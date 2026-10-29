import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/exam_eligibility_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/models/test_result_model.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';
import 'package:student_frontend/services/student_result_service.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

/// Service responsible for fetching available mock exams, starting exam sessions,
/// and submitting test answers.
///
/// Uses [ApiConstants.studentExams] as the base URL so the [ApiConstants.isLocalDev]
/// toggle is honoured automatically.
class StudentExamService {
  StudentExamService({http.Client? client, AuthService? authService})
      : _client = client ?? AuthenticatedHttpClient.instance,
        _authService = authService ?? AuthService();

  final http.Client _client;
  final AuthService _authService;

  /// Retrieves the JWT token, checking Hive first then SharedPreferences.
  Future<String?> _getAuthToken() async {
    return await _authService.getToken();
  }

  /// Fetches available exams for the authenticated student, optionally filtered
  /// by [testType].
  ///
  /// **Routing by test type:**
  /// - `testType == 'grand_mock'` (or any non-course value): fetches tests from
  ///   the backend and returns them **without any `courseId` filter**. Grand Mock
  ///   Tests are global and do NOT require a `courseId`.
  /// - `testType == 'course_test'` (or no `testType` on a mixed call): applies
  ///   the `registeredCourseId` filter so only the student's own course tests are
  ///   returned.
  ///
  /// GET `/api/student/exams` (or `/api/student/exams?testType=grand_mock|course_test`)
  /// Includes `Authorization: Bearer <token>` header.
  /// Throws an [Exception] if the auth token is missing/empty or the HTTP
  /// response indicates an error.
  static final Map<String, Future<List<StudentExamModel>>> _inFlightExams = {};
  static final Map<String, List<StudentExamModel>> _cachedExamData = {};

  /// Extracts all normalized (trimmed, lowercase) identifiers associated with
  /// the student's registered course(s).
  /// For multi-course students, includes all enrolled course IDs from the
  /// canonical enrolledCourseIds[] field.
  static Set<String> getStudentCourseIdentifiers(UserModel? user) {
    if (user == null) return const {};
    final Set<String> identifiers = {};

    void addVal(dynamic val) {
      if (val == null) return;
      if (val is String) {
        final s = val.trim().toLowerCase();
        if (s.isNotEmpty && s != 'null' && s != '[object object]') {
          identifiers.add(s);
        }
      } else if (val is Map) {
        for (final key in [
          '_id',
          'id',
          'courseId',
          'course_id',
          'courseRef',
          'course_ref',
          'course',
          'title',
          'name',
          'courseTitle',
          'course_title',
          'courseName',
          'course_name',
          'code',
        ]) {
          addVal(val[key]);
        }
      }
    }

    // ── Multi-course canonical: include all enrolled course IDs ──────────────
    for (final id in user.enrolledCourseIds) {
      addVal(id);
    }
    // ────────────────────────────────────────────────────────────────────────

    // Legacy single-course fallback (also handles cases where enrolledCourseIds
    // isn't populated but the user has a courseId / courseRef / course field).
    addVal(user.courseId);
    addVal(user.courseRef);
    addVal(user.registeredCourseId);
    addVal(user.course);
    addVal(user.enrolledCourse);
    addVal(user.registeredCourseName);

    for (final sub in user.subscriptions) {
      addVal(sub);
    }

    return identifiers;
  }

  /// Extracts all normalized (trimmed, lowercase) course identifiers associated
  /// with an exam. Supports single-course legacy fields and multi-course arrays.
  static Set<String> getExamCourseIdentifiers(StudentExamModel exam) {
    final Set<String> identifiers = {};
    void addVal(dynamic val) {
      if (val == null) return;
      if (val is String) {
        final s = val.trim().toLowerCase();
        if (s.isNotEmpty && s != 'null' && s != '[object object]') {
          identifiers.add(s);
        }
      } else if (val is Map) {
        for (final key in [
          '_id',
          'id',
          'courseId',
          'course_id',
          'courseRef',
          'course_ref',
          'course',
          'title',
          'name',
          'courseTitle',
          'course_title',
          'courseName',
          'course_name',
          'code',
        ]) {
          addVal(val[key]);
        }
      }
    }

    addVal(exam.courseId);
    addVal(exam.courseName);
    for (final id in exam.courseIds) {
      addVal(id);
    }
    for (final name in exam.courseNames) {
      addVal(name);
    }
    return identifiers;
  }

