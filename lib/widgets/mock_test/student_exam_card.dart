import 'package:student_frontend/models/student_result_model.dart';
import 'package:flutter/material.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/widgets/mock_test/attempt_history_dialog.dart';
import 'package:student_frontend/widgets/mock_test/reattempt_confirmation_dialog.dart';

/// Reusable Exam Card widget for the Student Portal Mock Test screens.
///
/// Supports:
/// - Start Test / Continue Test / View Result flows.
/// - Reattempt option for completed Course Test cards alongside View Result.
/// - Performance overview section displaying Latest Score, Best Score, and Total Attempts.
/// - Expandable attempt-history breakdown with mock/preview disclaimers.
class StudentExamCard extends StatefulWidget {
  final StudentExamModel exam;
  final String? courseLabel;
  final VoidCallback? onActionPressed;
  final VoidCallback? onStartTest;
  final VoidCallback? onContinueTest;
  final VoidCallback? onViewResult;
  final void Function(String? resultId)? onViewResultWithId;
  final VoidCallback? onReattempt;
  final bool? isCourseTest;
  final List<StudentResult>? availableResults;

  const StudentExamCard({
    super.key,
    required this.exam,
    this.courseLabel,
    this.onActionPressed,
    this.onStartTest,
    this.onContinueTest,
    this.onViewResult,
    this.onViewResultWithId,
    this.onReattempt,
    this.isCourseTest,
    this.availableResults,
  });

  @override
  State<StudentExamCard> createState() => _StudentExamCardState();
}

class _StudentExamCardState extends State<StudentExamCard> {
  bool _isHistoryExpanded = false;

  bool get _isCourseTest => widget.isCourseTest ?? widget.exam.isCourseTest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isCompleted = widget.exam.isCompleted;

