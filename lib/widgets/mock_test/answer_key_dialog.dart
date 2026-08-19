import 'package:flutter/material.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';

/// Helper to normalize any option representation (letter, index, label, text) to standard 'A', 'B', 'C', 'D'.
String normalizeOptionKey(dynamic raw, Map<String, String> options) {
  if (raw == null) return '';
  final str = raw.toString().trim();
  if (str.isEmpty) return '';

  final upper = str.toUpperCase();
  // 1. Single standard letter
  if (upper == 'A' || upper == 'B' || upper == 'C' || upper == 'D') {
    return upper;
  }

  // 2. Formats like "Option A", "Option_A", "Opt A", "(A)"
  final match = RegExp(r'^(?:OPTION[\s_]*)?\(?([A-D])\)?$', caseSensitive: false).firstMatch(str);
  if (match != null) {
    return match.group(1)!.toUpperCase();
  }

  // 3. Integer index: 0 -> A, 1 -> B, 2 -> C, 3 -> D
  final numVal = int.tryParse(str);
  if (numVal != null) {
    if (numVal >= 0 && numVal <= 3) {
      return const ['A', 'B', 'C', 'D'][numVal];
    } else if (numVal >= 1 && numVal <= 4) {
      return const ['A', 'B', 'C', 'D'][numVal - 1];
    }
  }

  // 4. Exact match on option keys (e.g., '1', '2', etc.)
  for (final key in options.keys) {
    if (key.trim().toUpperCase() == upper) {
      return key.trim().toUpperCase();
    }
  }

  // 5. Match on option text value (e.g. raw is "Pulsatilla nigricans")
  final lowerRaw = str.toLowerCase();
  for (final entry in options.entries) {
    final val = entry.value.trim().toLowerCase();
    if (val.isNotEmpty && (val == lowerRaw || val.contains(lowerRaw) || lowerRaw.contains(val))) {
      return entry.key.trim().toUpperCase();
    }
  }

  return upper;
}

/// Representation of an item in the Answer Key breakdown list.
class AnswerKeyItem {
  final int index;
  final String questionId;
  final String questionText;
  final Map<String, String> options;
  final String selectedOption;
  final String correctOption;
  final bool isCorrect;
  final bool isAnswered;
  final String? explanation;

  const AnswerKeyItem({
    required this.index,
    required this.questionId,
    required this.questionText,
    this.options = const {},
    required this.selectedOption,
    required this.correctOption,
    required this.isCorrect,
    required this.isAnswered,
    this.explanation,
  });

  /// Helper to get clean option text given an option key like 'A' or 'B' or full text
  String getOptionLabel(String key) {
    if (key.trim().isEmpty) return '';
    final cleanKey = normalizeOptionKey(key, options);

    if (options.containsKey(cleanKey)) {
      return options[cleanKey]!;
    }
    // Search case-insensitively
    for (final entry in options.entries) {
      if (entry.key.trim().toUpperCase() == cleanKey) {
        return entry.value;
      }
    }
    // If key itself matches one of the option values
    for (final val in options.values) {
      if (val.trim().toLowerCase() == key.trim().toLowerCase()) {
        return val.trim();
      }
    }
    return '';
  }
}

