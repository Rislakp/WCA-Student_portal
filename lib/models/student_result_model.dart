import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

/// Models representing student exam results retrieved from GET `/api/student/results`.
class StudentResult {
  final String id;
  final String studentId;
  final ExamResultInfo exam;
  final String? testType;
  final double score;
  final int totalMarks;
  final int totalAttempted;
  final int totalCorrect;
  final int totalWrong;
  final int? unansweredQuestions;
  final String status;
  final List<StudentAnswer> answers;
  final double negativeMark;
  final double? penalty;
  final double? rawPercentage;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const StudentResult({
    required this.id,
    required this.studentId,
    required this.exam,
    this.testType,
    required this.score,
    required this.totalMarks,
    required this.totalAttempted,
    required this.totalCorrect,
    required this.totalWrong,
    this.unansweredQuestions,
    required this.status,
    required this.answers,
    this.negativeMark = 0.0,
    this.penalty,
    this.rawPercentage,
    this.createdAt,
    this.updatedAt,
  });

  /// Helper to check if this exam result is for a course test.
  bool get isCourseTest {
    final type = (testType ?? exam.testType ?? '').toLowerCase().trim();
    return type == 'course_test' || type == 'course' || type.contains('course');
  }

  /// Helper to check if this exam result is for a grand mock test.
  bool get isGrandMock => !isCourseTest;

  /// User-friendly display label for the test type.
  String get displayTestType => isCourseTest ? 'Course Test' : 'Grand Mock';

  /// Calculates the percentage of total score safely, using backend percentage if available.
  double get percentage {
    if (rawPercentage != null && rawPercentage! >= 0) return rawPercentage!;
    return totalMarks > 0 ? ((score / totalMarks) * 100).clamp(0.0, 100.0) : 0.0;
  }

  /// Effective negative mark weight per wrong answer.
  double get effectiveNegativeMarkRate {
    if (negativeMark > 0) return negativeMark;
    if (exam.negativeMark > 0) return exam.negativeMark;
    return 0.0;
  }

  /// Computed penalty marks deducted (always positive magnitude).
  double get calculatedPenalty {
    if (penalty != null && penalty! > 0) return penalty!;
    final rate = effectiveNegativeMarkRate;
    return (totalWrong * rate).abs();
  }

  /// Total skipped/unanswered questions count.
  int get totalSkipped =>
      unansweredQuestions ??
      (exam.totalQuestions > totalAttempted
          ? exam.totalQuestions - totalAttempted
          : 0);

