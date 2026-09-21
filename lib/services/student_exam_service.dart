import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/models/test_result_model.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/grand_mock_service.dart';

/// Service responsible for fetching available mock exams, starting exam sessions,
/// and submitting test answers.
///
/// Uses [ApiConstants.studentExams] as the base URL so the [ApiConstants.isLocalDev]
/// toggle is honoured automatically.
class StudentExamService {
  static const String _authBoxName = 'authBox';
  final GrandMockService _grandMockService = GrandMockService();

  /// Retrieves the JWT token, checking Hive first then SharedPreferences.
  /// This mirrors [AuthService.getToken()] to avoid false "Session expired" errors.
  Future<String?> _getAuthToken() async {
    try {
      if (Hive.isBoxOpen(_authBoxName)) {
        final box = Hive.box(_authBoxName);
        final String? hiveToken = box.get('token');
        if (hiveToken != null && hiveToken.isNotEmpty) return hiveToken;
      } else {
        final box = await Hive.openBox(_authBoxName);
        final String? hiveToken = box.get('token');
        if (hiveToken != null && hiveToken.isNotEmpty) return hiveToken;
      }
    } catch (e) {
      debugPrint('StudentExamService: Hive token read failed: $e');
    }

    // Fallback to SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token');
  }

  /// Fetches available exams for the authenticated student, optionally filtered by [testType].
  ///
  /// - When [testType] is `'grand_mock'`: fetches directly from the global grand mock
  ///   endpoint without filtering by `courseId`.
  /// - When [testType] is `'course_test'`: fetches course-specific tests and filters
  ///   client-side by the student's `registeredCourseId`.
  /// - When [testType] is null/empty: combines global grand mock tests and course tests.
  Future<List<StudentExamModel>> getAvailableExams({
    String? token,
    String? testType,
  }) async {
    final String? authToken = token ?? await _getAuthToken();

    if (authToken == null || authToken.trim().isEmpty) {
      debugPrint('[EXAM API] ERROR: Token is missing or null. Unauthorized.');
      throw Exception('Session expired. Please log in again.');
    }

    // ── 1. Independent Grand Mock Route ──────────────────────────────────
    if (testType == 'grand_mock') {
      return _grandMockService.getGrandMockTests(token: authToken);
    }

    // ── 2. Combined Overview (All Tests) ─────────────────────────────────
    if (testType == null || testType.trim().isEmpty) {
      List<StudentExamModel> grandMocks = [];
      try {
        grandMocks = await _grandMockService.getGrandMockTests(token: authToken);
      } catch (e) {
        debugPrint('[EXAM API] Error fetching grand mocks for combined view: $e');
      }

      List<StudentExamModel> courseTests = [];
      try {
        courseTests = await _fetchCourseTests(authToken);
      } catch (e) {
        debugPrint('[EXAM API] Error fetching course tests for combined view: $e');
      }

      return [...grandMocks, ...courseTests];
    }

    // ── 3. Course-Specific Tests ─────────────────────────────────────────
    return _fetchCourseTests(authToken, testType: testType);
  }

