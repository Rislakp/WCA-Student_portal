import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/auth/sign_up_screen.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/pages/mock_test/active_exam_screen.dart';
import 'package:student_frontend/pages/mock_test/all_mock_tests_screen.dart';
import 'package:student_frontend/pages/mock_test/result_summary_screen.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

class MockTestSection extends StatefulWidget {
  const MockTestSection({super.key});

  @override
  State<MockTestSection> createState() => _MockTestSectionState();
}

class _MockTestSectionState extends State<MockTestSection> {
  final StudentExamService _examService = StudentExamService();
  final AuthService _authService = AuthService();

  bool _isLoggedIn = false;
  bool _isLoading = true;
  List<StudentExamModel> _exams = [];

  @override
  void initState() {
    super.initState();
    _checkAuthAndFetchExams();
    CustomAppBar.authNotifier.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    CustomAppBar.authNotifier.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (mounted) {
      _checkAuthAndFetchExams(forceRefresh: true);
    }
  }

  Future<void> _checkAuthAndFetchExams({bool forceRefresh = false}) async {
    if (_exams.isEmpty) {
      setState(() {
        _isLoading = true;
      });
    }

    final bool loggedIn = await _authService.isLoggedIn();
    if (!mounted) return;

    if (_isLoggedIn != loggedIn) {
      setState(() {
        _isLoggedIn = loggedIn;
      });
    }

    if (loggedIn) {
      try {
        // The dashboard homepage preview shows Grand Mock Tests.
        // We explicitly request testType: 'grand_mock' so no courseId filter
        // is applied — Grand Mock Tests are global and need no course association.
        final List<StudentExamModel> apiExams =
            await _examService.getAvailableExams(
          testType: 'grand_mock',
          forceRefresh: forceRefresh,
        );
        if (!mounted) return;

        setState(() {
          _exams = apiExams;
          _isLoading = false;
        });
      } catch (e) {
        if (!mounted) return;
        debugPrint("Error loading student exams from API: $e");
        setState(() {
          if (_exams.isEmpty) _exams = [];
          _isLoading = false;
        });
      }
    } else {
      // Guest mode: hide mock tests or show empty
      setState(() {
        _exams = [];
        _isLoading = false;
      });
    }
  }

