import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/models/test_result_model.dart';
import 'package:student_frontend/services/auth_service.dart';

/// Service responsible for fetching available mock exams, starting exam sessions,
/// and submitting test answers.
///
/// Uses [ApiConstants.studentExams] as the base URL so the [ApiConstants.isLocalDev]
/// toggle is honoured automatically.
class StudentExamService {
  static const String _authBoxName = 'authBox';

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
  /// GET `/api/student/exams` (or `/api/student/exams?testType=grand_mock|course_test`)
  /// Includes `Authorization: Bearer <token>` header.
  /// Throws an [Exception] if token is missing/empty or if the HTTP response
  /// indicates an error.
  Future<List<StudentExamModel>> getAvailableExams({
    String? token,
    String? testType,
  }) async {
    Uri url = Uri.parse(ApiConstants.studentExams);
    if (testType != null && testType.trim().isNotEmpty) {
      url = url.replace(queryParameters: {'testType': testType.trim()});
    }
    debugPrint('StudentExamService.getAvailableExams → GET $url');

    final String? authToken = token ?? await _getAuthToken();

    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await http.get(url, headers: headers);
      debugPrint('getAvailableExams status: ${response.statusCode}');
      debugPrint('getAvailableExams body: ${response.body}');

      Map<String, dynamic> responseData = {};
      if (response.body.isNotEmpty) {
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            responseData = decoded;
          }
        } catch (e) {
          debugPrint('JSON decode error in getAvailableExams: $e');
        }
      }

      if (response.statusCode == 200) {
        final bool isSuccess = responseData['success'] == true;
        if (isSuccess && responseData['data'] is List) {
          final List<dynamic> dataList = responseData['data'] as List<dynamic>;
          List<StudentExamModel> exams = dataList
              .map((item) =>
                  StudentExamModel.fromJson(item as Map<String, dynamic>))
              .toList();

          final currentUser = await AuthService().fetchUserProfile() ??
              await AuthService().getCurrentUser();
          final registeredCourseId = currentUser?.registeredCourseId;
          if (registeredCourseId == null || registeredCourseId.isEmpty) {
            throw Exception('Your registered course could not be loaded.');
          }

          if (exams.isNotEmpty &&
              exams.every((exam) {
                return exam.courseId == null || exam.courseId!.trim().isEmpty;
              })) {
            throw Exception(
              'Mock Test API does not currently expose a reliable course relationship.',
            );
          }

          for (final exam in exams) {
            debugPrint('[STUDENT EXAM]');
            debugPrint('id: ${exam.id}');
            debugPrint('title: ${exam.title}');
            debugPrint('testType: ${exam.testType}');
            debugPrint('courseId: ${exam.courseId}');
            debugPrint('courseName: ${exam.courseName}');
            debugPrint('moduleId: ${exam.moduleId}');
            debugPrint('moduleName: ${exam.moduleName}');
            debugPrint('status: ${exam.status}');
          }

          return exams.where((exam) {
            final courseMatches =
                exam.courseId?.trim().toLowerCase() == registeredCourseId;
            final typeMatches = testType == null ||
                exam.testType?.trim().toLowerCase() ==
                    testType.trim().toLowerCase();
            return courseMatches && typeMatches;
          }).toList();
        } else {
          final String errorMessage = responseData['message'] as String? ??
              'Failed to fetch available exams.';
          throw Exception(errorMessage);
        }
      } else {
        final String errorMessage = responseData['message'] as String? ??
            responseData['error'] as String? ??
            'Failed to fetch exams (Status: ${response.statusCode}).';
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.getAvailableExams: $e');
      rethrow;
    }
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
    final String baseUrl = ApiConstants.studentExams;
    final Uri url = Uri.parse('$baseUrl/$examId/start');
    debugPrint('StudentExamService.startExam → GET $url');

    final String? authToken = await _getAuthToken();

    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final currentUser = await AuthService().getCurrentUser();
    final registeredCourseId = currentUser?.registeredCourseId;
    if (registeredCourseId == null || registeredCourseId.isEmpty) {
      throw Exception('Your registered course could not be loaded.');
    }

    final availableExams = await getAvailableExams();
    final belongsToStudentCourse = availableExams.any(
      (exam) =>
          exam.id == examId &&
          exam.courseId?.trim().toLowerCase() == registeredCourseId,
    );
    if (!belongsToStudentCourse) {
      throw Exception('This test is not available for your registered course.');
    }

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await http.get(url, headers: headers);
      debugPrint('startExam status: ${response.statusCode}');
      debugPrint('startExam body: ${response.body}');

      Map<String, dynamic> responseData = {};
      if (response.body.isNotEmpty) {
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            responseData = decoded;
          }
        } catch (e) {
          debugPrint('JSON decode error in startExam: $e');
        }
      }

      if (response.statusCode == 200) {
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
            (responseData.containsKey('_id') ||
                responseData.containsKey('title'))) {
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
          return parsedExam;
        }

        final String errorMessage = responseData['message'] as String? ??
            'Failed to start exam. Unexpected response format.';
        throw Exception(errorMessage);
      } else {
        final String errorMessage = responseData['message'] as String? ??
            responseData['error'] as String? ??
            'Failed to start exam (Status: ${response.statusCode}).';
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.startExam: $e');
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