  /// Fetches course-specific exams, preserving courseId filtering.
  Future<List<StudentExamModel>> _fetchCourseTests(
    String authToken, {
    String? testType,
  }) async {
    // ── 1. Resolve the student's registered course ─────────────────────────
    final authService = AuthService();
    UserModel? currentUser;
    try {
      currentUser = await authService.getCurrentUser();
      if (currentUser == null || currentUser.registeredCourseId == null) {
        currentUser = await authService.fetchUserProfile();
      }
    } catch (e) {
      debugPrint('[EXAM API] WARNING: Could not fetch current user: $e');
    }

    final String? registeredCourseId = currentUser?.registeredCourseId;
    final String? registeredCourseName = currentUser?.registeredCourseName;

    // ── 2. [STUDENT] debug block ────────────────────────────────────────────
    debugPrint('\n[STUDENT]');
    debugPrint('studentId: ${currentUser?.id ?? "(unknown)"}');
    debugPrint('studentName: ${currentUser?.name ?? "(unknown)"}');
    debugPrint('registeredCourseId: ${registeredCourseId ?? "(none)"}');
    debugPrint('registeredCourseName: ${registeredCourseName ?? "(none)"}');

    // Guard: student must have a registered course to load course tests
    if (registeredCourseId == null || registeredCourseId.trim().isEmpty) {
      debugPrint(
        '[EXAM API] WARNING: Student has no active registeredCourseId. '
        'Returning empty course test list.',
      );
      return [];
    }

    // ── 3. Build URL for course tests using active registeredCourseId ───
    final Uri baseStudentExamsUri = Uri.parse(ApiConstants.studentExams);
    final String effectiveType = testType ?? 'course_test';
    final Map<String, dynamic> queryParams = {
      'testType': effectiveType.trim(),
      'courseId': registeredCourseId.trim(),
    };
    final Uri url = baseStudentExamsUri.replace(queryParameters: queryParams);

    // ── 4. [EXAM API] debug block ───────────────────────────────────────────
    debugPrint('\n[EXAM API]');
    debugPrint('endpoint: $url');
    debugPrint('testType: $effectiveType');
    debugPrint('courseId: $registeredCourseId');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await http.get(url, headers: headers);
      debugPrint('HTTP status: ${response.statusCode}');
      debugPrint('HTTP body: ${response.body}');

      if (response.statusCode == 401 || response.statusCode == 403) {
        final errorMsg = '[EXAM API] Token expired or unauthorized (HTTP ${response.statusCode}): ${response.body}';
        debugPrint(errorMsg);
        throw Exception('Session expired or unauthorized. Please log in again.');
      }

      if (response.statusCode == 404) {
        debugPrint('[EXAM API] 404 Not Found: ${response.body}');
        throw Exception('Exam endpoint not found. Please contact support.');
      }

      if (response.statusCode == 400) {
        debugPrint('[EXAM API] 400 Bad Request: ${response.body}');
        throw Exception('Invalid request. Please try again.');
      }

      if (response.statusCode >= 500) {
        debugPrint('[EXAM API] Server Error ${response.statusCode}: ${response.body}');
        throw Exception('Server error. Please try again later.');
      }

      dynamic decodedBody;
      if (response.body.isNotEmpty) {
        try {
          decodedBody = json.decode(response.body);
        } catch (e) {
          debugPrint('[EXAM API] JSON decode error: $e');
        }
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        List<dynamic> dataList = [];
        if (decodedBody is List) {
          dataList = decodedBody;
        } else if (decodedBody is Map) {
          final map = Map<String, dynamic>.from(decodedBody);
          final dynamic rawData = map['data'] ?? map['exams'];
          if (rawData is List) {
            dataList = rawData;
          } else if (rawData is Map) {
            final subMap = Map<String, dynamic>.from(rawData);
            if (subMap['exams'] is List) {
              dataList = subMap['exams'] as List;
            } else if (subMap['data'] is List) {
              dataList = subMap['data'] as List;
            } else {
              dataList = [subMap];
            }
          }
        }

        debugPrint('total API course exams returned: ${dataList.length}');

        // Parse all returned exams
        final List<StudentExamModel> allExams = [];
        for (final item in dataList) {
          if (item is! Map) {
            debugPrint('[EXAM API] Skipping malformed entry: $item');
            continue;
          }
          try {
            final Map<String, dynamic> itemMap = Map<String, dynamic>.from(item);
            if (itemMap['testType'] == null && itemMap['type'] == null) {
              itemMap['testType'] = 'course_test';
            }
            if (itemMap['courseId'] == null && itemMap['course_id'] == null) {
              itemMap['courseId'] = registeredCourseId;
            }
            allExams.add(StudentExamModel.fromJson(itemMap));
          } catch (error) {
            debugPrint('[EXAM API] Skipping malformed exam entry: $error');
          }
        }

        // ── 5. Per-exam debug log ─────────────────────────────────────────
        for (final exam in allExams) {
          debugPrint('\nExam:');
          debugPrint('  examId: ${exam.id}');
          debugPrint('  title: ${exam.title}');
          debugPrint('  testType: ${exam.testType ?? "(none)"}');
          debugPrint('  examCourseId: ${exam.courseId ?? "(none)"}');
          debugPrint('  examCourseName: ${exam.courseName ?? "(none)"}');
          debugPrint('  moduleName: ${exam.moduleName ?? "(none)"}');
        }

        // ── 6. Client-side courseId filter ───────────────────────────────
        final List<StudentExamModel> filteredExams = allExams.where((exam) {
          final examCourseId = exam.courseId?.trim().toLowerCase() ?? '';
          if (examCourseId.isNotEmpty) {
            final match = examCourseId == registeredCourseId.trim().toLowerCase();
            debugPrint(
              '  → ${exam.title} (examCourseId: ${exam.courseId}) '
              '${match ? "MATCH" : "NOT MATCH"} (registeredCourseId: $registeredCourseId)',
            );
            return match;
          }
          debugPrint('  → ${exam.title} has no explicit courseId; kept from course query.');
          return true;
        }).toList();

        // ── 7. [FILTER] summary debug block ─────────────────────────────
        debugPrint('\n[FILTER]');
        debugPrint('registeredCourseId: $registeredCourseId');
        debugPrint('matchingExamCount: ${filteredExams.length}');

        return filteredExams;
      } else {
        final Map<String, dynamic> errMap = decodedBody is Map
            ? Map<String, dynamic>.from(decodedBody)
            : {};
        final String errorMessage = _responseMessage(
          errMap,
          'Failed to fetch exams (Status: ${response.statusCode}).',
        );
        debugPrint('[EXAM API] Failed: $errorMessage');
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('[EXAM API] Error in _fetchCourseTests: $e');
      rethrow;
    }
  }

