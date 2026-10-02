import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/student_result_service.dart';

/// Service dedicated to fetching and managing Grand Mock tests.
///
/// Grand Mock tests are global, curriculum-wide medical entrance simulations
/// that are accessible to all students independently without requiring enrollment
/// in any specific course or matching a `courseId`.
class GrandMockService {
  static const String _authBoxName = 'authBox';

  /// Retrieves the JWT token, checking Hive first then SharedPreferences.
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
      debugPrint('GrandMockService: Hive token read failed: $e');
    }

    // Fallback to SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token');
  }

  /// Fetches all Grand Mock tests exclusively from the global grand mock endpoint.
  ///
  /// Calls `GET ApiConstants.grandMock` (`/api/exams/grand-mock`) directly.
  /// Does NOT pass or check any `registeredCourseId`.
  Future<List<StudentExamModel>> getGrandMockTests({String? token}) async {
    final String? authToken = token ?? await _getAuthToken();

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      if (authToken != null && authToken.trim().isNotEmpty)
        'Authorization': 'Bearer $authToken',
    };

    final Uri globalUrl = Uri.parse(ApiConstants.grandMock);
    debugPrint('\n[GRAND MOCK SERVICE]');
    debugPrint('Exclusive Endpoint: $globalUrl');

    try {
      final response = await http
          .get(globalUrl, headers: headers)
          .timeout(const Duration(seconds: 15));

      debugPrint('Global Grand Mock HTTP status: ${response.statusCode}');
      debugPrint('Global Grand Mock HTTP body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final List<StudentExamModel> exams = _parseExamList(response.body);

        // Cross-check with student results to ensure all attempted Grand Mocks reflect Completed
        List<StudentResult> studentResults = [];
        try {
          studentResults = await StudentResultService().getStudentResults();
        } catch (e) {
          debugPrint('GrandMockService: Could not fetch student results for cross-check: $e');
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

        // Academic student: Exclude Unani exams from Academic Grand Mock list
        final currentUser = await AuthService().fetchUserProfile() ??
            await AuthService().getCurrentUser();
        final bool isUnani = currentUser?.isUnaniStudent ?? false;

        List<StudentExamModel> filteredExams = enrichedExams;
        if (!isUnani) {
          filteredExams = filteredExams.where((exam) => !exam.isUnaniExam).toList();
        }

        debugPrint('Fetched ${filteredExams.length} grand mock tests from global endpoint.');
        return filteredExams;
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw Exception('Session expired or unauthorized. Please log in again.');
      }

      throw Exception(
        'Failed to load Grand Mock tests (Status: ${response.statusCode}).',
      );
    } catch (e) {
      debugPrint('Error fetching exclusively from global grand mock endpoint: $e');
      rethrow;
    }
  }

  /// Safely parses the exam list from JSON body supporting multiple response shapes:
  /// - `{ "success": true, "data": [ ... ] }`
  /// - `{ "data": { "exams": [ ... ] } }`
  /// - `{ "exams": [ ... ] }`
  /// - `[ ... ]`
  List<StudentExamModel> _parseExamList(String responseBody) {
    if (responseBody.trim().isEmpty) return [];

    try {
      final decoded = json.decode(responseBody);
      List<dynamic> rawList = [];

      if (decoded is List) {
        rawList = decoded;
      } else if (decoded is Map<String, dynamic>) {
        final dynamic rawData = decoded['data'] ?? decoded['exams'];
        if (rawData is List) {
          rawList = rawData;
        } else if (rawData is Map<String, dynamic>) {
          if (rawData['exams'] is List) {
            rawList = rawData['exams'] as List;
          } else if (rawData['data'] is List) {
            rawList = rawData['data'] as List;
          } else {
            rawList = [rawData];
          }
        }
      } else if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        final dynamic rawData = map['data'] ?? map['exams'];
        if (rawData is List) {
          rawList = rawData;
        }
      }

      final List<StudentExamModel> results = [];
      for (final item in rawList) {
        if (item is! Map) continue;
        try {
          final Map<String, dynamic> itemMap = Map<String, dynamic>.from(item);
          // Ensure testType is set to 'grand_mock' if not explicitly set
          if (itemMap['testType'] == null && itemMap['type'] == null) {
            itemMap['testType'] = 'grand_mock';
          }
          results.add(StudentExamModel.fromJson(itemMap));
        } catch (e) {
          debugPrint('GrandMockService: Error parsing exam entry: $e');
        }
      }

      return results;
    } catch (e) {
      debugPrint('GrandMockService: JSON parsing error: $e');
      return [];
    }
  }
}
