import 'package:student_frontend/models/exam_eligibility_model.dart';
import 'package:flutter/material.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/models/student_exam_model.dart';

/// Confirmation dialog presented to students prior to initiating a reattempt
/// on a completed Course Test.
///
/// Clarifies that:
/// 1. A new test session will be started.
/// 2. Previous attempt records and scores remain safely preserved and accessible.
class ReattemptConfirmationDialog extends StatelessWidget {
  final StudentExamModel exam;
  final String? courseLabel;
  final ExamEligibilityModel? eligibility;

  const ReattemptConfirmationDialog({
    super.key,
    required this.exam,
    this.courseLabel,
    this.eligibility,
  });

  /// Static helper to display the dialog.
  static Future<bool?> show({
    required BuildContext context,
    required StudentExamModel exam,
    String? courseLabel,
    ExamEligibilityModel? eligibility,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ReattemptConfirmationDialog(
        exam: exam,
        courseLabel: courseLabel,
        eligibility: eligibility,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final mediaQuery = MediaQuery.of(context);
    final bool isMobile = mediaQuery.size.width < 500;

    return Dialog(
      key: const Key('reattempt_confirmation_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 24,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // -------------------------------------------------------------
            // Top Header: Primary Gradient with Icon & Title
            // -------------------------------------------------------------
            Container(
              padding: EdgeInsets.all(isMobile ? 16 : 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.replay_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Start Test Reattempt?',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Course Test Evaluation',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),

            // -------------------------------------------------------------
            // Body Content
            // -------------------------------------------------------------
            Flexible(
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(isMobile ? 18 : 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  // Exam Title & Badge
                  Text(
                    exam.title.isNotEmpty ? exam.title : 'Course Test',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                      fontSize: 16,
                    ),
                  ),
                  if (courseLabel != null && courseLabel!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      courseLabel!.trim(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Info Notice Box
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.22),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'A new attempt will be started.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Your previous scores and answers will remain safely available in your result history. You can review past attempts anytime.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Quick Exam Metadata Row
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildMetaItem(
                          context,
                          icon: Icons.timer_outlined,
                          label: 'Duration',
                          value: '${exam.durationMinutes}m',
                        ),
                        Container(
                          width: 1,
                          height: 28,
                          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                        ),
                        _buildMetaItem(
                          context,
                          icon: Icons.help_outline_rounded,
                          label: 'Questions',
                          value: '${exam.totalQuestions} Qs',
                        ),
                        Container(
                          width: 1,
                          height: 28,
                          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                        ),
                        _buildMetaItem(
                          context,
                          icon: Icons.analytics_outlined,
                          label: 'Previous',
                          value: (eligibility?.latestScore ?? exam.latestScore ?? exam.previousScore) != null
                              ? '${eligibility?.latestScore ?? exam.latestScore ?? exam.previousScore}/${exam.totalMarks}'
                              : '--',
                        ),
                        if (eligibility != null && eligibility!.attemptsRemaining != null) ...[
                          Container(
                            width: 1,
                            height: 28,
                            color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                          _buildMetaItem(
                            context,
                            icon: Icons.replay_rounded,
                            label: 'Remaining',
                            value: '${eligibility!.attemptsRemaining}',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Action Buttons Row (Responsive)
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton(
                        key: const Key('cancel_reattempt_button'),
                        onPressed: () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colorScheme.onSurfaceVariant,
                          side: BorderSide(
                            color: colorScheme.outlineVariant,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton.icon(
                        key: const Key('confirm_reattempt_button'),
                        onPressed: () => Navigator.of(context).pop(true),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('Confirm & Start Reattempt'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          textStyle: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  ),
);
  }

  Widget _buildMetaItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: colorScheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
