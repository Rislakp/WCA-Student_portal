import 'package:student_frontend/models/student_result_model.dart';

/// Model representing the evaluation summary returned by backend upon submitting an exam.
class TestResultModel {
  final String? resultId;
  final String? examId;
  final String? examTitle;
  final String? testType;
  final double score;
  final int totalMarks;
  final int totalAttempted;
  final int totalCorrect;
  final int totalWrong;
  final int? unansweredQuestions;
  final String status;
  final double percentage;
  final double negativeMark;
  final double? penalty;
  final double? marksPerQuestion;
  final int? totalQuestions;
  final List<StudentAnswer>? answers;

  const TestResultModel({
    this.resultId,
    this.examId,
    this.examTitle,
    this.testType,
    required this.score,
    required this.totalMarks,
    required this.totalAttempted,
    required this.totalCorrect,
    required this.totalWrong,
    this.unansweredQuestions,
    required this.status,
    required this.percentage,
    this.negativeMark = 0.0,
    this.penalty,
    this.marksPerQuestion,
    this.totalQuestions,
    this.answers,
  });

  /// Computed penalty value deducted for wrong answers.
  double get calculatedPenalty {
    if (penalty != null && penalty! > 0) return penalty!;
    return (totalWrong * negativeMark).abs();
  }

  /// Computed skipped/unanswered question count.
  int get totalSkipped =>
      unansweredQuestions ??
      ((totalQuestions != null && totalQuestions! > totalAttempted)
          ? totalQuestions! - totalAttempted
          : 0);

  /// Helper to check if this exam result is for a course test.
  bool get isCourseTest {
    final type = (testType ?? '').toLowerCase().trim();
    return type == 'course_test' || type == 'course' || type.contains('course');
  }

  /// Helper to check if this exam result is for a grand mock test.
  bool get isGrandMock => !isCourseTest;

  /// Display test type label.
  String get displayTestType => isCourseTest ? 'Course Test' : 'Grand Mock';

  TestResultModel copyWith({
    String? resultId,
    String? examId,
    String? examTitle,
    String? testType,
    double? score,
    int? totalMarks,
    int? totalAttempted,
    int? totalCorrect,
    int? totalWrong,
    int? unansweredQuestions,
    String? status,
    double? percentage,
    double? negativeMark,
    double? penalty,
    double? marksPerQuestion,
    int? totalQuestions,
    List<StudentAnswer>? answers,
  }) {
    return TestResultModel(
      resultId: resultId ?? this.resultId,
      examId: examId ?? this.examId,
      examTitle: examTitle ?? this.examTitle,
      testType: testType ?? this.testType,
      score: score ?? this.score,
      totalMarks: totalMarks ?? this.totalMarks,
      totalAttempted: totalAttempted ?? this.totalAttempted,
      totalCorrect: totalCorrect ?? this.totalCorrect,
      totalWrong: totalWrong ?? this.totalWrong,
      unansweredQuestions: unansweredQuestions ?? this.unansweredQuestions,
      status: status ?? this.status,
      percentage: percentage ?? this.percentage,
      negativeMark: negativeMark ?? this.negativeMark,
      penalty: penalty ?? this.penalty,
      marksPerQuestion: marksPerQuestion ?? this.marksPerQuestion,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      answers: answers ?? this.answers,
    );
  }

