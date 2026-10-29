import 'package:student_frontend/models/exam_eligibility_model.dart';
import 'package:student_frontend/provider/student_result_provider.dart';
import 'package:student_frontend/widgets/mock_test/reattempt_confirmation_dialog.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/pages/mock_test/active_exam_screen.dart';
import 'package:student_frontend/pages/mock_test/result_summary_screen.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';
import 'package:student_frontend/widgets/mock_test/student_exam_card.dart';

/// Screen displaying available exams for students with test type filtering
/// (Grand Mock Tests vs Course Tests).
class StudentMockTestScreen extends StatefulWidget {
  final String initialTestType;

  const StudentMockTestScreen({
    super.key,
    this.initialTestType = 'grand_mock',
  });

  @override
  State<StudentMockTestScreen> createState() => _StudentMockTestScreenState();
}

class _StudentMockTestScreenState extends State<StudentMockTestScreen> {
  final StudentExamService _examService = StudentExamService();
  final AuthService _authService = AuthService();
  // Start with a completed empty future so the widget always has a safe value
  // to render, including if initialization is interrupted before a request is
  // scheduled.
  Future<List<StudentExamModel>> _examsFuture =
      Future<List<StudentExamModel>>.value(const []);
  late String _selectedTestType;

  @override
  void initState() {
    super.initState();
    _selectedTestType = widget.initialTestType;
    _examsFuture = _examService.getAvailableExams(testType: _selectedTestType);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          context.read<StudentResultProvider>().fetchStudentResults(testType: _selectedTestType);
        } catch (_) {}
      }
    });
  }

  /// Initiates or refreshes the API call to fetch available tests for [testType].
  void _fetchExams([String? testType]) {
    final String type = testType ?? _selectedTestType;
    final Future<List<StudentExamModel>> nextFuture =
        _examService.getAvailableExams(testType: type);
    if (!mounted) return;
    setState(() {
      _selectedTestType = type;
      _examsFuture = nextFuture;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          context.read<StudentResultProvider>().fetchStudentResults(testType: type);
        } catch (_) {}
      }
    });
  }

  /// Handles starting an active exam session.
  /// If the exam is already completed, delegates to reattempt check.
  Future<void> _handleStartExam(StudentExamModel exam) async {
    if (exam.isCompleted) {
      await _handleReattempt(exam);
      return;
    }
    await _executeStartExam(exam);
  }

  /// Reattempt eligibility check and initiation flow.
  Future<void> _handleReattempt(StudentExamModel exam) async {
    // Show a loading indicator while checking backend eligibility
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    ExamEligibilityModel? eligibility;
    try {
      eligibility = await _examService.checkReattemptEligibility(exam.id);
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      final String errorMessage =
          e.toString().replaceAll('Exception: ', '').trim();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pop(); // dismiss loading dialog

    // If an attempt is already in progress, resume session directly
    if (eligibility.hasInProgressAttempt) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You have an exam session already in progress. Resuming exam...'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _executeStartExam(exam);
      return;
    }

    // If not eligible, show alert dialog explaining reason
    if (!eligibility.eligible) {
      final reasonMsg = eligibility.displayReason.isNotEmpty
          ? eligibility.displayReason
          : 'You are not eligible to reattempt this exam.';
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reattempt Not Allowed'),
          content: Text(reasonMsg),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    // Student is eligible: show confirmation dialog
    final confirmed = await ReattemptConfirmationDialog.show(
      context: context,
      exam: exam,
      eligibility: eligibility,
    );

    if (confirmed == true && mounted) {
      await _executeStartExam(exam);
    }
  }

  /// Executes starting or resuming an exam session after all pre-conditions are met.
  Future<void> _executeStartExam(StudentExamModel exam) async {
    // Security check: verify exam.courseId matches student's registeredCourseId
    if (exam.isCourseTest) {
      try {
        final user = await _authService.getCurrentUser();
        final studentIds = StudentExamService.getStudentCourseIdentifiers(user);
        final isMatch = StudentExamService.isExamMatchingStudentCourse(exam, user);

        debugPrint('[SECURITY] startExam -- studentCourseIds: $studentIds, examCourseId: ${exam.courseId}, examCourseName: ${exam.courseName}');

        if (studentIds.isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Your course information could not be verified. Please refresh your profile.',
              ),
              backgroundColor: Theme.of(context).colorScheme.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        if (!isMatch) {
          debugPrint('[SECURITY] ACCESS DENIED: exam (${exam.courseId} / ${exam.courseName}) != student ($studentIds)');
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'You do not have access to this exam. It belongs to a different course.',
              ),
              backgroundColor: Theme.of(context).colorScheme.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
      } catch (e) {
        debugPrint('[SECURITY] Could not verify course access: $e');
      }
    }

    // Show a modal loading indicator while fetching questions
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    try {
      final String examTypeContext = exam.testType ?? _selectedTestType;
      final ActiveExamModel activeExam =
          await _examService.startExam(exam.id, testType: examTypeContext);

      if (!mounted) return;

      // Close loading dialog
      Navigator.of(context).pop();

      // Navigate to ActiveExamScreen with testType context
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ActiveExamScreen(
            activeExam: activeExam,
            testType: examTypeContext,
          ),
        ),
      ).then((_) {
        if (mounted) {
          _fetchExams();
        }
      });
    } catch (e) {
      if (!mounted) return;

      // Close loading dialog
      Navigator.of(context).pop();

      final String errorMessage =
          e.toString().replaceAll('Exception: ', '').trim();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Opens ResultSummaryScreen for viewing a specific attempt or the latest result.
  void _handleViewResult(StudentExamModel exam, [String? resultId]) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ResultSummaryScreen(
          examId: exam.id,
          resultId: resultId ?? exam.latestResultId ?? exam.resultId,
          testType: exam.testType ?? _selectedTestType,
        ),
      ),
    ).then((_) {
      if (mounted) {
        _fetchExams();
      }
    });
  }

  /// Navigates to ResultSummaryScreen for viewing past result history.
  void _handleOpenResultHistory() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ResultSummaryScreen(
          testType: _selectedTestType,
        ),
      ),
    ).then((_) {
      if (mounted) {
        _fetchExams();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final enrolledCourses =
        context.watch<CourseProvider>().enrolledCourseObjects;
    final double screenWidth = MediaQuery.of(context).size.width;

    final bool isMobile = screenWidth < 640;
    final bool isTablet = screenWidth >= 640 && screenWidth < 1024;
    final double horizontalPadding = isMobile ? 16.0 : (isTablet ? 24.0 : 40.0);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: const CustomAppBar(),
      body: SingleChildScrollView(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: isMobile ? 24.0 : 36.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ---------------------------------------------------------
                  // 1. PAGE HEADER (Title, Tabs, Subtitle & Section Header)
                  // ---------------------------------------------------------
                  _buildPageHeader(context),
                  const SizedBox(height: 28),

                  // ---------------------------------------------------------
                  // 2. FUTURE BUILDER (Loading, Error, Empty, Data States)
                  // ---------------------------------------------------------
                  FutureBuilder<List<StudentExamModel>>(
                    future: _examsFuture,
                    builder: (context, snapshot) {
                      // Loading State
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 80),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: colorScheme.primary,
                            ),
                          ),
                        );
                      }

                      // Error State
                      if (snapshot.hasError) {
                        final String errorMessage = snapshot.error
                                ?.toString()
                                .replaceAll('Exception: ', '') ??
                            'Failed to load tests. Please try again.';

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 60),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  size: 52,
                                  color: colorScheme.error,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  errorMessage.contains('Course information is not available') 
                                    ? 'Course Information Missing'
                                    : 'Unable to Load Tests',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: colorScheme.error,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  child: Text(
                                    errorMessage.contains('Course information is not available')
                                      ? 'Course information is not available.\nPlease refresh your profile or contact the academy.'
                                      : errorMessage,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                FilledButton.icon(
                                  onPressed: () => _fetchExams(),
                                  icon: const Icon(Icons.refresh_rounded, size: 18),
                                  label: const Text('Retry'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: colorScheme.primary,
                                    foregroundColor: colorScheme.onPrimary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final List<StudentExamModel> exams = snapshot.data ?? [];

                      // Empty State
                      if (exams.isEmpty) {
                        final bool isCourse = _selectedTestType == 'course_test';
                        final String emptyTitle = isCourse
                            ? 'No Course Tests available for your course.'
                            : 'No Grand Mock Tests available at the moment.';
                        final String emptySubtitle = isCourse
                            ? 'New course tests will appear here when they are published.'
                            : 'New mock tests will appear here when they are published.';

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 60),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isCourse
                                      ? Icons.menu_book_outlined
                                      : Icons.quiz_outlined,
                                  size: 52,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  emptyTitle,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: colorScheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  child: Text(
                                    emptySubtitle,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                IconButton.filledTonal(
                                  onPressed: () => _fetchExams(),
                                  icon: const Icon(Icons.refresh_rounded),
                                  tooltip: 'Refresh',
                                  style: IconButton.styleFrom(
                                    foregroundColor: colorScheme.primary,
                                    backgroundColor: colorScheme.primaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      // Data State: Responsive Grid
                      return _buildResponsiveGrid(
                        context,
                        exams,
                        enrolledCourses,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds the page header with Title, Test Type Filter Tabs, Subtitle, and Section Header Row.
  Widget _buildPageHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isCourse = _selectedTestType == 'course_test';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Title Row
        Text(
          isCourse ? 'Course Tests' : 'Grand Mock Tests',
          style: (theme.textTheme.headlineLarge ?? theme.textTheme.headlineMedium)?.copyWith(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),

        // Subtitle
        Text(
          isCourse
              ? 'Chapter-wise evaluations, module drills, and curriculum assessments to test your topic mastery.'
              : 'Full-length, timed simulations of the medical entrance exam — attempt, review, and track your progress.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),

        // ---------------------------------------------------------------------
        // TEST TYPE FILTER TABS
        // ---------------------------------------------------------------------
        _buildTestTypeFilterTabs(context),
        const SizedBox(height: 24),

        // Section Header Row: "AVAILABLE TESTS" & "Result History"
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              isCourse ? 'AVAILABLE COURSE TESTS' : 'AVAILABLE GRAND MOCKS',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurfaceVariant,
                letterSpacing: 1.2,
                fontSize: 15,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.refresh_rounded, size: 20, color: colorScheme.primary),
                  tooltip: 'Refresh Tests',
                  onPressed: () => _fetchExams(),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: _handleOpenResultHistory,
                  icon: Icon(
                    Icons.history_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  label: Text(
                    'Result History',
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Divider(height: 1),
      ],
    );
  }

  /// Builds a segmented pill-tab bar allowing students to switch between
  /// "Grand Mock Tests" and "Course Tests".
  Widget _buildTestTypeFilterTabs(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      padding: const EdgeInsets.all(4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool isNarrow = constraints.maxWidth < 420;

          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildFilterTabItem(
                context,
                title: 'Grand Mock Tests',
                typeKey: 'grand_mock',
                icon: Icons.military_tech_rounded,
                isNarrow: isNarrow,
              ),
              _buildFilterTabItem(
                context,
                title: 'Course Tests',
                typeKey: 'course_test',
                icon: Icons.menu_book_rounded,
                isNarrow: isNarrow,
              ),
            ],
          );
        },
      ),
    );
  }

  /// Single Tab Button widget
  Widget _buildFilterTabItem(
    BuildContext context, {
    required String title,
    required String typeKey,
    required IconData icon,
    required bool isNarrow,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isSelected = _selectedTestType == typeKey;

    return InkWell(
      onTap: () {
        if (_selectedTestType != typeKey) {
          _fetchExams(typeKey);
        }
      },
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 14 : 20,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: isSelected ? colorScheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isSelected
              ? Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.25),
                  width: 1,
                )
              : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds a responsive grid of StudentExamCard widgets.
  Widget _buildResponsiveGrid(
    BuildContext context,
    List<StudentExamModel> exams,
    List<CourseModel> enrolledCourses,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = MediaQuery.sizeOf(context).width;
        final double maxWidth = (constraints.maxWidth.isFinite && constraints.maxWidth > 0)
            ? constraints.maxWidth
            : (screenWidth > 0 ? screenWidth : 360.0);

        int crossAxisCount = 3;
        if (maxWidth < 640) {
          crossAxisCount = 1;
        } else if (maxWidth < 980) {
          crossAxisCount = 2;
        }

        const double spacing = 20.0;
        final double totalSpacing = spacing * (crossAxisCount - 1);
        final double calculatedWidth = (maxWidth - totalSpacing) / crossAxisCount;
        final double itemWidth = (calculatedWidth > 0 && calculatedWidth.isFinite)
            ? calculatedWidth
            : maxWidth;

        StudentResultProvider? resultProvider;
        try {
          resultProvider = context.watch<StudentResultProvider>();
        } catch (_) {
          resultProvider = null;
        }

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: exams.map((exam) {
            final availableResults =
                resultProvider?.getResultsForExam(exam.id) ?? const [];

            return SizedBox(
              width: itemWidth,
              child: StudentExamCard(
                exam: exam,
                availableResults: availableResults,
                courseLabel: exam.isCourseTest
                    ? resolveStudentExamCourseLabel(exam, enrolledCourses)
                    : null,
                onStartTest: () => _handleStartExam(exam),
                onContinueTest: () => _handleStartExam(exam),
                onReattempt: () => _handleReattempt(exam),
                onViewResult: () => _handleViewResult(exam),
                onViewResultWithId: (resultId) => _handleViewResult(exam, resultId),
                onActionPressed: () {
                  if (exam.isCompleted) {
                    _handleViewResult(exam);
                  } else {
                    _handleStartExam(exam);
                  }
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
