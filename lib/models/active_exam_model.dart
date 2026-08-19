/// Model representing a single sanitized question (without sensitive answer key data)
/// provided to students during an active exam session.
class SanitizedQuestionModel {
  final String id;
  final String questionText;
  final Map<String, String> options;
  final String? correctAnswer;
  final String? explanation;

  const SanitizedQuestionModel({
    required this.id,
    required this.questionText,
    required this.options,
    this.correctAnswer,
    this.explanation,
  });

  /// Factory constructor to parse a [SanitizedQuestionModel] from JSON.
  ///
  /// Handles three options payload shapes emitted by the backend:
  ///   1. Map  — `{ "A": "Sulphur", "B": "Calc carb", ... }`
  ///   2. List — `["Sulphur", "Calc carb", "Lyco", "Puls"]` → mapped to A/B/C/D
  ///   3. Flat — `optionA`, `optionB`, `optionC`, `optionD` top-level fields
  factory SanitizedQuestionModel.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final Map<String, String> parsedOptions = {};

    if (rawOptions is Map) {
      // Shape 1: { "A": "...", "B": "...", ... }
      rawOptions.forEach((key, value) {
        if (key != null && value != null) {
          parsedOptions[key.toString()] = value.toString();
        }
      });
    } else if (rawOptions is List) {
      // Shape 2: ["opt1", "opt2", "opt3", "opt4"] → A/B/C/D
      const keys = ['A', 'B', 'C', 'D'];
      for (int i = 0; i < rawOptions.length && i < keys.length; i++) {
        if (rawOptions[i] != null) {
          parsedOptions[keys[i]] = rawOptions[i].toString();
        }
      }
    }

    // Shape 3 fallback: flat optionA/B/C/D fields (used by TestQuestionModel shape)
    if (parsedOptions.isEmpty) {
      final optA = json['optionA'] ?? json['option_a'];
      final optB = json['optionB'] ?? json['option_b'];
      final optC = json['optionC'] ?? json['option_c'];
      final optD = json['optionD'] ?? json['option_d'];
      if (optA != null) parsedOptions['A'] = optA.toString();
      if (optB != null) parsedOptions['B'] = optB.toString();
      if (optC != null) parsedOptions['C'] = optC.toString();
      if (optD != null) parsedOptions['D'] = optD.toString();
    }

    final String parsedId = json['_id'] as String? ??
        json['id'] as String? ??
        json['questionId'] as String? ??
        '';

    String? correct;
    final rawCorrect = json['correctAnswer'] ??
        json['correctOption'] ??
        json['correct_answer'] ??
        json['correct_option'] ??
        json['correct'] ??
        json['answerKey'] ??
        json['answer'];

    if (rawCorrect != null) {
      final str = rawCorrect.toString().trim();
      if (str.isNotEmpty) {
        correct = str;
      }
    }

    if (correct == null) {
      final rawIndex = json['correctIndex'] ??
          json['correctAnswerIndex'] ??
          json['correctOptionIndex'];
      if (rawIndex != null) {
        final idx = int.tryParse(rawIndex.toString());
        if (idx != null) {
          const letters = ['A', 'B', 'C', 'D'];
          if (idx >= 0 && idx < letters.length) {
            correct = letters[idx];
          }
        }
      }
    }

    final rawExpl = json['explanation'] ??
        json['rationale'] ??
        json['solution'] ??
        json['description'];
    final String? explanation = (rawExpl != null && rawExpl.toString().trim().isNotEmpty)
        ? rawExpl.toString().trim()
        : null;

    return SanitizedQuestionModel(
      id: parsedId,
      questionText: json['questionText'] as String? ?? json['question'] as String? ?? '',
      options: parsedOptions,
      correctAnswer: correct,
      explanation: explanation,
    );
  }

  /// Converts the model instance into a JSON map.
  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'questionText': questionText,
      'options': options,
      if (correctAnswer != null) 'correctAnswer': correctAnswer,
      if (explanation != null) 'explanation': explanation,
    };
  }

  @override
  String toString() {
    return 'SanitizedQuestionModel(id: $id, questionText: $questionText, optionsCount: ${options.length})';
  }
}

/// Model representing an active exam session containing sanitized metadata and questions.
class ActiveExamModel {
  final String id;
  final String title;
  final double marksPerQuestion;
  final double negativeMark;
  final int durationMinutes;
  final int totalQuestions;
  final List<SanitizedQuestionModel> questions;

  const ActiveExamModel({
    required this.id,
    required this.title,
    required this.marksPerQuestion,
    this.negativeMark = 0.0,
    required this.durationMinutes,
    required this.totalQuestions,
    required this.questions,
  });

  /// Factory constructor to parse an [ActiveExamModel] from JSON.
  factory ActiveExamModel.fromJson(Map<String, dynamic> json) {
    final List<dynamic> questionList = json['questions'] as List<dynamic>? ?? [];

    return ActiveExamModel(
      id: json['_id'] as String? ?? json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      marksPerQuestion: (json['marksPerQuestion'] as num?)?.toDouble() ?? 0.0,
      negativeMark: (json['negativeMark'] as num?)?.toDouble() ??
          (json['negativeMarks'] as num?)?.toDouble() ??
          (json['negativeMarksPerQuestion'] as num?)?.toDouble() ??
          0.0,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      totalQuestions: (json['totalQuestions'] as num?)?.toInt() ?? questionList.length,
      questions: questionList
          .map((item) =>
              SanitizedQuestionModel.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Converts the model instance into a JSON map.
  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'title': title,
      'marksPerQuestion': marksPerQuestion,
      'negativeMark': negativeMark,
      'durationMinutes': durationMinutes,
      'totalQuestions': totalQuestions,
      'questions': questions.map((q) => q.toJson()).toList(),
    };
  }

  @override
  String toString() {
    return 'ActiveExamModel(id: $id, title: $title, durationMinutes: $durationMinutes, negativeMark: $negativeMark, questionsCount: ${questions.length})';
  }
}
