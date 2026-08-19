/// Models representing student exam results retrieved from GET `/api/student/results`.
class StudentResult {
  final String id;
  final String studentId;
  final ExamResultInfo exam;
  final double score;
  final int totalMarks;
  final int totalAttempted;
  final int totalCorrect;
  final int totalWrong;
  final String status;
  final List<StudentAnswer> answers;
  final double negativeMark;
  final double? penalty;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const StudentResult({
    required this.id,
    required this.studentId,
    required this.exam,
    required this.score,
    required this.totalMarks,
    required this.totalAttempted,
    required this.totalCorrect,
    required this.totalWrong,
    required this.status,
    required this.answers,
    this.negativeMark = 0.0,
    this.penalty,
    this.createdAt,
    this.updatedAt,
  });

  /// Calculates the percentage of total score safely.
  double get percentage =>
      totalMarks > 0 ? ((score / totalMarks) * 100).clamp(0.0, 100.0) : 0.0;

  /// Effective negative mark weight per wrong answer.
  double get effectiveNegativeMarkRate {
    if (negativeMark > 0) return negativeMark;
    if (exam.negativeMark > 0) return exam.negativeMark;
    return 0.0;
  }

  /// Computed penalty marks deducted (always positive magnitude).
  double get calculatedPenalty {
    if (penalty != null && penalty! > 0) return penalty!.abs();
    final rate = effectiveNegativeMarkRate;
    return (totalWrong * rate).abs();
  }

