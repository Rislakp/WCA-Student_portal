import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/pages/live_classes/models/live_class_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';

class StudentRecordingService {
  StudentRecordingService({http.Client? client, AuthService? authService})
      : _client = client ?? AuthenticatedHttpClient.instance,
        _authService = authService ?? AuthService();

  final http.Client _client;
  final AuthService _authService;

  Future<List<LiveClassModel>> getCourseRecordings() async {
    final user = await _authService.getCurrentUser();
    final registeredCourseId = user?.registeredCourseId;
    if (registeredCourseId == null || registeredCourseId.isEmpty) {
      throw Exception('Your registered course could not be loaded.');
    }

    final token = await _authService.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Session expired. Please login again.');
    }

    final headers = {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };

    for (final endpoint in [
      ApiConstants.recordings,
      ApiConstants.liveRecords
    ]) {
      try {
        final response = await _client.get(Uri.parse(endpoint), headers: headers);
        if (response.statusCode == 404) continue;
        if (response.statusCode != 200) {
          throw Exception('Unable to load live classes.');
        }

        final decoded = json.decode(response.body);
        final rawItems = _extractList(decoded);
        if (rawItems == null) return [];

        return rawItems
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where((item) {
              final courseId = _courseId(item);
              return courseId != null &&
                  courseId.trim().toLowerCase() == registeredCourseId;
            })
            .map(_toLiveClass)
            .toList();
      } catch (error) {
        debugPrint('StudentRecordingService error for $endpoint: $error');
      }
    }

    return [];
  }

  static List<dynamic>? _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is! Map) return null;
    for (final key in [
      'data',
      'recordings',
      'liveClasses',
      'items',
      'results'
    ]) {
      final value = decoded[key];
      if (value is List) return value;
      if (value is Map) {
        final nested = _extractList(value);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  static String? _courseId(Map<String, dynamic> item) {
    final direct = item['courseId'] ?? item['course_id'];
    if (direct != null && direct.toString().trim().isNotEmpty) {
      return direct.toString().trim().toLowerCase();
    }
    final course = item['course'];
    if (course is Map) {
      final nested = course['courseId'] ??
          course['course_id'] ??
          course['_id'] ??
          course['id'];
      if (nested != null && nested.toString().trim().isNotEmpty) {
        return nested.toString().trim().toLowerCase();
      }
    }
    return null;
  }

  static LiveClassModel _toLiveClass(Map<String, dynamic> item) {
    final rawStart = item['startTime'] ?? item['scheduledAt'] ?? item['date'];
    final startTime =
        DateTime.tryParse(rawStart?.toString() ?? '') ?? DateTime.now();
    final title = (item['title'] ?? item['name'] ?? 'Live Class').toString();
    final faculty = (item['facultyName'] ??
            item['instructor'] ??
            item['faculty'] ??
            'Faculty')
        .toString();

    return LiveClassModel(
      title: title,
      facultyName: faculty,
      startTime: startTime,
      dayLabel: '${startTime.day}/${startTime.month}/${startTime.year}',
      courseId: _courseId(item),
    );
  }
}
