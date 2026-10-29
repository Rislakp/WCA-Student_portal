import 'package:flutter/material.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';

/// Single attempt record model for student exams.
class ExamAttemptItem {
  final String? resultId;
  final int attemptNumber;
  final num score;
  final num totalMarks;
  final double percentage;
  final int correctAnswers;
  final int wrongAnswers;
  final DateTime submissionDate;
  final bool isPreview;

  const ExamAttemptItem({
    this.resultId,
    required this.attemptNumber,
    required this.score,
    required this.totalMarks,
    required this.percentage,
    required this.correctAnswers,
    required this.wrongAnswers,
    required this.submissionDate,
    this.isPreview = false,
  });
}

/// Helper to safely resolve attempt history from available frontend data.
///
/// Follows Requirement 6:
/// - Uses existing available data only.
/// - If multi-attempt data is unavailable in the backend, supplies clearly
///   identified static preview data marked [isPreview: true] without presenting
///   it as real results.
class ExamAttemptHistoryResolver {
  static List<ExamAttemptItem> resolve({
    required StudentExamModel exam,
    List<StudentResult>? availableResults,
    List<Map<String, dynamic>>? unaniAttempts,
  }) {
    // 0. Resolve from dedicated Unani attempts if provided
    if (unaniAttempts != null && unaniAttempts.isNotEmpty) {
      final List<Map<String, dynamic>> valid = List.from(unaniAttempts);
      valid.sort((a, b) {
        final aDate = DateTime.tryParse(a['createdAt']?.toString() ?? a['submittedAt']?.toString() ?? '');
        final bDate = DateTime.tryParse(b['createdAt']?.toString() ?? b['submittedAt']?.toString() ?? '');
        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return aDate.compareTo(bDate);
      });

      return List.generate(valid.length, (index) {
        final a = valid[index];
        final num score = num.tryParse(a['score']?.toString() ?? '0') ?? 0;
        final num total = num.tryParse(a['totalMarks']?.toString() ?? '0') ?? (exam.totalMarks > 0 ? exam.totalMarks : 50);
        final double pct = num.tryParse(a['percentage']?.toString() ?? '0')?.toDouble() ?? (total > 0 ? (score / total) * 100 : 0.0);
        final int correct = int.tryParse((a['correctAnswers'] ?? a['correct'])?.toString() ?? '0') ?? 0;
        final int wrong = int.tryParse((a['wrongAnswers'] ?? a['wrong'])?.toString() ?? '0') ?? 0;
        final DateTime dt = DateTime.tryParse(a['createdAt']?.toString() ?? a['submittedAt']?.toString() ?? '') ?? DateTime.now();

        return ExamAttemptItem(
          resultId: (a['_id'] ?? a['resultId'] ?? a['id'])?.toString(),
          attemptNumber: index + 1,
          score: score,
          totalMarks: total,
          percentage: pct,
          correctAnswers: correct,
          wrongAnswers: wrong,
          submissionDate: dt,
          isPreview: false,
        );
      });
    }

    // 1. Look for existing result matches
    final List<StudentResult> matches = (availableResults ?? [])
        .where((r) =>
            (r.exam.id.isNotEmpty && r.exam.id == exam.id) ||
            (exam.resultId != null && exam.resultId!.isNotEmpty && r.id == exam.resultId) ||
            (exam.latestResultId != null && exam.latestResultId!.isNotEmpty && r.id == exam.latestResultId))
        .toList();

    // Deduplicate matches by result id
    final Map<String, StudentResult> uniqueMap = {};
    for (final r in matches) {
      if (r.id.isNotEmpty) {
        uniqueMap[r.id] = r;
      }
    }
    final uniqueMatches = uniqueMap.values.toList();

    if (uniqueMatches.isNotEmpty) {
      // Sort oldest to newest so Attempt 1 is earliest, Attempt N is latest
      uniqueMatches.sort((a, b) {
        if (a.createdAt == null && b.createdAt == null) return 0;
        if (a.createdAt == null) return 1;
        if (b.createdAt == null) return -1;
        return a.createdAt!.compareTo(b.createdAt!);
      });

      return List.generate(uniqueMatches.length, (index) {
        final r = uniqueMatches[index];
        final total = r.totalMarks > 0 ? r.totalMarks : exam.totalMarks;
        return ExamAttemptItem(
          resultId: r.id,
          attemptNumber: index + 1,
          score: r.score,
          totalMarks: total,
          percentage: r.percentage,
          correctAnswers: r.totalCorrect,
          wrongAnswers: r.totalWrong,
          submissionDate: r.createdAt ?? exam.lastAttemptedAt ?? DateTime.now(),
          isPreview: false,
        );
      });
    }

    // 2. Single attempt fallback from exam attempt metrics
    final num? realScore = exam.latestScore ?? exam.previousScore;
    if (realScore != null) {
      final num totalMarks = exam.totalMarks > 0 ? exam.totalMarks : 50;
      final int totalQuestions =
          exam.totalQuestions > 0 ? exam.totalQuestions : 50;
      final double marksPerQuestion =
          exam.marksPerQuestion > 0 ? exam.marksPerQuestion : 1.0;
      final double realPct =
          totalMarks > 0 ? (realScore / totalMarks) * 100 : 0.0;
      final int realCorrect =
          (realScore / marksPerQuestion).round().clamp(0, totalQuestions);
      final int realWrong =
          (totalQuestions - realCorrect).clamp(0, totalQuestions);
      final DateTime realDate = exam.lastAttemptedAt ?? DateTime.now();

      return [
        ExamAttemptItem(
          resultId: exam.latestResultId ?? exam.resultId,
          attemptNumber: 1,
          score: realScore,
          totalMarks: totalMarks,
          percentage: realPct,
          correctAnswers: realCorrect,
          wrongAnswers: realWrong,
          submissionDate: realDate,
          isPreview: false,
        )
      ];
    }

    return const [];
  }
}

