/// Model representing a mock exam item for the Student Portal.
class StudentExamModel {
  final String id;
  final String title;
  final double marksPerQuestion;
  final double negativeMark;
  final int durationMinutes;
  final int totalQuestions;
  final String status;
  final int? previousScore;
  final int totalMarks;
  final DateTime? lastAttemptedAt;
  final String? resultId;
  final String? testType;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const StudentExamModel({
    required this.id,
    required this.title,
    required this.marksPerQuestion,
    this.negativeMark = 0.0,
    required this.durationMinutes,
    required this.totalQuestions,
    required this.status,
    this.previousScore,
    required this.totalMarks,
    this.lastAttemptedAt,
    this.resultId,
    this.testType,
    this.createdAt,
    this.updatedAt,
  });

  /// Helper getter to check if the student has attempted or completed the exam.
  bool get isAttempted {
    final s = status.toLowerCase().trim();
    return s == 'attempted' ||
        s == 'completed' ||
        s == 'submitted' ||
        previousScore != null ||
        resultId != null;
  }

  /// Alias for [isAttempted].
  bool get isCompleted => isAttempted;

  /// Helper to check if this exam is a course-specific test.
  bool get isCourseTest {
    final type = (testType ?? '').toLowerCase().trim();
    return type == 'course_test' || type == 'course' || type.contains('course');
  }

  /// Helper to check if this exam is a grand mock test.
  bool get isGrandMock => !isCourseTest;

  /// User-friendly display label for the test type.
  String get displayTestType => isCourseTest ? 'Course Test' : 'Grand Mock';

  /// Factory constructor to parse a [StudentExamModel] from JSON map.
  factory StudentExamModel.fromJson(Map<String, dynamic> json) {
    final double marksPerQ =
        (json['marksPerQuestion'] as num?)?.toDouble() ?? 0.0;
    final double negMark = (json['negativeMark'] as num?)?.toDouble() ??
        (json['negativeMarks'] as num?)?.toDouble() ??
        (json['negativeMarksPerQuestion'] as num?)?.toDouble() ??
        0.0;
    final int totalQ = (json['totalQuestions'] as num?)?.toInt() ?? 0;
    final int calculatedTotalMarks = (marksPerQ * totalQ).round();

    return StudentExamModel(
      id: json['_id'] as String? ?? json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      marksPerQuestion: marksPerQ,
      negativeMark: negMark,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      totalQuestions: totalQ,
      status: json['status'] as String? ?? 'Not Started',
      previousScore: (json['previousScore'] as num?)?.toInt(),
      totalMarks: (json['totalMarks'] as num?)?.toInt() ?? calculatedTotalMarks,
      lastAttemptedAt: json['lastAttemptedAt'] != null
          ? DateTime.tryParse(json['lastAttemptedAt'].toString())
          : null,
      resultId: json['resultId'] as String?,
      testType: json['testType'] as String? ?? json['type'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  /// Converts the model instance to a JSON map.
  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'title': title,
      'marksPerQuestion': marksPerQuestion,
      'negativeMark': negativeMark,
      'durationMinutes': durationMinutes,
      'totalQuestions': totalQuestions,
      'status': status,
      'previousScore': previousScore,
      'totalMarks': totalMarks,
      if (testType != null) 'testType': testType,
      if (lastAttemptedAt != null)
        'lastAttemptedAt': lastAttemptedAt!.toIso8601String(),
      if (resultId != null) 'resultId': resultId,
      if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    };
  }

  @override
  String toString() {
    return 'StudentExamModel(id: $id, title: $title, testType: $testType, status: $status, previousScore: $previousScore, totalMarks: $totalMarks, negativeMark: $negativeMark)';
  }
}