  factory StudentResult.fromJson(Map<String, dynamic> json) {
    // Handle exam field (can be populated Map or plain string ID)
    ExamResultInfo examInfo;
    if (json['examId'] is Map<String, dynamic>) {
      examInfo = ExamResultInfo.fromJson(json['examId'] as Map<String, dynamic>);
    } else if (json['exam'] is Map<String, dynamic>) {
      examInfo = ExamResultInfo.fromJson(json['exam'] as Map<String, dynamic>);
    } else if (json['examId'] != null) {
      examInfo = ExamResultInfo(
        id: json['examId'].toString(),
        title: json['examTitle']?.toString() ?? 'Grand Mock Test Result',
        marksPerQuestion: 0,
        negativeMark: 0.0,
        durationMinutes: 0,
        totalQuestions: 0,
      );
    } else {
      examInfo = const ExamResultInfo(
        id: '',
        title: 'Grand Mock Test Result',
        marksPerQuestion: 0,
        negativeMark: 0.0,
        durationMinutes: 0,
        totalQuestions: 0,
      );
    }

    // Collect and map all available questions from exam / root payload
    final Map<String, Map<String, dynamic>> examQuestionsMap = {};
    for (int i = 0; i < examInfo.rawQuestions.length; i++) {
      final q = examInfo.rawQuestions[i];
      final qId = q['_id']?.toString() ?? q['id']?.toString() ?? '';
      if (qId.isNotEmpty) {
        examQuestionsMap[qId] = q;
      }
      examQuestionsMap['$i'] = q;
    }

    if (json['questions'] is List) {
      final list = json['questions'] as List;
      for (int i = 0; i < list.length; i++) {
        if (list[i] is Map<String, dynamic>) {
          final q = list[i] as Map<String, dynamic>;
          final qId = q['_id']?.toString() ?? q['id']?.toString() ?? '';
          if (qId.isNotEmpty) {
            examQuestionsMap[qId] = q;
          }
          examQuestionsMap['$i'] = q;
        }
      }
    }

    // Parse answers array safely with question data merged
    List<StudentAnswer> parsedAnswers = [];
    if (json['answers'] is List) {
      final ansList = json['answers'] as List;
      for (int i = 0; i < ansList.length; i++) {
        final item = ansList[i];
        if (item is Map<String, dynamic>) {
          final qId = item['questionId']?.toString() ??
              item['_id']?.toString() ??
              item['id']?.toString() ??
              '';
          final matchedQ = examQuestionsMap[qId] ?? examQuestionsMap['$i'];

          Map<String, dynamic> merged = Map<String, dynamic>.from(item);
          if (matchedQ != null) {
            merged['questionText'] ??= matchedQ['questionText'] ?? matchedQ['question'] ?? matchedQ['title'];
            merged['options'] ??= matchedQ['options'];
            merged['optionA'] ??= matchedQ['optionA'] ?? matchedQ['option_a'];
            merged['optionB'] ??= matchedQ['optionB'] ?? matchedQ['option_b'];
            merged['optionC'] ??= matchedQ['optionC'] ?? matchedQ['option_c'];
            merged['optionD'] ??= matchedQ['optionD'] ?? matchedQ['option_d'];
            merged['correctAnswer'] ??= matchedQ['correctAnswer'] ??
                matchedQ['correctOption'] ??
                matchedQ['correct_answer'] ??
                matchedQ['correct_option'] ??
                matchedQ['correct'] ??
                matchedQ['answerKey'] ??
                matchedQ['answer'];
            merged['correctIndex'] ??= matchedQ['correctIndex'] ??
                matchedQ['correctAnswerIndex'] ??
                matchedQ['correctOptionIndex'];
            merged['explanation'] ??= matchedQ['explanation'] ??
                matchedQ['rationale'] ??
                matchedQ['solution'];
          }
          parsedAnswers.add(StudentAnswer.fromJson(merged));
        }
      }
    }

    DateTime? parsedCreatedAt;
    if (json['createdAt'] != null) {
      parsedCreatedAt = DateTime.tryParse(json['createdAt'].toString());
    }

    DateTime? parsedUpdatedAt;
    if (json['updatedAt'] != null) {
      parsedUpdatedAt = DateTime.tryParse(json['updatedAt'].toString());
    }

    final double negMark = (json['negativeMark'] as num?)?.toDouble() ??
        (json['negativeMarks'] as num?)?.toDouble() ??
        (json['negativeMarksPerQuestion'] as num?)?.toDouble() ??
        (json['negativeMarkPerQuestion'] as num?)?.toDouble() ??
        (json['negative_mark'] as num?)?.toDouble() ??
        (json['negative_marks'] as num?)?.toDouble() ??
        (json['negMark'] as num?)?.toDouble() ??
        (json['penaltyPerWrong'] as num?)?.toDouble() ??
        (json['negative'] as num?)?.toDouble() ??
        examInfo.negativeMark;

    final double? penaltyVal = (json['penalty'] as num?)?.abs().toDouble() ??
        (json['negativeMarksDeducted'] as num?)?.abs().toDouble() ??
        (json['penaltyMarks'] as num?)?.abs().toDouble() ??
        (json['penaltyDeducted'] as num?)?.abs().toDouble() ??
        (json['negativeScore'] as num?)?.abs().toDouble();

    final double parsedScore = (json['score'] as num?)?.toDouble() ??
        (json['totalScore'] as num?)?.toDouble() ??
        (json['marksObtained'] as num?)?.toDouble() ??
        0.0;

    return StudentResult(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      studentId: json['studentId']?.toString() ?? '',
      exam: examInfo,
      score: parsedScore,
      totalMarks: (json['totalMarks'] as num?)?.toInt() ??
          (json['maxMarks'] as num?)?.toInt() ??
          0,
      totalAttempted: (json['totalAttempted'] as num?)?.toInt() ??
          (json['attempted'] as num?)?.toInt() ??
          0,
      totalCorrect: (json['totalCorrect'] as num?)?.toInt() ??
          (json['correct'] as num?)?.toInt() ??
          0,
      totalWrong: (json['totalWrong'] as num?)?.toInt() ??
          (json['wrong'] as num?)?.toInt() ??
          0,
      status: json['status']?.toString() ?? 'Completed',
      answers: parsedAnswers,
      negativeMark: negMark,
      penalty: penaltyVal,
      createdAt: parsedCreatedAt,
      updatedAt: parsedUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'studentId': studentId,
      'examId': exam.toJson(),
      'score': score,
      'totalMarks': totalMarks,
      'totalAttempted': totalAttempted,
      'totalCorrect': totalCorrect,
      'totalWrong': totalWrong,
      'status': status,
      'negativeMark': negativeMark,
      if (penalty != null) 'penalty': penalty,
      'answers': answers.map((a) => a.toJson()).toList(),
      if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    };
  }
}