/// Reusable attempt-history UI component showing:
/// - Attempt Number
/// - Score
/// - Percentage
/// - Correct Answers
/// - Wrong Answers
/// - Submission Date
///
/// Responsive across mobile (<600px), tablet (600-1024px), laptop, and desktop.
class AttemptHistoryView extends StatelessWidget {
  final List<ExamAttemptItem> attempts;
  final bool showPreviewBanner;
  final VoidCallback? onOpenFullDialog;
  final void Function(String? resultId)? onViewResult;

  const AttemptHistoryView({
    super.key,
    required this.attempts,
    this.showPreviewBanner = true,
    this.onOpenFullDialog,
    this.onViewResult,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool hasPreview = attempts.any((a) => a.isPreview);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // -----------------------------------------------------------------
        // UI Preview Notice Banner (Requirement 6)
        // -----------------------------------------------------------------
        if (showPreviewBanner && hasPreview) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7), // Amber-100
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: Color(0xFFB45309), // Amber-700
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Static preview shown for reattempt demonstration. Live history will update once multi-attempt backend integration is approved.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF92400E),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // -----------------------------------------------------------------
        // Attempts List / Table (Responsive)
        // -----------------------------------------------------------------
        LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 640;

            if (isCompact) {
              return Column(
                children: attempts
                    .map((item) => _buildCompactAttemptCard(context, item))
                    .toList(),
              );
            }

