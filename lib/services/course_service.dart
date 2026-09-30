import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/services/auth_service.dart';

class CourseService {
  final AuthService _authService = AuthService();

  /// Fetches the authenticated student's course(s) from `/api/student/courses`.
  /// When [registeredCourseId] is provided, only the exact database identifier
  /// from the fresh student profile is returned.
  /// Fetches the authenticated student's course(s) from `/api/student/courses`.
  /// When [registeredCourseId] is provided, only the exact database identifier
  /// from the fresh student profile is returned.
  static final Map<String, Future<List<CourseModel>>> _inFlightActiveCourses = {};

  Future<List<CourseModel>> getActiveCourses({
    String? registeredCourseId,
    String? courseRef,
  }) async {
    final cacheKey = '${registeredCourseId ?? ''}|${courseRef ?? ''}';
    if (_inFlightActiveCourses.containsKey(cacheKey)) {
      debugPrint('CourseService: Deduplicating in-flight getActiveCourses: $cacheKey');
      return _inFlightActiveCourses[cacheKey]!;
    }

    final future = _getActiveCoursesInternal(
      registeredCourseId: registeredCourseId,
      courseRef: courseRef,
    );
    _inFlightActiveCourses[cacheKey] = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightActiveCourses.remove(cacheKey);
    }
  }

  Future<List<CourseModel>> _getActiveCoursesInternal({
    String? registeredCourseId,
    String? courseRef,
  }) async {
    final Uri url = Uri.parse(ApiConstants.studentCourses);
    final String resolvedCourseId = registeredCourseId?.trim() ?? '';
    final String resolvedCourseRef = courseRef?.trim() ?? '';

    final token = await _authService.getToken();
    final bool hasAuth = token != null && token.trim().isNotEmpty;

    final headers = <String, String>{
      'Accept': 'application/json',
      if (hasAuth) 'Authorization': 'Bearer $token',
    };

    debugPrint('[COURSE REQUEST]');
    debugPrint('URL: $url');
    debugPrint('Authorization present: $hasAuth');
    debugPrint('x-student-id present: ${headers.containsKey('x-student-id')}');
    debugPrint('x-user-id present: ${headers.containsKey('x-user-id')}');
    debugPrint('courseId: ${resolvedCourseId.isEmpty ? '(missing)' : resolvedCourseId}');
    debugPrint('courseRef: ${resolvedCourseRef.isEmpty ? '(missing)' : resolvedCourseRef}');

    if (!hasAuth) {
      debugPrint('CourseService.getActiveCourses: Token is missing or null. Unauthorized.');
      throw Exception('Session expired. Please log in again.');
    }

    try {
      final response = await http
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 10));

      debugPrint('[COURSE RESPONSE] Status: ${response.statusCode}');
      debugPrint('Response body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = json.decode(response.body);
        final courseMaps = _extractCourseMaps(decoded);
        debugPrint('response count: ${courseMaps.length}');

        final matchedMaps = (resolvedCourseId.isEmpty && resolvedCourseRef.isEmpty)
            ? courseMaps
            : courseMaps.where((course) {
                final matches = _courseMatchesId(course, resolvedCourseId, resolvedCourseRef);
                if (matches) {
                  debugPrint('matched course: ${_courseDocumentId(course)}');
                }
                return matches;
              }).toList();

        final List<Map<String, dynamic>> finalCourseMaps;
        if (matchedMaps.isNotEmpty) {
          finalCourseMaps = matchedMaps;
        } else if (courseMaps.length == 1) {
          finalCourseMaps = courseMaps;
        } else {
          finalCourseMaps = [];
        }

        return finalCourseMaps
            .map(CourseModel.fromJson)
            .where((course) => course.title.trim().isNotEmpty)
            .toList();
      } else if (response.statusCode == 401) {
        debugPrint('CourseService.getActiveCourses HTTP 401');
        throw Exception('Session expired. Please log in again.');
      } else if (response.statusCode == 403) {
        debugPrint('CourseService.getActiveCourses HTTP 403');
        throw Exception('Access denied while loading your course.');
      } else if (response.statusCode >= 500 && response.statusCode < 600) {
        debugPrint('CourseService.getActiveCourses HTTP ${response.statusCode}');
        throw Exception('Unable to load course. Please try again.');
      } else {
        final errorMsg = _responseMessage(
          response.body,
          'Unable to load course. Please try again.',
        );
        debugPrint('CourseService.getActiveCourses HTTP ${response.statusCode}: $errorMsg');
        throw Exception(errorMsg);
      }
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('socket') || errStr.contains('network') || errStr.contains('clientexception') || errStr.contains('timeout')) {
        throw Exception('Network connection error.');
      }
      rethrow;
    }
  }

  static List<Map<String, dynamic>> _extractCourseMaps(dynamic decoded) {
    dynamic data = decoded;
    if (decoded is Map) {
      final root = Map<String, dynamic>.from(decoded);
      data = root['data'] ?? root['courses'] ?? root['course'] ?? root;
      if (data is Map) {
        final nested = Map<String, dynamic>.from(data);
        data = nested['courses'] ?? nested['course'] ?? nested['data'] ?? nested;
      }
    }

    if (data is List) {
      return data
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    if (data is Map) return [Map<String, dynamic>.from(data)];
    return const [];
  }

  static bool _courseMatchesId(
    Map<String, dynamic> course,
    String registeredCourseId, [
    String? courseRef,
  ]) {
    final targetId = registeredCourseId.trim().toLowerCase();
    final targetRef = (courseRef ?? '').trim().toLowerCase();

    final candidateValues = [
      course['_id'],
      course['id'],
      course['courseId'],
      course['courseRef'],
      course['code'],
      course['title'],
    ].map((value) => value?.toString().trim().toLowerCase() ?? '').toList();

    if (targetId.isNotEmpty && candidateValues.contains(targetId)) {
      return true;
    }
    if (targetRef.isNotEmpty && candidateValues.contains(targetRef)) {
      return true;
    }
    return false;
  }

  static String _courseDocumentId(Map<String, dynamic> course) {
    return (course['_id'] ?? course['id'] ?? course['courseId'] ?? '(missing)')
        .toString();
  }

  static String _responseMessage(String responseBody, String fallback) {
    try {
      final decoded = json.decode(responseBody);
      if (decoded is Map) {
        final message = decoded['message'] ?? decoded['error'];
        final text = message?.toString().trim() ?? '';
        if (text.isNotEmpty) return text;
      }
    } catch (_) {
      // Keep the status-based fallback for non-JSON responses.
    }
    return fallback;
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
      Uri.parse('${ApiConstants.baseUrl}/student/courses/$cleanId/progress'),
      Uri.parse('${ApiConstants.baseUrl}/courses/$cleanId/progress'),
      Uri.parse('${ApiConstants.baseUrl}/student/progress/$cleanId'),
      Uri.parse('${ApiConstants.baseUrl}/progress/courses/$cleanId'),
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
      Uri.parse('${ApiConstants.baseUrl}/student/courses/$cleanCourseId/lessons/$cleanLessonId/progress'),
      Uri.parse('${ApiConstants.baseUrl}/v1/student/courses/$cleanCourseId/modules/$cleanModuleId/lessons/$cleanLessonId/progress'),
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

  Future<Map<String, dynamic>?> updateContentItemProgress({
    required String courseId,
    required String moduleId,
    required String lessonId,
    required String itemId,
    required String itemType,
    required bool completed,
    double? durationSeconds,
  }) async {
    final cleanCourseId = courseId.trim();
    final cleanModuleId = moduleId.trim();
    final cleanLessonId = lessonId.trim();
    final cleanItemId = itemId.trim();
    if (cleanCourseId.isEmpty ||
        cleanModuleId.isEmpty ||
        cleanLessonId.isEmpty ||
        cleanItemId.isEmpty) {
      return null;
    }

    final token = await _authService.getToken();
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final Map<String, dynamic> body = {
      'itemType': itemType,
      'completed': completed,
      if (durationSeconds != null && durationSeconds > 0) ...{
        'durationSeconds': durationSeconds.round(),
        'studyTimeSeconds': durationSeconds.round(),
        'seconds': durationSeconds.round(),
      },
    };

    debugPrint(
      '[ITEM PROGRESS REQUEST]\n'
      'courseId: $cleanCourseId\n'
      'moduleId: $cleanModuleId\n'
      'lessonId: $cleanLessonId\n'
      'itemId: $cleanItemId\n'
      'itemType: $itemType\n'
      'completed: $completed',
    );

    final candidateUrls = [
      Uri.parse(ApiConstants.studentPatchItemProgress(
          cleanCourseId, cleanModuleId, cleanLessonId, cleanItemId)),
      Uri.parse(ApiConstants.patchItemProgress(
          cleanCourseId, cleanModuleId, cleanLessonId, cleanItemId)),
      Uri.parse(
          '${ApiConstants.baseUrl}/student/courses/$cleanCourseId/modules/$cleanModuleId/lessons/$cleanLessonId/items/$cleanItemId/progress'),
      Uri.parse(
          '${ApiConstants.baseUrl}/courses/$cleanCourseId/modules/$cleanModuleId/lessons/$cleanLessonId/items/$cleanItemId/progress'),
    ];

    for (final url in candidateUrls) {
      try {
        final response = await http
            .patch(
              url,
              headers: headers,
              body: json.encode(body),
            )
            .timeout(const Duration(seconds: 10));

        debugPrint(
          '[ITEM PROGRESS RESPONSE]\n'
          'status: ${response.statusCode}\n'
          'response: ${response.body}',
        );

        if (response.statusCode == 200 || response.statusCode == 201) {
          debugPrint('Content item progress updated successfully via $url');
          try {
            final decoded = json.decode(response.body);
            if (decoded is Map<String, dynamic>) {
              return decoded;
            } else if (decoded is Map) {
              return Map<String, dynamic>.from(decoded);
            }
          } catch (_) {}
          return {'success': true};
        }
      } catch (e) {
        debugPrint('CourseService.updateContentItemProgress error for $url: $e');
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> recordStudyTime({
    required String courseId,
    required double durationSeconds,
    String? moduleId,
    String? lessonId,
    String? itemId,
    String? itemType,
  }) async {
    final cleanCourseId = courseId.trim();
    if (cleanCourseId.isEmpty || durationSeconds <= 0) return null;

    final token = await _authService.getToken();
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final Map<String, dynamic> body = {
      'durationSeconds': durationSeconds.round(),
      'studyTimeSeconds': durationSeconds.round(),
      'seconds': durationSeconds.round(),
      'duration': durationSeconds.round(),
      if (moduleId != null && moduleId.isNotEmpty) 'moduleId': moduleId,
      if (lessonId != null && lessonId.isNotEmpty) 'lessonId': lessonId,
      if (itemId != null && itemId.isNotEmpty) 'itemId': itemId,
      if (itemType != null && itemType.isNotEmpty) 'itemType': itemType,
    };

    final candidateUrls = [
      Uri.parse(ApiConstants.studentCourseStudyTime(cleanCourseId)),
      Uri.parse(ApiConstants.courseStudyTime(cleanCourseId)),
      Uri.parse('${ApiConstants.baseUrl}/student/courses/$cleanCourseId/study-time'),
      Uri.parse('${ApiConstants.baseUrl}/courses/$cleanCourseId/study-time'),
    ];

    for (final url in candidateUrls) {
      try {
        final response = await http
            .post(
              url,
              headers: headers,
              body: json.encode(body),
            )
            .timeout(const Duration(seconds: 10));

        debugPrint(
          '[STUDY TIME]\n'
          'durationSeconds: ${durationSeconds.round()}\n'
          'API status: ${response.statusCode}\n'
          'response: ${response.body}',
        );

        if (response.statusCode == 200 || response.statusCode == 201) {
          try {
            final decoded = json.decode(response.body);
            if (decoded is Map<String, dynamic>) {
              return decoded;
            } else if (decoded is Map) {
              return Map<String, dynamic>.from(decoded);
            }
          } catch (_) {}
          return {'success': true};
        }
      } catch (e) {
        debugPrint('CourseService.recordStudyTime error for $url: $e');
      }
    }
    return null;
  }
}