  /// Evaluates whether an exam belongs to the authenticated student's course.
  /// Grand mock tests are global and always return true.
  static bool isExamMatchingStudentCourse(StudentExamModel exam, UserModel? user) {
    if (!exam.isCourseTest) return true; // Grand Mock is global
    if (user == null) return false;

    final studentIds = getStudentCourseIdentifiers(user);
    if (studentIds.isEmpty) return false;

    final examIds = getExamCourseIdentifiers(exam);
    if (examIds.isEmpty) return false;

    return studentIds.any((sId) => examIds.contains(sId));
  }

  Future<List<StudentExamModel>> getAvailableExams({
    String? token,
    String? testType,
    int? page,
    int? limit,
  }) async {
    final cacheKey = '${token ?? ''}|${testType ?? ''}|${page ?? ''}|${limit ?? ''}';
    if (_inFlightExams.containsKey(cacheKey)) {
      debugPrint('StudentExamService: Deduplicating in-flight getAvailableExams: $cacheKey');
      return _inFlightExams[cacheKey]!;
    }

    final future = _getAvailableExamsInternal(token: token, testType: testType, page: page, limit: limit);
    _inFlightExams[cacheKey] = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightExams.remove(cacheKey);
    }
  }

  Future<List<StudentExamModel>> _getAvailableExamsInternal({
    String? token,
    String? testType,
    int? page,
    int? limit,
  }) async {
    final cacheKey = '${token ?? ''}|${testType ?? ''}|${page ?? ''}|${limit ?? ''}';
    // Canonicalize the type key so comparisons are case-insensitive.
    final String normalizedType = (testType ?? '').trim().toLowerCase();
    final bool isGrandMock =
        normalizedType == 'grand_mock' || normalizedType == 'grandmock';
    final bool isCourseTest =
        normalizedType == 'course_test' || normalizedType == 'coursetest';

    Uri url = Uri.parse(ApiConstants.studentExams);
    final Map<String, String> queryParams = {};
    if (testType != null && testType.trim().isNotEmpty) {
      queryParams['testType'] = testType.trim();
    }
    if (page != null && page > 0) {
      queryParams['page'] = page.toString();
    }
    if (limit != null && limit > 0) {
      queryParams['limit'] = limit.toString();
    }
    // OPTION A: Cache-busting query parameter dynamically generated for Course Test
    // requests to prevent browsers/proxies from returning unusable 304 on fresh page loads.
    if (isCourseTest) {
      queryParams['_t'] = DateTime.now().millisecondsSinceEpoch.toString();
    }
    if (queryParams.isNotEmpty) {
      url = url.replace(queryParameters: queryParams);
    }

    debugPrint('StudentExamService.getAvailableExams → GET $url');
    debugPrint('  isGrandMock=$isGrandMock  isCourseTest=$isCourseTest');

    final String? authToken = token ?? await _getAuthToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $authToken',
      if (isCourseTest) ...{
        'Cache-Control': 'no-cache, no-store, must-revalidate',
        'Pragma': 'no-cache',
        'Expires': '0',
      },
    };

    try {
      final response = await _client.get(url, headers: headers);
      debugPrint('getAvailableExams status: ${response.statusCode}');
      debugPrint('getAvailableExams body length: ${response.body.length}');

      List<StudentExamModel> exams = [];

      if (response.statusCode == 200) {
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

        final bool isSuccess = responseData['success'] == true;
        if (!isSuccess || responseData['data'] is! List) {
          final String errorMessage = responseData['message'] as String? ??
              'Failed to fetch available exams.';
          throw Exception(errorMessage);
        }

        final List<dynamic> dataList = responseData['data'] as List<dynamic>;
        exams = dataList
            .map((item) =>
                StudentExamModel.fromJson(item as Map<String, dynamic>))
            .toList();

        // Update cached data
        _cachedExamData[cacheKey] = exams;
      } else if (response.statusCode == 304) {
        debugPrint('[getAvailableExams] HTTP 304 Not Modified received');
        if (_cachedExamData.containsKey(cacheKey) && _cachedExamData[cacheKey]!.isNotEmpty) {
          debugPrint('[getAvailableExams] Using existing in-memory cached exams: ${_cachedExamData[cacheKey]!.length} items');
          exams = List<StudentExamModel>.from(_cachedExamData[cacheKey]!);
        } else if (response.body.isNotEmpty) {
          try {
            final decoded = json.decode(response.body);
            if (decoded is Map && decoded['data'] is List) {
              final List<dynamic> dataList = decoded['data'] as List<dynamic>;
              exams = dataList
                  .map((item) =>
                      StudentExamModel.fromJson(item as Map<String, dynamic>))
                  .toList();
              _cachedExamData[cacheKey] = exams;
            }
          } catch (_) {}
        }

        // 304 + no in-memory cached data: DO NOT return [].
        // Retry the request once with dynamic cache-busting to fetch fresh 200 data.
        if (exams.isEmpty) {
          debugPrint('[getAvailableExams] 304 received with empty cache — retrying with fresh cache-buster...');
          try {
            final retryUrl = url.replace(queryParameters: {
              if (testType != null && testType.trim().isNotEmpty) 'testType': testType.trim(),
              '_t': DateTime.now().millisecondsSinceEpoch.toString(),
              '_retry': '1',
            });
            final retryHeaders = {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $authToken',
              'Cache-Control': 'no-cache, no-store, must-revalidate',
              'Pragma': 'no-cache',
            };
            final retryResponse = await _client.get(retryUrl, headers: retryHeaders);
            debugPrint('[getAvailableExams] Retry response status: ${retryResponse.statusCode}');
            if (retryResponse.statusCode == 200 && retryResponse.body.isNotEmpty) {
              final decoded = json.decode(retryResponse.body);
              if (decoded is Map && decoded['data'] is List) {
                final List<dynamic> dataList = decoded['data'] as List<dynamic>;
                exams = dataList
                    .map((item) =>
                        StudentExamModel.fromJson(item as Map<String, dynamic>))
                    .toList();
                _cachedExamData[cacheKey] = exams;
              }
            }
          } catch (retryError) {
            debugPrint('[getAvailableExams] Retry failed: $retryError');
          }
        }
      } else {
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
        final String errorMessage = responseData['message'] as String? ??
            responseData['error'] as String? ??
            'Failed to fetch exams (Status: ${response.statusCode}).';
        throw Exception(errorMessage);
      }

      // Cross-check with student's result history to ensure all attempted exams reflect Completed status
      List<StudentResult> studentResults = [];
      String? resultsStatusLog;
      try {
        studentResults = await StudentResultService().getStudentResults();
        resultsStatusLog = '${studentResults.length} records';
      } catch (e) {
        debugPrint('[getAvailableExams] Student results cross-check notice: $e');
        resultsStatusLog = 'Unavailable / Error: $e';
      }

      final Map<String, StudentResult> resultMap = {};
      for (final r in studentResults) {
        if (r.exam.id.isNotEmpty) {
          resultMap[r.exam.id] = r;
        }
        if (r.id.isNotEmpty) {
          resultMap[r.id] = r;
        }
      }

      final List<StudentExamModel> enrichedExams = exams.map((exam) {
        final matchedResult = resultMap[exam.id];
        if (matchedResult != null) {
          return exam.copyWith(
            status: 'Completed',
            resultId: matchedResult.id,
            previousScore: matchedResult.score,
            lastAttemptedAt: matchedResult.createdAt,
          );
        }
        return exam;
      }).toList();

      for (final exam in enrichedExams) {
        debugPrint('[STUDENT EXAM]');
        debugPrint('  id: ${exam.id}');
        debugPrint('  title: ${exam.title}');
        debugPrint('  testType: ${exam.testType}');
        debugPrint('  courseId: ${exam.courseId}');
        debugPrint('  courseName: ${exam.courseName}');
        debugPrint('  status: ${exam.status}');
      }

      // -----------------------------------------------------------------------
      // GRAND MOCK PATH — Academic Grand Mock Tests ONLY
      // Grand Mock Tests in the Academic student portal are global for academic
      // curricula. Unani exams must NEVER be merged into the Academic exam list.
      // -----------------------------------------------------------------------
      if (isGrandMock) {
        debugPrint('[getAvailableExams] Grand Mock path — filtering for Academic Grand Mocks.');
        final currentUser = await AuthService().fetchUserProfile() ??
            await AuthService().getCurrentUser();
        final bool isUnani = currentUser?.isUnaniStudent ?? false;

        List<StudentExamModel> filteredGrandMocks = enrichedExams;
        if (!isUnani) {
          // Academic student: Exclude all Unani exams
          filteredGrandMocks = filteredGrandMocks.where((exam) => !exam.isUnaniExam).toList();
        }

        if (testType != null && testType.trim().isNotEmpty) {
          return filteredGrandMocks.where((exam) {
            final t = (exam.testType ?? '').trim().toLowerCase();
            return t == normalizedType || t.isEmpty;
          }).toList();
        }
        return filteredGrandMocks;
      }

      // -----------------------------------------------------------------------
      // COURSE TEST PATH — requires and filters by registeredCourseId / course
      // -----------------------------------------------------------------------
      if (isCourseTest) {
        debugPrint('[getAvailableExams] Course Test path — applying courseId filter.');
        final currentUser = await AuthService().fetchUserProfile() ??
            await AuthService().getCurrentUser();
        final studentCourseIds = getStudentCourseIdentifiers(currentUser);

        if (studentCourseIds.isEmpty) {
          throw Exception(
            'Course information is not available. Please refresh your profile.',
          );
        }
        debugPrint('[getAvailableExams] Filtering by studentCourseIds: $studentCourseIds');

        final Set<String> seenExamIds = {};
        final filtered = enrichedExams.where((exam) {
          if (!seenExamIds.add(exam.id)) return false;
          return isExamMatchingStudentCourse(exam, currentUser);
        }).toList();

        // Course Test Debug Logs per Step 10 and prompt requirements
        debugPrint('[COURSE TEST DEBUG]');
        debugPrint('requestUrl: $url');
        debugPrint('statusCode: ${response.statusCode}');
        debugPrint('responseBodyLength: ${response.body.length}');
        debugPrint('responseCount: ${exams.length}');
        debugPrint('studentId: ${currentUser?.id ?? "(unknown)"}');
        debugPrint('studentCourseId: ${currentUser?.courseId ?? currentUser?.registeredCourseId ?? "(none)"}');
        debugPrint('studentCourseName: ${currentUser?.registeredCourseName ?? currentUser?.course ?? "(none)"}');
        for (final exam in exams) {
          debugPrint('title: ${exam.title}');
          debugPrint('courseId: ${exam.courseId}');
          debugPrint('courseName: ${exam.courseName}');
          debugPrint('testType: ${exam.testType}');
          debugPrint('status: ${exam.status}');
          debugPrint('published: true');
        }
        debugPrint('filteredCount: ${filtered.length}');
        debugPrint('resultsStatus: $resultsStatusLog');

        return filtered;
      }

      // -----------------------------------------------------------------------
      // NO testType specified — mixed/dashboard call:
      // Return all academic exams.
      // -----------------------------------------------------------------------
      debugPrint('[getAvailableExams] No testType — returning academic exams.');
      final currentUser = await AuthService().fetchUserProfile() ??
          await AuthService().getCurrentUser();
      final bool isUnani = currentUser?.isUnaniStudent ?? false;

      if (!isUnani) {
        return enrichedExams.where((exam) => !exam.isUnaniExam).toList();
      }
      return enrichedExams;
    } catch (e) {
      debugPrint('Error in StudentExamService.getAvailableExams: $e');
      rethrow;
    }
  }

  /// Dedicated API endpoint for Unani students.
  /// Calls GET `/api/unani-exams/student` directly without mixing into Academic lists.
  Future<List<StudentExamModel>> getUnaniStudentExams({String? token}) async {
    final String? authToken = token ?? await _getAuthToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Uri url = Uri.parse(ApiConstants.unaniStudentExams);
    debugPrint('StudentExamService.getUnaniStudentExams → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await _client.get(url, headers: headers);
      debugPrint('getUnaniStudentExams status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        List<dynamic> rawList = [];
        if (decoded is List) {
          rawList = decoded;
        } else if (decoded is Map<String, dynamic>) {
          final dynamic rawData = decoded['data'] ?? decoded['exams'];
          if (rawData is List) {
            rawList = rawData;
          }
        }

        return rawList
            .whereType<Map<String, dynamic>>()
            .map((item) => StudentExamModel.fromJson(item))
            .toList();
      } else {
        throw Exception('Failed to fetch Unani exams (Status: ${response.statusCode}).');
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.getUnaniStudentExams: $e');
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
  /// **Course access validation:**
  /// - Grand Mock Tests: no pre-flight course check — they are global.
  /// - Course Tests: validates that [examId] appears in the student's course-
  ///   filtered exam list before hitting the start endpoint.
  ///
  /// Throws an [Exception] if session token is missing or API returns an error status.
  Future<ActiveExamModel> startExam(String examId, {String? testType}) async {
    final String baseUrl = ApiConstants.studentExams;
    final Uri url = Uri.parse('$baseUrl/$examId/start');
    debugPrint('StudentExamService.startExam → GET $url  testType=$testType');

    final String? authToken = await _getAuthToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    // -----------------------------------------------------------------------
    // PRE-FLIGHT COURSE ACCESS CHECK — Course Tests only.
    // Grand Mock Tests are globally accessible and must NOT require a courseId.
    // -----------------------------------------------------------------------
    final String normalizedType = (testType ?? '').trim().toLowerCase();
    final bool isCourseTest =
        normalizedType == 'course_test' || normalizedType == 'coursetest';

    if (isCourseTest) {
      debugPrint('[startExam] Course Test — verifying course membership...');
      final currentUser = await AuthService().getCurrentUser();
      final studentIds = getStudentCourseIdentifiers(currentUser);

      if (studentIds.isEmpty) {
        throw Exception(
          'Your registered course could not be loaded. Please refresh your profile.',
        );
      }

      // Fetch only this student's course tests and verify the requested exam
      // is in that list before allowing the start endpoint call.
      final List<StudentExamModel> courseExams =
          await getAvailableExams(testType: 'course_test');
      final bool belongsToStudentCourse = courseExams.any(
        (exam) => exam.id == examId,
      );
      if (!belongsToStudentCourse) {
        debugPrint(
          '[startExam] ACCESS DENIED: examId=$examId not in course exams for $studentIds',
        );
        throw Exception(
          'This test is not available for your registered course.',
        );
      }
    } else {
      debugPrint('[startExam] Grand Mock path — skipping course membership check.');
    }

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      http.Response response;
      try {
        response = await _client.post(
          url,
          headers: headers,
          body: json.encode({}),
        );
        if (response.statusCode == 405) {
          response = await _client.get(url, headers: headers);
        }
      } catch (_) {
        response = await _client.get(url, headers: headers);
      }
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
      final response = await _client.post(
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
            return result.copyWith(testType: testType);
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
  static final Map<String, Future<List<AnswerKeyItem>>> _inFlightAnswerKeys = {};

  /// Downloads the backend-generated answer key PDF binary data for [examId].
  /// Optionally passes [resultId] to retrieve the attempt-specific answer key PDF,
  /// avoiding falling back to the latest attempt when reviewing past attempts.
  /// If [isUnani] is true, calls the dedicated Unani exam answer-key download endpoint.
  Future<List<int>> downloadAnswerKeyPdf(
    String examId, {
    String? resultId,
    bool isUnani = false,
  }) async {
    final String cleanExamId = examId.trim();
    final String? cleanResultId =
        (resultId != null && resultId.trim().isNotEmpty) ? resultId.trim() : null;

    final String url = isUnani
        ? ApiConstants.unaniExamAnswerKeyDownload(cleanExamId, cleanResultId)
        : ApiConstants.studentAnswerKeyDownload(cleanExamId, cleanResultId);

    debugPrint(
        'StudentExamService.downloadAnswerKeyPdf → GET $url (resultId=$cleanResultId, isUnani=$isUnani)');

    final String? authToken = await _getAuthToken();

    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Map<String, String> headers = {
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await _client.get(Uri.parse(url), headers: headers);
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

  /// Fetches answer key JSON data from the backend and parses it into [AnswerKeyItem]s.
  /// Deduplicates concurrent in-flight requests for the same exam, attempt, and exam type.
  Future<List<AnswerKeyItem>> fetchAnswerKeyItems(
    String examId, {
    String? resultId,
    bool isUnani = false,
  }) async {
    final cleanExamId = examId.trim();
    final cleanResultId =
        (resultId != null && resultId.trim().isNotEmpty) ? resultId.trim() : null;
    final cacheKey = '$cleanExamId|${cleanResultId ?? ''}|$isUnani';

    if (_inFlightAnswerKeys.containsKey(cacheKey)) {
      debugPrint(
          'StudentExamService: Deduplicating in-flight fetchAnswerKeyItems: $cacheKey');
      return _inFlightAnswerKeys[cacheKey]!;
    }

    final future = _fetchAnswerKeyItemsInternal(
      cleanExamId,
      resultId: cleanResultId,
      isUnani: isUnani,
    );
    _inFlightAnswerKeys[cacheKey] = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightAnswerKeys.remove(cacheKey);
    }
  }

  Future<List<AnswerKeyItem>> _fetchAnswerKeyItemsInternal(
    String examId, {
    String? resultId,
    bool isUnani = false,
  }) async {
    final String url = isUnani
        ? ApiConstants.unaniExamAnswerKey(examId, resultId)
        : ApiConstants.studentAnswerKey(examId, resultId);

    debugPrint('StudentExamService.fetchAnswerKeyItems → GET $url');

    final String? authToken = await _getAuthToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await _client.get(Uri.parse(url), headers: headers);
      debugPrint('fetchAnswerKeyItems status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final dynamic rawData = (decoded is Map<String, dynamic>)
            ? (decoded['data'] ?? decoded)
            : decoded;

        List<dynamic> rawQuestions = [];
        if (rawData is Map<String, dynamic>) {
          if (rawData['questions'] is List) {
            rawQuestions = rawData['questions'] as List;
          } else if (rawData['answers'] is List) {
            rawQuestions = rawData['answers'] as List;
          }
        } else if (rawData is List) {
          rawQuestions = rawData;
        }

        final List<AnswerKeyItem> items = [];
        for (int i = 0; i < rawQuestions.length; i++) {
          final item = rawQuestions[i];
          if (item is! Map) continue;

          final itemMap = Map<String, dynamic>.from(item);
          final String qId =
              (itemMap['questionId'] ?? itemMap['_id'] ?? itemMap['id'] ?? '$i')
                  .toString()
                  .trim();
          final String qText = (itemMap['questionText'] ??
                  itemMap['question'] ??
                  itemMap['title'] ??
                  'Question ${i + 1}')
              .toString();

          final options = parseCanonicalOptions(itemMap['options'], itemMap);

          final rawCorrect = (itemMap['correctOption'] ??
                  itemMap['correctAnswer'] ??
                  itemMap['correct'] ??
                  '')
              .toString();
          final rawSelected = (itemMap['selectedOption'] ??
                  itemMap['selectedAnswer'] ??
                  itemMap['studentAnswer'] ??
                  itemMap['studentSelectedOption'] ??
                  '')
              .toString();

          final canonicalCorrectKey =
              normalizeCanonicalOptionKey(rawCorrect, options);
          final selectedResolution =
              resolveOptionTextAndKey(rawSelected, options);
          final correctResolution = resolveOptionTextAndKey(
              canonicalCorrectKey.isNotEmpty ? canonicalCorrectKey : rawCorrect,
              options);

          final resolvedCorrectKey = canonicalCorrectKey.isNotEmpty
              ? canonicalCorrectKey
              : (correctResolution.key.isNotEmpty
                  ? correctResolution.key
                  : rawCorrect);

          final bool isAnswered =
              selectedResolution.key.isNotEmpty || rawSelected.trim().isNotEmpty;
          final bool isCorrect = itemMap['isCorrect'] is bool
              ? itemMap['isCorrect'] as bool
              : (isAnswered &&
                  isAnswerCorrect(
                    selectedOption: rawSelected,
                    correctOption: resolvedCorrectKey,
                    options: options,
                    isCorrectFromBackend: itemMap['isCorrect'] == true,
                  ));

          String? itemImageUrl;
          final dynamic rawImg =
              itemMap['imageUrl'] ?? itemMap['image_url'] ?? itemMap['image'];
          if (rawImg is String && rawImg.trim().isNotEmpty) {
            itemImageUrl = DocumentViewerUtils.resolveUrl(rawImg.trim());
          }

          final String? explanation =
              (itemMap['explanation'] ?? itemMap['explanationText'])?.toString();

          items.add(AnswerKeyItem(
            index: i + 1,
            questionId: qId,
            questionText: qText,
            options: options,
            selectedOption: selectedResolution.key.isNotEmpty
                ? selectedResolution.key
                : rawSelected.trim(),
            correctOption: resolvedCorrectKey,
            isCorrect: isCorrect,
            isAnswered: isAnswered,
            explanation: (explanation != null && explanation.trim().isNotEmpty)
                ? explanation
                : null,
            imageUrl: itemImageUrl,
          ));
        }

        return items;
      } else {
        String errorMessage =
            'Failed to fetch answer key (Status: ${response.statusCode}).';
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            errorMessage = decoded['message'] as String? ??
                decoded['error'] as String? ??
                errorMessage;
          }
        } catch (_) {}
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.fetchAnswerKeyItems: $e');
      rethrow;
    }
  }

  /// Fetches historical exam attempts for a specific Unani exam.
  /// Calls GET `/api/unani-exams/:examId/results`.
  Future<List<Map<String, dynamic>>> getUnaniExamHistory(String examId) async {
    final String? authToken = await _getAuthToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Uri url = Uri.parse(ApiConstants.unaniExamResults(examId));
    debugPrint('StudentExamService.getUnaniExamHistory → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await _client.get(url, headers: headers);
      debugPrint('getUnaniExamHistory status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        List<dynamic> rawList = [];
        if (decoded is Map<String, dynamic>) {
          final dynamic data = decoded['data'] ?? decoded['results'];
          if (data is List) {
            rawList = data;
          } else if (data is Map<String, dynamic> && data['rankings'] is List) {
            rawList = data['rankings'] as List;
          }
        } else if (decoded is List) {
          rawList = decoded;
        }

        return rawList.whereType<Map<String, dynamic>>().toList();
      } else {
        throw Exception(
            'Failed to fetch Unani exam history (Status: ${response.statusCode}).');
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.getUnaniExamHistory: $e');
      rethrow;
    }
  }

  /// Fetches student's calculated result for a Unani exam (or specific attempt by [resultId]).
  /// Calls GET `/api/unani-exams/:examId/results/:resultId` or `/api/unani-exams/student/:examId/result`.
  Future<Map<String, dynamic>?> getUnaniStudentResult(String examId,
      {String? resultId}) async {
    final String? authToken = await _getAuthToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Uri url = (resultId != null && resultId.trim().isNotEmpty)
        ? Uri.parse(ApiConstants.unaniExamResultById(examId, resultId.trim()))
        : Uri.parse(ApiConstants.unaniExamStudentResult(examId));

    debugPrint('StudentExamService.getUnaniStudentResult → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await _client.get(url, headers: headers);
      debugPrint('getUnaniStudentResult status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is Map<String, dynamic>) {
          final dynamic data = decoded['data'] ?? decoded;
          if (data is Map<String, dynamic>) {
            return data;
          }
        }
        return null;
      } else {
        String errorMessage =
            'Failed to fetch Unani result (Status: ${response.statusCode}).';
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            errorMessage =
                decoded['message'] as String? ?? errorMessage;
          }
        } catch (_) {}
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.getUnaniStudentResult: $e');
      rethrow;
    }
  }
  /// Checks whether the student is eligible to reattempt the exam [examId].
  ///
  /// GET /api/student/exams/:id/eligibility
  /// Includes Authorization: Bearer \<token>\ header.
  /// Returns parsed [ExamEligibilityModel] with eligibility metrics and reasons.
  Future<ExamEligibilityModel> checkReattemptEligibility(String examId) async {
    final String url = ApiConstants.studentExamEligibility(examId);
    debugPrint('StudentExamService.checkReattemptEligibility ? GET $url');

    final String? authToken = await _getAuthToken();
    if (authToken == null || authToken.trim().isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $authToken',
    };

    try {
      final response = await _client.get(Uri.parse(url), headers: headers);
      debugPrint('checkReattemptEligibility status: ${response.statusCode}');
      debugPrint('checkReattemptEligibility body: ${response.body}');

      Map<String, dynamic> responseData = {};
      if (response.body.isNotEmpty) {
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            responseData = decoded;
          }
        } catch (e) {
          debugPrint('JSON decode error in checkReattemptEligibility: $e');
        }
      }

      if (response.statusCode == 200) {
        return ExamEligibilityModel.fromJson(responseData);
      } else if (response.statusCode == 400 || response.statusCode == 403) {
        final model = ExamEligibilityModel.fromJson(responseData);
        final String? msg = responseData['message'] as String? ??
            responseData['reason'] as String?;
        return ExamEligibilityModel(
          eligible: false,
          isReattempt: model.isReattempt,
          totalAttempts: model.totalAttempts,
          maxAttempts: model.maxAttempts,
          attemptsRemaining: model.attemptsRemaining,
          hasInProgressAttempt: model.hasInProgressAttempt,
          latestScore: model.latestScore,
          bestScore: model.bestScore,
          message: model.message ?? msg,
          reason: model.reason ??
              msg ??
              'You are not eligible to reattempt this exam.',
        );
      } else if (response.statusCode == 404) {
        final String msg = responseData['message'] as String? ??
            'Eligibility check endpoint not found or exam not found.';
        throw Exception(msg);
      } else {
        final String errorMessage = responseData['message'] as String? ??
            responseData['error'] as String? ??
            'Failed to check exam eligibility (Status: ${response.statusCode}).';
        throw Exception(errorMessage);
      }
    } catch (e) {
      debugPrint('Error in StudentExamService.checkReattemptEligibility: $e');
      rethrow;
    }
  }
}