            return _buildTabularAttemptView(context);
          },
        ),

        if (onOpenFullDialog != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onOpenFullDialog,
              icon: const Icon(Icons.open_in_new_rounded, size: 14),
              label: const Text('Full History View'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: colorScheme.primary,
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Compact card layout for mobile / narrow card spaces.
  Widget _buildCompactAttemptCard(
    BuildContext context,
    ExamAttemptItem item,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Attempt Number & Preview Tag & Date
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Attempt ${item.attemptNumber}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  if (item.resultId != null && item.resultId!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '#${item.resultId!.length > 8 ? item.resultId!.substring(0, 8) : item.resultId}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (item.isPreview) ...[
                    const SizedBox(width: 6),
                    _buildPreviewChip(),
                  ],
                ],
              ),
              Text(
                _formatDate(item.submissionDate),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Score & Accuracy Pills Row
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Score & Percentage
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${item.score}/${item.totalMarks} (${item.percentage.toStringAsFixed(1)}%)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ),

              // Correct
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 13,
                    color: Color(0xFF15803D),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${item.correctAnswers} Correct',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF15803D),
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),

              // Wrong
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cancel_rounded,
                    size: 13,
                    color: Color(0xFFB91C1C),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${item.wrongAnswers} Wrong',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFB91C1C),
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              if (onViewResult != null && item.resultId != null && item.resultId!.isNotEmpty) ...[
                const Spacer(),
                OutlinedButton.icon(
                  key: Key('compact_view_result_btn_${item.attemptNumber}'),
                  onPressed: () => onViewResult!(item.resultId),
                  icon: const Icon(Icons.analytics_outlined, size: 12),
                  label: const Text('View Result'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    foregroundColor: colorScheme.primary,
                    side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.5)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Clean tabular layout for tablet, laptop, and desktop.
  Widget _buildTabularAttemptView(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.3), // Attempt
          1: FlexColumnWidth(1.3), // Score & %
          2: FlexColumnWidth(1.6), // Accuracy
          3: FlexColumnWidth(1.5), // Date
          4: FlexColumnWidth(1.2), // Action
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          // Table Header
          TableRow(
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
            ),
            children: [
              _buildTableCell(context, 'Attempt', isHeader: true),
              _buildTableCell(context, 'Score (%)', isHeader: true),
              _buildTableCell(context, 'Accuracy', isHeader: true),
              _buildTableCell(context, 'Submitted Date', isHeader: true),
              _buildTableCell(context, 'Action', isHeader: true),
            ],
          ),

          // Table Rows
          ...attempts.map((item) {
            return TableRow(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
              ),
              children: [
                // Attempt
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Attempt ${item.attemptNumber}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      if (item.isPreview) ...[
                        _buildPreviewChip(),
                      ],
                    ],
                  ),
                ),

                // Score (%)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Text(
                    '${item.score}/${item.totalMarks} (${item.percentage.toStringAsFixed(1)}%)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
                  ),
                ),

                // Accuracy (Correct / Wrong)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${item.correctAnswers}✓',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF15803D),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${item.wrongAnswers}✗',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFB91C1C),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),

                // Date
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Text(
                    _formatDate(item.submissionDate),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),

                // Action
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: onViewResult != null && item.resultId != null && item.resultId!.isNotEmpty
                      ? OutlinedButton(
                          key: Key('table_view_result_btn_${item.attemptNumber}'),
                          onPressed: () => onViewResult!(item.resultId),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            foregroundColor: colorScheme.primary,
                            side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.5)),
                          ),
                          child: const Text('View Result', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTableCell(
    BuildContext context,
    String text, {
    bool isHeader = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: isHeader ? FontWeight.w800 : FontWeight.w500,
          color: isHeader ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
          fontSize: isHeader ? 11 : 12,
        ),
      ),
    );
  }

  Widget _buildPreviewChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFFDE68A), width: 0.8),
      ),
      child: const Text(
        'UI Preview',
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: Color(0xFF92400E),
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final month = months[(date.month - 1).clamp(0, 11)];
    final hour = date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final ampm = date.hour >= 12 ? 'PM' : 'AM';
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} $month ${date.year}, $hour:$minute $ampm';
  }
}

/// Standalone modal dialog to view detailed attempt history for a test.
class AttemptHistoryDialog extends StatelessWidget {
  final StudentExamModel exam;
  final List<ExamAttemptItem> attempts;
  final void Function(String? resultId)? onViewResult;

  const AttemptHistoryDialog({
    super.key,
    required this.exam,
    required this.attempts,
    this.onViewResult,
  });

  static Future<void> show({
    required BuildContext context,
    required StudentExamModel exam,
    required List<ExamAttemptItem> attempts,
    void Function(String? resultId)? onViewResult,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AttemptHistoryDialog(
        exam: exam,
        attempts: attempts,
        onViewResult: onViewResult,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMobile = MediaQuery.of(context).size.width < 500;

    return Dialog(
      key: const Key('attempt_history_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 24,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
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
                      Icons.history_rounded,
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
                          'Attempt History',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          exam.title.isNotEmpty ? exam.title : 'Course Test',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  ),
                ],
              ),
            ),

            // Content
            Flexible(
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(isMobile ? 16 : 20),
                  child: AttemptHistoryView(
                    attempts: attempts,
                    showPreviewBanner: true,
                    onViewResult: onViewResult,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
