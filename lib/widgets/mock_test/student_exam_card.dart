import 'package:flutter/material.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/services/student_exam_service.dart';

/// Reusable Exam Card widget for the Student Portal Grand Mock Test screen.
class StudentExamCard extends StatelessWidget {
  final StudentExamModel exam;
  final String? courseLabel;
  final VoidCallback? onActionPressed;
  final VoidCallback? onStartTest;
  final VoidCallback? onContinueTest;
  final VoidCallback? onViewResult;
  final VoidCallback? onReattempt;

  const StudentExamCard({
    super.key,
    required this.exam,
    this.courseLabel,
    this.onActionPressed,
    this.onStartTest,
    this.onContinueTest,
    this.onViewResult,
    this.onReattempt,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isCompleted = exam.isCompleted;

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
                    exam.title.isNotEmpty ? exam.title : 'Grand Mock Test',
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
            if (exam.isCourseTest &&
                (courseLabel?.trim().isNotEmpty ?? false)) ...[
              const SizedBox(height: 8),
              _buildCourseBadge(context, courseLabel!.trim()),
            ],
            const SizedBox(height: 14),

            // -----------------------------------------------------------
            // 2. Stats Row: Questions, Marks, Duration
            // -----------------------------------------------------------
            _buildStatsRow(context),
            const SizedBox(height: 16),

            // -----------------------------------------------------------
            // 3. Previous Score Container (Conditional: Attempted & score exists)
            // -----------------------------------------------------------
            if (isCompleted && exam.previousScore != null) ...[
              _buildPreviousScoreContainer(context),
              const SizedBox(height: 16),
            ],

            const Divider(height: 1),
            const SizedBox(height: 14),

            // -----------------------------------------------------------
            // 4. Action Row: Status Badge & Primary Action Button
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
    final bool isCourse = exam.isCourseTest;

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
          label: '${exam.totalQuestions} Qs',
          color: colorScheme.onSurfaceVariant,
        ),
        _buildStatItem(
          context,
          icon: Icons.timer_outlined,
          label: '${exam.durationMinutes} mins',
          color: colorScheme.onSurfaceVariant,
        ),
        _buildStatItem(
          context,
          icon: Icons.emoji_events_outlined,
          label: '${exam.totalMarks} Marks',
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

  /// Builds the full-width previous score banner showing score / totalMarks.
  Widget _buildPreviousScoreContainer(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final latest = exam.latestScore ?? exam.previousScore;
    final best = exam.bestScore ?? exam.previousScore;
    final attempts = exam.totalAttempts > 0 ? exam.totalAttempts : 1;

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
      child: Column(
        children: [
          Row(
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
                    'Latest Score',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Text(
                '$latest / ${exam.totalMarks}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (best != null && best != latest) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Best Score',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '$best / ${exam.totalMarks}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
          if (attempts > 1) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total Attempts',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '$attempts',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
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

    if (exam.isCompleted) {
      label = 'Completed';
      bgColor = const Color(0xFFDCFCE7); // Soft Green
      textColor = const Color(0xFF15803D); // Forest Green
      borderColor = const Color(0xFF86EFAC);
      icon = Icons.check_circle_outline_rounded;
    } else if (exam.isInProgress) {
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

  /// Builds the primary action button based on the actual status:
  /// - Completed: 'View Result >'
  /// - In Progress: 'Continue Test >'
  /// - Not Started: 'Start Test >'
  Widget _buildActionButton(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (exam.isCompleted) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: onViewResult ?? onActionPressed,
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
            onPressed: onReattempt ?? onStartTest ?? onActionPressed,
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

    if (exam.isInProgress) {
      return ElevatedButton.icon(
        onPressed: onContinueTest ?? onActionPressed,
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
      onPressed: onStartTest ??
          onActionPressed ??
          () {
            debugPrint('Exam selected: ${exam.id} (${exam.title})');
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
    final validNames = exam.courseNames.where((n) => n.trim().isNotEmpty).toList();
    if (validNames.isNotEmpty) return validNames.join(', ');
  }

  return null;
}
