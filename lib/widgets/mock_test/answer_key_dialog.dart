import 'package:flutter/material.dart';
import 'package:student_frontend/core/utils/download_helper.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/answer_key_pdf_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'package:student_frontend/widgets/mock_test/structured_question_content.dart';

/// Data structure representing resolved option key (e.g. "B") and corresponding option text (e.g. "Right coronary artery").
class OptionResolution {
  final String key;
  final String text;

  const OptionResolution({this.key = '', this.text = ''});

  bool get isValid => key.isNotEmpty || text.isNotEmpty;

  /// Explicitly display letter and text e.g. "Option B (Right coronary artery)"
  String get displayText {
    final cleanKey = key.trim().toUpperCase();
    final cleanText = text.trim();

    if (cleanKey.isNotEmpty && cleanText.isNotEmpty) {
      return 'Option $cleanKey ($cleanText)';
    } else if (cleanKey.isNotEmpty) {
      return 'Option $cleanKey';
    } else if (cleanText.isNotEmpty) {
      return cleanText;
    }
    return '';
  }
}

/// Helper function to safely match raw backend option (letter key "B", index 1, or option text) against the question's options list.
OptionResolution resolveOptionTextAndKey(
    dynamic rawOption, Map<String, String> options) {
  if (rawOption == null) return const OptionResolution();

  if (rawOption is Map) {
    // Correct-answer payloads may wrap the option key and display text in an
    // object. Prefer an identifier, then resolve its text if needed.
    for (final field in const [
      'key',
      'option',
      'letter',
      'optionKey',
      'correctOption',
      'correctAnswer',
      'correctOptionKey',
      'correctAnswerKey',
      'correctOptionId',
      'correctAnswerId',
      'correct_option',
      'correct_answer',
      'correct_option_key',
      'correct_answer_key',
      'answerKey',
      'answer_key',
      'answer',
      'rightAnswer',
      'right_answer',
      'rightOption',
      'right_option',
      'correctVal',
      'correct_val',
      'expectedAnswer',
      'expected_answer',
      'expectedOption',
      'expected_option',
      'correct',
      'index',
      'value',
    ]) {
      final value = rawOption[field];
      if (_usableCorrectAnswerValue(value).isEmpty && value is! Map) continue;
      final resolved = resolveOptionTextAndKey(value, options);
      if (resolved.key.isNotEmpty) return resolved;
    }
    for (final field in const ['text', 'optionText', 'answerText']) {
      final value = rawOption[field];
      if (_usableCorrectAnswerValue(value).isEmpty && value is! Map) continue;
      final resolved = resolveOptionTextAndKey(value, options);
      if (resolved.key.isNotEmpty) return resolved;
    }
    return const OptionResolution();
  }

  final str = rawOption.toString().trim();
  if (str.isEmpty) return const OptionResolution();

  final upper = str.toUpperCase();
  final lower = str.toLowerCase();

  // 1. Direct match on options map keys (case-insensitive) e.g. key 'B' or 'b'
  int directIdx = 0;
  for (final entry in options.entries) {
    if (entry.key.trim().toUpperCase() == upper) {
      final canonicalKey =
          AnswerKeyPdfService.formatOptionKey(directIdx, entry.key);
      return OptionResolution(key: canonicalKey, text: entry.value.trim());
    }
    directIdx++;
  }

  // 2. Exact match on option text values in options map
  int textIdx = 0;
  for (final entry in options.entries) {
    if (entry.value.trim().toLowerCase() == lower) {
      final canonicalKey =
          AnswerKeyPdfService.formatOptionKey(textIdx, entry.key);
      return OptionResolution(key: canonicalKey, text: entry.value.trim());
    }
    textIdx++;
  }

  // 3. Extract an option letter from labels, including display values such as
  // "Option C (Paris)" and "Option C - Paris".
  final letterMatch = RegExp(
    r'^(?:OPTION|OPT|CHOICE)[\s_\-\.]*\(?([A-Z])\)?(?:\s*(?:\([^)]*\)|[-:–].*))?[\.\)]*$',
    caseSensitive: false,
  ).firstMatch(str);
  if (letterMatch != null) {
    final letter = letterMatch.group(1)!.toUpperCase();
    final optionText = _lookupTextByKeyOrIndex(letter, options);
    return OptionResolution(key: letter, text: optionText);
  }

  final standaloneLetterMatch = RegExp(
    r'^\(?([A-Z])\)?[\.\)]*$',
    caseSensitive: false,
  ).firstMatch(str);
  if (standaloneLetterMatch != null) {
    final letter = standaloneLetterMatch.group(1)!.toUpperCase();
    final optionText = _lookupTextByKeyOrIndex(letter, options);
    return OptionResolution(key: letter, text: optionText);
  }

  // 4. Extract numeric index e.g. 0 -> 1st option, 1 -> 2nd option, 2 -> 3rd option
  final numVal = int.tryParse(str);
  if (numVal != null && options.isNotEmpty) {
    if (numVal >= 0 && numVal < options.length) {
      final entry = options.entries.elementAt(numVal);
      final canonicalKey =
          AnswerKeyPdfService.formatOptionKey(numVal, entry.key);
      return OptionResolution(key: canonicalKey, text: entry.value.trim());
    } else if (numVal >= 1 && numVal <= options.length) {
      final entry = options.entries.elementAt(numVal - 1);
      final canonicalKey =
          AnswerKeyPdfService.formatOptionKey(numVal - 1, entry.key);
      return OptionResolution(key: canonicalKey, text: entry.value.trim());
    }
  }

  // 5. Substring match on option text values for longer strings (>2 chars)
  if (lower.length > 2) {
    int subIdx = 0;
    for (final entry in options.entries) {
      final val = entry.value.trim().toLowerCase();
      if (val.isNotEmpty &&
          (val == lower || val.contains(lower) || lower.contains(val))) {
        final canonicalKey =
            AnswerKeyPdfService.formatOptionKey(subIdx, entry.key);
        return OptionResolution(key: canonicalKey, text: entry.value.trim());
      }
      subIdx++;
    }
  }

  // 6. If str is a letter A-D even if options map is empty or unpopulated
  if (upper.length == 1 && RegExp(r'[A-Z]').hasMatch(upper)) {
    return OptionResolution(
        key: upper, text: _lookupTextByKeyOrIndex(upper, options));
  }

  // 7. Check if str matches option values with all whitespace and symbols stripped
  final cleanStr = str.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
  if (cleanStr.isNotEmpty) {
    int cleanIdx = 0;
    for (final entry in options.entries) {
      final cleanVal =
          entry.value.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
      if (cleanVal.isNotEmpty && cleanVal == cleanStr) {
        final canonicalKey =
            AnswerKeyPdfService.formatOptionKey(cleanIdx, entry.key);
        return OptionResolution(key: canonicalKey, text: entry.value.trim());
      }
      cleanIdx++;
    }
  }

  return OptionResolution(key: upper.length <= 2 ? upper : '', text: str);
}