/// Helper function to build a complete list of [AnswerKeyItem]s from available data.
List<AnswerKeyItem> buildAnswerKeyItems({
  required StudentResult? result,
  List<SanitizedQuestionModel>? questions,
  Map<String, String>? selectedAnswers,
}) {
  final List<AnswerKeyItem> items = [];

  // Map of question ID / index to SanitizedQuestionModel if available
  final Map<String, SanitizedQuestionModel> questionMap = {};
  if (questions != null) {
    for (int i = 0; i < questions.length; i++) {
      final q = questions[i];
      if (q.id.isNotEmpty) {
        questionMap[q.id] = q;
      }
      questionMap['$i'] = q;
    }
  }

  // Case 1: Result has detailed answers list
  if (result != null && result.answers.isNotEmpty) {
    for (int i = 0; i < result.answers.length; i++) {
      final ans = result.answers[i];
      final matchedQ = questionMap[ans.questionId] ?? questionMap['$i'];

      // Extract raw question map from exam info if present
      Map<String, dynamic>? rawExamQ;
      if (result.exam.rawQuestions.length > i) {
        rawExamQ = result.exam.rawQuestions[i];
      }

      String qText = ans.questionText.isNotEmpty
          ? ans.questionText
          : (matchedQ != null && matchedQ.questionText.isNotEmpty
              ? matchedQ.questionText
              : (rawExamQ?['questionText']?.toString() ??
                  rawExamQ?['question']?.toString() ??
                  'Question ${i + 1}'));

      Map<String, String> opts = {};
      if (ans.options != null && ans.options!.isNotEmpty) {
        opts = ans.options!;
      } else if (matchedQ != null && matchedQ.options.isNotEmpty) {
        opts = matchedQ.options;
      } else if (rawExamQ != null && rawExamQ['options'] is Map) {
        opts = (rawExamQ['options'] as Map).map(
          (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
        );
      }

      String userAns = ans.selectedOption.trim();

      // Find correct answer from all possible sources
      String rawCorrect = '';
      if (ans.correctAnswer != null && ans.correctAnswer!.trim().isNotEmpty) {
        rawCorrect = ans.correctAnswer!.trim();
      } else if (matchedQ?.correctAnswer != null && matchedQ!.correctAnswer!.trim().isNotEmpty) {
        rawCorrect = matchedQ.correctAnswer!.trim();
      } else if (rawExamQ != null) {
        rawCorrect = (rawExamQ['correctAnswer'] ??
                rawExamQ['correctOption'] ??
                rawExamQ['correct_answer'] ??
                rawExamQ['correct_option'] ??
                rawExamQ['correct'] ??
                rawExamQ['answerKey'] ??
                rawExamQ['answer'] ??
                '')
            .toString()
            .trim();
      }

      if (rawCorrect.isEmpty && ans.isCorrect && userAns.isNotEmpty) {
        rawCorrect = userAns;
      }

      final normalizedUserAns = normalizeOptionKey(userAns, opts);
      final normalizedCorrect = normalizeOptionKey(rawCorrect, opts);

      final bool isAns = normalizedUserAns.isNotEmpty || userAns.isNotEmpty;
      final bool isCorr = ans.isCorrect ||
          (normalizedCorrect.isNotEmpty &&
              normalizedUserAns.isNotEmpty &&
              normalizedCorrect == normalizedUserAns);

      items.add(
        AnswerKeyItem(
          index: i + 1,
          questionId: ans.questionId,
          questionText: qText,
          options: opts,
          selectedOption: normalizedUserAns.isNotEmpty ? normalizedUserAns : userAns,
          correctOption: normalizedCorrect.isNotEmpty ? normalizedCorrect : rawCorrect,
          isCorrect: isCorr,
          isAnswered: isAns,
          explanation: ans.explanation ?? matchedQ?.explanation ?? rawExamQ?['explanation']?.toString(),
        ),
      );
    }
    return items;
  }

  // Case 2: Questions list is passed directly with selected answers map
  if (questions != null && questions.isNotEmpty) {
    for (int i = 0; i < questions.length; i++) {
      final q = questions[i];
      final String userAns = selectedAnswers?[q.id] ??
          selectedAnswers?['$i'] ??
          '';

      final String qText =
          q.questionText.isNotEmpty ? q.questionText : 'Question ${i + 1}';

      final String correctAns = q.correctAnswer ?? '';
      final normalizedUserAns = normalizeOptionKey(userAns, q.options);
      final normalizedCorrect = normalizeOptionKey(correctAns, q.options);

      final bool isCorr = normalizedCorrect.isNotEmpty &&
          normalizedUserAns.isNotEmpty &&
          normalizedCorrect == normalizedUserAns;

      items.add(
        AnswerKeyItem(
          index: i + 1,
          questionId: q.id,
          questionText: qText,
          options: q.options,
          selectedOption: normalizedUserAns.isNotEmpty ? normalizedUserAns : userAns,
          correctOption: normalizedCorrect.isNotEmpty ? normalizedCorrect : correctAns,
          isCorrect: isCorr,
          isAnswered: userAns.isNotEmpty,
          explanation: q.explanation,
        ),
      );
    }
    return items;
  }

  // Case 3: Fallback if count is known but no questions
  final int totalCount = result?.totalAttempted ?? result?.exam.totalQuestions ?? 0;
  for (int i = 0; i < totalCount; i++) {
    items.add(
      AnswerKeyItem(
        index: i + 1,
        questionId: 'q_${i + 1}',
        questionText: 'Question ${i + 1}',
        options: const {},
        selectedOption: '',
        correctOption: '',
        isCorrect: false,
        isAnswered: false,
      ),
    );
  }

  return items;
}

/// Displays the Answer Key modal breakdown view as a responsive bottom sheet or dialog.
Future<void> showAnswerKeyModal({
  required BuildContext context,
  required String examTitle,
  required List<AnswerKeyItem> items,
  int? totalCorrect,
  int? totalWrong,
}) {
  final isMobile = MediaQuery.of(context).size.width < 640;

  if (isMobile) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AnswerKeyBottomSheet(
        examTitle: examTitle,
        items: items,
        totalCorrect: totalCorrect,
        totalWrong: totalWrong,
      ),
    );
  } else {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 750,
            maxHeight: 850,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AnswerKeyDialogContent(
              examTitle: examTitle,
              items: items,
              totalCorrect: totalCorrect,
              totalWrong: totalWrong,
            ),
          ),
        ),
      ),
    );
  }
}

