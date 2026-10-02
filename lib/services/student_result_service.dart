import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';

/// Service responsible for fetching student exam results from backend API.
class StudentResultService {
  static const String _authBoxName = 'authBox';
  static const String _authTokenKey = 'auth_token';

  /// Helper to get or open Hive [authBox].
  Future<Box> _getAuthBox() async {
    if (Hive.isBoxOpen(_authBoxName)) {
      return Hive.box(_authBoxName);
    } else {
      return await Hive.openBox(_authBoxName);
    }
  }

  /// Retrieves the saved student auth token from Hive (or SharedPreferences).
  Future<String?> _getToken() async {
    try {
      final Box authBox = await _getAuthBox();
      final String? token = authBox.get('token');
      if (token != null && token.trim().isNotEmpty) {
        return token.trim();
      }

      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_authTokenKey)?.trim();
    } catch (e) {
      debugPrint('StudentResultService._getToken error: $e');
      return null;
    }
  }

  /// Fetches exam results for the authenticated student, optionally filtered by [testType].
  ///
  /// Calls GET /api/student/results (or /api/student/results?testType=...)
  /// and applies client-side courseId filtering.
  static final Map<String, Future<List<StudentResult>>> _inFlightResults = {};

  Future<List<StudentResult>> getStudentResults({String? testType}) async {
    final cacheKey = testType ?? '';
    if (_inFlightResults.containsKey(cacheKey)) {
      debugPrint('StudentResultService: Deduplicating in-flight getStudentResults: $cacheKey');
      return _inFlightResults[cacheKey]!;
    }

    final future = _getStudentResultsInternal(testType: testType);
    _inFlightResults[cacheKey] = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightResults.remove(cacheKey);
    }
  }

  Future<List<StudentResult>> _getStudentResultsInternal({String? testType}) async {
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

    Uri url = Uri.parse(ApiConstants.studentResults);
    if (testType != null && testType.trim().isNotEmpty) {
      url = url.replace(queryParameters: {'testType': testType.trim()});
    }

    final Map<String, String> headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    try {
      final response = await http.get(url, headers: headers);
      debugPrint('[STUDENT RESULTS DEBUG] URL: $url');
      debugPrint('[STUDENT RESULTS DEBUG] Status: ${response.statusCode}');
      debugPrint('[STUDENT RESULTS DEBUG] Body: ${response.body}');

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
                        r.exam.courseName!.trim().isEmpty))) {
              return true;
            }
            if (studentCourseIds.isEmpty) {
              return true;
            }
            final examCourseId = r.exam.courseId?.trim().toLowerCase();
            final examCourseName = r.exam.courseName?.trim().toLowerCase();
            return (examCourseId != null &&
                    studentCourseIds.contains(examCourseId)) ||
                (examCourseName != null &&
                    studentCourseIds.contains(examCourseName));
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
