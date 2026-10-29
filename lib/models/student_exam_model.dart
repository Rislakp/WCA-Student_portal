/// Model representing a mock exam item for the Student Portal.
class StudentExamModel {
  final String id;
  final String title;
  final double marksPerQuestion;
  final double negativeMark;
  final int durationMinutes;
  final int totalQuestions;
  final String status;
  final String? attemptStatus;
  final num? latestScore;
  final num? bestScore;
  final int totalAttempts;
  final String? latestResultId;
  final num? previousScore;
  final int totalMarks;
  final DateTime? lastAttemptedAt;
  final String? resultId;
  final String? testType;
  final String? examType;
  final String? category;
  final String? stream;
  final String? slug;
  final bool isUnani;
  final String? courseId;
  final String? courseName;
  final List<String> courseIds;
  final List<String> courseNames;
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
    this.attemptStatus,
    this.previousScore,
    this.latestScore,
    this.bestScore,
    this.totalAttempts = 0,
    this.latestResultId,
    required this.totalMarks,
    this.lastAttemptedAt,
    this.resultId,
    this.testType,
    this.examType,
    this.category,
    this.stream,
    this.slug,
    this.isUnani = false,
    this.courseId,
    this.courseName,
    this.courseIds = const [],
    this.courseNames = const [],
    this.moduleId,
    this.moduleName,
    this.createdAt,
    this.updatedAt,
  });

  /// Helper getter to check if the student has completed/submitted the exam.
  bool get isCompleted {
    final s = status.toLowerCase().trim();
    final a = (attemptStatus ?? '').toLowerCase().trim();
    return s == 'attempted' ||
        s == 'completed' ||
        s == 'submitted' ||
        a == 'attempted' ||
        a == 'completed' ||
        a == 'submitted' ||
        previousScore != null ||
        latestScore != null ||
        latestResultId != null ||
        resultId != null;
  }

  /// Alias for [isCompleted].
  bool get isAttempted => isCompleted;

  /// Helper to check if the exam is currently in progress.
  bool get isInProgress {
    if (isCompleted) return false;
    final s = status.toLowerCase().trim();
    final a = (attemptStatus ?? '').toLowerCase().trim();
    return s == 'in_progress' ||
        s == 'in progress' ||
        s == 'started' ||
        a == 'in_progress' ||
        a == 'in progress' ||
        a == 'started';
  }

  /// Helper to check if the student has never started or attempted the exam.
  bool get isNotStarted => !isCompleted && !isInProgress;

  /// User-friendly label for current attempt status ('Not Started', 'In Progress', 'Completed').
  String get displayAttemptStatus {
    if (isCompleted) return 'Completed';
    if (isInProgress) return 'In Progress';
    return 'Not Started';
  }

  /// Helper to check if this exam is a course-specific test.
  bool get isCourseTest {
    final type = (testType ?? '').toLowerCase().trim();
    return type == 'course_test' || type == 'course' || type.contains('course');
  }

  /// Helper to check if this exam is a grand mock test.
  bool get isGrandMock => !isCourseTest;

  /// User-friendly display label for the test type.
  String get displayTestType => isCourseTest ? 'Course Test' : 'Grand Mock';

  /// Differentiates whether this exam is a Unani-specific exam based on
  /// backend metadata fields: [isUnani], [category], [examType], [stream],
  /// [slug], [courseName], [courseId], or [title].
  bool get isUnaniExam {
    if (isUnani) return true;

    final cat = (category ?? '').toLowerCase().trim();
    if (cat == 'unani' || cat.contains('unani')) return true;

    final str = (stream ?? '').toLowerCase().trim();
    if (str == 'unani' || str.contains('unani')) return true;

    final ext = (examType ?? '').toLowerCase().trim();
    if (ext.contains('unani')) return true;

    final slg = (slug ?? '').toLowerCase().trim();
    if (slg.contains('unani')) return true;

    final cName = (courseName ?? '').toLowerCase().trim();
    if (cName.contains('unani')) return true;

    final cId = (courseId ?? '').toLowerCase().trim();
    if (cId.contains('unani')) return true;

    final ttl = title.toLowerCase().trim();
    if (ttl.contains('unani')) return true;

    return false;
  }

  /// Factory constructor to parse a [StudentExamModel] from JSON map.
  factory StudentExamModel.fromJson(Map<String, dynamic> json) {
    final List<String> parsedCourseIds = [];
    final List<String> parsedCourseNames = [];

    void extractCourseEntry(dynamic item) {
      if (item == null) return;
      if (item is String) {
        final s = item.trim();
        if (s.isNotEmpty && s != 'null' && s != '[object Object]') {
          parsedCourseIds.add(s);
        }
      } else if (item is Map) {
        final dynamic id = item['courseId'] ??
            item['course_id'] ??
            item['code'] ??
            item['_id'] ??
            item['id'] ??
            item['courseRef'] ??
            item['course_ref'];
        if (id != null) {
          final idStr = id.toString().trim();
          if (idStr.isNotEmpty && idStr != 'null' && idStr != '[object Object]') {
            parsedCourseIds.add(idStr);
          }
        }
        final dynamic mongoId = item['_id']?.toString().trim();
        if (mongoId != null &&
            mongoId.isNotEmpty &&
            mongoId != 'null' &&
            mongoId != '[object Object]' &&
            !parsedCourseIds.contains(mongoId)) {
          parsedCourseIds.add(mongoId);
        }

        final dynamic title = item['courseTitle'] ??
            item['course_title'] ??
            item['title'] ??
            item['name'] ??
            item['courseName'] ??
            item['course_name'] ??
            item['subject'];
        if (title != null) {
          final titleStr = title.toString().trim();
          if (titleStr.isNotEmpty && titleStr != 'null') {
            parsedCourseNames.add(titleStr);
          }
        }
      }
    }

    void extractCourseList(dynamic rawList) {
      if (rawList == null) return;
      if (rawList is List) {
        for (final item in rawList) {
          extractCourseEntry(item);
        }
      } else {
        extractCourseEntry(rawList);
      }
    }

    extractCourseList(json['courseIds']);
    extractCourseList(json['course_ids']);
    extractCourseList(json['courses']);
    extractCourseList(json['assignedCourses']);
    extractCourseList(json['assigned_courses']);
    extractCourseList(json['assignedCourseIds']);
    extractCourseList(json['assigned_course_ids']);
    extractCourseList(json['course']);
    extractCourseList(json['courseId']);
    extractCourseList(json['course_id']);
    extractCourseList(json['courseRef']);
    extractCourseList(json['course_ref']);
    extractCourseList(json['courseNames']);
    extractCourseList(json['course_names']);

    // Deduplicate lists while preserving order
    final seenIds = <String>{};
    final uniqueCourseIds = parsedCourseIds.where((id) => seenIds.add(id.toLowerCase())).toList();

    final seenNames = <String>{};
    final uniqueCourseNames = parsedCourseNames.where((name) => seenNames.add(name.toLowerCase())).toList();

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
                : (courseObject is String
                    ? courseObject
                    : (uniqueCourseIds.isNotEmpty ? uniqueCourseIds.first : null))));
    final dynamic parsedCourseName = json['courseName'] ??
        json['course_name'] ??
        json['courseTitle'] ??
        json['course_title'] ??
        json['subject'] ??
        (courseObject is Map
            ? (courseObject['name'] ??
                courseObject['title'] ??
                courseObject['courseTitle'] ??
                courseObject['courseName'])
            : (courseObject is String &&
                    !RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(courseObject.trim())
                ? courseObject
                : (uniqueCourseNames.isNotEmpty ? uniqueCourseNames.first : null)));
    final double marksPerQ = _asDouble(json['marksPerQuestion']);
    final double negMark = _asDouble(json['negativeMark'], fallback:
        _asDouble(json['negativeMarks'], fallback:
            _asDouble(json['negativeMarksPerQuestion'])));
    final int totalQ = _asInt(json['totalQuestions']);
    final int calculatedTotalMarks = (marksPerQ * totalQ).round();

    // 1. Direct boolean flags
    final bool hasAttempted = json['hasAttempted'] == true ||
        json['has_attempted'] == true ||
        json['isAttempted'] == true ||
        json['is_attempted'] == true ||
        json['attempted'] == true;

    final bool completedFlag = json['completed'] == true ||
        json['isCompleted'] == true ||
        json['is_completed'] == true;

    final bool submittedFlag = json['submitted'] == true ||
        json['isSubmitted'] == true ||
        json['is_submitted'] == true;

    final bool isUnaniFlag = json['isUnani'] == true ||
        json['is_unani'] == true ||
        json['isUnaniExam'] == true ||
        json['is_unani_exam'] == true;

    // 2. Nested attempt / result objects
    final dynamic rawAttempt = json['attempt'] ??
        json['latestAttempt'] ??
        json['studentAttempt'] ??
        json['userAttempt'];
    final Map<String, dynamic>? attemptMap =
        rawAttempt is Map ? Map<String, dynamic>.from(rawAttempt) : null;

    final dynamic rawResult = json['result'] ??
        json['latestResult'] ??
        json['studentResult'] ??
        json['userResult'] ??
        json['submission'] ??
        json['latestSubmission'];
    final Map<String, dynamic>? resultMap =
        rawResult is Map ? Map<String, dynamic>.from(rawResult) : null;

    // 3. Extract resultId
    final String? parsedResultId = _asNullableString(
      json['resultId'] ??
          json['result_id'] ??
          resultMap?['_id'] ??
          resultMap?['id'] ??
          resultMap?['resultId'] ??
          attemptMap?['resultId'] ??
          attemptMap?['result_id'] ??
          attemptMap?['_id'] ??
          attemptMap?['id'],
    );

    // 4. Extract previousScore
    final num? parsedPreviousScore = _asNullableNum(
      json['previousScore'] ??
          json['score'] ??
          json['userScore'] ??
          json['obtainedMarks'] ??
          resultMap?['score'] ??
          resultMap?['obtainedMarks'] ??
          attemptMap?['score'] ??
          attemptMap?['obtainedMarks'],
    );

    // 5. Extract lastAttemptedAt
    final dynamic rawLastAttempted = json['lastAttemptedAt'] ??
        json['last_attempted_at'] ??
        resultMap?['createdAt'] ??
        resultMap?['updatedAt'] ??
        attemptMap?['submittedAt'] ??
        attemptMap?['completedAt'] ??
        attemptMap?['createdAt'] ??
        attemptMap?['updatedAt'];
    final DateTime? parsedLastAttemptedAt = rawLastAttempted != null
        ? DateTime.tryParse(rawLastAttempted.toString())
        : null;

    // 6. Extract status strings
    final String rawAttemptStatus = _asString(
      json['attemptStatus'] ??
          json['attempt_status'] ??
          json['userStatus'] ??
          json['studentStatus'] ??
          attemptMap?['status'] ??
          resultMap?['status'],
    ).toLowerCase();

    final String rawExamStatus = _asString(json['status']).toLowerCase();

    // 7. Determine authoritative student attempt status
    String determinedStatus = 'Not Started';

    if (hasAttempted ||
        completedFlag ||
        submittedFlag ||
        parsedResultId != null ||
        parsedPreviousScore != null ||
        rawAttemptStatus == 'completed' ||
        rawAttemptStatus == 'submitted' ||
        rawAttemptStatus == 'attempted' ||
        rawExamStatus == 'completed' ||
        rawExamStatus == 'submitted' ||
        rawExamStatus == 'attempted') {
      determinedStatus = 'Completed';
    } else if (rawAttemptStatus == 'in_progress' ||
        rawAttemptStatus == 'in progress' ||
        rawAttemptStatus == 'started' ||
        rawExamStatus == 'in_progress' ||
        rawExamStatus == 'in progress' ||
        rawExamStatus == 'started') {
      determinedStatus = 'In Progress';
    } else if (rawExamStatus.isNotEmpty &&
        rawExamStatus != 'active' &&
        rawExamStatus != 'published' &&
        rawExamStatus != 'draft' &&
        rawExamStatus != 'archived') {
      if (rawExamStatus.contains('progress')) {
        determinedStatus = 'In Progress';
      } else if (rawExamStatus.contains('complete') ||
          rawExamStatus.contains('submit')) {
        determinedStatus = 'Completed';
      } else {
        determinedStatus = 'Not Started';
      }
    }

    final String? parsedAttemptStatus = _asNullableString(
      json['attemptStatus'] ??
          json['attempt_status'] ??
          attemptMap?['status'] ??
          resultMap?['status'],
    );

    final num? parsedLatestScore = _asNullableNum(
      json['latestScore'] ??
          json['latest_score'] ??
          parsedPreviousScore,
    );

    final num? parsedBestScore = _asNullableNum(
      json['bestScore'] ??
          json['best_score'] ??
          attemptMap?['bestScore'] ??
          resultMap?['bestScore'],
    );

    int parsedTotalAttempts = _asInt(
      json['totalAttempts'] ??
          json['total_attempts'] ??
          json['attemptsCount'] ??
          attemptMap?['totalAttempts'] ??
          resultMap?['totalAttempts'],
    );
    if (parsedTotalAttempts == 0 && determinedStatus == 'Completed') {
      parsedTotalAttempts = 1;
    }

    final String? parsedLatestResultId = _asNullableString(
      json['latestResultId'] ??
          json['latest_result_id'] ??
          parsedResultId,
    );

    return StudentExamModel(
      id: _asString(json['_id'] ?? json['id']),
      title: _asString(json['title']),
      marksPerQuestion: marksPerQ,
      negativeMark: negMark,
      durationMinutes: _asInt(json['durationMinutes']),
      totalQuestions: totalQ,
      status: determinedStatus,
      attemptStatus: parsedAttemptStatus ?? (determinedStatus == 'Completed' ? 'completed' : (determinedStatus == 'In Progress' ? 'in_progress' : 'not_started')),
      latestScore: parsedLatestScore ?? parsedPreviousScore,
      bestScore: parsedBestScore ?? parsedLatestScore ?? parsedPreviousScore,
      totalAttempts: parsedTotalAttempts,
      latestResultId: parsedLatestResultId ?? parsedResultId,
      previousScore: parsedPreviousScore,
      totalMarks: _asInt(json['totalMarks'], fallback: calculatedTotalMarks),
      lastAttemptedAt: parsedLastAttemptedAt,
      resultId: parsedResultId,
      testType: _asNullableString(json['testType'] ?? json['type']),
      examType: _asNullableString(json['examType'] ?? json['exam_type']),
      category: _asNullableString(json['category'] ?? json['examCategory'] ?? json['exam_category']),
      stream: _asNullableString(json['stream'] ?? json['department'] ?? json['streamName']),
      slug: _asNullableString(json['slug']),
      isUnani: isUnaniFlag,
      courseId: parsedCourseId?.toString(),
      courseName: parsedCourseName?.toString(),
      courseIds: uniqueCourseIds,
      courseNames: uniqueCourseNames,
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

  /// Creates a copy of this [StudentExamModel] with updated fields.
  StudentExamModel copyWith({
    String? id,
    String? title,
    double? marksPerQuestion,
    double? negativeMark,
    int? durationMinutes,
    int? totalQuestions,
    String? status,
    String? attemptStatus,
    num? latestScore,
    num? bestScore,
    int? totalAttempts,
    String? latestResultId,
    num? previousScore,
    int? totalMarks,
    DateTime? lastAttemptedAt,
    String? resultId,
    String? testType,
    String? examType,
    String? category,
    String? stream,
    String? slug,
    bool? isUnani,
    String? courseId,
    String? courseName,
    List<String>? courseIds,
    List<String>? courseNames,
    String? moduleId,
    String? moduleName,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return StudentExamModel(
      id: id ?? this.id,
      title: title ?? this.title,
      marksPerQuestion: marksPerQuestion ?? this.marksPerQuestion,
      negativeMark: negativeMark ?? this.negativeMark,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      status: status ?? this.status,
      attemptStatus: attemptStatus ?? this.attemptStatus,
      latestScore: latestScore ?? this.latestScore,
      bestScore: bestScore ?? this.bestScore,
      totalAttempts: totalAttempts ?? this.totalAttempts,
      latestResultId: latestResultId ?? this.latestResultId,
      previousScore: previousScore ?? this.previousScore,
      totalMarks: totalMarks ?? this.totalMarks,
      lastAttemptedAt: lastAttemptedAt ?? this.lastAttemptedAt,
      resultId: resultId ?? this.resultId,
      testType: testType ?? this.testType,
      examType: examType ?? this.examType,
      category: category ?? this.category,
      stream: stream ?? this.stream,
      slug: slug ?? this.slug,
      isUnani: isUnani ?? this.isUnani,
      courseId: courseId ?? this.courseId,
      courseName: courseName ?? this.courseName,
      courseIds: courseIds ?? this.courseIds,
      courseNames: courseNames ?? this.courseNames,
      moduleId: moduleId ?? this.moduleId,
      moduleName: moduleName ?? this.moduleName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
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
      if (attemptStatus != null) 'attemptStatus': attemptStatus,
      if (latestScore != null) 'latestScore': latestScore,
      if (bestScore != null) 'bestScore': bestScore,
      'totalAttempts': totalAttempts,
      if (latestResultId != null) 'latestResultId': latestResultId,
      'previousScore': previousScore,
      'totalMarks': totalMarks,
      if (testType != null) 'testType': testType,
      if (examType != null) 'examType': examType,
      if (category != null) 'category': category,
      if (stream != null) 'stream': stream,
      if (slug != null) 'slug': slug,
      if (isUnani) 'isUnani': isUnani,
      if (courseId != null) 'courseId': courseId,
      if (courseName != null) 'courseName': courseName,
      if (courseIds.isNotEmpty) 'courseIds': courseIds,
      if (courseNames.isNotEmpty) 'courseNames': courseNames,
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
    return 'StudentExamModel(id: $id, title: $title, testType: $testType, examType: $examType, category: $category, stream: $stream, isUnani: $isUnani, status: $status, previousScore: $previousScore, totalMarks: $totalMarks, negativeMark: $negativeMark)';
  }
}