enum _AnswerKeyFilter { all, correct, wrong, unanswered }

/// Content widget used inside both Dialog and BottomSheet
class AnswerKeyDialogContent extends StatefulWidget {
  final String examTitle;
  final List<AnswerKeyItem> items;
  final int? totalCorrect;
  final int? totalWrong;

  const AnswerKeyDialogContent({
    super.key,
    required this.examTitle,
    required this.items,
    this.totalCorrect,
    this.totalWrong,
  });

  @override
  State<AnswerKeyDialogContent> createState() => _AnswerKeyDialogContentState();
}

class _AnswerKeyDialogContentState extends State<AnswerKeyDialogContent> {
  _AnswerKeyFilter _currentFilter = _AnswerKeyFilter.all;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AnswerKeyItem> get _filteredItems {
    return widget.items.where((item) {
      // 1. Filter match
      switch (_currentFilter) {
        case _AnswerKeyFilter.all:
          break;
        case _AnswerKeyFilter.correct:
          if (!item.isCorrect) return false;
          break;
        case _AnswerKeyFilter.wrong:
          if (item.isCorrect || !item.isAnswered) return false;
          break;
        case _AnswerKeyFilter.unanswered:
          if (item.isAnswered) return false;
          break;
      }

      // 2. Search match
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchNum = 'question ${item.index}'.contains(q) || 'q${item.index}'.contains(q);
        final matchText = item.questionText.toLowerCase().contains(q);
        final matchOptions = item.options.values.any((val) => val.toLowerCase().contains(q));
        return matchNum || matchText || matchOptions;
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final int correctCount = widget.totalCorrect ??
        widget.items.where((i) => i.isCorrect).length;
    final int answeredCount = widget.items.where((i) => i.isAnswered).length;
    final int wrongCount = widget.totalWrong ??
        widget.items.where((i) => i.isAnswered && !i.isCorrect).length;
    final int unansweredCount = widget.items.length - answeredCount;

    return Container(
      color: colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // -------------------------------------------------------------
          // 1. HEADER SECTION
          // -------------------------------------------------------------
          Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
              border: Border(
                bottom: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.fact_check_rounded,
                        color: colorScheme.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Exam Answer Key',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.examTitle.isNotEmpty
                                ? widget.examTitle
                                : 'Grand Mock Test',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Quick Statistics Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildHeaderChip(
                        context: context,
                        label: 'Total: ${widget.items.length}',
                        icon: Icons.quiz_outlined,
                        color: colorScheme.onSurfaceVariant,
                        bgColor: colorScheme.surfaceContainerHighest,
                      ),
                      const SizedBox(width: 8),
                      _buildHeaderChip(
                        context: context,
                        label: 'Correct: $correctCount',
                        icon: Icons.check_circle_rounded,
                        color: Colors.green.shade700,
                        bgColor: Colors.green.shade50,
                      ),
                      const SizedBox(width: 8),
                      _buildHeaderChip(
                        context: context,
                        label: 'Wrong: $wrongCount',
                        icon: Icons.cancel_rounded,
                        color: Colors.red.shade700,
                        bgColor: Colors.red.shade50,
                      ),
                      if (unansweredCount > 0) ...[
                        const SizedBox(width: 8),
                        _buildHeaderChip(
                          context: context,
                          label: 'Unanswered: $unansweredCount',
                          icon: Icons.remove_circle_outline_rounded,
                          color: Colors.orange.shade800,
                          bgColor: Colors.orange.shade50,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // -------------------------------------------------------------
          // 2. SEARCH & FILTER SECTION
          // -------------------------------------------------------------
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                // Filter tabs
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(
                        context: context,
                        label: 'All (${widget.items.length})',
                        filter: _AnswerKeyFilter.all,
                      ),
                      const SizedBox(width: 6),
                      _buildFilterChip(
                        context: context,
                        label: 'Correct ($correctCount)',
                        filter: _AnswerKeyFilter.correct,
                        activeColor: Colors.green.shade700,
                      ),
                      const SizedBox(width: 6),
                      _buildFilterChip(
                        context: context,
                        label: 'Wrong ($wrongCount)',
                        filter: _AnswerKeyFilter.wrong,
                        activeColor: Colors.red.shade700,
                      ),
                      if (unansweredCount > 0) ...[
                        const SizedBox(width: 6),
                        _buildFilterChip(
                          context: context,
                          label: 'Unanswered ($unansweredCount)',
                          filter: _AnswerKeyFilter.unanswered,
                          activeColor: Colors.orange.shade800,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Search Box
                SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) {
                      setState(() {
                        _searchQuery = val.trim();
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Search questions, options...',
                      hintStyle: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                });
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 0,
                        horizontal: 12,
                      ),
                      filled: true,
                      fillColor: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // -------------------------------------------------------------
          // 3. QUESTIONS LIST SECTION
          // -------------------------------------------------------------
          Expanded(
            child: _filteredItems.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 44,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No questions match the criteria',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: _filteredItems.length,
                    itemBuilder: (context, index) {
                      final item = _filteredItems[index];
                      return _buildQuestionCard(context, item);
                    },
                  ),
          ),

          // -------------------------------------------------------------
          // 4. FOOTER ACTION
          // -------------------------------------------------------------
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              border: Border(
                top: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Showing ${_filteredItems.length} of ${widget.items.length} questions',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                  ),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderChip({
    required BuildContext context,
    required String label,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required BuildContext context,
    required String label,
    required _AnswerKeyFilter filter,
    Color? activeColor,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isSelected = _currentFilter == filter;

    final color = activeColor ?? colorScheme.primary;

    return InkWell(
      onTap: () {
        setState(() {
          _currentFilter = filter;
        });
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.12)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : colorScheme.outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: isSelected ? color : colorScheme.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionCard(BuildContext context, AnswerKeyItem item) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bool isCorrect = item.isCorrect;
    final bool isAnswered = item.isAnswered;

    Color statusColor;
    Color statusBgColor;
    String statusText;
    IconData statusIcon;

    if (isCorrect) {
      statusColor = Colors.green.shade700;
      statusBgColor = Colors.green.shade50;
      statusText = 'Correct';
      statusIcon = Icons.check_circle_rounded;
    } else if (isAnswered) {
      statusColor = Colors.red.shade700;
      statusBgColor = Colors.red.shade50;
      statusText = 'Wrong';
      statusIcon = Icons.cancel_rounded;
    } else {
      statusColor = Colors.orange.shade800;
      statusBgColor = Colors.orange.shade50;
      statusText = 'Unanswered';
      statusIcon = Icons.remove_circle_outline_rounded;
    }

    // Resolve student's selected label and text
    final String selectedLabel = normalizeOptionKey(item.selectedOption, item.options);
    final String selectedText = item.getOptionLabel(selectedLabel.isNotEmpty ? selectedLabel : item.selectedOption);

    // Resolve actual correct label and text
    String correctLabel = normalizeOptionKey(item.correctOption, item.options);
    if (correctLabel.isEmpty && isCorrect && selectedLabel.isNotEmpty) {
      correctLabel = selectedLabel;
    }
    final String correctText = item.getOptionLabel(correctLabel.isNotEmpty ? correctLabel : item.correctOption);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCorrect
              ? Colors.green.shade200
              : (!isAnswered
                  ? colorScheme.outlineVariant
                  : Colors.red.shade200),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Question Index & Status Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Question ${item.index}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBgColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 14, color: statusColor),
                      const SizedBox(width: 5),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Row 2: Question Text
            Text(
              item.questionText,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
                height: 1.4,
              ),
            ),

            // Row 3: Options (if available)
            if (item.options.isNotEmpty) ...[
              const SizedBox(height: 12),
              Column(
                children: item.options.entries.map((entry) {
                  final optKey = entry.key.trim().toUpperCase();
                  final optVal = entry.value;

                  final bool isOptionCorrect = correctLabel.isNotEmpty &&
                      optKey == correctLabel.trim().toUpperCase();
                  final bool isOptionSelected = isAnswered &&
                      selectedLabel.isNotEmpty &&
                      optKey == selectedLabel.trim().toUpperCase();

                  Color optBg = Colors.transparent;
                  Color optBorder = colorScheme.outlineVariant.withValues(alpha: 0.6);
                  Color optTextColor = colorScheme.onSurface;
                  FontWeight optWeight = FontWeight.normal;
                  Widget? trailingBadge;

                  if (isOptionCorrect) {
                    optBg = Colors.green.shade50;
                    optBorder = Colors.green.shade500;
                    optTextColor = Colors.green.shade900;
                    optWeight = FontWeight.w600;
                    trailingBadge = Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.green.shade100,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.green.shade400),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 13,
                            color: Colors.green.shade800,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isOptionSelected
                                ? 'Your Choice (Correct)'
                                : 'Correct Answer',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade900,
                            ),
                          ),
                        ],
                      ),
                    );
                  } else if (isOptionSelected && !isCorrect) {
                    optBg = Colors.red.shade50;
                    optBorder = Colors.red.shade400;
                    optTextColor = Colors.red.shade900;
                    optWeight = FontWeight.w600;
                    trailingBadge = Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.red.shade300),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cancel_rounded,
                            size: 13,
                            color: Colors.red.shade800,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Your Choice',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade900,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: optBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: optBorder,
                        width: (isOptionCorrect || (isOptionSelected && !isCorrect))
                            ? 1.5
                            : 1.0,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isOptionCorrect
                                ? Colors.green.shade600
                                : (isOptionSelected
                                    ? Colors.red.shade600
                                    : colorScheme.surfaceContainerHighest),
                          ),
                          child: (isOptionCorrect && !isOptionSelected)
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: Colors.white,
                                )
                              : (isOptionSelected && !isCorrect)
                                  ? const Icon(
                                      Icons.close_rounded,
                                      size: 15,
                                      color: Colors.white,
                                    )
                                  : Text(
                                      optKey,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: (isOptionCorrect || isOptionSelected)
                                            ? Colors.white
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            optVal,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: optTextColor,
                              fontWeight: optWeight,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (trailingBadge != null) trailingBadge,
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: 12),

            // Row 4: Answer Summary Breakdown (Single line for correct, dual lines for incorrect/unanswered)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isCorrect
                    ? Colors.green.shade50.withValues(alpha: 0.5)
                    : (isAnswered
                        ? Colors.red.shade50.withValues(alpha: 0.35)
                        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isCorrect
                      ? Colors.green.shade200
                      : (isAnswered
                          ? Colors.red.shade200
                          : colorScheme.outlineVariant.withValues(alpha: 0.5)),
                  width: 1.1,
                ),
              ),
              child: isCorrect
                  ? // 1. SINGLE LINE DISPLAY for Correct Questions (Matches image_5.png)
                  Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: Colors.green.shade700,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Your Answer: ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            selectedText.isNotEmpty
                                ? 'Option $selectedLabel ($selectedText)'
                                : (selectedLabel.isNotEmpty
                                    ? 'Option $selectedLabel'
                                    : (isAnswered ? 'Option ${item.selectedOption}' : 'Not Attempted')),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade800,
                            ),
                          ),
                        ),
                      ],
                    )
                  : // 2. DUAL DISPLAY for Incorrect / Unanswered Questions (Matches image_6.png)
                  Column(
                      children: [
                        // Line 1: Student's Choice (with red 'x' icon)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isAnswered
                                  ? Icons.cancel_rounded
                                  : Icons.remove_circle_outline_rounded,
                              size: 16,
                              color: isAnswered
                                  ? Colors.red.shade700
                                  : colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Your Answer: ',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                selectedText.isNotEmpty
                                    ? 'Option $selectedLabel ($selectedText)'
                                    : (selectedLabel.isNotEmpty
                                        ? 'Option $selectedLabel'
                                        : (isAnswered
                                            ? 'Option ${item.selectedOption}'
                                            : 'Not Attempted')),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isAnswered
                                      ? Colors.red.shade800
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 16, thickness: 0.8),

                        // Line 2: Actual Correct Option (with green '✓' icon)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_circle_outline_rounded,
                              size: 16,
                              color: Colors.green.shade700,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Correct Answer: ',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Colors.green.shade900,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                correctLabel.isNotEmpty
                                    ? (correctText.isNotEmpty
                                        ? 'Option $correctLabel ($correctText)'
                                        : 'Option $correctLabel')
                                    : (correctText.isNotEmpty
                                        ? correctText
                                        : (item.correctOption.isNotEmpty
                                            ? 'Option ${item.correctOption}'
                                            : (item.options.isNotEmpty
                                                ? 'Option ${item.options.keys.first} (${item.options.values.first})'
                                                : 'Not Specified'))),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green.shade800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),

            // Row 5: Explanation (if available)
            if (item.explanation != null &&
                item.explanation!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 16,
                      color: Colors.amber.shade900,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Explanation',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: Colors.amber.shade900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.explanation!.trim(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.brown.shade900,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Mobile BottomSheet wrapper for the Answer Key content
class AnswerKeyBottomSheet extends StatelessWidget {
  final String examTitle;
  final List<AnswerKeyItem> items;
  final int? totalCorrect;
  final int? totalWrong;

  const AnswerKeyBottomSheet({
    super.key,
    required this.examTitle,
    required this.items,
    this.totalCorrect,
    this.totalWrong,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      height: screenHeight * 0.90,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: AnswerKeyDialogContent(
                examTitle: examTitle,
                items: items,
                totalCorrect: totalCorrect,
                totalWrong: totalWrong,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