String _lookupTextByKeyOrIndex(String key, Map<String, String> options) {
  if (options.isEmpty) return '';
  final upperKey = key.trim().toUpperCase();

  if (options.containsKey(upperKey)) {
    return options[upperKey]!.trim();
  }

  for (final entry in options.entries) {
    if (entry.key.trim().toUpperCase() == upperKey) {
      return entry.value.trim();
    }
  }

  const standardKeys = ['A', 'B', 'C', 'D'];
  final idx = standardKeys.indexOf(upperKey);
  if (idx >= 0 && options.length > idx) {
    return options.values.elementAt(idx).trim();
  }

  return '';
}

/// Helper function to safely extract correct answer keys from any question map structure (flat or nested)
String extractCorrectOptionFromMap(Map<String, dynamic>? map) {
  if (map == null) return '';

  Map<String, dynamic> target = Map<String, dynamic>.from(map);
  for (final subKey in const [
    'question',
    'questionId',
    'questionData',
    'questionDetails',
    'data',
    'details',
  ]) {
    if (map[subKey] is Map) {
      target.addAll(Map<String, dynamic>.from(map[subKey] as Map));
    }
  }

  // A complete question can carry a blank or placeholder field before the
  // populated answer field. Keep searching until a usable value is found.
  for (final key in const [
    'correctOption',
    'correctAnswer',
    'correctOptionId',
    'correctAnswerId',
    'correctOptionKey',
    'correctAnswerKey',
    'correct_option',
    'correct_answer',
    'correct_option_key',
    'correct_answer_key',
    'correct_option_id',
    'correct_answer_id',
    'correct',
    'answerKey',
    'answer_key',
    'answer',
    'rightAnswer',
    'right_answer',
    'rightOption',
    'right_option',
    'correct_val',
    'correctVal',
    'expectedAnswer',
    'expected_answer',
    'expectedOption',
    'expected_option',
  ]) {
    final raw = target[key];
    if (raw == null) continue;
    if (raw is Map) {
      for (final optionKey in const [
        'key',
        'option',
        'letter',
        'optionKey',
        'correctOption',
        'correctAnswer',
        'correctOptionId',
        'correctAnswerId',
        'correctOptionKey',
        'correctAnswerKey',
        'correct_option',
        'correct_answer',
        'correct_option_key',
        'correct_answer_key',
        'answerKey',
        'answer_key',
        'answer',
        'rightAnswer',
        'rightOption',
        'correctVal',
        'correct_val',
        'index',
        'value',
        'text',
        'optionText',
        'correct',
      ]) {
        final nestedVal = raw[optionKey];
        if (nestedVal is Map) {
          final res =
              extractCorrectOptionFromMap(Map<String, dynamic>.from(nestedVal));
          if (res.isNotEmpty) return res;
        } else {
          final value = _usableCorrectAnswerValue(nestedVal);
          if (value.isNotEmpty) return value;
        }
      }
    } else {
      final value = _usableCorrectAnswerValue(raw);
      if (value.isNotEmpty) return value;
    }
  }

  for (final key in const [
    'correctIndex',
    'correct_index',
    'correctAnswerIndex',
    'correct_answer_index',
    'correctOptionIndex',
    'correct_option_index',
  ]) {
    final rawIndex = target[key];
    if (_usableCorrectAnswerValue(rawIndex).isEmpty) continue;
    final idx = int.tryParse(rawIndex.toString().trim());
    if (idx != null) {
      const letters = ['A', 'B', 'C', 'D'];
      if (idx >= 0 && idx < letters.length) {
        return letters[idx];
      } else if (idx >= 1 && idx <= letters.length) {
        return letters[idx - 1];
      }
    }
  }

  // Check if options list or map contains an option with isCorrect == true
  final rawOpts = target['options'];
  if (rawOpts is List) {
    for (int i = 0; i < rawOpts.length; i++) {
      final opt = rawOpts[i];
      if (opt is Map &&
          (opt['isCorrect'] == true ||
              opt['correct'] == true ||
              opt['is_correct'] == true ||
              opt['isAnswer'] == true ||
              opt['is_answer'] == true ||
              opt['isRight'] == true)) {
        final explicitKey = opt['key'] ??
            opt['letter'] ??
            opt['optionKey'] ??
            opt['id'] ??
            opt['_id'];
        final usable = _usableCorrectAnswerValue(explicitKey);
        if (usable.isNotEmpty) return usable;
        const letters = ['A', 'B', 'C', 'D'];
        return i < letters.length
            ? letters[i]
            : (opt['text']?.toString() ?? '');
      }
    }
  } else if (rawOpts is Map) {
    int i = 0;
    for (final entry in rawOpts.entries) {
      final opt = entry.value;
      if (opt is Map &&
          (opt['isCorrect'] == true ||
              opt['correct'] == true ||
              opt['is_correct'] == true ||
              opt['isAnswer'] == true ||
              opt['is_answer'] == true ||
              opt['isRight'] == true)) {
        final explicitKey =
            opt['key'] ?? opt['letter'] ?? opt['optionKey'] ?? entry.key;
        final usable = _usableCorrectAnswerValue(explicitKey);
        if (usable.isNotEmpty) return usable;
        const letters = ['A', 'B', 'C', 'D'];
        return i < letters.length ? letters[i] : entry.key.toString();
      }
      i++;
    }
  }

  return '';
}

