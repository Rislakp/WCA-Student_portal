import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';
import 'package:student_frontend/services/student_exam_service.dart';

/// Service responsible for fetching student exam results from backend API.
class StudentResultService {
  StudentResultService({http.Client? client, AuthService? authService})
      : _client = client ?? AuthenticatedHttpClient.instance,
        _authService = authService ?? AuthService();

  final http.Client _client;
  final AuthService _authService;

  /// Retrieves the saved student auth token.
  Future<String?> _getToken() async {
    return await _authService.getToken();
  }

  /// Fetches exam results for the authenticated student, optionally filtered by [testType].
  ///
  /// Calls GET /api/student/results (or /api/student/results?testType=...)
  /// and applies client-side courseId filtering.
  static final Map<String, Future<List<StudentResult>>> _inFlightResults = {};

  Future<List<StudentResult>> getStudentResults({
    String? testType,
    int? page,
    int? limit,
  }) async {
    final cacheKey = testType ?? '';
    if (_inFlightResults.containsKey(cacheKey)) {
      debugPrint('StudentResultService: Deduplicating in-flight getStudentResults: $cacheKey');
      return _inFlightResults[cacheKey]!;
    }

    final future = _getStudentResultsInternal(testType: testType, page: page, limit: limit);
    _inFlightResults[cacheKey] = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightResults.remove(cacheKey);
    }
  }

  Future<List<StudentResult>> _getStudentResultsInternal({
    String? testType,
    int? page,
    int? limit,
  }) async {
    final AuthService authService = AuthService();
    final currentUser = await authService.getCurrentUser();
    if (currentUser == null) {
      throw Exception('Session expired. Please login again.');
    }

    final studentCourseIds =
        StudentExamService.getStudentCourseIdentifiers(currentUser);
    final String? token = await _getToken();

    if (token == null || token.isEmpty) {
      throw Exception('Session expired. Please login again.');
    }

    final Map<String, String> queryParams = {};
    if (testType != null && testType.trim().isNotEmpty) {
      queryParams['testType'] = testType.trim();
    }
    if (page != null) {
      queryParams['page'] = page.toString();
    }
    if (limit != null) {
      queryParams['limit'] = limit.toString();
    }
    Uri url = Uri.parse(ApiConstants.studentResults);
    if (queryParams.isNotEmpty) {
      url = url.replace(queryParameters: queryParams);
    }

    final Map<String, String> headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    try {
      final response = await _client.get(url, headers: headers);
      debugPrint('[STUDENT RESULTS DEBUG] URL: $url');
      debugPrint('[STUDENT RESULTS DEBUG] Status: ${response.statusCode}');
      debugPrint('[STUDENT RESULTS DEBUG] Response received');

      Map<String, dynamic> responseData = {};
      if (response.body.isNotEmpty) {
        try {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            responseData = decoded;
          }
        } catch (e) {
          debugPrint('StudentResultService JSON decode error: $e');
        }
      }

      if (response.statusCode == 200 || response.statusCode == 304) {
        final dynamic rawData = responseData['data'] ?? responseData['results'];
        if (rawData is List) {
          final List<StudentResult> results = rawData
              .whereType<Map<String, dynamic>>()
              .map((item) => StudentResult.fromJson(item))
              .toList();

          final filteredResults = results.where((r) {
            // Grand Mock tests are global and must not be filtered out by courseId
            if (r.isGrandMock ||
                r.exam.isGrandMock ||
                ((r.exam.courseId == null || r.exam.courseId!.trim().isEmpty) &&
                    (r.exam.courseName == null ||
                        r.exam.courseName!.trim().isEmpty) &&
                    r.exam.courseIds.isEmpty &&
                    r.exam.courseNames.isEmpty)) {
              return true;
            }
            if (studentCourseIds.isEmpty) {
              return true;
            }
            final examIds = <String>{};
            void addVal(String? val) {
              if (val != null) {
                final s = val.trim().toLowerCase();
                if (s.isNotEmpty && s != 'null' && s != '[object object]') {
                  examIds.add(s);
                }
              }
            }
            addVal(r.exam.courseId);
            addVal(r.exam.courseName);
            for (final id in r.exam.courseIds) {
              addVal(id);
            }
            for (final name in r.exam.courseNames) {
              addVal(name);
            }
            return studentCourseIds.any((sId) => examIds.contains(sId));
          }).toList();

          // Sort by createdAt descending (most recent first)
          filteredResults.sort((a, b) {
            final aCreated = a.createdAt;
            final bCreated = b.createdAt;
            if (aCreated == null && bCreated == null) return 0;
            if (aCreated == null) return 1;
            if (bCreated == null) return -1;
            return bCreated.compareTo(aCreated);
          });

          return filteredResults;
        } else {
          return [];
        }
      } else if (response.statusCode == 403) {
        debugPrint(
            'StudentResultService: /results returned HTTP 403 Forbidden. Results unavailable, returning empty list.');
        return [];
      } else if (response.statusCode == 401) {
        throw Exception('Session expired. Please login again.');
      } else if (response.statusCode >= 500) {
        throw Exception('Unable to load exam results. Please try again.');
      } else {
        final String errorMessage = responseData['message'] as String? ??
            responseData['error'] as String? ??
            'Unable to load exam results. Please try again.';
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      if (e.message.contains('Failed to fetch') ||
          e.message.contains('SocketException')) {
        throw Exception('Unable to connect to server. Please check your internet connection.');
      }
      throw Exception('Unable to connect to server. Please check your internet connection.');
    } on FormatException {
      throw Exception('Something went wrong while loading your result.');
    } catch (e) {
      debugPrint('StudentResultService.getStudentResults error: $e');
      if (e is Exception) rethrow;
      throw Exception('Something went wrong while loading your result.');
    }
  }
}