    return Card(
      elevation: 0,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // -----------------------------------------------------------
            // 1. Header Row: Title & Difficulty/Pattern Badge
            // -----------------------------------------------------------
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    widget.exam.title.isNotEmpty
                        ? widget.exam.title
                        : 'Grand Mock Test',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                _buildPatternBadge(context),
              ],
            ),
            if (_isCourseTest &&
                (widget.courseLabel?.trim().isNotEmpty ?? false)) ...[
              const SizedBox(height: 8),
              _buildCourseBadge(context, widget.courseLabel!.trim()),
            ],
            const SizedBox(height: 14),

            // -----------------------------------------------------------
            // 2. Stats Row: Questions, Marks, Duration
            // -----------------------------------------------------------
            _buildStatsRow(context),
            const SizedBox(height: 16),

            // -----------------------------------------------------------
            // 3. Score & Performance Section (Conditional: Completed)
            // -----------------------------------------------------------
            if (isCompleted) ...[
              if (_isCourseTest) ...[
                _buildCourseTestResultSection(context),
              ] else if (widget.exam.previousScore != null || widget.exam.latestScore != null) ...[
                _buildPreviousScoreContainer(context),
              ],
              const SizedBox(height: 16),
            ],

            const Divider(height: 1),
            const SizedBox(height: 14),

            // -----------------------------------------------------------
            // 4. Action Row: Status Badge & Action Button(s)
            // -----------------------------------------------------------
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 10,
              children: [
                _buildStatusBadge(context),
                _buildActionButton(context),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCourseBadge(BuildContext context, String label) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      constraints: const BoxConstraints(maxWidth: double.infinity),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.secondary.withValues(alpha: 0.22)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: colorScheme.secondary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  /// Builds a small header badge dynamically showing 'Course Test' or 'Grand Mock'.
  Widget _buildPatternBadge(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isCourse = _isCourseTest;

    final Color badgeBg = colorScheme.primary.withValues(alpha: 0.08);
    final Color badgeBorder = colorScheme.primary.withValues(alpha: 0.25);
    final Color badgeText = colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: badgeBorder,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isCourse ? Icons.menu_book_rounded : Icons.military_tech_rounded,
            size: 13,
            color: badgeText,
          ),
          const SizedBox(width: 5),
          Text(
            isCourse ? 'Course Test' : 'Grand Mock',
            style: theme.textTheme.labelSmall?.copyWith(
              color: badgeText,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the stats row with 3 muted icons and labels.
  Widget _buildStatsRow(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        _buildStatItem(
          context,
          icon: Icons.help_outline_rounded,
          label: '${widget.exam.totalQuestions} Qs',
          color: colorScheme.onSurfaceVariant,
        ),
        _buildStatItem(
          context,
          icon: Icons.timer_outlined,
          label: '${widget.exam.durationMinutes} mins',
          color: colorScheme.onSurfaceVariant,
        ),
        _buildStatItem(
          context,
          icon: Icons.emoji_events_outlined,
          label: '${widget.exam.totalMarks} Marks',
          color: colorScheme.onSurfaceVariant,
        ),
      ],
    );
  }

  Widget _buildStatItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
  }) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  /// Standard previous score banner for grand mock exams.
  Widget _buildPreviousScoreContainer(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.18),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                Icons.analytics_outlined,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Previous Score',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Text(
            '${widget.exam.latestScore ?? widget.exam.previousScore} / ${widget.exam.totalMarks}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  /// Enhanced result section for completed Course Test cards.
  ///
  /// Displays:
  /// - Latest Score (shows existing score where available)
  /// - Best Score
  /// - Total Attempts
  /// - Attempt History expandable toggle & layout
  Widget _buildCourseTestResultSection(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final attempts = ExamAttemptHistoryResolver.resolve(
      exam: widget.exam,
      availableResults: widget.availableResults,
    );

    final num? latestScoreNum = widget.exam.latestScore ??
        widget.exam.previousScore ??
        (attempts.isNotEmpty ? attempts.last.score : null);

    final num bestScoreNum = widget.exam.bestScore ??
        (attempts.isNotEmpty
            ? attempts.map((a) => a.score).reduce((a, b) => a > b ? a : b)
            : (latestScoreNum ?? 0));

    final int totalAttemptsCount = widget.exam.totalAttempts > 0
        ? widget.exam.totalAttempts
        : attempts.length;

    final String latestScoreText = latestScoreNum != null
        ? '$latestScoreNum / ${widget.exam.totalMarks}'
        : '-- / ${widget.exam.totalMarks}';

    final String bestScoreText = '$bestScoreNum / ${widget.exam.totalMarks}';

    return Container(
      key: const Key('course_test_result_section'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.18),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // -------------------------------------------------------------
          // Header: "Result Overview" + Attempt History Toggle Button
          // -------------------------------------------------------------
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.analytics_outlined,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Result Overview',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              InkWell(
                key: Key('attempt_history_toggle_${widget.exam.id}'),
                onTap: () {
                  setState(() {
                    _isHistoryExpanded = !_isHistoryExpanded;
                  });
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _isHistoryExpanded ? 'Hide History' : 'Attempt History',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        _isHistoryExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // -------------------------------------------------------------
          // 3 Metric Tiles: Latest Score, Best Score, Total Attempts
          // -------------------------------------------------------------
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 360;

              if (isNarrow) {
                return Column(
                  children: [
                    _buildStatTile(
                      context,
                      icon: Icons.flag_outlined,
                      title: 'Latest Score',
                      subtitle: 'Previous Score',
                      value: latestScoreText,
                    ),
                    const SizedBox(height: 6),
                    _buildStatTile(
                      context,
                      icon: Icons.emoji_events_outlined,
                      title: 'Best Score',
                      value: bestScoreText,
                    ),
                    const SizedBox(height: 6),
                    _buildStatTile(
                      context,
                      icon: Icons.replay_rounded,
                      title: 'Total Attempts',
                      value: '$totalAttemptsCount',
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(
                    child: _buildStatTile(
                      context,
                      icon: Icons.flag_outlined,
                      title: 'Latest Score',
                      subtitle: 'Previous Score',
                      value: latestScoreText,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildStatTile(
                      context,
                      icon: Icons.emoji_events_outlined,
                      title: 'Best Score',
                      value: bestScoreText,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildStatTile(
                      context,
                      icon: Icons.replay_rounded,
                      title: 'Total Attempts',
                      value: '$totalAttemptsCount',
                    ),
                  ),
                ],
              );
            },
          ),

          // -------------------------------------------------------------
          // Expandable Attempt History Layout
          // -------------------------------------------------------------
          if (_isHistoryExpanded) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            AttemptHistoryView(
              attempts: attempts,
              showPreviewBanner: attempts.any((a) => a.isPreview),
              onViewResult: widget.onViewResultWithId,
              onOpenFullDialog: () {
                AttemptHistoryDialog.show(
                  context: context,
                  exam: widget.exam,
                  attempts: attempts,
                  onViewResult: widget.onViewResultWithId,
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required String value,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: colorScheme.primary,
              fontSize: 12,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                fontSize: 9,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  /// Builds the status badge (Completed vs In Progress vs Not Started).
  Widget _buildStatusBadge(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final String label;
    final Color bgColor;
    final Color textColor;
    final Color borderColor;
    final IconData icon;

    if (widget.exam.isCompleted) {
      label = 'Completed';
      bgColor = const Color(0xFFDCFCE7); // Soft Green
      textColor = const Color(0xFF15803D); // Forest Green
      borderColor = const Color(0xFF86EFAC);
      icon = Icons.check_circle_outline_rounded;
    } else if (widget.exam.isInProgress) {
      label = 'In Progress';
      bgColor = const Color(0xFFFEF3C7); // Soft Amber
      textColor = const Color(0xFFB45309); // Dark Amber
      borderColor = const Color(0xFFFDE68A);
      icon = Icons.timelapse_rounded;
    } else {
      label = 'Not Started';
      bgColor = colorScheme.surfaceContainerHighest.withValues(alpha: 0.5);
      textColor = colorScheme.onSurfaceVariant;
      borderColor = colorScheme.outlineVariant;
      icon = Icons.radio_button_unchecked_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: textColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Triggers the Reattempt confirmation dialog prior to callback execution.
  Future<void> _handleReattemptPressed() async {
    if (widget.onReattempt != null) {
      widget.onReattempt!();
      return;
    }

    final confirmed = await ReattemptConfirmationDialog.show(
      context: context,
      exam: widget.exam,
      courseLabel: widget.courseLabel,
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Reattempt confirmed for "${widget.exam.title}".',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Builds the action button(s):
  /// - Completed Course Test: BOTH 'View Result >' AND 'Reattempt'
  /// - Completed Grand Mock: 'View Result >'
  /// - In Progress: 'Continue Test >'
  /// - Not Started: 'Start Test >'
  Widget _buildActionButton(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isCourse = _isCourseTest;

    if (widget.exam.isCompleted) {
      if (isCourse) {
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: Key('view_result_button_${widget.exam.id}'),
              onPressed: widget.onViewResult ?? widget.onActionPressed,
              icon: const Icon(Icons.analytics_outlined, size: 15),
              label: const Text('View Result >'),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: colorScheme.primary,
                  width: 1.5,
                ),
                foregroundColor: colorScheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                textStyle: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            ElevatedButton.icon(
              key: Key('reattempt_button_${widget.exam.id}'),
              onPressed: _handleReattemptPressed,
              icon: const Icon(Icons.replay_rounded, size: 15),
              label: const Text('Reattempt'),
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                textStyle: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        );
      }

      return OutlinedButton.icon(
        key: Key('view_result_button_${widget.exam.id}'),
        onPressed: widget.onViewResult ?? widget.onActionPressed,
        icon: const Icon(Icons.analytics_outlined, size: 15),
        label: const Text('View Result >'),
        style: OutlinedButton.styleFrom(
          side: BorderSide(
            color: colorScheme.primary,
            width: 1.5,
          ),
          foregroundColor: colorScheme.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          textStyle: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      );
    }

    if (widget.exam.isInProgress) {
      return ElevatedButton.icon(
        onPressed: widget.onContinueTest ?? widget.onActionPressed,
        icon: const Icon(Icons.play_circle_outline_rounded, size: 15),
        label: const Text('Continue Test >'),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: const Color(0xFFD97706), // Amber-600
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          textStyle: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      );
    }

    return ElevatedButton(
      onPressed: widget.onStartTest ??
          widget.onActionPressed ??
          () {
            debugPrint('Exam selected: ${widget.exam.id} (${widget.exam.title})');
          },
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        textStyle: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
      child: const Text('Start Test >'),
    );
  }
}

/// Resolves a display label from the test's existing course fields, then from
/// the already-loaded enrolled course list. Returns null when no association
/// is available so the UI can omit the badge.
String? resolveStudentExamCourseLabel(
  StudentExamModel exam,
  List<CourseModel> enrolledCourses,
) {
  final examIdentifiers = StudentExamService.getExamCourseIdentifiers(exam);

  // 1. Look for enrolled course that matches any of the exam's identifiers
  for (final course in enrolledCourses) {
    final cId = course.canonicalCourseId.trim().toLowerCase();
    final mId = course.id.trim().toLowerCase();
    final cTitle = course.title.trim().toLowerCase();
    if ((cId.isNotEmpty && examIdentifiers.contains(cId)) ||
        (mId.isNotEmpty && examIdentifiers.contains(mId)) ||
        (cTitle.isNotEmpty && examIdentifiers.contains(cTitle))) {
      final title = course.title.trim();
      if (title.isNotEmpty) return title;
    }
  }

  // 2. Direct course name on the exam
  final directName = exam.courseName?.trim();
  if (directName != null && directName.isNotEmpty) return directName;

  // 3. Exam course names list
  if (exam.courseNames.isNotEmpty) {
    final validNames =
        exam.courseNames.where((n) => n.trim().isNotEmpty).toList();
    if (validNames.isNotEmpty) return validNames.join(', ');
  }

  return null;
}
