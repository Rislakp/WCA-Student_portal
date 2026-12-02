import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/utils/download_helper.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/test_result_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/provider/student_result_provider.dart';
import 'package:student_frontend/services/answer_key_pdf_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

/// Screen displaying the dynamically fetched exam result summary for the authenticated student.
class ResultSummaryScreen extends StatefulWidget {
  final String? examId;
  final String? resultId;
  final String? testType;
  final TestResultModel? result;
  final int? totalExamMarks;
  final double? negativeMark;
  final List<SanitizedQuestionModel>? questions;
  final Map<String, String>? selectedAnswers;

  const ResultSummaryScreen({
    super.key,
    this.examId,
    this.resultId,
    this.testType,
    this.result,
    this.totalExamMarks,
    this.negativeMark,
    this.questions,
    this.selectedAnswers,
  });

  @override
  State<ResultSummaryScreen> createState() => _ResultSummaryScreenState();
}

class _ResultSummaryScreenState extends State<ResultSummaryScreen> {
  bool _isDownloadingPdf = false;

  Future<void> _openAuthorizedAnswerKey(
      StudentResult? result, String examTitle) async {
    final examId =
        result?.exam.id ?? widget.examId ?? widget.result?.examId ?? '';
    if (examId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Exam data not available.')));
      return;
    }
    try {
      final data = await StudentExamService()
          .getAnswerKey(examId, resultId: result?.id ?? widget.resultId);
      final items = buildAnswerKeyItemsFromJson(
        data,
        rawQuestions: result?.exam.rawQuestions ?? const [],
      );
      if (!mounted) return;
      showAnswerKeyModal(
        context: context,
        examTitle: examTitle,
        items: items,
        totalCorrect: result?.totalCorrect,
        totalWrong: result?.totalWrong,
        examId: examId,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error.toString().replaceFirst('Exception: ', '')),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  void initState() {
    super.initState();
    // Fetch live student results from GET /api/student/results upon opening
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<StudentResultProvider>().fetchStudentResults();
      }
    });
  }

  Future<void> _handleDownloadPdf(
    String examId,
    String examTitle, {
    StudentResult? activeResult,
  }) async {
    if (_isDownloadingPdf) return;

    setState(() {
      _isDownloadingPdf = true;
    });

    try {
      final items = buildAnswerKeyItems(
        result: activeResult,
        questions: widget.questions,
        selectedAnswers: widget.selectedAnswers,
      );

      List<int> bytes;
      if (items.isNotEmpty) {
        bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
          examTitle: examTitle,
          items: items,
          totalCorrect: activeResult?.totalCorrect,
          totalQuestions: items.length,
          score: activeResult?.score,
          totalMarks: activeResult?.totalMarks.toDouble(),
          percentage: activeResult?.percentage,
        );
      } else if (examId.isNotEmpty) {
        bytes = await StudentExamService().downloadAnswerKeyPdf(examId);
      } else {
        throw Exception('Exam data not available for download.');
      }

      final sanitizedTitle = examTitle
          .replaceAll(RegExp(r'[^\w\s\-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      final fileName = sanitizedTitle.isNotEmpty
          ? 'Answer_Key_$sanitizedTitle.pdf'
          : (examId.isNotEmpty ? 'Answer_Key_$examId.pdf' : 'Answer_Key.pdf');

      FileDownloadHelper.downloadBytes(bytes, fileName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_outline, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child:
                      Text('Watermarked answer key PDF downloaded ($fileName)'),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final cleanMsg = e.toString().replaceAll('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(child: Text(cleanMsg)),
              ],
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDownloadingPdf = false;
        });
      }
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final month = months[local.month - 1];
    final day = local.day;
    final year = local.year;
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    return '$day $month $year, $hour:$minute $ampm';
  }

  String _formatNumber(num val) {
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    return val.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  String _formatPenalty(double penaltyVal) {
    if (penaltyVal <= 0) return '0';
    final formatted = _formatNumber(penaltyVal.abs());
    return '-$formatted';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor:
          colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      appBar: AppBar(
        title: const Text(
          'Exam Result Summary',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop(true);
            } else {
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
          },
        ),
      ),
      body: Consumer<StudentResultProvider>(
        builder: (context, provider, child) {
          // ------------------------------------------------------------------
          // 1. LOADING STATE
          // ------------------------------------------------------------------
          if (provider.isLoading &&
              provider.results.isEmpty &&
              widget.result == null) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          // ------------------------------------------------------------------
          // 2. ERROR STATE
          // ------------------------------------------------------------------
          if (provider.errorMessage != null &&
              provider.results.isEmpty &&
              widget.result == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 48,
                      color: colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      provider.errorMessage!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () {
                        provider.fetchStudentResults();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst);
                      },
                      child: const Text('Back to Dashboard'),
                    ),
                  ],
                ),
              ),
            );
          }

          // ------------------------------------------------------------------
          // 3. RESOLVE MATCHING RESULT DATA
          // ------------------------------------------------------------------
          StudentResult? activeResult;
          if (provider.results.isNotEmpty) {
            activeResult = provider.getResultByIds(
              examId: widget.examId ?? widget.result?.examId,
              resultId: widget.resultId ?? widget.result?.resultId,
            );
          }

          // Fallback to widget.result if API results list is empty or answers are unpopulated
          if (activeResult == null && widget.result != null) {
            final fallback = widget.result!;
            final String fallbackType =
                widget.testType ?? fallback.testType ?? 'grand_mock';
            final bool isFallbackCourse =
                fallbackType.toLowerCase().contains('course');

            final int resolvedTotalQ = (fallback.totalQuestions != null &&
                    fallback.totalQuestions! > 0)
                ? fallback.totalQuestions!
                : (widget.questions != null && widget.questions!.isNotEmpty
                    ? widget.questions!.length
                    : (widget.totalExamMarks != null &&
                            widget.totalExamMarks! > 0 &&
                            fallback.marksPerQuestion != null &&
                            fallback.marksPerQuestion! > 0
                        ? (widget.totalExamMarks! / fallback.marksPerQuestion!)
                            .round()
                        : fallback.totalAttempted));

            final double resolvedMarksPerQ =
                (fallback.marksPerQuestion != null &&
                        fallback.marksPerQuestion! > 0)
                    ? fallback.marksPerQuestion!
                    : (widget.totalExamMarks != null &&
                            widget.totalExamMarks! > 0 &&
                            resolvedTotalQ > 0
                        ? widget.totalExamMarks! / resolvedTotalQ
                        : (fallback.totalMarks > 0 && resolvedTotalQ > 0
                            ? fallback.totalMarks / resolvedTotalQ
                            : 1.0));

            activeResult = StudentResult(
              id: fallback.resultId ?? '',
              studentId: '',
              exam: ExamResultInfo(
                id: fallback.examId ?? '',
                title: fallback.examTitle ??
                    (isFallbackCourse
                        ? 'Course Test Result'
                        : 'Grand Mock Test Result'),
                testType: fallbackType,
                marksPerQuestion: resolvedMarksPerQ,
                negativeMark: fallback.negativeMark,
                durationMinutes: 0,
                totalQuestions: resolvedTotalQ,
                rawQuestions:
                    widget.questions?.map((q) => q.toJson()).toList() ??
                        const [],
              ),
              testType: fallbackType,
              score: fallback.score,
              totalMarks: widget.totalExamMarks ?? fallback.totalMarks,
              totalAttempted: fallback.totalAttempted,
              totalCorrect: fallback.totalCorrect,
              totalWrong: fallback.totalWrong,
              unansweredQuestions: fallback.unansweredQuestions ??
                  (resolvedTotalQ > fallback.totalAttempted
                      ? resolvedTotalQ - fallback.totalAttempted
                      : null),
              status: fallback.status,
              negativeMark: fallback.negativeMark,
              penalty: fallback.penalty ?? fallback.calculatedPenalty,
              rawPercentage: fallback.percentage,
              answers: fallback.answers ?? const [],
              createdAt: DateTime.now(),
            );
          } else if (activeResult != null &&
              activeResult.answers.isEmpty &&
              widget.result?.answers != null &&
              widget.result!.answers!.isNotEmpty) {
            // Merge answers from submission if provider result had empty answers
            activeResult = StudentResult(
              id: activeResult.id,
              studentId: activeResult.studentId,
              exam: activeResult.exam,
              testType: activeResult.testType,
              score: activeResult.score,
              totalMarks: activeResult.totalMarks,
              totalAttempted: activeResult.totalAttempted,
              totalCorrect: activeResult.totalCorrect,
              totalWrong: activeResult.totalWrong,
              unansweredQuestions: activeResult.unansweredQuestions,
              status: activeResult.status,
              negativeMark: activeResult.negativeMark,
              penalty: activeResult.penalty,
              rawPercentage: activeResult.rawPercentage,
              answers: widget.result!.answers!,
              createdAt: activeResult.createdAt,
              updatedAt: activeResult.updatedAt,
            );
          }

          // ------------------------------------------------------------------
          // 4. EMPTY RESULT STATE
          // ------------------------------------------------------------------
          if (activeResult == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.quiz_outlined,
                      size: 48,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No exam results found',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () {
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst);
                      },
                      child: const Text('Back to Dashboard'),
                    ),
                  ],
                ),
              ),
            );
          }

          // ------------------------------------------------------------------
          // 5. SUCCESS STATE WITH DYNAMIC DATA & RECALCULATED MATH
          // ------------------------------------------------------------------
          final bool isCourse = (widget.testType ??
                  activeResult.testType ??
                  activeResult.exam.testType ??
                  '')
              .toLowerCase()
              .contains('course');

          final String examTitle = activeResult.exam.title.isNotEmpty
              ? activeResult.exam.title
              : (isCourse ? 'Course Test Result' : 'Grand Mock Test Result');

          final bool isCompleted =
              activeResult.status.toLowerCase() == 'completed' ||
                  activeResult.status.toLowerCase() == 'submitted';

          final String dateStr = _formatDate(activeResult.createdAt);

          // Resolve designated negative marking weight per question from all available sources
          final double negativeMarkRate = widget.negativeMark ??
              (activeResult.negativeMark > 0
                  ? activeResult.negativeMark
                  : (activeResult.exam.negativeMark > 0
                      ? activeResult.exam.negativeMark
                      : (widget.result?.negativeMark ?? 0.0)));

          final int totalAttemptedCount = activeResult.totalAttempted;
          final int totalCorrectCount = activeResult.totalCorrect;
          final int totalWrongCount = activeResult.totalWrong;

          final int totalQuestions = activeResult.exam.totalQuestions > 0
              ? activeResult.exam.totalQuestions
              : (widget.questions?.length ??
                  (widget.result?.totalQuestions != null &&
                          widget.result!.totalQuestions! > 0
                      ? widget.result!.totalQuestions!
                      : (activeResult.answers.isNotEmpty
                          ? activeResult.answers.length
                          : totalAttemptedCount)));

          final int totalMarks = activeResult.totalMarks > 0
              ? activeResult.totalMarks
              : (widget.totalExamMarks ?? 0);

          final double marksPerQ = activeResult.exam.marksPerQuestion > 0
              ? activeResult.exam.marksPerQuestion.toDouble()
              : (widget.result?.marksPerQuestion != null &&
                      widget.result!.marksPerQuestion! > 0
                  ? widget.result!.marksPerQuestion!
                  : (totalMarks > 0 && totalQuestions > 0
                      ? totalMarks.toDouble() / totalQuestions
                      : 1.0));

          // Authoritative values from backend result:
          // Student frontend should display the backend result and should NOT independently recalculate the score.
          final double score = activeResult.score;

          // Resolve penalty deducted: use backend stored penalty if available, else (totalWrongCount * negativeMarkRate)
          final double penaltyDeducted = activeResult.penalty ??
              (totalWrongCount * negativeMarkRate).abs();

          final double percentage = activeResult.percentage;

          final String formattedScore = _formatNumber(score);
          final String formattedTotalMarks = _formatNumber(totalMarks > 0
              ? totalMarks
              : (totalQuestions * marksPerQ).round());

          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 600),
                padding: const EdgeInsets.all(32.0),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top Icon
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: percentage >= 50
                            ? Colors.green.shade50
                            : Colors.red.shade50,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        percentage >= 50
                            ? Icons.check_circle_outline_rounded
                            : Icons.info_outline_rounded,
                        color: percentage >= 50
                            ? Colors.green.shade600
                            : Colors.red.shade400,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Test Type Tag
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        isCourse ? 'COURSE TEST RESULT' : 'GRAND MOCK RESULT',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Dynamic Exam Title
                    Text(
                      examTitle,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),

                    // Dynamic Status
                    Text(
                      activeResult.status,
                      style: TextStyle(
                        color: isCompleted ? Colors.green : Colors.red,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    if (dateStr.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        dateStr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],

                    const SizedBox(height: 28),

                    // Dynamic Main Score Box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 24, horizontal: 16),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '$formattedScore / $formattedTotalMarks',
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Total Score (${percentage.toStringAsFixed(1)}%)',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (penaltyDeducted > 0) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange.shade50,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.orange.shade200,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 15,
                                    color: Colors.deepOrange.shade700,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      negativeMarkRate > 0
                                          ? 'Penalty: ${_formatPenalty(penaltyDeducted)} ${penaltyDeducted == 1 ? 'mark' : 'marks'} (${_formatNumber(negativeMarkRate)} ${negativeMarkRate == 1 ? 'mark' : 'marks'}/wrong answer) applied'
                                          : 'Penalty: ${_formatPenalty(penaltyDeducted)} ${penaltyDeducted == 1 ? 'mark' : 'marks'} applied due to incorrect answers',
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: Colors.deepOrange.shade900,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Dynamic Stats Row (Attempted, Correct, Wrong, Penalty)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final double spacing =
                            constraints.maxWidth < 450 ? 6 : 10;
                        return Row(
                          children: [
                            Expanded(
                              child: _buildStatBox(
                                context: context,
                                icon: Icons.playlist_add_check_rounded,
                                label: 'Attempted',
                                value: totalAttemptedCount.toString(),
                                bgColor: Colors.blue.shade50,
                                iconColor: Colors.blue.shade600,
                              ),
                            ),
                            SizedBox(width: spacing),
                            Expanded(
                              child: _buildStatBox(
                                context: context,
                                icon: Icons.check_circle_outline_rounded,
                                label: 'Correct',
                                value: totalCorrectCount.toString(),
                                bgColor: Colors.green.shade50,
                                iconColor: Colors.green.shade600,
                              ),
                            ),
                            SizedBox(width: spacing),
                            Expanded(
                              child: _buildStatBox(
                                context: context,
                                icon: Icons.highlight_off_rounded,
                                label: 'Wrong',
                                value: totalWrongCount.toString(),
                                bgColor: Colors.red.shade50,
                                iconColor: Colors.red.shade600,
                              ),
                            ),
                            SizedBox(width: spacing),
                            Expanded(
                              child: _buildStatBox(
                                context: context,
                                icon: Icons.remove_circle_outline_rounded,
                                label: 'Penalty',
                                value: _formatPenalty(penaltyDeducted),
                                bgColor: Colors.orange.shade50,
                                iconColor: Colors.deepOrange.shade700,
                              ),
                            ),
                          ],
                        );
                      },
                    ),

                    // Dynamic Question Breakdown (if available)
                    if (activeResult.answers.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Question Breakdown',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: colorScheme.outlineVariant),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: activeResult.answers.length,
                          separatorBuilder: (context, index) => Divider(
                              height: 1, color: colorScheme.outlineVariant),
                          itemBuilder: (context, idx) {
                            final ans = activeResult!.answers[idx];
                            return InkWell(
                              onTap: () => _openAuthorizedAnswerKey(
                                  activeResult, examTitle),
                              borderRadius: idx == 0
                                  ? const BorderRadius.vertical(
                                      top: Radius.circular(10))
                                  : (idx == activeResult.answers.length - 1
                                      ? const BorderRadius.vertical(
                                          bottom: Radius.circular(10))
                                      : BorderRadius.zero),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Question ${idx + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        Text(
                                          ans.selectedOption.isNotEmpty
                                              ? 'Selected: ${ans.displayLabelFor(ans.selectedOption)}'
                                              : 'Unanswered',
                                          style: TextStyle(
                                            fontSize: 15,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: ans.isCorrect
                                                ? Colors.green.shade50
                                                : Colors.red.shade50,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            ans.isCorrect ? 'Correct' : 'Wrong',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: ans.isCorrect
                                                  ? Colors.green.shade700
                                                  : Colors.red.shade700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],

                    const SizedBox(height: 32),

                    // Primary Action: Download Watermarked Answer Key PDF
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: _isDownloadingPdf
                            ? null
                            : () {
                                final targetId = activeResult?.exam.id ??
                                    widget.examId ??
                                    widget.resultId ??
                                    widget.result?.examId ??
                                    '';
                                if (targetId.isNotEmpty ||
                                    activeResult != null) {
                                  _handleDownloadPdf(targetId, examTitle,
                                      activeResult: activeResult);
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'Exam ID not available for download.'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                        icon: _isDownloadingPdf
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.file_download_outlined,
                                size: 20),
                        label: Text(
                          _isDownloadingPdf
                              ? 'Downloading PDF...'
                              : 'Download Watermarked Answer Key',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Action Buttons (Answer Key & Back to Dashboard)
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _openAuthorizedAnswerKey(activeResult, examTitle),
                        icon: const Icon(Icons.fact_check_outlined, size: 20),
                        label: const Text(
                          'Answer Key',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: colorScheme.primary,
                            width: 1.5,
                          ),
                          foregroundColor: colorScheme.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Back to Dashboard Action Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: () {
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop(true);
                          } else {
                            Navigator.of(context)
                                .popUntil((route) => route.isFirst);
                          }
                        },
                        icon: const Icon(Icons.home_rounded, size: 20),
                        label: const Text('Back to Dashboard'),
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Helper method to build the statistic boxes
  Widget _buildStatBox({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required Color bgColor,
    required Color iconColor,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: iconColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                color: iconColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: iconColor.withValues(alpha: 0.85),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
