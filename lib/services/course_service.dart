import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/services/auth_service.dart';

class CourseService {
  final AuthService _authService = AuthService();

  /// Fetches published and active courses for students from `/api/student/courses`.
  Future<List<CourseModel>> getActiveCourses() async {
    final Uri url = Uri.parse(ApiConstants.studentCourses);
    debugPrint('CourseService.getActiveCourses -> GET $url');

    try {
      final token = await _authService.getToken();
      if (token == null || token.trim().isEmpty) {
        const errorMsg = 'CourseService.getActiveCourses: Token is missing or null. Unauthorized.';
        debugPrint(errorMsg);
        return [];
      }

      final headers = {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      };

      final response = await http
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 10));

      debugPrint('CourseService.getActiveCourses status: ${response.statusCode}');
      debugPrint('CourseService.getActiveCourses body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = json.decode(response.body);
        // Parse the response JSON where data is inside response.data['data']
        final dynamic rawData = decoded is Map<String, dynamic>
            ? (decoded['data'] ?? decoded['courses'])
            : decoded;

        List<dynamic> courseList = [];
        if (rawData is List) {
          courseList = rawData;
        } else if (rawData is Map<String, dynamic>) {
          // If a single course object is returned inside data
          courseList = [rawData];
        }

        if (courseList.isNotEmpty) {
          final courses = courseList
              .whereType<Map<String, dynamic>>()
              .map(CourseModel.fromJson)
              .where((c) => c.title.trim().isNotEmpty)
              .toList();

          for (final course in courses) {
            debugPrint('[STUDENT REGISTERED COURSE] id: ${course.id}, title: ${course.title}');
          }

          return courses;
        }
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        final errorMsg = 'CourseService.getActiveCourses: Token expired or unauthorized (HTTP ${response.statusCode}): ${response.body}';
        debugPrint(errorMsg);
        throw Exception('Session expired or unauthorized. Please log in again.');
      } else {
        final errorMsg = 'CourseService.getActiveCourses failed with status ${response.statusCode}: ${response.body}';
        debugPrint(errorMsg);
      }
    } catch (e) {
      final errorMsg = 'CourseService.getActiveCourses error: $e';
      debugPrint(errorMsg);
      rethrow;
    }

    return [];
  }

  /// Fetches detailed course data including curriculum modules and lessons from `/courses/:id/learn`.
  Future<CourseModel?> getCourseById(String id) async {
    final cleanId = id.trim();
    if (cleanId.isEmpty) return null;

    UserModel? currentUser = await _authService.getCurrentUser();
    if (currentUser == null || (currentUser.registeredCourseId == null && currentUser.course == null)) {
      try {
        currentUser = await _authService.fetchUserProfile();
      } catch (_) {}
    }

    final registeredCourseId = currentUser?.registeredCourseId ?? cleanId;
    final registeredCourseName = currentUser?.registeredCourseName ?? currentUser?.name ?? "Student";

    debugPrint('[COURSE DETAIL]');
    debugPrint('registeredCourseId: $registeredCourseId');
    debugPrint('registeredCourseName: $registeredCourseName');

    final candidateUrls = [
      Uri.parse(ApiConstants.studentCourseLearn(cleanId)),
      Uri.parse(ApiConstants.courseLearn(cleanId)),
      Uri.parse(ApiConstants.directCourseLearn(cleanId)),
    ];

    final token = await _authService.getToken();
    final headers = {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    for (final url in candidateUrls) {
      try {
        debugPrint('CourseService.getCourseById -> GET $url');
        final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 12));

        debugPrint('[LEARNING API]');
        debugPrint('GET $url');
        debugPrint('status: ${response.statusCode}');

        if (response.statusCode == 200 || response.statusCode == 201) {
          final decoded = json.decode(response.body);
          debugPrint('success: ${decoded is Map ? (decoded["success"] ?? true) : true}');

          Map<String, dynamic>? courseData;
          Map<String, dynamic> progressMap = {};

          if (decoded is Map) {
            if (decoded['data'] is Map) {
              final dataMap = decoded['data'] as Map;
              if (dataMap['course'] is Map) {
                courseData = Map<String, dynamic>.from(dataMap['course']);
              } else {
                courseData = Map<String, dynamic>.from(dataMap);
              }
              if (dataMap['progress'] is Map) {
                progressMap = Map<String, dynamic>.from(dataMap['progress']);
              }
            } else if (decoded['course'] is Map) {
              courseData = Map<String, dynamic>.from(decoded['course']);
            } else {
              courseData = Map<String, dynamic>.from(decoded);
            }
            if (decoded['progress'] is Map) {
              progressMap = Map<String, dynamic>.from(decoded['progress']);
            }
          }

          if (courseData != null) {
            final courseIdVal = (courseData['_id'] ?? courseData['id'] ?? courseData['courseId'] ?? cleanId).toString();
            final courseTitleVal = (courseData['courseTitle'] ?? courseData['title'] ?? courseData['name'] ?? '').toString();

            debugPrint('[COURSE]');
            debugPrint('courseId: $courseIdVal');
            debugPrint('courseTitle: $courseTitleVal');

            final rawModules = courseData['modules'] as List? ?? [];
            final List<Map<String, dynamic>> normalizedModules = [];

            debugPrint('[MODULES]');
            debugPrint('moduleCount: ${rawModules.length}');

            for (var i = 0; i < rawModules.length; i++) {
              final mod = rawModules[i];
              if (mod is! Map) continue;
              final modMap = Map<String, dynamic>.from(mod);

              final modId = (modMap['_id'] ?? modMap['id'] ?? 'mod_$i').toString();
              final modTitle = (modMap['title'] ??
                      modMap['moduleTitle'] ??
                      modMap['moduleName'] ??
                      'Module ${i + 1}')
                  .toString();

              modMap['_id'] = modId;
              modMap['id'] = modId;
              modMap['title'] = modTitle;
              modMap['moduleTitle'] = modTitle;
              modMap['moduleName'] = modTitle;

              final rawLessons = modMap['lessons'] as List? ?? [];
              final List<Map<String, dynamic>> normalizedLessons = [];

              debugPrint('moduleId: $modId');
              debugPrint('moduleTitle: $modTitle');
              debugPrint('lessonCount: ${rawLessons.length}');

              for (var j = 0; j < rawLessons.length; j++) {
                final les = rawLessons[j];
                if (les is! Map) continue;
                final lesMap = Map<String, dynamic>.from(les);

                final lesId = (lesMap['_id'] ?? lesMap['id'] ?? 'les_${i}_$j').toString();
                final lesTitle = (lesMap['title'] ??
                        lesMap['lessonTitle'] ??
                        lesMap['name'] ??
                        'Lesson ${j + 1}')
                    .toString();

                lesMap['_id'] = lesId;
                lesMap['id'] = lesId;
                lesMap['title'] = lesTitle;
                lesMap['lessonTitle'] = lesTitle;

                final videoUrlVal = (lesMap['videoUrl'] ?? '').toString();
                final pdfNotes = lesMap['pdfNotes'] as List? ?? [];

                debugPrint('lessonId: $lesId');
                debugPrint('lessonTitle: $lesTitle');
                debugPrint('videoUrl: $videoUrlVal');
                debugPrint('pdfCount: ${pdfNotes.length}');

                // Attach progress from progressMap if available
                if (progressMap.containsKey(lesId)) {
                  final p = progressMap[lesId];
                  if (p is Map) {
                    final existingProgress = lesMap['progress'] is Map
                        ? Map<String, dynamic>.from(lesMap['progress'])
                        : <String, dynamic>{};
                    p.forEach((k, v) => existingProgress[k.toString()] = v);
                    lesMap['progress'] = existingProgress;
                  }
                }

                normalizedLessons.add(lesMap);
              }

              modMap['lessons'] = normalizedLessons;
              normalizedModules.add(modMap);
            }

            debugPrint('[PROGRESS]');
            debugPrint('progress records: $progressMap');

            courseData['modules'] = normalizedModules;
            courseData['title'] = courseTitleVal.isNotEmpty ? courseTitleVal : (courseData['title'] ?? '');
            courseData['id'] = courseIdVal;
            courseData['isEnrolled'] = true;

            return CourseModel.fromJson(courseData);
          }
        } else if (response.statusCode == 404) {
          // Fall through to next candidate URL
          continue;
        } else if (response.statusCode == 401 || response.statusCode == 403) {
          throw Exception('Access denied: You are not authorized to access this course content.');
        }
      } catch (e) {
        debugPrint('CourseService.getCourseById request error for $url: $e');
        if (url == candidateUrls.last) rethrow;
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> getCourseProgress(String courseId) async {
    final cleanId = courseId.trim();
    if (cleanId.isEmpty) return null;

    final token = await _authService.getToken();
    final headers = {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final candidateUrls = [
      Uri.parse(ApiConstants.studentCourseProgress(cleanId)),
      Uri.parse(ApiConstants.courseProgress(cleanId)),
    ];

    for (final url in candidateUrls) {
      try {
        final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 10));
        if (response.statusCode == 200 || response.statusCode == 201) {
          final decoded = json.decode(response.body);
          if (decoded is Map<String, dynamic>) {
            return decoded;
          } else if (decoded is Map) {
            return Map<String, dynamic>.from(decoded);
          }
        }
      } catch (e) {
        debugPrint('CourseService.getCourseProgress error for $url: $e');
      }
    }
    return null;
  }

  Future<bool> updateLessonProgress({
    required String courseId,
    required String moduleId,
    required String lessonId,
    double? videoProgress,
    double? videoDuration,
    bool? videoWatched,
    bool? pdfDownloaded,
  }) async {
    final cleanCourseId = courseId.trim();
    final cleanModuleId = moduleId.trim();
    final cleanLessonId = lessonId.trim();
    if (cleanCourseId.isEmpty || cleanModuleId.isEmpty || cleanLessonId.isEmpty) return false;

    final token = await _authService.getToken();
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final Map<String, dynamic> body = {};
    if (videoProgress != null) body['videoProgress'] = videoProgress;
    if (videoDuration != null) body['videoDuration'] = videoDuration;
    if (videoWatched != null) body['videoWatched'] = videoWatched;
    if (pdfDownloaded != null) body['pdfDownloaded'] = pdfDownloaded;

    final candidateUrls = [
      Uri.parse(ApiConstants.studentPatchLessonProgress(cleanCourseId, cleanModuleId, cleanLessonId)),
      Uri.parse(ApiConstants.patchLessonProgress(cleanCourseId, cleanModuleId, cleanLessonId)),
    ];

    for (final url in candidateUrls) {
      try {
        final response = await http.patch(
          url,
          headers: headers,
          body: json.encode(body),
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200 || response.statusCode == 201) {
          debugPrint('Lesson progress updated successfully via $url');
          return true;
        }
      } catch (e) {
        debugPrint('CourseService.updateLessonProgress error for $url: $e');
      }
    }
    return false;
  }
}