String _usableCorrectAnswerValue(dynamic raw) {
  if (raw == null || raw is bool) return '';
  final value = raw.toString().trim();
  if (value.isEmpty) return '';
  const placeholders = {
    'not specified',
    'not specified.',
    'not specified!',
    'not answered',
    'not attempted',
    'unanswered',
    'n/a',
    'na',
    'null',
    'undefined',
    'none',
  };
  return placeholders.contains(value.toLowerCase()) ? '' : value;
}

/// Normalized canonical single-letter option key ('A', 'B', 'C', 'D')
/// shared as the SINGLE source of truth for both UI and PDF.
String normalizeCanonicalOptionKey(dynamic raw, Map<String, String> options) {
  if (raw == null) return '';
  final usable = _usableCorrectAnswerValue(raw);
  if (usable.isEmpty && raw is! Map) return '';

  // 1. If raw is a Map (e.g. {key: 'C'}, {correctOption: 'C'}), extract first
  dynamic effectiveRaw = raw;
  if (raw is Map) {
    final extracted =
        extractCorrectOptionFromMap(Map<String, dynamic>.from(raw));
    if (extracted.isNotEmpty) {
      effectiveRaw = extracted;
    }
  }

  // 2. Resolve via resolveOptionTextAndKey
  final res = resolveOptionTextAndKey(effectiveRaw, options);
  if (res.key.isNotEmpty) {
    final keyUpper = res.key.trim().toUpperCase();
    if (keyUpper.length == 1 && RegExp(r'^[A-Z]$').hasMatch(keyUpper)) {
      return keyUpper;
    }
    final formatted = AnswerKeyPdfService.formatOptionKey(0, keyUpper);
    if (formatted.length == 1 && RegExp(r'^[A-Z]$').hasMatch(formatted)) {
      return formatted;
    }
  }

  // 3. Match against options text directly
  final effectiveUsable = _usableCorrectAnswerValue(effectiveRaw);
  if (effectiveUsable.isNotEmpty) {
    final lower = effectiveUsable.toLowerCase();
    int idx = 0;
    for (final entry in options.entries) {
      if (entry.value.trim().toLowerCase() == lower) {
        return AnswerKeyPdfService.formatOptionKey(idx, entry.key);
      }
      idx++;
    }

    // 4. Pattern match "Option C (Paris)", "Option C", "Choice C"
    final letterMatch = RegExp(
      r'^(?:OPTION|OPT|CHOICE)[\s_\-\.]*\(?([A-Z])\)?(?:\s*(?:\([^)]*\)|[-:–].*))?[\.\)]*$',
      caseSensitive: false,
    ).firstMatch(effectiveUsable);
    if (letterMatch != null) {
      return letterMatch.group(1)!.toUpperCase();
    }

    // 5. Standalone letter A-Z
    final standalone = RegExp(r'^\(?([A-Z])\)?[\.\)]*$', caseSensitive: false)
        .firstMatch(effectiveUsable);
    if (standalone != null) {
      return standalone.group(1)!.toUpperCase();
    }

    // 6. Numeric index e.g. 0 -> A, 1 -> B, 2 -> C, 3 -> D
    final numVal = int.tryParse(effectiveUsable);
    if (numVal != null) {
      if (numVal >= 0 && numVal < 26) {
        return String.fromCharCode(65 + numVal);
      } else if (numVal >= 1 && numVal <= 26) {
        return String.fromCharCode(65 + (numVal - 1));
      }
    }
  }

  return '';
}