/// Information about the exam attached to a result.
class ExamResultInfo {
  final String id;
  final String title;
  final int marksPerQuestion;
  final double negativeMark;
  final int durationMinutes;
  final int totalQuestions;
  final List<Map<String, dynamic>> rawQuestions;

  const ExamResultInfo({
    required this.id,
    required this.title,
    required this.marksPerQuestion,
    this.negativeMark = 0.0,
    required this.durationMinutes,
    required this.totalQuestions,
    this.rawQuestions = const [],
  });

  factory ExamResultInfo.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> questionsList = [];
    if (json['questions'] is List) {
      questionsList = (json['questions'] as List)
          .whereType<Map<String, dynamic>>()
          .toList();
    }

    final double negMark = (json['negativeMark'] as num?)?.toDouble() ??
        (json['negativeMarks'] as num?)?.toDouble() ??
        (json['negativeMarksPerQuestion'] as num?)?.toDouble() ??
        (json['negativeMarkPerQuestion'] as num?)?.toDouble() ??
        (json['negative_mark'] as num?)?.toDouble() ??
        (json['negative_marks'] as num?)?.toDouble() ??
        (json['negMark'] as num?)?.toDouble() ??
        (json['penaltyPerWrong'] as num?)?.toDouble() ??
        (json['negative'] as num?)?.toDouble() ??
        0.0;

    return ExamResultInfo(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      title: json['title']?.toString() ??
          json['name']?.toString() ??
          'Grand Mock Test Result',
      marksPerQuestion: (json['marksPerQuestion'] as num?)?.toInt() ?? 0,
      negativeMark: negMark,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      totalQuestions: (json['totalQuestions'] as num?)?.toInt() ?? 0,
      rawQuestions: questionsList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'title': title,
      'marksPerQuestion': marksPerQuestion,
      'negativeMark': negativeMark,
      'durationMinutes': durationMinutes,
      'totalQuestions': totalQuestions,
      if (rawQuestions.isNotEmpty) 'questions': rawQuestions,
    };
  }
}

/// Answer detail for a specific question in a student result.
class StudentAnswer {
  final String questionId;
  final String questionText;
  final String selectedOption;
  final String? correctAnswer;
  final bool isCorrect;
  final Map<String, String>? options;
  final String? explanation;

  const StudentAnswer({
    required this.questionId,
    this.questionText = '',
    required this.selectedOption,
    this.correctAnswer,
    required this.isCorrect,
    this.options,
    this.explanation,
  });

