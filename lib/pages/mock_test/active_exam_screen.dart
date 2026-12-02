import 'dart:async';
import 'package:flutter/material.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/test_result_model.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/pages/mock_test/result_summary_screen.dart';
import 'package:student_frontend/widgets/mock_test/structured_question_content.dart';

/// Screen where students attempt an active exam, view questions, track remaining time,
/// navigate questions, and submit responses for evaluation.
class ActiveExamScreen extends StatefulWidget {
  final ActiveExamModel activeExam;
  final String? testType;

  const ActiveExamScreen({
    super.key,
    required this.activeExam,
    this.testType,
  });

  @override
  State<ActiveExamScreen> createState() => _ActiveExamScreenState();
}

class _ActiveExamScreenState extends State<ActiveExamScreen> with WidgetsBindingObserver {
  final StudentExamService _examService = StudentExamService();

  // --------------------------------------------------------------------------
  // State Variables
  // --------------------------------------------------------------------------
  int _currentIndex = 0;
  final Map<int, String> _selectedAnswers = {};
  final Set<int> _skippedQuestions = {};
  final Set<int> _flaggedQuestions = {};
  final Set<int> _visitedQuestions = {0};

  Timer? _examTimer;
  late int _remainingSeconds;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    final int durationMin = widget.activeExam.durationMinutes > 0
        ? widget.activeExam.durationMinutes
        : 60;
    _remainingSeconds = durationMin * 60;
    _startTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _examTimer?.cancel();
    super.dispose();
  }

  // --------------------------------------------------------------------------
  // Timer Management
  // --------------------------------------------------------------------------
  void _startTimer() {
    _examTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        if (mounted) {
          setState(() {
            _remainingSeconds--;
          });
        }
      } else {
        _examTimer?.cancel();
        _submitExam(autoSubmitted: true);
      }
    });
  }

  String _formatTime(int totalSeconds) {
    if (totalSeconds <= 0) return '00:00';
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;

    final String minutesStr = minutes.toString().padLeft(2, '0');
    final String secondsStr = seconds.toString().padLeft(2, '0');

    if (hours > 0) {
      final String hoursStr = hours.toString().padLeft(2, '0');
      return '$hoursStr:$minutesStr:$secondsStr';
    }
    return '$minutesStr:$secondsStr';
  }

  // --------------------------------------------------------------------------
  // Navigation & Selection Logic
  // --------------------------------------------------------------------------
  void _selectOption(int questionIndex, String optionKey) {
    setState(() {
      _selectedAnswers[questionIndex] = optionKey;
      _skippedQuestions.remove(questionIndex);
    });
  }

  void _clearSelection(int questionIndex) {
    setState(() {
      _selectedAnswers.remove(questionIndex);
      _skippedQuestions.add(questionIndex);
      _flaggedQuestions.add(questionIndex);
    });
  }

  void _toggleFlagQuestion(int questionIndex) {
    setState(() {
      if (_flaggedQuestions.contains(questionIndex)) {
        _flaggedQuestions.remove(questionIndex);
      } else {
        _flaggedQuestions.add(questionIndex);
      }
    });
  }

  void _navigateToQuestion(int targetIndex) {
    if (targetIndex < 0 ||
        targetIndex >= widget.activeExam.questions.length) {
      return;
    }
    setState(() {
      if (!_selectedAnswers.containsKey(_currentIndex)) {
        _skippedQuestions.add(_currentIndex);
        _flaggedQuestions.add(_currentIndex);
      }
      _currentIndex = targetIndex;
      _visitedQuestions.add(targetIndex);
    });
  }

  void _handleNextQuestion() {
    final int totalQuestions = widget.activeExam.questions.length;
    if (totalQuestions == 0) return;

    if (!_selectedAnswers.containsKey(_currentIndex)) {
      _skippedQuestions.add(_currentIndex);
      _flaggedQuestions.add(_currentIndex);
    }

    if (_currentIndex < totalQuestions - 1) {
      _navigateToQuestion(_currentIndex + 1);
    }
  }

  void _handlePreviousQuestion() {
    if (_currentIndex > 0) {
      _navigateToQuestion(_currentIndex - 1);
    }
  }

  // --------------------------------------------------------------------------
  // Exam Submission Handler
  // --------------------------------------------------------------------------
  Future<void> _submitExam({bool autoSubmitted = false}) async {
    if (_isSubmitting) return;

    if (!autoSubmitted) {
      _showSubmissionConfirmationDialog();
      return;
    }

    _confirmAndSubmit(autoSubmitted: autoSubmitted);
  }

  Future<void> _confirmAndSubmit({bool autoSubmitted = false}) async {
    setState(() {
      _isSubmitting = true;
    });

    _examTimer?.cancel();

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Expanded(
                child: Text(
                  autoSubmitted
                      ? 'Time expired! Submitting exam...'
                      : 'Submitting your responses...',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final Map<String, String> submissionAnswers = {};
      for (int i = 0; i < widget.activeExam.questions.length; i++) {
        if (_selectedAnswers.containsKey(i)) {
          final q = widget.activeExam.questions[i];
          final String key = q.id.trim().isNotEmpty
              ? q.id.trim()
              : '$i';
          submissionAnswers[key] = _selectedAnswers[i]!;
        }
      }

      final String? effectiveTestType =
          widget.testType ?? widget.activeExam.testType;

      final TestResultModel result = await _examService.submitExam(
        widget.activeExam.id,
        submissionAnswers,
        testType: effectiveTestType,
      );

      if (!mounted) return;

      Navigator.of(context).pop(); // Close loading dialog

      final int calculatedTotalMarks = (widget.activeExam.marksPerQuestion *
              widget.activeExam.totalQuestions)
          .round();

      final TestResultModel effectiveResult = result.copyWith(
        examTitle: (result.examTitle != null && result.examTitle!.isNotEmpty)
            ? result.examTitle
            : widget.activeExam.title,
        totalQuestions: result.totalQuestions ?? widget.activeExam.totalQuestions,
        marksPerQuestion: result.marksPerQuestion ?? widget.activeExam.marksPerQuestion,
        totalMarks: result.totalMarks > 0 ? result.totalMarks : calculatedTotalMarks,
        negativeMark: result.negativeMark > 0
            ? result.negativeMark
            : widget.activeExam.negativeMark,
      );

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => ResultSummaryScreen(
            examId: widget.activeExam.id,
            result: effectiveResult,
            testType: effectiveResult.testType ?? effectiveTestType,
            totalExamMarks: effectiveResult.totalMarks > 0
                ? effectiveResult.totalMarks
                : calculatedTotalMarks,
            negativeMark: effectiveResult.negativeMark > 0
                ? effectiveResult.negativeMark
                : widget.activeExam.negativeMark,
            questions: widget.activeExam.questions,
            selectedAnswers: submissionAnswers,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      Navigator.of(context).pop(); // Close loading dialog

      setState(() {
        _isSubmitting = false;
      });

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

  void _showSubmissionConfirmationDialog() {
    final int answered = _selectedAnswers.length;
    final int total = widget.activeExam.questions.length;
    final int remaining = total - answered;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Submit Exam?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Are you sure you want to submit your answers?'),
              const SizedBox(height: 12),
              Text('• Answered: $answered / $total'),
              Text('• Remaining: $remaining'),
              Text('• Skipped: ${_skippedQuestions.length}'),
              Text('• Flagged for Review: ${_flaggedQuestions.length}'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _confirmAndSubmit(autoSubmitted: false);
              },
              child: const Text('Confirm Submit'),
            ),
          ],
        );
      },
    );
  }

  void _showExitConfirmationDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Exit Exam?'),
          content: const Text(
            'Are you sure you want to leave? Your progress will be lost and the exam will end.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(); 
                Navigator.of(context).pop(); 
              },
              child: const Text('Exit'),
            ),
          ],
        );
      },
    );
  }

  // --------------------------------------------------------------------------
  // UI Build Methods
  // --------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final double screenWidth = MediaQuery.of(context).size.width;
    final bool isDesktopOrTablet = screenWidth >= 850;

    final List<dynamic> questions = widget.activeExam.questions;
    final int totalQuestions = questions.length;

    if (totalQuestions == 0) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.activeExam.title)),
        body: const Center(child: Text('No questions found for this exam.')),
      );
    }

    final currentQuestion = questions[_currentIndex];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _showExitConfirmationDialog();
      },
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              _buildProgressBanner(context, totalQuestions),
              Expanded(
                child: isDesktopOrTablet
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20.0),
                              child: _buildQuestionSection(
                                context,
                                currentQuestion,
                                totalQuestions,
                              ),
                            ),
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(
                            flex: 3,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20.0),
                              child: _buildNavigatorPalette(
                                context,
                                totalQuestions,
                              ),
                            ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(20.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildQuestionSection(
                              context,
                              currentQuestion,
                              totalQuestions,
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16.0),
                              child: Divider(height: 1),
                            ),
                            _buildNavigatorPalette(
                              context,
                              totalQuestions,
                              isMobile: true,
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isTimerLow = _remainingSeconds <= 300; // Warning threshold: 5 min

    final bool isCourse =
        (widget.testType ?? widget.activeExam.testType ?? '')
            .toLowerCase()
            .contains('course');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: colorScheme.outlineVariant, width: 1),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        isCourse ? 'COURSE TEST' : 'GRAND MOCK',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  widget.activeExam.title.isNotEmpty
                      ? widget.activeExam.title
                      : (isCourse ? 'Course Test' : 'Grand Mock Test'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isTimerLow
                  ? colorScheme.errorContainer
                  : colorScheme.primaryContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isTimerLow
                    ? colorScheme.error
                    : colorScheme.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.alarm_rounded,
                  size: 18,
                  color: isTimerLow
                      ? colorScheme.error
                      : colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'TIME REMAINING',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isTimerLow
                            ? colorScheme.error
                            : colorScheme.primary,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      _formatTime(_remainingSeconds),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isTimerLow
                            ? colorScheme.error
                            : colorScheme.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBanner(BuildContext context, int totalQuestions) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final int answeredCount = _selectedAnswers.length;
    final int skippedCount = _skippedQuestions.length;
    final int flaggedCount = _flaggedQuestions.length;
    final int remainingCount = totalQuestions - answeredCount;
    final double progressRatio =
        totalQuestions > 0 ? (_currentIndex + 1) / totalQuestions : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Question ${_currentIndex + 1} / $totalQuestions',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _buildStatBadge(
                    context,
                    label: 'Answered: $answeredCount',
                    color: colorScheme.primary,
                  ),
                  _buildStatBadge(
                    context,
                    label: 'Skipped: $skippedCount',
                    color: Colors.orange.shade800,
                  ),
                  _buildStatBadge(
                    context,
                    label: 'Flagged: $flaggedCount',
                    color: Colors.purple.shade700,
                  ),
                  _buildStatBadge(
                    context,
                    label: 'Remaining: $remainingCount',
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: progressRatio,
            backgroundColor: colorScheme.outlineVariant.withValues(alpha: 0.4),
            color: colorScheme.primary,
            borderRadius: BorderRadius.circular(4),
            minHeight: 6,
          ),
        ],
      ),
    );
  }

  Widget _buildStatBadge(
    BuildContext context, {
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildQuestionSection(
    BuildContext context,
    dynamic question,
    int totalQuestions,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final String? selectedOption = _selectedAnswers[_currentIndex];
    final bool isFlagged = _flaggedQuestions.contains(_currentIndex);

    final String? imageUrl = (question is SanitizedQuestionModel
            ? question.imageUrl
            : (question is Map
                ? (question['imageUrl'] ??
                    question['image_url'] ??
                    question['image'] ??
                    question['questionImage'] ??
                    question['imagePath'])
                : null))
        ?.toString()
        .trim();
    final bool hasImage = imageUrl != null && imageUrl.isNotEmpty;
    final Map<String, dynamic> questionJson = question is SanitizedQuestionModel
        ? question.toJson()
        : question is Map ? Map<String, dynamic>.from(question) : <String, dynamic>{};
    final structuredJson = Map<String, dynamic>.from(questionJson)..remove('imageUrl');
    structuredJson.remove('imageCaption');
    final displayQuestionNumber = questionJson['questionNumber'] ?? (_currentIndex + 1);

    // Temporary debug logging
    debugPrint('\n[QUESTION UI]');
    debugPrint('imageUrl: ${hasImage ? imageUrl.trim() : "(none)"}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                'Q$displayQuestionNumber. ${question.questionText}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Tooltip(
              message: isFlagged ? 'Remove Flag' : 'Flag for Review',
              child: InkWell(
                onTap: () => _toggleFlagQuestion(_currentIndex),
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isFlagged
                        ? Colors.purple.shade50
                        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isFlagged ? Colors.purple.shade400 : colorScheme.outlineVariant,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isFlagged ? Icons.flag_rounded : Icons.flag_outlined,
                        size: 16,
                        color: isFlagged ? Colors.purple.shade700 : colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isFlagged ? 'Flagged' : 'Flag',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isFlagged ? Colors.purple.shade700 : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        StructuredQuestionContent(question: structuredJson),
        // Optional Question Image (rendered between question text and options)
        if (hasImage) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              constraints: const BoxConstraints(
                maxHeight: 320,
                maxWidth: 600,
              ),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Image.network(
                imageUrl.trim(),
                fit: BoxFit.contain,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    height: 160,
                    alignment: Alignment.center,
                    child: CircularProgressIndicator(
                      value: loadingProgress.expectedTotalBytes != null
                          ? loadingProgress.cumulativeBytesLoaded /
                              loadingProgress.expectedTotalBytes!
                          : null,
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  debugPrint('[QUESTION UI] Error loading network image: $error (url: $imageUrl)');
                  return Container(
                    height: 120,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          size: 30,
                          color: colorScheme.error,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Unable to load question image',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Image source unavailable or storage access denied.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 24),
        ] else ...[
          const SizedBox(height: 24),
        ],
        if (questionJson['imageCaption'] != null && questionJson['imageCaption'].toString().trim().isNotEmpty)
          Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(questionJson['imageCaption'].toString(), style: theme.textTheme.bodySmall)),
        // Guard: if the backend returned no parseable options, surface the issue
        if (question.options.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: colorScheme.error),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Options could not be loaded for this question. '
                    'Please contact support.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          ...question.options.entries.map((entry) {
            final String key = entry.key;
            final String optionValue = entry.value;
            final bool isSelected = selectedOption == key;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: InkWell(
                onTap: () => _selectOption(_currentIndex, key),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.all(16.0),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colorScheme.primaryContainer.withValues(alpha: 0.4)
                        : colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.outlineVariant,
                      width: isSelected ? 2.0 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.surfaceContainerHighest,
                        ),
                        child: Center(
                          child: Text(
                            question is SanitizedQuestionModel
                                ? question.displayLabelFor(key)
                                : key,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(optionValue, style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? colorScheme.primary : colorScheme.onSurface,
                            )),
                            if (questionJson['optionImages'] is Map && (questionJson['optionImages'] as Map)[key] != null)
                              OptionQuestionImage(image: (questionJson['optionImages'] as Map)[key]),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            OutlinedButton.icon(
              onPressed:
                  _currentIndex > 0 ? _handlePreviousQuestion : null,
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Previous'),
            ),
            if (selectedOption != null)
              TextButton(
                onPressed: () => _clearSelection(_currentIndex),
                child: Text(
                  'Clear Selection',
                  style: TextStyle(color: colorScheme.error),
                ),
              ),
            FilledButton.icon(
              onPressed: _currentIndex < totalQuestions - 1
                  ? _handleNextQuestion
                  : _showSubmissionConfirmationDialog,
              icon: Icon(
                _currentIndex < totalQuestions - 1
                    ? Icons.arrow_forward_rounded
                    : Icons.check_circle_rounded,
                size: 18,
              ),
              label: Text(
                _currentIndex < totalQuestions - 1 ? 'Next' : 'Submit Exam',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNavigatorPalette(
    BuildContext context,
    int totalQuestions, {
    bool isMobile = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Question Navigator',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: [
            _buildLegendItem(context, color: colorScheme.primary, label: 'Answered', icon: Icons.check_circle_rounded),
            _buildLegendItem(context, color: Colors.purple.shade700, label: 'Flagged', icon: Icons.flag_rounded),
            _buildLegendItem(context, color: Colors.red.shade400, label: 'Skipped', icon: Icons.flag_rounded),
            _buildLegendItem(context, color: Colors.grey.shade400, label: 'Not Visited', icon: Icons.circle_outlined),
          ],
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1.1,
          ),
          itemCount: totalQuestions,
          itemBuilder: (context, index) {
            final bool isAnswered =
                _selectedAnswers.containsKey(index) && _selectedAnswers[index] != null;
            final bool isSkipped = _skippedQuestions.contains(index);
            final bool isFlagged = _flaggedQuestions.contains(index);
            final bool isActive = index == _currentIndex;

            Color bgColor;
            Color textColor;
            Color borderColor;
            bool showCheckmark = false;
            bool showPurpleFlag = false;

            if (isAnswered) {
              // Rule 2 (Answered) & Rule 3 (Answered with Doubt / Flagged)
              bgColor = colorScheme.primary;
              textColor = colorScheme.onPrimary;
              borderColor = colorScheme.primary;
              showCheckmark = true;
              showPurpleFlag = isFlagged;
            } else if (isSkipped || isFlagged) {
              // Rule 4: Skipped / Unanswered with Flag
              bgColor = Colors.red.shade50;
              textColor = Colors.red.shade900;
              borderColor = Colors.red.shade300;
              showCheckmark = false;
              showPurpleFlag = true;
            } else {
              // Rule 1: Not Visited / Unselected
              bgColor = colorScheme.surfaceContainerHighest;
              textColor = colorScheme.onSurfaceVariant;
              borderColor = colorScheme.outlineVariant;
              showCheckmark = false;
              showPurpleFlag = false;
            }

            return InkWell(
              onTap: () => _navigateToQuestion(index),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isActive
                        ? (isAnswered ? Colors.amber.shade400 : colorScheme.primary)
                        : borderColor,
                    width: isActive ? 2.5 : 1.0,
                  ),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: colorScheme.primary.withValues(alpha: 0.25),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          )
                        ]
                      : null,
                ),
                child: Stack(
                  children: [
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${index + 1}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isActive || isAnswered
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: textColor,
                            ),
                          ),
                          if (showCheckmark)
                            Icon(
                              Icons.check_rounded,
                              size: 11,
                              color: textColor.withValues(alpha: 0.9),
                            ),
                        ],
                      ),
                    ),
                    if (showPurpleFlag)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Colors.purple.shade700,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.flag_rounded,
                            size: 9,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton.icon(
            onPressed: _showSubmissionConfirmationDialog,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Submit Exam'),
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLegendItem(
    BuildContext context, {
    required Color color,
    required String label,
    IconData? icon,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon ?? Icons.circle_outlined,
          size: 13,
          color: color,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