  factory StudentResult.fromJson(Map<String, dynamic> json) {
    // Handle exam field (can be populated Map or plain string ID)
    ExamResultInfo examInfo;
    if (json['examId'] is Map<String, dynamic>) {
      examInfo = ExamResultInfo.fromJson(
        _withRelationshipFields(json['examId'] as Map<String, dynamic>, json),
      );
    } else if (json['exam'] is Map<String, dynamic>) {
      examInfo = ExamResultInfo.fromJson(
        _withRelationshipFields(json['exam'] as Map<String, dynamic>, json),
      );
    } else if (json['examId'] != null) {
      examInfo = ExamResultInfo(
        id: json['examId'].toString(),
        title: json['examTitle']?.toString() ?? 'Mock Test Result',
        marksPerQuestion: 0,
        negativeMark: 0.0,
        durationMinutes: 0,
        totalQuestions: 0,
      );
    } else {
      examInfo = const ExamResultInfo(
        id: '',
        title: 'Mock Test Result',
        marksPerQuestion: 0,
        negativeMark: 0.0,
        durationMinutes: 0,
        totalQuestions: 0,
      );
    }

    // Collect and map all available questions from exam / root payload
    final Map<String, Map<String, dynamic>> examQuestionsMap = {};
    final List<Map<String, dynamic>> collectedRootQuestions = [];

    void addQuestionToMap(dynamic q, int index) {
      if (q is Map) {
        final map = Map<String, dynamic>.from(q);
        final qId = map['_id']?.toString() ??
            map['id']?.toString() ??
            map['questionId']?.toString() ??
            '';
        if (qId.isNotEmpty) {
          examQuestionsMap[qId] = map;
        }
        examQuestionsMap['$index'] = map;
        collectedRootQuestions.add(map);
      }
    }

    for (int i = 0; i < examInfo.rawQuestions.length; i++) {
      addQuestionToMap(examInfo.rawQuestions[i], i);
    }

    if (json['questions'] is List) {
      final list = json['questions'] as List;
      for (int i = 0; i < list.length; i++) {
        addQuestionToMap(list[i], i);
      }
    }
    if (json['examQuestions'] is List) {
      final list = json['examQuestions'] as List;
      for (int i = 0; i < list.length; i++) {
        addQuestionToMap(list[i], i);
      }
    }
    if (json['testQuestions'] is List) {
      final list = json['testQuestions'] as List;
      for (int i = 0; i < list.length; i++) {
        addQuestionToMap(list[i], i);
      }
    }
    if (json['questionDetails'] is List) {
      final list = json['questionDetails'] as List;
      for (int i = 0; i < list.length; i++) {
        addQuestionToMap(list[i], i);
      }
    }

    if (examInfo.rawQuestions.isEmpty && collectedRootQuestions.isNotEmpty) {
      examInfo = ExamResultInfo(
        id: examInfo.id,
        title: examInfo.title,
        testType: examInfo.testType,
        marksPerQuestion: examInfo.marksPerQuestion,
        negativeMark: examInfo.negativeMark,
        durationMinutes: examInfo.durationMinutes,
        totalQuestions: examInfo.totalQuestions > 0
            ? examInfo.totalQuestions
            : collectedRootQuestions.length,
        courseId: examInfo.courseId,
        courseName: examInfo.courseName,
        moduleId: examInfo.moduleId,
        moduleName: examInfo.moduleName,
        rawQuestions: collectedRootQuestions,
      );
    }

    // Parse answers array safely with question data merged
    List<StudentAnswer> parsedAnswers = [];
    final dynamic rawAnswersList = json['answers'] ??
        json['results'] ??
        json['questionBreakdown'] ??
        json['details'] ??
        (json['questions'] is List && (json['questions'] as List).any((q) => q is Map && (q.containsKey('selectedOption') || q.containsKey('userAnswer'))) ? json['questions'] : null);

    if (rawAnswersList is List) {
      final ansList = rawAnswersList;
      for (int i = 0; i < ansList.length; i++) {
        final item = ansList[i];
        if (item is Map<String, dynamic>) {
          String extractedQId = '';
          final rawQId = item['questionId'] ?? item['_id'] ?? item['id'] ?? item['question'];
          if (rawQId is Map) {
            extractedQId =
                rawQId['_id']?.toString() ?? rawQId['id']?.toString() ?? rawQId['questionId']?.toString() ?? '';
          } else if (rawQId != null) {
            extractedQId = rawQId.toString();
          }

          final matchedQ =
              examQuestionsMap[extractedQId] ?? examQuestionsMap['$i'];

          Map<String, dynamic> merged = Map<String, dynamic>.from(item);
          if (rawQId is Map<String, dynamic>) {
            merged['questionId'] = extractedQId;
            merged.addAll(rawQId);
          }

          if (matchedQ != null) {
            merged['questionText'] ??= matchedQ['questionText'] ??
                matchedQ['question'] ??
                matchedQ['title'];
            merged['options'] ??= matchedQ['options'];
            merged['optionA'] ??= matchedQ['optionA'] ?? matchedQ['option_a'];
            merged['optionB'] ??= matchedQ['optionB'] ?? matchedQ['option_b'];
            merged['optionC'] ??= matchedQ['optionC'] ?? matchedQ['option_c'];
            merged['optionD'] ??= matchedQ['optionD'] ?? matchedQ['option_d'];
            merged['correctAnswer'] ??= matchedQ['correctOption'] ??
                matchedQ['correctAnswer'] ??
                matchedQ['correctOptionId'] ??
                matchedQ['correctAnswerId'] ??
                matchedQ['correctOptionKey'] ??
                matchedQ['correctAnswerKey'] ??
                matchedQ['correct_option'] ??
                matchedQ['correct_answer'] ??
                matchedQ['correct_option_id'] ??
                matchedQ['correct_answer_id'] ??
                matchedQ['correct_option_key'] ??
                matchedQ['correct_answer_key'] ??
                matchedQ['correct'] ??
                matchedQ['answerKey'] ??
                matchedQ['answer_key'] ??
                matchedQ['answer'] ??
                matchedQ['rightAnswer'] ??
                matchedQ['rightOption'] ??
                matchedQ['correctVal'] ??
                matchedQ['correct_val'];
            merged['correctIndex'] ??= matchedQ['correctIndex'] ??
                matchedQ['correct_index'] ??
                matchedQ['correctAnswerIndex'] ??
                matchedQ['correct_answer_index'] ??
                matchedQ['correctOptionIndex'] ??
                matchedQ['correct_option_index'];
            merged['explanation'] ??= matchedQ['explanation'] ??
                matchedQ['rationale'] ??
                matchedQ['solution'] ??
                matchedQ['description'];
            merged['imageUrl'] ??= matchedQ['imageUrl'] ??
                matchedQ['image_url'] ??
                matchedQ['image'] ??
                matchedQ['questionImage'] ??
                matchedQ['imagePath'] ??
                matchedQ['diagramUrl'];
            merged['questionType'] ??= matchedQ['questionType'] ?? matchedQ['type'];
            merged['questionNumber'] ??= matchedQ['questionNumber'];
            merged['questionData'] ??= matchedQ['questionData'];
            merged['passage'] ??= matchedQ['passage'];
            merged['tableData'] ??= matchedQ['tableData'];
            merged['imageCaption'] ??= matchedQ['imageCaption'];
            merged['optionImages'] ??= matchedQ['optionImages'];
            merged['optionLabels'] ??= matchedQ['optionLabels'];
            merged['optionLabelStyle'] ??= matchedQ['optionLabelStyle'];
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
        (json['penaltyRate'] as num?)?.toDouble() ??
        examInfo.negativeMark;

    // Counts from backend payload, with fallback to parsed answers if available
    int finalCorrect = (json['totalCorrect'] as num?)?.toInt() ??
        (json['correct'] as num?)?.toInt() ??
        (json['correctAnswers'] as num?)?.toInt() ??
        0;
    int finalAttempted = (json['totalAttempted'] as num?)?.toInt() ??
        (json['attempted'] as num?)?.toInt() ??
        (json['attemptedQuestions'] as num?)?.toInt() ??
        (json['questionsAttempted'] as num?)?.toInt() ??
        0;
    int finalWrong = (json['totalWrong'] as num?)?.toInt() ??
        (json['wrong'] as num?)?.toInt() ??
        (json['wrongAnswers'] as num?)?.toInt() ??
        (json['incorrect'] as num?)?.toInt() ??
        0;

    if (finalAttempted == 0 && finalCorrect == 0 && finalWrong == 0 && parsedAnswers.isNotEmpty) {
      finalCorrect = parsedAnswers.where((a) => a.isCorrect).length;
      finalAttempted =
          parsedAnswers.where((a) => a.selectedOption.trim().isNotEmpty).length;
      finalWrong = finalAttempted - finalCorrect;
      if (finalWrong < 0) finalWrong = 0;
    }

    final int rawTotalMarks = (json['totalMarks'] as num?)?.toInt() ??
        (json['maximumScore'] as num?)?.toInt() ??
        (json['maxMarks'] as num?)?.toInt() ??
        0;

    final int examTotalQ = examInfo.totalQuestions > 0
        ? examInfo.totalQuestions
        : ((json['totalQuestions'] as num?)?.toInt() ??
            (json['questionsCount'] as num?)?.toInt() ??
            0);

    final double examMarksPerQ = examInfo.marksPerQuestion > 0
        ? examInfo.marksPerQuestion.toDouble()
        : ((json['marksPerQuestion'] as num?)?.toDouble() ?? 0.0);

    final int totalQCount = examTotalQ > 0
        ? examTotalQ
        : (rawTotalMarks > 0 && examMarksPerQ > 0
            ? (rawTotalMarks / examMarksPerQ).round()
            : (parsedAnswers.isNotEmpty ? parsedAnswers.length : finalAttempted));

    final double marksPerQ = examMarksPerQ > 0
        ? examMarksPerQ
        : (rawTotalMarks > 0 && totalQCount > 0
            ? rawTotalMarks / totalQCount
            : 1.0);

    final double calculatedPenaltyVal = (json['penalty'] as num?)?.toDouble() ??
        (json['negativeMarks'] as num?)?.toDouble() ??
        (finalWrong * negMark).abs();

    // Prefer backend as the authoritative source of truth for score
    final double? backendScore = (json['score'] as num?)?.toDouble() ??
        (json['finalScore'] as num?)?.toDouble();

    final double finalScore = backendScore ??
        ((finalCorrect * marksPerQ) - calculatedPenaltyVal);

    final int? unansweredQ = (json['unansweredQuestions'] as num?)?.toInt() ??
        (json['unanswered'] as num?)?.toInt() ??
        (json['skipped'] as num?)?.toInt() ??
        (totalQCount > finalAttempted ? totalQCount - finalAttempted : null);

    final double? rawPct = (json['percentage'] as num?)?.toDouble();

    final int resolvedTotalMarks = rawTotalMarks > 0
        ? rawTotalMarks
        : (totalQCount > 0 ? (totalQCount * marksPerQ).round() : 0);

    // Ensure examInfo contains resolved question count and marks per question
    ExamResultInfo resolvedExamInfo = examInfo;
    if ((examInfo.marksPerQuestion == 0 && marksPerQ > 0) ||
        (examInfo.totalQuestions == 0 && totalQCount > 0) ||
        (examInfo.negativeMark == 0 && negMark > 0)) {
      resolvedExamInfo = ExamResultInfo(
        id: examInfo.id,
        title: examInfo.title,
        testType: examInfo.testType,
        marksPerQuestion: examInfo.marksPerQuestion > 0 ? examInfo.marksPerQuestion : marksPerQ,
        negativeMark: examInfo.negativeMark > 0 ? examInfo.negativeMark : negMark,
        durationMinutes: examInfo.durationMinutes,
        totalQuestions: examInfo.totalQuestions > 0 ? examInfo.totalQuestions : totalQCount,
        courseId: examInfo.courseId,
        courseName: examInfo.courseName,
        moduleId: examInfo.moduleId,
        moduleName: examInfo.moduleName,
        rawQuestions: examInfo.rawQuestions,
      );
    }

    return StudentResult(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      studentId: json['studentId']?.toString() ?? '',
      exam: resolvedExamInfo,
      testType: json['testType']?.toString() ??
          json['type']?.toString() ??
          resolvedExamInfo.testType,
      score: finalScore,
      totalMarks: resolvedTotalMarks,
      totalAttempted: finalAttempted,
      totalCorrect: finalCorrect,
      totalWrong: finalWrong,
      unansweredQuestions: unansweredQ,
      status: json['status']?.toString() ?? 'Completed',
      answers: parsedAnswers,
      negativeMark: negMark,
      penalty: calculatedPenaltyVal,
      rawPercentage: rawPct,
      createdAt: parsedCreatedAt,
      updatedAt: parsedUpdatedAt,
    );
  }

  static Map<String, dynamic> _withRelationshipFields(
    Map<String, dynamic> exam,
    Map<String, dynamic> result,
  ) {
    final merged = Map<String, dynamic>.from(exam);
    for (final key in [
      'courseId',
      'course_id',
      'courseName',
      'courseTitle',
      'moduleId',
      'moduleName',
      'module_name',
    ]) {
      if (!merged.containsKey(key) && result[key] != null) {
        merged[key] = result[key];
      }
    }
    // Also propagate questions if missing in exam
    if (merged['questions'] == null ||
        (merged['questions'] is List && (merged['questions'] as List).isEmpty)) {
      final rootQuestions = result['questions'] ??
          result['examQuestions'] ??
          result['testQuestions'] ??
          result['questionDetails'] ??
          result['rawQuestions'];
      if (rootQuestions is List && rootQuestions.isNotEmpty) {
        merged['questions'] = rootQuestions;
      }
    }
    return merged;
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'studentId': studentId,
      'examId': exam.toJson(),
      if (testType != null) 'testType': testType,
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
  final String? testType;
  final double marksPerQuestion;
  final double negativeMark;
  final int durationMinutes;
  final int totalQuestions;
  final String? courseId;
  final String? courseName;
  final List<String> courseIds;
  final List<String> courseNames;
  final String? moduleId;
  final String? moduleName;
  final List<Map<String, dynamic>> rawQuestions;

  const ExamResultInfo({
    required this.id,
    required this.title,
    this.testType,
    required this.marksPerQuestion,
    this.negativeMark = 0.0,
    required this.durationMinutes,
    required this.totalQuestions,
    this.courseId,
    this.courseName,
    this.courseIds = const [],
    this.courseNames = const [],
    this.moduleId,
    this.moduleName,
    this.rawQuestions = const [],
  });

  /// Helper to check if this exam is a course test.
  bool get isCourseTest {
    final type = (testType ?? '').toLowerCase().trim();
    return type == 'course_test' || type == 'course' || type.contains('course');
  }

  /// Helper to check if this exam is a grand mock test.
  bool get isGrandMock => !isCourseTest;

  /// User-friendly display label for the test type.
  String get displayTestType => isCourseTest ? 'Course Test' : 'Grand Mock';

  factory ExamResultInfo.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> questionsList = [];
    final rawQList = json['questions'] ??
        json['examQuestions'] ??
        json['testQuestions'] ??
        json['questionDetails'] ??
        json['rawQuestions'];
    if (rawQList is List) {
      for (final q in rawQList) {
        if (q is Map) {
          questionsList.add(Map<String, dynamic>.from(q));
        }
      }
    }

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
          if (idStr.isNotEmpty && idStr != 'null') {
            parsedCourseIds.add(idStr);
          }
        }
        final dynamic mongoId = item['_id']?.toString().trim();
        if (mongoId != null && mongoId.isNotEmpty && mongoId != 'null' && !parsedCourseIds.contains(mongoId)) {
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

    final seenIds = <String>{};
    final uniqueCourseIds = parsedCourseIds.where((id) => seenIds.add(id.toLowerCase())).toList();

    final seenNames = <String>{};
    final uniqueCourseNames = parsedCourseNames.where((name) => seenNames.add(name.toLowerCase())).toList();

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

    return ExamResultInfo(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      title: json['title']?.toString() ??
          json['name']?.toString() ??
          'Mock Test Result',
      testType: json['testType']?.toString() ?? json['type']?.toString(),
      marksPerQuestion: (json['marksPerQuestion'] as num?)?.toDouble() ?? 0.0,
      negativeMark: negMark,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      totalQuestions: (json['totalQuestions'] as num?)?.toInt() ?? 0,
      courseId: parsedCourseId?.toString(),
      courseName: parsedCourseName?.toString(),
      courseIds: uniqueCourseIds,
      courseNames: uniqueCourseNames,
      moduleId: (json['moduleId'] ?? json['module_id'])?.toString(),
      moduleName: (json['moduleName'] ?? json['module_name'])?.toString(),
      rawQuestions: questionsList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'title': title,
      if (testType != null) 'testType': testType,
      'marksPerQuestion': marksPerQuestion,
      'negativeMark': negativeMark,
      'durationMinutes': durationMinutes,
      'totalQuestions': totalQuestions,
      if (courseId != null) 'courseId': courseId,
      if (courseName != null) 'courseName': courseName,
      if (courseIds.isNotEmpty) 'courseIds': courseIds,
      if (courseNames.isNotEmpty) 'courseNames': courseNames,
      if (moduleId != null) 'moduleId': moduleId,
      if (moduleName != null) 'moduleName': moduleName,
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
  final Map<String, String>? optionLabels;
  final String? optionLabelStyle;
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

  const StudentAnswer({
    required this.questionId,
    this.questionText = '',
    required this.selectedOption,
    this.correctAnswer,
    required this.isCorrect,
    this.options,
    this.optionLabels,
    this.optionLabelStyle,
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

  /// Returns the original display label for a canonical option key ('A'-'D').
  String displayLabelFor(String key) {
    final label = optionLabels?[key];
    if (label != null && label.trim().isNotEmpty) return label.trim();
    return key;
  }

  factory StudentAnswer.fromJson(Map<String, dynamic> json) {
    String qId = '';
    String qText = '';
    String? correctAns;
    String? expl;
    Map<String, String>? opts;

    final directQId = extractCanonicalId(json['questionId']);
    if (directQId.isNotEmpty) {
      qId = directQId;
    }

    Map<String, dynamic>? qMap;
    if (json['questionId'] is Map<String, dynamic> &&
        ((json['questionId'] as Map).containsKey('questionText') ||
         (json['questionId'] as Map).containsKey('options') ||
         (json['questionId'] as Map).containsKey('correctOption'))) {
      qMap = json['questionId'] as Map<String, dynamic>;
    } else if (json['question'] is Map<String, dynamic>) {
      qMap = json['question'] as Map<String, dynamic>;
    } else if (json['questionData'] is Map<String, dynamic>) {
      qMap = json['questionData'] as Map<String, dynamic>;
    } else if (json['questionDetails'] is Map<String, dynamic>) {
      qMap = json['questionDetails'] as Map<String, dynamic>;
    }

    if (qMap != null) {
      if (qId.isEmpty) {
        qId = extractCanonicalId(qMap['_id']).isNotEmpty
            ? extractCanonicalId(qMap['_id'])
            : (extractCanonicalId(qMap['id']).isNotEmpty
                ? extractCanonicalId(qMap['id'])
                : (extractCanonicalId(qMap['questionId']).isNotEmpty
                    ? extractCanonicalId(qMap['questionId'])
                    : extractCanonicalId(qMap)));
      }
      qText = qMap['questionText']?.toString() ??
          qMap['question']?.toString() ??
          qMap['title']?.toString() ??
          '';
      correctAns = qMap['correctAnswer']?.toString() ??
          qMap['correctOption']?.toString() ??
          qMap['correctOptionId']?.toString() ??
          qMap['correctAnswerId']?.toString() ??
          qMap['correctOptionKey']?.toString() ??
          qMap['correctAnswerKey']?.toString() ??
          qMap['correct_answer']?.toString() ??
          qMap['correct_option']?.toString() ??
          qMap['correct_option_id']?.toString() ??
          qMap['correct_answer_id']?.toString() ??
          qMap['correct_option_key']?.toString() ??
          qMap['correct_answer_key']?.toString() ??
          qMap['correct']?.toString() ??
          qMap['answerKey']?.toString() ??
          qMap['answer_key']?.toString() ??
          qMap['answer']?.toString() ??
          qMap['rightAnswer']?.toString() ??
          qMap['rightOption']?.toString() ??
          qMap['correctVal']?.toString() ??
          qMap['correct_val']?.toString() ??
          qMap['expectedAnswer']?.toString() ??
          qMap['expectedOption']?.toString();
      expl = qMap['explanation']?.toString() ??
          qMap['rationale']?.toString() ??
          qMap['solution']?.toString() ??
          qMap['description']?.toString();
      if (qMap['options'] != null) {
        opts = parseCanonicalOptions(qMap['options'], qMap);
      }
    } else if (qId.isEmpty) {
      qId = extractCanonicalId(json['_id']).isNotEmpty
          ? extractCanonicalId(json['_id'])
          : extractCanonicalId(json['id']);
    }

    if (qText.isEmpty) {
      qText = json['questionText']?.toString() ??
          json['question']?.toString() ??
          json['title']?.toString() ??
          '';
    }

    correctAns ??= json['correctOption']?.toString() ??
        json['correctAnswer']?.toString() ??
        json['correctOptionId']?.toString() ??
        json['correctAnswerId']?.toString() ??
        json['correctOptionKey']?.toString() ??
        json['correctAnswerKey']?.toString() ??
        json['correct_option']?.toString() ??
        json['correct_answer']?.toString() ??
        json['correct_option_id']?.toString() ??
        json['correct_answer_id']?.toString() ??
        json['correct_option_key']?.toString() ??
        json['correct_answer_key']?.toString() ??
        json['correct']?.toString() ??
        json['answerKey']?.toString() ??
        json['answer_key']?.toString() ??
        json['answer']?.toString() ??
        json['rightAnswer']?.toString() ??
        json['right_answer']?.toString() ??
        json['rightOption']?.toString() ??
        json['right_option']?.toString() ??
        json['correctVal']?.toString() ??
        json['correct_val']?.toString() ??
        json['expectedAnswer']?.toString() ??
        json['expected_answer']?.toString() ??
        json['expectedOption']?.toString() ??
        json['expected_option']?.toString();

    // Check index-based correct answers
    if (correctAns == null || correctAns.isEmpty) {
      final rawIndex = json['correctIndex'] ??
          json['correct_index'] ??
          json['correctAnswerIndex'] ??
          json['correct_answer_index'] ??
          json['correctOptionIndex'] ??
          json['correct_option_index'] ??
          (qMap != null
              ? (qMap['correctIndex'] ??
                  qMap['correct_index'] ??
                  qMap['correctAnswerIndex'] ??
                  qMap['correct_answer_index'] ??
                  qMap['correctOptionIndex'] ??
                  qMap['correct_option_index'])
              : null);
      if (rawIndex != null) {
        final idx = int.tryParse(rawIndex.toString());
        if (idx != null) {
          const letters = ['A', 'B', 'C', 'D'];
          if (idx >= 0 && idx < letters.length) {
            correctAns = letters[idx];
          } else if (idx >= 1 && idx <= letters.length) {
            correctAns = letters[idx - 1];
          }
        }
      }
    }

    // Parse options from all possible structures (Map, List, flat optionA..D) using parseCanonicalOptions
    final rawOpts = qMap?['options'] ?? json['options'];
    opts = parseCanonicalOptions(rawOpts, qMap ?? json);

    // Check if any option object in raw options list has isCorrect == true
    if ((correctAns == null || correctAns.isEmpty) && rawOpts is List) {
      for (int i = 0; i < rawOpts.length; i++) {
        final opt = rawOpts[i];
        if (opt is Map &&
            (opt['isCorrect'] == true ||
                opt['correct'] == true ||
                opt['is_correct'] == true ||
                opt['isAnswer'] == true ||
                opt['is_answer'] == true ||
                opt['isRight'] == true)) {
          final explicitKey = opt['key'] ?? opt['letter'] ?? opt['optionKey'] ?? opt['id'] ?? opt['_id'];
          if (explicitKey != null) {
            correctAns = explicitKey.toString().trim();
          } else {
            const letters = ['A', 'B', 'C', 'D'];
            correctAns = i < letters.length ? letters[i] : opt['text']?.toString();
          }
          break;
        }
      }
    }

    expl ??= json['explanation']?.toString() ??
        json['rationale']?.toString() ??
        json['solution']?.toString() ??
        json['description']?.toString();

    final String selected = json['selectedOption']?.toString() ??
        json['selectedAnswer']?.toString() ??
        json['userAnswer']?.toString() ??
        json['user_answer']?.toString() ??
        json['studentAnswer']?.toString() ??
        '';

    final bool isBackendCorrect = json['isCorrect'] == true ||
        json['is_correct'] == true ||
        json['correct'] == true ||
        json['isCorrect'] == 'true' ||
        json['is_correct'] == 'true';

    // If backend marked it correct and correctAns wasn't explicit, student's selection IS correct
    if ((correctAns == null || correctAns.isEmpty) && isBackendCorrect && selected.isNotEmpty) {
      correctAns = selected;
    }

    final bool correct = isAnswerCorrect(
      selectedOption: selected,
      correctOption: correctAns,
      options: opts,
      isCorrectFromBackend: isBackendCorrect,
    );

    final dynamic rawImage = qMap?['imageUrl'] ??
        qMap?['image_url'] ??
        qMap?['image'] ??
        qMap?['questionImage'] ??
        qMap?['imagePath'] ??
        qMap?['diagramUrl'] ??
        json['imageUrl'] ??
        json['image_url'] ??
        json['image'] ??
        json['questionImage'] ??
        json['imagePath'] ??
        json['diagramUrl'];
    String? parsedImageUrl;
    if (rawImage != null) {
      if (rawImage is String && rawImage.trim().isNotEmpty) {
        parsedImageUrl = rawImage.trim();
      } else if (rawImage is Map) {
        final urlVal = rawImage['url'] ?? rawImage['secure_url'] ?? rawImage['secureUrl'];
        if (urlVal != null && urlVal.toString().trim().isNotEmpty) {
          parsedImageUrl = urlVal.toString().trim();
        }
      }
    }
    if (parsedImageUrl != null && parsedImageUrl.isNotEmpty) {
      parsedImageUrl = DocumentViewerUtils.resolveUrl(parsedImageUrl);
    }

    final rawOptionLabels = json['optionLabels'] ?? qMap?['optionLabels'];
    final Map<String, String>? parsedOptionLabels = rawOptionLabels is Map
        ? rawOptionLabels.map(
            (k, v) => MapEntry(k.toString(), v?.toString() ?? k.toString()),
          )
        : null;
    final String? parsedOptionLabelStyle =
        (json['optionLabelStyle'] ?? qMap?['optionLabelStyle'])?.toString();

    return StudentAnswer(
      questionId: qId,
      questionText: qText,
      selectedOption: selected,
      correctAnswer: correctAns,
      isCorrect: correct,
      options: opts,
      optionLabels: parsedOptionLabels,
      optionLabelStyle: parsedOptionLabelStyle,
      explanation: expl,
      imageUrl: parsedImageUrl,
      questionType: (json['questionType'] ?? qMap?['questionType'] ?? 'standard_mcq').toString(),
      questionNumber: (json['questionNumber'] ?? qMap?['questionNumber']) is num
          ? ((json['questionNumber'] ?? qMap?['questionNumber']) as num).toInt()
          : int.tryParse((json['questionNumber'] ?? qMap?['questionNumber'])?.toString() ?? ''),
      questionData: (json['questionData'] ?? qMap?['questionData']) is Map
          ? Map<String, dynamic>.from((json['questionData'] ?? qMap?['questionData']) as Map)
          : null,
      passage: (json['passage'] ?? qMap?['passage'])?.toString(),
      tableData: json['tableData'] ?? qMap?['tableData'],
      imageCaption: (json['imageCaption'] ?? qMap?['imageCaption'])?.toString(),
      optionImages: (json['optionImages'] ?? qMap?['optionImages']) is Map
          ? Map<String, dynamic>.from((json['optionImages'] ?? qMap?['optionImages']) as Map)
          : null,
      status: json['status']?.toString(),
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
      if (optionLabels != null) 'optionLabels': optionLabels,
      if (optionLabelStyle != null) 'optionLabelStyle': optionLabelStyle,
      if (explanation != null) 'explanation': explanation,
      if (imageUrl != null) 'imageUrl': imageUrl,
      'questionType': questionType,
      if (questionNumber != null) 'questionNumber': questionNumber,
      if (questionData != null) 'questionData': questionData,
      if (passage != null) 'passage': passage,
      if (tableData != null) 'tableData': tableData,
      if (imageCaption != null) 'imageCaption': imageCaption,
      if (optionImages != null) 'optionImages': optionImages,
      if (status != null) 'status': status,
    };
  }
}

typedef StudentResultModel = StudentResult;