/// Helper to normalize any option representation (letter, index, label, text) to standard option key e.g. 'A', 'B', 'C', 'D'.
String normalizeOptionKey(dynamic raw, Map<String, String> options) {
  final canonical = normalizeCanonicalOptionKey(raw, options);
  if (canonical.isNotEmpty) return canonical;
  return resolveOptionTextAndKey(raw, options).key;
}

/// Unified helper to verify whether a student's answer is correct.
bool isAnswerCorrect({
  required dynamic selectedOption,
  required dynamic correctOption,
  Map<String, String> options = const {},
  bool? isCorrectFromBackend,
}) {
  if (isCorrectFromBackend == true) return true;

  final userRes = resolveOptionTextAndKey(selectedOption, options);
  final correctRes = resolveOptionTextAndKey(correctOption, options);

  if (!userRes.isValid || !correctRes.isValid) return false;

  // 1. Direct key match (e.g. "B" == "B")
  if (userRes.key.isNotEmpty &&
      correctRes.key.isNotEmpty &&
      userRes.key == correctRes.key) {
    return true;
  }

  // 2. Direct text match (case-insensitive)
  if (userRes.text.isNotEmpty &&
      correctRes.text.isNotEmpty &&
      userRes.text.toLowerCase() == correctRes.text.toLowerCase()) {
    return true;
  }

  final selStr = selectedOption?.toString().trim() ?? '';
  final corrStr = correctOption?.toString().trim() ?? '';
  if (selStr.isNotEmpty &&
      corrStr.isNotEmpty &&
      selStr.toLowerCase() == corrStr.toLowerCase()) {
    return true;
  }

  return false;
}

/// Representation of an item in the Answer Key breakdown list.
class AnswerKeyItem {
  final int index;
  final String questionId;
  final String questionText;
  final Map<String, String> options;
  final Map<String, String>? optionLabels;
  final String? optionLabelStyle;
  final String selectedOption;
  final String correctOption;
  final bool isCorrect;
  final bool isAnswered;
  final String? explanation;
  final String? imageUrl;
  final String questionType;
  final int? questionNumber;
  final Map<String, dynamic>? questionData;
  final String? passage;
  final dynamic tableData;
  final String? imageCaption;
  final Map<String, dynamic>? optionImages;
  final String? status;

  const AnswerKeyItem({
    required this.index,
    required this.questionId,
    required this.questionText,
    this.options = const {},
    this.optionLabels,
    this.optionLabelStyle,
    required this.selectedOption,
    required this.correctOption,
    required this.isCorrect,
    required this.isAnswered,
    this.explanation,
    this.imageUrl,
    this.questionType = 'standard_mcq',
    this.questionNumber,
    this.questionData,
    this.passage,
    this.tableData,
    this.imageCaption,
    this.optionImages,
    this.status,
  });

  bool get hasImage => imageUrl != null && imageUrl!.trim().isNotEmpty;

  /// Canonical option key shared by the on-screen key and PDF renderer.
  String get correctOptionKey =>
      normalizeCanonicalOptionKey(correctOption, options);

  /// Returns the preserved original display label for a canonical option key.
  String displayLabelFor(String key, [String? fallback]) {
    final upper = key.trim().toUpperCase();
    final label = optionLabels?[upper] ?? optionLabels?[key];
    if (label != null && label.trim().isNotEmpty) return label.trim();
    return fallback ?? (upper.isNotEmpty ? upper : key);
  }

