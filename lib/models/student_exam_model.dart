/// Model representing a mock exam item for the Student Portal.
class StudentExamModel {
  final String id;
  final String title;
  final double marksPerQuestion;
  final double negativeMark;
  final int durationMinutes;
  final int totalQuestions;
  final String status;
  final num? previousScore;
  final int totalMarks;
  final DateTime? lastAttemptedAt;
  final String? resultId;
  final String? testType;
  final String? courseId;
  final String? courseName;
  final String? moduleId;
  final String? moduleName;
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
    this.courseId,
    this.courseName,
    this.moduleId,
    this.moduleName,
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
    final dynamic rawCourseId = json['courseId'] ??
        json['course_id'] ??
        json['courseRef'] ??
        json['course_ref'];
    final dynamic courseObject = json['course'];
    final dynamic parsedCourseId = rawCourseId is Map
        ? (rawCourseId['_id'] ?? rawCourseId['id'] ?? rawCourseId['courseId'])
        : (rawCourseId ??
            (courseObject is Map
                ? (courseObject['_id'] ??
                    courseObject['id'] ??
                    courseObject['courseId'])
                : (courseObject is String ? courseObject : null)));
    final dynamic parsedCourseName = json['courseName'] ??
        json['courseTitle'] ??
        (courseObject is Map
            ? (courseObject['name'] ?? courseObject['title'])
            : (courseObject is String &&
                    !RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(courseObject.trim())
                ? courseObject
                : null));
    final double marksPerQ = _asDouble(json['marksPerQuestion']);
    final double negMark = _asDouble(json['negativeMark'], fallback:
        _asDouble(json['negativeMarks'], fallback:
            _asDouble(json['negativeMarksPerQuestion'])));
    final int totalQ = _asInt(json['totalQuestions']);
    final int calculatedTotalMarks = (marksPerQ * totalQ).round();

    return StudentExamModel(
      id: _asString(json['_id'] ?? json['id']),
      title: _asString(json['title']),
      marksPerQuestion: marksPerQ,
      negativeMark: negMark,
      durationMinutes: _asInt(json['durationMinutes']),
      totalQuestions: totalQ,
      status: _asString(json['status'], fallback: 'Not Started'),
      previousScore: _asNullableNum(json['previousScore']),
      totalMarks: _asInt(json['totalMarks'], fallback: calculatedTotalMarks),
      lastAttemptedAt: json['lastAttemptedAt'] != null
          ? DateTime.tryParse(json['lastAttemptedAt'].toString())
          : null,
      resultId: _asNullableString(json['resultId']),
      testType: _asNullableString(json['testType'] ?? json['type']),
      courseId: parsedCourseId?.toString(),
      courseName: parsedCourseName?.toString(),
      moduleId: (json['moduleId'] ?? json['module_id'])?.toString(),
      moduleName: (json['moduleName'] ?? json['module_name'])?.toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  static String _asString(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;
    final result = value.toString().trim();
    return result.isEmpty ? fallback : result;
  }

  static String? _asNullableString(dynamic value) {
    final result = _asString(value);
    return result.isEmpty ? null : result;
  }

  static double _asDouble(dynamic value, {double fallback = 0}) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static int _asInt(dynamic value, {int fallback = 0}) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static num? _asNullableNum(dynamic value) {
    if (value == null) return null;
    if (value is num) return value;
    return num.tryParse(value.toString());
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
      if (courseId != null) 'courseId': courseId,
      if (courseName != null) 'courseName': courseName,
      if (moduleId != null) 'moduleId': moduleId,
      if (moduleName != null) 'moduleName': moduleName,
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