  factory StudentAnswer.fromJson(Map<String, dynamic> json) {
    String qId = '';
    String qText = '';
    String? correctAns;
    String? expl;
    Map<String, String>? opts;

    Map<String, dynamic>? qMap;
    if (json['questionId'] is Map<String, dynamic>) {
      qMap = json['questionId'] as Map<String, dynamic>;
    } else if (json['question'] is Map<String, dynamic>) {
      qMap = json['question'] as Map<String, dynamic>;
    } else if (json['questionData'] is Map<String, dynamic>) {
      qMap = json['questionData'] as Map<String, dynamic>;
    } else if (json['questionDetails'] is Map<String, dynamic>) {
      qMap = json['questionDetails'] as Map<String, dynamic>;
    }

    if (qMap != null) {
      qId = qMap['_id']?.toString() ?? qMap['id']?.toString() ?? '';
      qText = qMap['questionText']?.toString() ??
          qMap['question']?.toString() ??
          qMap['title']?.toString() ??
          '';
      correctAns = qMap['correctAnswer']?.toString() ??
          qMap['correctOption']?.toString() ??
          qMap['correct_answer']?.toString() ??
          qMap['correct_option']?.toString() ??
          qMap['correct']?.toString() ??
          qMap['answerKey']?.toString() ??
          qMap['answer']?.toString();
      expl = qMap['explanation']?.toString() ??
          qMap['rationale']?.toString() ??
          qMap['solution']?.toString();
      if (qMap['options'] is Map) {
        opts = (qMap['options'] as Map).map(
          (k, v) => MapEntry(k.toString().toUpperCase(), v?.toString() ?? ''),
        );
      }
    } else {
      qId = json['questionId']?.toString() ??
          json['_id']?.toString() ??
          json['id']?.toString() ??
          '';
    }

    if (qText.isEmpty) {
      qText = json['questionText']?.toString() ??
          json['question']?.toString() ??
          json['title']?.toString() ??
          '';
    }

    correctAns ??= json['correctAnswer']?.toString() ??
        json['correctOption']?.toString() ??
        json['correct_answer']?.toString() ??
        json['correct_option']?.toString() ??
        json['correct']?.toString() ??
        json['answerKey']?.toString() ??
        json['answer']?.toString();

    // Check index-based correct answers
    if (correctAns == null) {
      final rawIndex = json['correctIndex'] ??
          json['correctAnswerIndex'] ??
          json['correctOptionIndex'] ??
          (qMap != null
              ? (qMap['correctIndex'] ??
                  qMap['correctAnswerIndex'] ??
                  qMap['correctOptionIndex'])
              : null);
      if (rawIndex != null) {
        final idx = int.tryParse(rawIndex.toString());
        if (idx != null) {
          const letters = ['A', 'B', 'C', 'D'];
          if (idx >= 0 && idx < letters.length) {
            correctAns = letters[idx];
          }
        }
      }
    }

    expl ??= json['explanation']?.toString() ??
        json['rationale']?.toString() ??
        json['solution']?.toString();

    // Parse options from all possible structures (Map, List, flat optionA..D)
    if (opts == null) {
      final rawOpts = qMap?['options'] ?? json['options'];
      if (rawOpts is Map) {
        opts = rawOpts.map(
          (k, v) => MapEntry(k.toString().toUpperCase(), v?.toString() ?? ''),
        );
      } else if (rawOpts is List) {
        const keys = ['A', 'B', 'C', 'D'];
        opts = {};
        for (int i = 0; i < rawOpts.length && i < keys.length; i++) {
          if (rawOpts[i] != null) {
            opts[keys[i]] = rawOpts[i].toString();
          }
        }
      } else {
        final optA = qMap?['optionA'] ?? json['optionA'] ?? qMap?['option_a'] ?? json['option_a'];
        final optB = qMap?['optionB'] ?? json['optionB'] ?? qMap?['option_b'] ?? json['option_b'];
        final optC = qMap?['optionC'] ?? json['optionC'] ?? qMap?['option_c'] ?? json['option_c'];
        final optD = qMap?['optionD'] ?? json['optionD'] ?? qMap?['option_d'] ?? json['option_d'];
        if (optA != null || optB != null || optC != null || optD != null) {
          opts = {
            if (optA != null) 'A': optA.toString(),
            if (optB != null) 'B': optB.toString(),
            if (optC != null) 'C': optC.toString(),
            if (optD != null) 'D': optD.toString(),
          };
        }
      }
    }

    final String selected = json['selectedOption']?.toString() ??
        json['selectedAnswer']?.toString() ??
        json['userAnswer']?.toString() ??
        '';

    final bool correct = json['isCorrect'] == true ||
        (correctAns != null &&
            correctAns.isNotEmpty &&
            selected.isNotEmpty &&
            selected.trim().toUpperCase() == correctAns.trim().toUpperCase());

    return StudentAnswer(
      questionId: qId,
      questionText: qText,
      selectedOption: selected,
      correctAnswer: correctAns,
      isCorrect: correct,
      options: opts,
      explanation: expl,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'questionId': questionId,
      if (questionText.isNotEmpty) 'questionText': questionText,
      'selectedOption': selectedOption,
      if (correctAnswer != null) 'correctAnswer': correctAnswer,
      'isCorrect': isCorrect,
      if (options != null) 'options': options,
      if (explanation != null) 'explanation': explanation,
    };
  }
}

typedef StudentResultModel = StudentResult;