  /// Handles starting an exam for authenticated students
  Future<void> _handleStartExam(StudentExamModel exam) async {
    if (!_isLoggedIn) {
      SignupScreen.show(context);
      return;
    }

    if (exam.isAttempted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This exam has already been completed and cannot be re-attempted.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }


    // Security check: verify exam.courseId matches student's registeredCourseId
    // for course-specific tests. Grand mock tests are globally accessible.
    if (exam.isCourseTest) {
      try {
        final user = await _authService.getCurrentUser();
        final studentIds = StudentExamService.getStudentCourseIdentifiers(user);
        final isMatch = StudentExamService.isExamMatchingStudentCourse(exam, user);

        debugPrint('[SECURITY] dashboard startExam -- studentCourseIds: $studentIds, examCourseId: ${exam.courseId}, examCourseName: ${exam.courseName}');

        if (studentIds.isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Your course information could not be verified. Please refresh.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        if (!isMatch) {
          debugPrint('[SECURITY] ACCESS DENIED: exam (${exam.courseId} / ${exam.courseName}) != student ($studentIds)');
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('You do not have access to this exam.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
      } catch (e) {
        debugPrint('[SECURITY] Could not verify course access: $e');
      }
    }
    // Show modal loading indicator
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    try {
      final String examTypeContext = exam.testType ?? 'grand_mock';
      final ActiveExamModel activeExam =
          await _examService.startExam(exam.id, testType: examTypeContext);

      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog

      // Navigate to existing ActiveExamScreen
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ActiveExamScreen(
            activeExam: activeExam,
            testType: examTypeContext,
          ),
        ),
      ).then((_) {
        if (mounted) {
          _checkAuthAndFetchExams();
        }
      });
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog

      final String err = e.toString().replaceAll('Exception: ', '').trim();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err.isNotEmpty
                ? err
                : 'Unable to start exam session. Please try again.',
          ),
          backgroundColor: const Color(0xFF5F0515),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _navigateToAllMockTests() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AllMockTestsScreen()),
    ).then((_) {
      if (mounted) {
        _checkAuthAndFetchExams();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final bool isMobile = width < 640;

        int columns = 3;
        if (width < 640) {
          columns = 1;
        } else if (width < 1080) {
          columns = 2;
        }

        return Container(
          width: double.infinity,
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // =============================================================
              // 1. SECTION HEADER
              // =============================================================
              _buildSectionHeader(isMobile),
              const SizedBox(height: 32),

              // =============================================================
              // 2. MOCK TESTS GRID OR LOADING
              // =============================================================
              if (_isLoading && _exams.isEmpty)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                )
              else if (_exams.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      'No mock tests available at the moment.',
                      style: GoogleFonts.inter(
                        fontSize: 19,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                )
              else if (isMobile)
                // Single horizontal scrolling row showcase for mobile view
                SizedBox(
                  height: 390,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    clipBehavior: Clip.none,
                    itemCount: _exams.length.clamp(0, 5),
                    separatorBuilder: (_, __) => const SizedBox(width: 16),
                    itemBuilder: (context, index) {
                      final exam = _exams[index];
                      return SizedBox(
                        width: (width - 48).clamp(280.0, 330.0),
                        child: _MockTestCard(
                          exam: exam,
                          isLoggedIn: _isLoggedIn,
                          onStartExam: () => _handleStartExam(exam),
                          onAuthRequired: () => SignupScreen.show(context),
                          onLoginRequired: () => LoginScreen.show(context),
                        ),
                      );
                    },
                  ),
                )
              else
                // Fixed single-row showcase on desktop/tablet (strictly limited to 1 row of up to 3 cards)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _exams.length.clamp(0, columns),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 20,
                    mainAxisSpacing: 20,
                    mainAxisExtent: 365,
                  ),
                  itemBuilder: (context, index) {
                    final exam = _exams[index];
                    return _MockTestCard(
                      exam: exam,
                      isLoggedIn: _isLoggedIn,
                      onStartExam: () => _handleStartExam(exam),
                      onAuthRequired: () => SignupScreen.show(context),
                      onLoginRequired: () => LoginScreen.show(context),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSectionHeader(bool isMobile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Badge Chip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.primaryBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.circle, size: 8, color: AppColors.primary),
              SizedBox(width: 8),
              Text(
                'MOCK TESTS',
                style: TextStyle(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  letterSpacing: 1.0,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Heading + "View All" Action
        if (isMobile) ...[
          Text(
            "Test Your Preparation",
            style: GoogleFonts.inter(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Attempt realistic medical entrance mock tests and measure your preparation with confidence.",
            style: GoogleFonts.inter(
              fontSize: 18,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _navigateToAllMockTests,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            label: const Text('View All Mock Tests'),
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            iconAlignment: IconAlignment.end,
          ),
        ] else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Test Your Preparation",
                      style: GoogleFonts.inter(
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "Attempt realistic medical entrance mock tests and measure your preparation with confidence.",
                      style: GoogleFonts.inter(
                        fontSize: 19,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              OutlinedButton.icon(
                onPressed: _navigateToAllMockTests,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.border),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                label: const Text(
                  'View All Mock Tests →',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Premium Medical Entrance Mock Test Card
// -----------------------------------------------------------------------------
class _MockTestCard extends StatefulWidget {
  final StudentExamModel exam;
  final bool isLoggedIn;
  final VoidCallback onStartExam;
  final VoidCallback onAuthRequired;
  final VoidCallback onLoginRequired;

  const _MockTestCard({
    required this.exam,
    required this.isLoggedIn,
    required this.onStartExam,
    required this.onAuthRequired,
    required this.onLoginRequired,
  });

  @override
  State<_MockTestCard> createState() => _MockTestCardState();
}

class _MockTestCardState extends State<_MockTestCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final exam = widget.exam;
    final bool isCompleted = exam.isAttempted;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isHovered ? AppColors.primary : AppColors.border,
            width: _isHovered ? 1.5 : 1.0,
          ),
          boxShadow: _isHovered ? AppColors.hoverShadow : AppColors.softShadow,
        ),
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Top Badges Row: Exam Pattern Tag & Status
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.primaryBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.quiz_rounded,
                            size: 13, color: AppColors.primary),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'FULL SIMULATION',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                              letterSpacing: 0.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.isLoggedIn && isCompleted)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: const Text(
                      'COMPLETED',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  )
                else if (widget.isLoggedIn && exam.isInProgress)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: const Text(
                      'IN PROGRESS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFB45309),
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'TIMED EXAM',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. Exam Title
            Text(
              exam.title.isNotEmpty ? exam.title : 'Grand Mock Test',
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
                height: 1.25,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),

            // 3. Short Description
            Text(
              'Full-length examination simulation designed to evaluate your national entrance rank.',
              style: GoogleFonts.inter(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),

            // 4. Metric Stats Box (200 Questions, 800 Marks, 180 Mins, Marking)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildMetricItem(
                      icon: Icons.help_outline_rounded,
                      label: 'Questions',
                      value: '${exam.totalQuestions}',
                    ),
                  ),
                  Container(width: 1, height: 26, color: const Color(0xFFCBD5E1)),
                  Expanded(
                    child: _buildMetricItem(
                      icon: Icons.emoji_events_outlined,
                      label: 'Marks',
                      value: '${exam.totalMarks}',
                    ),
                  ),
                  Container(width: 1, height: 26, color: const Color(0xFFCBD5E1)),
                  Expanded(
                    child: _buildMetricItem(
                      icon: Icons.timer_outlined,
                      label: 'Duration',
                      value: '${exam.durationMinutes}m',
                    ),
                  ),
                ],
              ),
            ),

            const Spacer(),

            // 5. Access Control & CTA Button
            if (!widget.isLoggedIn) ...[
              // Logged-out access state
              Row(
                children: const [
                  Icon(Icons.lock_outline_rounded,
                      size: 13, color: Color(0xFF64748B)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Registration required to attend the mock test.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: widget.onAuthRequired,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF5F0515), // Deep Wine
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                  label: Text(
                    'Sign Up to Attend',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ] else ...[
              // Logged-in student action
              SizedBox(
                width: double.infinity,
                height: 42,
                child: isCompleted
                    ? OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ResultSummaryScreen(
                                examId: exam.id,
                                resultId: exam.resultId,
                                testType: exam.testType ?? 'grand_mock',
                              ),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(
                            color: AppColors.primary,
                            width: 1.5,
                          ),
                          foregroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.analytics_outlined, size: 16),
                        label: Text(
                          'View Result >',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    : ElevatedButton.icon(
                        onPressed: widget.onStartExam,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: exam.isInProgress
                              ? const Color(0xFFD97706)
                              : AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: Icon(
                          exam.isInProgress
                              ? Icons.play_circle_outline_rounded
                              : Icons.play_circle_fill_rounded,
                          size: 16,
                        ),
                        label: Text(
                          exam.isInProgress
                              ? 'Continue Mock Test >'
                              : 'Start Mock Test >',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: AppColors.primary),
            const SizedBox(width: 4),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