  /// Factory constructor to safely parse a [TestResultModel] from backend JSON response.
  factory TestResultModel.fromJson(Map<String, dynamic> json) {
    // Handle nested 'data' or 'result' objects if returned by backend
    final Map<String, dynamic> data = (json['data'] is Map<String, dynamic>)
        ? json['data'] as Map<String, dynamic>
        : (json['result'] is Map<String, dynamic>)
            ? json['result'] as Map<String, dynamic>
            : json;

    final int totalM = (data['totalMarks'] as num?)?.toInt() ??
        (data['maximumScore'] as num?)?.toInt() ??
        (data['maxMarks'] as num?)?.toInt() ??
        0;

    final int totalAtt = (data['totalAttempted'] as num?)?.toInt() ??
        (data['attempted'] as num?)?.toInt() ??
        (data['attemptedQuestions'] as num?)?.toInt() ??
        (data['questionsAttempted'] as num?)?.toInt() ??
        0;

    final int totalCorr = (data['totalCorrect'] as num?)?.toInt() ??
        (data['correct'] as num?)?.toInt() ??
        (data['correctAnswers'] as num?)?.toInt() ??
        0;

    final int totalW = (data['totalWrong'] as num?)?.toInt() ??
        (data['wrong'] as num?)?.toInt() ??
        (data['wrongAnswers'] as num?)?.toInt() ??
        (data['incorrect'] as num?)?.toInt() ??
        0;

    final double negMark = (data['negativeMark'] as num?)?.toDouble() ??
        (data['negativeMarks'] as num?)?.toDouble() ??
        (data['negativeMarksPerQuestion'] as num?)?.toDouble() ??
        (data['negativeMarkPerQuestion'] as num?)?.toDouble() ??
        (data['negative_mark'] as num?)?.toDouble() ??
        (data['negative_marks'] as num?)?.toDouble() ??
        (data['negMark'] as num?)?.toDouble() ??
        (data['penaltyPerWrong'] as num?)?.toDouble() ??
        (data['negative'] as num?)?.toDouble() ??
        (data['penaltyRate'] as num?)?.toDouble() ??
        0.0;

    final int? rawTotalQ = (data['totalQuestions'] as num?)?.toInt() ??
        (data['questionsCount'] as num?)?.toInt();

    final double? rawMarksPerQ = (data['marksPerQuestion'] as num?)?.toDouble();

    final int effectiveTotalQ = (rawTotalQ != null && rawTotalQ > 0)
        ? rawTotalQ
        : (totalM > 0 && rawMarksPerQ != null && rawMarksPerQ > 0
            ? (totalM / rawMarksPerQ).round()
            : 0);

    final double effectiveMarksPerQ = (rawMarksPerQ != null && rawMarksPerQ > 0)
        ? rawMarksPerQ
        : (totalM > 0 && effectiveTotalQ > 0
            ? (totalM / effectiveTotalQ)
            : 1.0);

    final double calculatedPenaltyVal = (data['penalty'] as num?)?.toDouble() ??
        (data['negativeMarks'] as num?)?.toDouble() ??
        (totalW * negMark).abs();

    // Prefer backend as the authoritative source of truth for score
    final double? backendScore = (data['score'] as num?)?.toDouble() ??
        (data['finalScore'] as num?)?.toDouble();

    final double finalScore = backendScore ??
        ((totalCorr * effectiveMarksPerQ) - calculatedPenaltyVal);

    final int resolvedTotalMarks = totalM > 0
        ? totalM
        : (effectiveTotalQ > 0 ? (effectiveTotalQ * effectiveMarksPerQ).round() : 0);

    final double pct = (data['percentage'] as num?)?.toDouble() ??
        (resolvedTotalMarks > 0
            ? ((finalScore / resolvedTotalMarks) * 100).clamp(0.0, 100.0)
            : 0.0);

    final int? unansweredQ = (data['unansweredQuestions'] as num?)?.toInt() ??
        (data['unanswered'] as num?)?.toInt() ??
        (data['skipped'] as num?)?.toInt() ??
        (effectiveTotalQ > totalAtt ? effectiveTotalQ - totalAtt : null);

    List<StudentAnswer>? parsedAnswers;
    final dynamic rawAnsList = data['answers'] ??
        data['results'] ??
        data['questions'] ??
        data['questionBreakdown'] ??
        data['details'];
    if (rawAnsList is List) {
      final list = rawAnsList;
      parsedAnswers = list
          .whereType<Map<String, dynamic>>()
          .map((item) => StudentAnswer.fromJson(item))
          .toList();
    }

    return TestResultModel(
      resultId: data['_id']?.toString() ?? data['resultId']?.toString(),
      examId: data['examId'] is Map ? data['examId']['_id']?.toString() : data['examId']?.toString(),
      examTitle: data['examTitle']?.toString() ?? data['title']?.toString(),
      testType: data['testType']?.toString() ?? data['type']?.toString(),
      score: finalScore,
      totalMarks: resolvedTotalMarks,
      totalAttempted: totalAtt,
      totalCorrect: totalCorr,
      totalWrong: totalW,
      unansweredQuestions: unansweredQ,
      status: data['status']?.toString() ?? 'Completed',
      percentage: pct,
      negativeMark: negMark,
      penalty: calculatedPenaltyVal,
      marksPerQuestion: effectiveMarksPerQ,
      totalQuestions: effectiveTotalQ > 0 ? effectiveTotalQ : null,
      answers: parsedAnswers,
    );
  }

  /// Converts model to JSON map.
  Map<String, dynamic> toJson() {
    return {
      if (resultId != null) '_id': resultId,
      if (examId != null) 'examId': examId,
      if (examTitle != null) 'examTitle': examTitle,
      if (testType != null) 'testType': testType,
      'score': score,
      'totalMarks': totalMarks,
      'totalAttempted': totalAttempted,
      'totalCorrect': totalCorrect,
      'totalWrong': totalWrong,
      if (unansweredQuestions != null) 'unansweredQuestions': unansweredQuestions,
      'status': status,
      'percentage': percentage,
      'negativeMark': negativeMark,
      if (penalty != null) 'penalty': penalty,
      if (marksPerQuestion != null) 'marksPerQuestion': marksPerQuestion,
      if (totalQuestions != null) 'totalQuestions': totalQuestions,
    };
  }

  @override
  String toString() {
    return 'TestResultModel(score: $score/$totalMarks, testType: $testType, attempted: $totalAttempted, correct: $totalCorrect, wrong: $totalWrong, penalty: $calculatedPenalty)';
  }
}
