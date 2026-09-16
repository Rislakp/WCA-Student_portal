import 'package:flutter/material.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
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
  late Future<List<StudentExamModel>> _examsFuture;
  late String _selectedTestType;

  @override
  void initState() {
    super.initState();
    _selectedTestType = widget.initialTestType;
    _fetchExams(_selectedTestType);
  }

  /// Initiates or refreshes the API call to fetch available tests for [testType].
  void _fetchExams([String? testType]) {
    final String type = testType ?? _selectedTestType;
    setState(() {
      _selectedTestType = type;
      _examsFuture = _examService.getAvailableExams(testType: type);
    });
  }

  /// Handles starting an active exam session by fetching questions and navigating.
  Future<void> _handleStartExam(StudentExamModel exam) async {
    // Guard: Prevent re-attempting an already completed exam
    if (exam.isAttempted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'This exam has already been completed and cannot be attempted again.',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Show a modal loading indicator while fetching questions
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

      // Display SnackBar with Theme error background
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
                                  'Unable to Load Tests',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: colorScheme.error,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  child: Text(
                                    errorMessage,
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
                            ? 'No Course Tests available at the moment.'
                            : 'No Grand Mock Tests available at the moment.';
                        final String emptySubtitle = isCourse
                            ? 'Curriculum tests and module assessments for your enrolled courses will appear here.'
                            : 'Please check back later for upcoming entrance examination simulations.';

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
                      return _buildResponsiveGrid(context, exams);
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
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount = 3;
        if (constraints.maxWidth < 640) {
          crossAxisCount = 1;
        } else if (constraints.maxWidth < 980) {
          crossAxisCount = 2;
        }

        const double spacing = 20.0;
        final double totalSpacing = spacing * (crossAxisCount - 1);
        final double itemWidth =
            (constraints.maxWidth - totalSpacing) / crossAxisCount;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: exams.map((exam) {
            return SizedBox(
              width: itemWidth,
              child: StudentExamCard(
                exam: exam,
                onActionPressed:
                    exam.isAttempted ? null : () => _handleStartExam(exam),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
