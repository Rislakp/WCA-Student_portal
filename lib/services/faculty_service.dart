import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/faculty_model.dart';

/// Service responsible for fetching dynamic faculty data from backend.
/// Fully accessible to public/unauthenticated users (no JWT token required).
class FacultyService {
  /// GET `/api/student/faculty`
  /// Fetches faculty list dynamically without requiring JWT authentication.
  /// Uses limit=100 so all active faculty members (including newly added members) are returned.
  Future<List<Faculty>> getFacultyList({int limit = 100}) async {
    final String separator = ApiConstants.studentFaculty.contains('?') ? '&' : '?';
    final Uri url = Uri.parse('${ApiConstants.studentFaculty}${separator}limit=$limit');
    debugPrint('FacultyService.getFacultyList → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
    };

    try {
      final response = await http.get(url, headers: headers);
      debugPrint('FacultyService response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        final bool isSuccess = responseData['success'] != false;

        if (isSuccess && responseData['data'] is List) {
          final List<dynamic> dataList = responseData['data'] as List<dynamic>;
          return dataList
              .map((item) => Faculty.fromJson(item as Map<String, dynamic>))
              .toList();
        } else {
          final String errorMessage = responseData['message'] as String? ??
              'Failed to parse faculty list from response.';
          throw Exception(errorMessage);
        }
      } else {
        String errorMessage = 'Failed to fetch faculty list (Status: ${response.statusCode}).';
        if (response.body.isNotEmpty) {
          try {
            final decoded = json.decode(response.body);
            if (decoded is Map<String, dynamic>) {
              errorMessage = decoded['message'] as String? ??
                  decoded['error'] as String? ??
                  errorMessage;
            }
          } catch (_) {}
        }
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      throw Exception('Network error: Unable to connect to server ($e)');
    } catch (e) {
      debugPrint('Error in FacultyService.getFacultyList: $e');
      rethrow;
    }
  }

  /// GET `/api/student/faculty/:id`
  /// Fetches individual faculty details dynamically without requiring JWT authentication.
  Future<Faculty> getFacultyById(String id) async {
    final Uri url = Uri.parse(ApiConstants.studentFacultyById(id));
    debugPrint('FacultyService.getFacultyById → GET $url');

    final Map<String, String> headers = {
      'Content-Type': 'application/json',
    };

    try {
      final response = await http.get(url, headers: headers);
      debugPrint('FacultyService.getFacultyById response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        final bool isSuccess = responseData['success'] != false;

        if (isSuccess && responseData['data'] != null) {
          return Faculty.fromJson(responseData['data'] as Map<String, dynamic>);
        } else {
          final String errorMessage = responseData['message'] as String? ??
              'Failed to parse faculty details from response.';
          throw Exception(errorMessage);
        }
      } else {
        String errorMessage = 'Failed to fetch faculty details (Status: ${response.statusCode}).';
        if (response.body.isNotEmpty) {
          try {
            final decoded = json.decode(response.body);
            if (decoded is Map<String, dynamic>) {
              errorMessage = decoded['message'] as String? ??
                  decoded['error'] as String? ??
                  errorMessage;
            }
          } catch (_) {}
        }
        throw Exception(errorMessage);
      }
    } on http.ClientException catch (e) {
      throw Exception('Network error: Unable to connect to server ($e)');
    } catch (e) {
      debugPrint('Error in FacultyService.getFacultyById: $e');
      rethrow;
    }
  }
}