  /// Helper to get clean option text given an option key like 'A' or 'B' or full text
  String getOptionLabel(String key) {
    if (key.trim().isEmpty) return '';
    final cleanKey = normalizeOptionKey(key, options);

    // 1. Direct lookup by key (e.g. 'B')
    if (options.containsKey(cleanKey)) {
      return options[cleanKey]!;
    }
    // 2. Case-insensitive key lookup
    for (final entry in options.entries) {
      if (entry.key.trim().toUpperCase() == cleanKey) {
        return entry.value;
      }
    }
    // 3. Positional lookup for A, B, C, D if options map keys are indexed
    const standardKeys = ['A', 'B', 'C', 'D'];
    final keyIdx = standardKeys.indexOf(cleanKey);
    if (keyIdx >= 0 && options.length > keyIdx) {
      return options.values.elementAt(keyIdx);
    }
    // 4. If key itself matches one of option text values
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

  final answersByQuestionId = <String, StudentAnswer>{};
  for (final answer in result?.answers ?? const <StudentAnswer>[]) {
    if (answer.questionId.trim().isNotEmpty) {
      answersByQuestionId[answer.questionId.trim()] = answer;
    }
  }

  // The complete exam question set is authoritative. Answers are merged onto
  // it so skipped questions remain visible in the answer key.
  final completeQuestions = <Map<String, dynamic>>[];
  if (questions != null && questions.isNotEmpty) {
    for (int i = 0; i < questions.length; i++) {
      final question = questions[i];
      Map<String, dynamic>? matchingRaw;
      if (result != null && result.exam.rawQuestions.isNotEmpty) {
        if (i < result.exam.rawQuestions.length) {
          final candidate = result.exam.rawQuestions[i];
          final cId =
              (candidate['_id'] ?? candidate['id'] ?? candidate['questionId'])
                  ?.toString();
          if (cId == question.id || cId == null || cId.isEmpty) {
            matchingRaw = candidate;
          }
        }
        if (matchingRaw == null) {
          for (final raw in result.exam.rawQuestions) {
            final cId =
                (raw['_id'] ?? raw['id'] ?? raw['questionId'])?.toString();
            if (cId == question.id) {
              matchingRaw = raw;
              break;
            }
          }
        }
      }

      final qMap = <String, dynamic>{
        'id': question.id,
        'questionText': question.questionText,
        'options': question.options,
        if (question.optionLabels != null)
          'optionLabels': question.optionLabels,
        if (question.optionLabelStyle != null)
          'optionLabelStyle': question.optionLabelStyle,
        'imageUrl': question.imageUrl,
        'questionType': question.questionType,
        'questionNumber': question.questionNumber,
        'questionData': question.questionData,
        'passage': question.passage,
        'tableData': question.tableData,
        'imageCaption': question.imageCaption,
        'optionImages': question.optionImages,
      };

      if (matchingRaw != null) {
        if (_usableCorrectAnswerValue(qMap['correctAnswer']).isEmpty) {
          final extracted = extractCorrectOptionFromMap(matchingRaw);
          if (extracted.isNotEmpty) {
            qMap['correctAnswer'] = extracted;
          }
        }
        if (question.options.isEmpty && matchingRaw['options'] != null) {
          qMap['options'] = matchingRaw['options'];
        }
        matchingRaw.forEach((k, v) {
          if (!qMap.containsKey(k) ||
              qMap[k] == null ||
              qMap[k].toString().trim().isEmpty) {
            qMap[k] = v;
          }
        });
      }

      completeQuestions.add(qMap);
    }
  } else if (result != null && result.exam.rawQuestions.isNotEmpty) {
    completeQuestions.addAll(result.exam.rawQuestions);
  }

  if (completeQuestions.isNotEmpty) {
    for (int i = 0; i < completeQuestions.length; i++) {
      final question = completeQuestions[i];
      final rawQuestionId =
          question['_id'] ?? question['id'] ?? question['questionId'];
      final questionId = (rawQuestionId is Map
              ? (rawQuestionId['_id'] ??
                  rawQuestionId['id'] ??
                  rawQuestionId['questionId'])
              : rawQuestionId ?? '$i')
          .toString()
          .trim();
      final answer = answersByQuestionId[questionId] ??
          (i < (result?.answers.length ?? 0) &&
                  (result!.answers[i].questionId.trim().isEmpty ||
                      result.answers[i].questionId == '$i' ||
                      result.answers[i].questionId == questionId)
              ? result.answers[i]
              : null);
      final options = parseCanonicalOptions(question['options'], question);
      final selected = (selectedAnswers?[questionId] ??
              selectedAnswers?['$i'] ??
              answer?.selectedOption ??
              '')
          .trim();
      // Extract correct option by checking question map AND answer object if available
      String correct = extractCorrectOptionFromMap(question);
      if (_usableCorrectAnswerValue(correct).isEmpty && answer != null) {
        correct = extractCorrectOptionFromMap({
          'correctOption': answer.correctAnswer,
          'correctAnswer': answer.correctAnswer,
          'options': answer.options,
        });
      }
      if (_usableCorrectAnswerValue(correct).isEmpty &&
          result != null &&
          result.exam.rawQuestions.isNotEmpty) {
        for (final raw in result.exam.rawQuestions) {
          final cId =
              (raw['_id'] ?? raw['id'] ?? raw['questionId'])?.toString();
          if (cId == questionId || cId == '$i') {
            correct = extractCorrectOptionFromMap(raw);
            if (_usableCorrectAnswerValue(correct).isNotEmpty) break;
          }
        }
      }

      final canonicalCorrectKey = normalizeCanonicalOptionKey(correct, options);
      final selectedResolution = resolveOptionTextAndKey(selected, options);
      final correctResolution = resolveOptionTextAndKey(
          canonicalCorrectKey.isNotEmpty ? canonicalCorrectKey : correct,
          options);

      final resolvedCorrectKey = canonicalCorrectKey.isNotEmpty
          ? canonicalCorrectKey
          : (correctResolution.key.isNotEmpty
              ? correctResolution.key
              : correct);

      final isAnswered = selected.isNotEmpty;
      final isCorrect = isAnswered &&
          isAnswerCorrect(
            selectedOption: selected,
            correctOption: resolvedCorrectKey,
            options: options,
            isCorrectFromBackend: answer?.isCorrect == true,
          );

      final dynamic rawItemImage = question['imageUrl'] ??
          question['image_url'] ??
          question['image'] ??
          question['questionImage'] ??
          question['imagePath'] ??
          question['diagramUrl'] ??
          answer?.imageUrl;
      String? itemImageUrl;
      if (rawItemImage != null) {
        if (rawItemImage is String && rawItemImage.trim().isNotEmpty) {
          itemImageUrl = rawItemImage.trim();
        } else if (rawItemImage is Map) {
          final urlVal = rawItemImage['url'] ??
              rawItemImage['secure_url'] ??
              rawItemImage['secureUrl'];
          if (urlVal != null && urlVal.toString().trim().isNotEmpty) {
            itemImageUrl = urlVal.toString().trim();
          }
        }
      }
      if (itemImageUrl != null && itemImageUrl.isNotEmpty) {
        itemImageUrl = DocumentViewerUtils.resolveUrl(itemImageUrl);
      }

      Map<String, String>? itemOptionLabels;
      final rawLabels = question['optionLabels'] ?? answer?.optionLabels;
      if (rawLabels is Map) {
        final parsed = <String, String>{};
        rawLabels.forEach((k, v) {
          final kStr = k.toString().trim().toUpperCase();
          final vStr = v?.toString().trim() ?? '';
          if (kStr.isNotEmpty && vStr.isNotEmpty) parsed[kStr] = vStr;
        });
        if (parsed.isNotEmpty) itemOptionLabels = parsed;
      }
      final itemOptionLabelStyle =
          (question['optionLabelStyle'] ?? answer?.optionLabelStyle)
              ?.toString();

      items.add(AnswerKeyItem(
        index: i + 1,
        questionId: questionId,
        questionText: (question['questionText'] ??
                question['question'] ??
                question['title'] ??
                'Question ${i + 1}')
            .toString(),
        options: options,
        optionLabels: itemOptionLabels,
        optionLabelStyle: itemOptionLabelStyle,
        selectedOption: selectedResolution.key.isNotEmpty
            ? selectedResolution.key
            : selected,
        correctOption: resolvedCorrectKey,
        isCorrect: isCorrect,
        isAnswered: isAnswered,
        explanation: answer?.explanation ?? question['explanation']?.toString(),
        imageUrl: itemImageUrl,
        questionType: normalizeQuestionType(
          question['questionType']?.toString() ?? question['type']?.toString(),
        ),
        questionNumber: question['questionNumber'] is num
            ? (question['questionNumber'] as num).toInt()
            : int.tryParse(question['questionNumber']?.toString() ?? ''),
        questionData: question['questionData'] is Map
            ? Map<String, dynamic>.from(question['questionData'] as Map)
            : null,
        passage: question['passage']?.toString(),
        tableData: question['tableData'],
        imageCaption: question['imageCaption']?.toString(),
        optionImages: question['optionImages'] is Map
            ? Map<String, dynamic>.from(question['optionImages'] as Map)
            : null,
        status: question['status']?.toString() ?? answer?.status,
      ));
    }
    return items;
  }

  // Fall back to answer records only if the complete exam questions were not
  // supplied by the current result payload.
  for (int i = 0; i < (result?.answers.length ?? 0); i++) {
    final answer = result!.answers[i];
    final options = answer.options ?? const <String, String>{};
    final selectedResolution =
        resolveOptionTextAndKey(answer.selectedOption, options);
    final correctResolution =
        resolveOptionTextAndKey(answer.correctAnswer, options);
    String? ansImg = answer.imageUrl;
    if (ansImg != null && ansImg.trim().isNotEmpty) {
      ansImg = DocumentViewerUtils.resolveUrl(ansImg.trim());
    }
    items.add(AnswerKeyItem(
      index: i + 1,
      questionId: answer.questionId,
      questionText: answer.questionText.isNotEmpty
          ? answer.questionText
          : 'Question ${i + 1}',
      options: options,
      optionLabels: answer.optionLabels,
      optionLabelStyle: answer.optionLabelStyle,
      selectedOption: selectedResolution.key.isNotEmpty
          ? selectedResolution.key
          : answer.selectedOption,
      correctOption: correctResolution.key.isNotEmpty
          ? correctResolution.key
          : (answer.correctAnswer ?? ''),
      isCorrect: answer.isCorrect,
      isAnswered: answer.selectedOption.trim().isNotEmpty,
      explanation: answer.explanation,
      imageUrl: ansImg,
      questionType: normalizeQuestionType(answer.questionType),
      questionNumber: answer.questionNumber,
      questionData: answer.questionData,
      passage: answer.passage,
      tableData: answer.tableData,
      imageCaption: answer.imageCaption,
      optionImages: answer.optionImages,
      status: answer.status,
    ));
  }
  if (items.isNotEmpty) return items;

  final int totalCount = result?.exam.totalQuestions ?? 0;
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

/// Maps the authorized backend JSON answer-key response without filling in
/// fields the API omitted.
List<AnswerKeyItem> buildAnswerKeyItemsFromJson(
  Map<String, dynamic> payload, {
  List<Map<String, dynamic>> rawQuestions = const [],
}) {
  final raw = payload['questions'];
  if (raw is! List) return const [];
  return raw.whereType<Map>().map((rawQuestion) {
    final q = Map<String, dynamic>.from(rawQuestion);
    final options = parseCanonicalOptions(q['options'], q);
    final optionImages = q['optionImages'] is Map
        ? Map<String, dynamic>.from(q['optionImages'] as Map)
        : null;
    final index = q['questionNumber'] is num
        ? (q['questionNumber'] as num).toInt()
        : int.tryParse(q['questionNumber']?.toString() ?? '') ?? 0;
    final questionId =
        extractCanonicalId(q['questionId'] ?? q['_id'] ?? q['id']);
    final matchingPaperQuestion = questionId.isEmpty
        ? null
        : rawQuestions.cast<Map?>().firstWhere(
              (candidate) =>
                  candidate != null &&
                  extractCanonicalId(candidate['_id'] ??
                          candidate['id'] ??
                          candidate['questionId']) ==
                      questionId,
              orElse: () => null,
            );
    final originalNumber = matchingPaperQuestion?['questionNumber'];
    final displayNumber = originalNumber is num
        ? originalNumber.toInt()
        : int.tryParse(originalNumber?.toString() ?? '') ?? index;
    return AnswerKeyItem(
      index: index > 0 ? index : 1,
      questionId: questionId,
      questionText: q['questionText']?.toString() ?? '',
      options: options,
      selectedOption: q['selectedOption']?.toString() ?? '',
      correctOption:
          (q['correctOption'] ?? q['correctAnswer'])?.toString() ?? '',
      isCorrect: q['isCorrect'] == true,
      isAnswered: q['selectedOption'] != null &&
          q['selectedOption'].toString().isNotEmpty,
      explanation: q['explanation']?.toString(),
      imageUrl: q['imageUrl']?.toString(),
      questionType: normalizeQuestionType(
        q['questionType']?.toString() ?? q['type']?.toString(),
      ),
      questionNumber: displayNumber > 0 ? displayNumber : null,
      questionData: q['questionData'] is Map
          ? Map<String, dynamic>.from(q['questionData'] as Map)
          : null,
      passage: q['passage']?.toString(),
      tableData: q['tableData'],
      imageCaption: q['imageCaption']?.toString(),
      optionImages: optionImages,
      status: q['status']?.toString(),
    );
  }).toList();
}

/// Displays the Answer Key modal breakdown view as a responsive bottom sheet or dialog.
Future<void> showAnswerKeyModal({
  required BuildContext context,
  required String examTitle,
  required List<AnswerKeyItem> items,
  int? totalCorrect,
  int? totalWrong,
  String? examId,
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
        examId: examId,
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
              examId: examId,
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
  final String? examId;

  const AnswerKeyDialogContent({
    super.key,
    required this.examTitle,
    required this.items,
    this.totalCorrect,
    this.totalWrong,
    this.examId,
  });

  @override
  State<AnswerKeyDialogContent> createState() => _AnswerKeyDialogContentState();
}

class _AnswerKeyDialogContentState extends State<AnswerKeyDialogContent> {
  _AnswerKeyFilter _currentFilter = _AnswerKeyFilter.all;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _isDownloadingPdf = false;

  Future<void> _downloadPdf() async {
    final examId = widget.examId;
    if (_isDownloadingPdf) return;

    setState(() {
      _isDownloadingPdf = true;
    });

    try {
      List<int> bytes;
      if (widget.items.isNotEmpty) {
        bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
          examTitle: widget.examTitle,
          items: widget.items,
          totalCorrect: widget.totalCorrect,
          totalQuestions: widget.items.length,
        );
      } else if (examId != null && examId.isNotEmpty) {
        bytes = await StudentExamService().downloadAnswerKeyPdf(examId);
      } else {
        throw Exception('Exam data not available for download.');
      }

      final sanitizedTitle = widget.examTitle
          .replaceAll(RegExp(r'[^\w\s\-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      final fileName = sanitizedTitle.isNotEmpty
          ? 'Answer_Key_$sanitizedTitle.pdf'
          : (examId != null && examId.isNotEmpty
              ? 'Answer_Key_$examId.pdf'
              : 'Answer_Key.pdf');

      FileDownloadHelper.downloadBytes(bytes, fileName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Answer key PDF downloaded ($fileName)'),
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
            content: Text(cleanMsg),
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
        final matchNum = 'question ${item.index}'.contains(q) ||
            'q${item.index}'.contains(q);
        final matchText = item.questionText.toLowerCase().contains(q);
        final matchOptions =
            item.options.values.any((val) => val.toLowerCase().contains(q));
        return matchNum || matchText || matchOptions;
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final int correctCount = widget.items.where((i) => i.isCorrect).length;
    final int answeredCount = widget.items.where((i) => i.isAnswered).length;
    final int wrongCount =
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
              color:
                  colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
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
                        color:
                            colorScheme.primaryContainer.withValues(alpha: 0.6),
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
                    if (widget.examId != null && widget.examId!.isNotEmpty) ...[
                      _isDownloadingPdf
                          ? const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8.0),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : IconButton(
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              tooltip: 'Download Watermarked PDF',
                              color: colorScheme.primary,
                              onPressed: _downloadPdf,
                            ),
                    ],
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
                          color: colorScheme.onSurfaceVariant,
                          bgColor: colorScheme.surfaceContainerHighest,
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
                          activeColor: colorScheme.onSurfaceVariant,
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
                          color:
                              colorScheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color:
                              colorScheme.outlineVariant.withValues(alpha: 0.5),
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
              fontSize: 13,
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

    // The item owns the one normalized correct-option key used by every
    // Answer Key consumer, including this UI and the PDF renderer.
    final userRes = resolveOptionTextAndKey(item.selectedOption, item.options);
    final correctKey = item.correctOptionKey;
    final correctRes = resolveOptionTextAndKey(correctKey, item.options);

    // Dynamic evaluation check: Correct if item.isCorrect OR if keys match OR if option texts match
    bool isCorrect = item.isCorrect ||
        (userRes.key.isNotEmpty &&
            correctRes.key.isNotEmpty &&
            userRes.key == correctRes.key) ||
        (userRes.text.isNotEmpty &&
            correctRes.text.isNotEmpty &&
            userRes.text.toLowerCase() == correctRes.text.toLowerCase()) ||
        isAnswerCorrect(
          selectedOption: item.selectedOption,
          correctOption: correctKey,
          options: item.options,
        );

    final bool isAnswered = item.isAnswered;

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
            // Row 1: Question Index
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Question ${item.questionNumber ?? item.index}',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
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
            StructuredQuestionContent(question: {
              'questionType': item.questionType,
              'questionText': item.questionText,
              'questionData': item.questionData,
              'passage': item.passage,
              'tableData': item.tableData,
              'imageCaption': item.imageCaption,
            }),
            if (item.status != null && item.status!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Status: ${item.status}',
                    style: theme.textTheme.labelMedium),
              ),

            // Optional Question Image (rendered between question text and options)
            if (item.hasImage) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: const BoxConstraints(
                    maxHeight: 300,
                    maxWidth: 550,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Image.network(
                    item.imageUrl!.trim(),
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        height: 140,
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
                      return Container(
                        height: 100,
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
                              size: 26,
                              color: colorScheme.error,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Unable to load question image',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],

            // Row 3: Options (if available)
            if (item.options.isNotEmpty) ...[
              const SizedBox(height: 12),
              Column(
                children: () {
                  final optEntries = item.options.entries.toList();
                  return List.generate(optEntries.length, (optIdx) {
                    final entry = optEntries[optIdx];
                    final optKey = entry.key.trim().toUpperCase();
                    final optVal = entry.value.trim();
                    final displayedOptionKey =
                        AnswerKeyPdfService.formatOptionKey(optIdx, entry.key)
                            .trim()
                            .toUpperCase();
                    final correctKey =
                        item.correctOptionKey.trim().toUpperCase();
                    final userKey = item.selectedOption.trim().toUpperCase();

                    final bool isOptionSelected = isAnswered &&
                        ((userRes.key.isNotEmpty &&
                                (displayedOptionKey == userRes.key ||
                                    optKey == userRes.key)) ||
                            (userRes.text.isNotEmpty &&
                                optVal.toLowerCase() ==
                                    userRes.text.toLowerCase()) ||
                            (userKey.isNotEmpty &&
                                (displayedOptionKey == userKey ||
                                    optKey == userKey)) ||
                            isAnswerCorrect(
                              selectedOption: optKey,
                              correctOption: item.selectedOption,
                              options: item.options,
                            ));

                    final bool isOptionCorrect = correctKey.isNotEmpty &&
                        (displayedOptionKey == correctKey ||
                            optKey == correctKey);

                    Color optBg = Colors.transparent;
                    Color optBorder =
                        colorScheme.outlineVariant.withValues(alpha: 0.6);
                    Color optTextColor = colorScheme.onSurface;
                    FontWeight optWeight = FontWeight.normal;
                    Widget? trailingBadge;

                    if (isOptionCorrect) {
                      optBg = Colors.green.shade50;
                      optBorder = Colors.green.shade500;
                      optTextColor = Colors.green.shade900;
                      optWeight = FontWeight.bold;
                      trailingBadge = Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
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
                              'Correct Answer',
                              style: TextStyle(
                                fontSize: 13,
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
                      trailingBadge = null;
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
                          width: (isOptionCorrect ||
                                  (isOptionSelected && !isCorrect))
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
                            child: isOptionCorrect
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
                                        item.displayLabelFor(
                                          displayedOptionKey,
                                          displayedOptionKey,
                                        ),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: (isOptionCorrect ||
                                                  isOptionSelected)
                                              ? Colors.white
                                              : colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(optVal,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                        color: optTextColor,
                                        fontWeight: optWeight,
                                        fontSize: 15.5)),
                                if (item.optionImages?[optKey] != null)
                                  OptionQuestionImage(
                                      image: item.optionImages![optKey]),
                              ])),
                          if (trailingBadge != null) trailingBadge,
                        ],
                      ),
                    );
                  });
                }(),
              ),
            ],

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
                              fontSize: 14,
                              color: Colors.amber.shade900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.explanation!.trim(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.brown.shade900,
                              fontSize: 14,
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
  final String? examId;

  const AnswerKeyBottomSheet({
    super.key,
    required this.examTitle,
    required this.items,
    this.totalCorrect,
    this.totalWrong,
    this.examId,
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
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              child: AnswerKeyDialogContent(
                examTitle: examTitle,
                items: items,
                totalCorrect: totalCorrect,
                totalWrong: totalWrong,
                examId: examId,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