  static String _responseMessage(
    Map<String, dynamic> responseData,
    String fallback,
  ) {
    final dynamic message = responseData['message'] ?? responseData['error'];
    final String text = message?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  /// Initiates an active exam session and fetches sanitized questions for [examId].
  /// Optionally attaches [testType] context to the active exam session model.
  ///
  /// GET `/api/student/exams/:id/start`
  /// Includes `Authorization: Bearer <token>` header.
  ///
  /// Handles response shapes:
  ///   • `{ success, data: { _id, title, questions, ... } }` — flat data object
  ///   • `{ success, data: { exam: { _id, title, questions, ... } } }` — nested exam key
  ///
  /// Throws an [Exception] if session token is missing or API returns an error status.
  Future<ActiveExamModel> startExam(String examId, {String? testType}) async {
    final String? authToken = await _getAuthToken();

    if (authToken == null || authToken.trim().isEmpty) {
      const errorMsg = 'StudentExamService.startExam: Token is missing or null. Unauthorized.';
      debugPrint(errorMsg);
      throw Exception('Session expired. Please log in again.');
    }

    final authService = AuthService();
    UserModel? currentUser;
    try {
      currentUser = await authService.getCurrentUser();
    } catch (e) {
      debugPrint('StudentExamService.startExam: Error getting current user: $e');
    }

    final studentCourseId = currentUser?.registeredCourseId;

    final String baseUrl = ApiConstants.studentExams;
    Uri url = Uri.parse('$baseUrl/$examId/start');
    final Map<String, dynamic> queryParams = {};
    if (testType != 'grand_mock' &&
        studentCourseId != null &&
        studentCourseId.trim().isNotEmpty) {
      queryParams['courseId'] = studentCourseId.trim();
    }
    if (testType != null && testType.trim().isNotEmpty) {
      queryParams['testType'] = testType.trim();
    }
    if (queryParams.isNotEmpty) {
      url = url.replace(queryParameters: queryParams);
    }

    debugPrint('StudentExamService.startExam → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await http.get(url, headers: headers);
      debugPrint('startExam status: ${response.statusCode}');
      debugPrint('startExam body: ${response.body}');

      if (response.statusCode == 401 || response.statusCode == 403) {
        final errorMsg = 'StudentExamService.startExam: Token expired or unauthorized (HTTP ${response.statusCode}): ${response.body}';
        debugPrint(errorMsg);
        throw Exception('Session expired or unauthorized. Please log in again.');
      }

      Map<String, dynamic> responseData = {};
      if (response.body.isNotEmpty) {
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            responseData = decoded;
          } else if (decoded is Map) {
            responseData = Map<String, dynamic>.from(decoded);
          }
        } catch (e) {
          final errorMsg = 'JSON decode error in startExam: $e';
          debugPrint(errorMsg);
        }
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        final dynamic rawData = responseData['data'];

        ActiveExamModel? parsedExam;

        // Shape 1: data is a Map containing the exam directly
        if (rawData is Map<String, dynamic>) {
          // Shape 1a: { data: { exam: {...} } } — nested under "exam" key
          if (rawData.containsKey('exam') &&
              rawData['exam'] is Map<String, dynamic>) {
            debugPrint('startExam: parsing nested data.exam shape');
            parsedExam = ActiveExamModel.fromJson(
                rawData['exam'] as Map<String, dynamic>);
          } else {
            // Shape 1b: { data: { _id, title, questions, ... } } — flat
            debugPrint('startExam: parsing flat data shape');
            parsedExam = ActiveExamModel.fromJson(rawData);
          }
        }

        // Shape 2: No data wrapper — root object IS the exam
        if (parsedExam == null &&
            (responseData.containsKey('_id') || responseData.containsKey('title'))) {
          debugPrint('startExam: parsing root-level exam shape');
          parsedExam = ActiveExamModel.fromJson(responseData);
        }

        if (parsedExam != null) {
          // Ensure testType is retained if provided by caller or missing in backend response
          if ((parsedExam.testType == null || parsedExam.testType!.isEmpty) &&
              testType != null &&
              testType.isNotEmpty) {
            parsedExam = ActiveExamModel(
              id: parsedExam.id,
              title: parsedExam.title,
              testType: testType,
              courseId: parsedExam.courseId,
              moduleId: parsedExam.moduleId,
              moduleName: parsedExam.moduleName,
              marksPerQuestion: parsedExam.marksPerQuestion,
              negativeMark: parsedExam.negativeMark,
              durationMinutes: parsedExam.durationMinutes,
              totalQuestions: parsedExam.totalQuestions,
              questions: parsedExam.questions,
            );
          }

          // Temporary debug log for exam questions
          for (final q in parsedExam.questions) {
            debugPrint('\n[EXAM QUESTION]');
            debugPrint('ID: ${q.id}');
            debugPrint('Text: ${q.questionText}');
            debugPrint('Image URL: ${q.imageUrl ?? "(none)"}');
          }

          debugPrint('Successfully started exam session: ${parsedExam.id} (${parsedExam.title})');
          return parsedExam;
        }

        final errorMsg = 'startExam: Unexpected response shape: ${response.body}';
        debugPrint(errorMsg);
        throw Exception('Failed to parse active exam response.');
      } else {
        final String errorMessage = _responseMessage(
          responseData,
          'Failed to start exam (Status: ${response.statusCode}).',
        );
        final errorMsg = 'StudentExamService.startExam error: $errorMessage';
        debugPrint(errorMsg);
        throw Exception(errorMessage);
      }
    } catch (e) {
      final errorMsg = 'Error in StudentExamService.startExam: $e';
      debugPrint(errorMsg);
      rethrow;
    }
  }

  /// Submits the student's answered questions for [examId] to backend.
  /// Passes along [testType] context to the backend payload and evaluation result.
  ///
  /// POST `/api/student/exams/:id/submit`
  /// Payload format: `{ "answers": [ { "questionId": "...", "selectedOption": "A" } ], "testType": "..." }`
  /// Returns parsed [TestResultModel] on 200/201 success response.
  Future<TestResultModel> submitExam(
    String examId,
    Map<String, String> selectedAnswers, {
    String? testType,
  }) async {
    final Uri url = Uri.parse('${ApiConstants.studentExams}/$examId/submit');
    debugPrint('StudentExamService.submitExam → POST $url');

    final String? authToken = await _getAuthToken();

    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    // Format payload: { "answers": [ { "questionId": "...", "selectedOption": "..." } ] }
    final List<Map<String, String>> formattedAnswers =
        selectedAnswers.entries.map((entry) {
      return {
        'questionId': entry.key,
        'selectedOption': entry.value,
      };
    }).toList();

    final Map<String, dynamic> body = {
      'answers': formattedAnswers,
      if (testType != null && testType.isNotEmpty) 'testType': testType,
    };

    try {
      final response = await http.post(
        url,
        headers: headers,
        body: json.encode(body),
      );

      debugPrint('submitExam status: ${response.statusCode}');
      debugPrint('submitExam body: ${response.body}');

      Map<String, dynamic> responseData = {};
      if (response.body.isNotEmpty) {
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            responseData = decoded;
          }
        } catch (e) {
          debugPrint('JSON decode error in submitExam: $e');
        }
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        final dynamic data = responseData['data'] ?? responseData;
        if (data is Map<String, dynamic>) {
          final result = TestResultModel.fromJson(data);
          if ((result.testType == null || result.testType!.isEmpty) &&
              testType != null &&
              testType.isNotEmpty) {
            return TestResultModel(
              resultId: result.resultId,
              examId: result.examId,
              examTitle: result.examTitle,
              testType: testType,
              score: result.score,
              totalMarks: result.totalMarks,
              totalAttempted: result.totalAttempted,
              totalCorrect: result.totalCorrect,
              totalWrong: result.totalWrong,
              status: result.status,
              percentage: result.percentage,
              negativeMark: result.negativeMark,
              penalty: result.penalty,
              answers: result.answers,
            );
          }
          return result;
        } else {
          throw Exception('Invalid submission response format from backend.');
        }
      } else {
        final String errorMessage = responseData['message'] as String? ??
            responseData['error'] as String? ??
            'Failed to submit exam (Status: ${response.statusCode}).';
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.submitExam: $e');
      rethrow;
    }
  }

  /// Downloads the backend-generated answer key PDF binary data for [examId].
  ///
  /// GET `/api/student/exams/:id/answer-key/download`
  /// Includes `Authorization: Bearer <token>` header.
  /// Returns raw binary PDF bytes ([List<int>]). The PDF watermark is owned by
  /// the backend because this client does not generate or parse PDF pages.
  /// Throws an [Exception] if session token is missing or if the backend returns an error.
  Future<List<int>> downloadAnswerKeyPdf(String examId) async {
    final String url = ApiConstants.studentAnswerKeyDownload(examId);
    debugPrint('StudentExamService.downloadAnswerKeyPdf → GET $url');

    final String? authToken = await _getAuthToken();

    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Map<String, String> headers = {
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await http.get(Uri.parse(url), headers: headers);
      debugPrint('downloadAnswerKeyPdf status: ${response.statusCode}');

      if (response.statusCode == 200) {
        if (response.bodyBytes.isEmpty) {
          throw Exception('Received empty answer key file from server.');
        }
        return response.bodyBytes;
      } else {
        String errorMessage =
            'Failed to download answer key (Status: ${response.statusCode}).';
        if (response.body.isNotEmpty) {
          try {
            final decoded = json.decode(response.body);
            if (decoded is Map<String, dynamic>) {
              errorMessage = decoded['message'] as String? ??
                  decoded['error'] as String? ??
                  errorMessage;
            }
          } catch (e) {
            debugPrint(
                'JSON decode error in downloadAnswerKeyPdf error handler: $e');
          }
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.downloadAnswerKeyPdf: $e');
      rethrow;
    }
  }
}
