import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/core/utils/network_diagnostics.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';

class CourseService {
  CourseService({http.Client? client, AuthService? authService})
      : _client = client ?? AuthenticatedHttpClient.instance,
        _authService = authService ?? AuthService();

  final http.Client _client;
  final AuthService _authService;

  /// Fetches the complete authenticated enrollment list from `/api/student/courses`.
  /// This endpoint is already scoped to the student; never narrow it to the
  /// legacy single-course profile field.
  /// Default timeout for curriculum loading that accommodates Render cold starts
  /// and complex course module queries without prematurely failing.
  static const Duration curriculumRequestTimeout = Duration(seconds: 35);

  static final Map<String, Future<List<CourseModel>>> _inFlightActiveCourses =
      {};
  static final Map<String, Future<CourseModel?>> _inFlightCourseById = {};

  @visibleForTesting
  static void clearInFlightCourseById() => _inFlightCourseById.clear();

  @visibleForTesting
  static Map<String, dynamic>? extractCoursePayload(dynamic decoded) {
    if (decoded is! Map) return null;
    final root = Map<String, dynamic>.from(decoded);
    dynamic payload = root['data'] ?? root;
    if (payload is! Map) return null;

    final payloadMap = Map<String, dynamic>.from(payload);
    final course = payloadMap['course'] ?? root['course'];
    if (course is Map) {
      final rootFields = Map<String, dynamic>.from(root)
        ..remove('data')
        ..remove('course');
      final payloadFields = Map<String, dynamic>.from(payloadMap)
        ..remove('course');
      return <String, dynamic>{
        ...rootFields,
        ...Map<String, dynamic>.from(course),
        ...payloadFields,
      };
    }
    return payloadMap;
  }

  static List<dynamic> _asList(dynamic value) =>
      value is List ? value : const [];

  static Map<String, dynamic> _normalizeMediaItem(dynamic value) {
    if (value is! Map) {
      final reference = value?.toString().trim() ?? '';
      return {'url': reference};
    }
    final item = Map<String, dynamic>.from(value);
    final nested = item['media'] is Map
        ? Map<String, dynamic>.from(item['media'] as Map)
        : item['videoMedia'] is Map
            ? Map<String, dynamic>.from(item['videoMedia'] as Map)
            : item['documentMedia'] is Map
                ? Map<String, dynamic>.from(item['documentMedia'] as Map)
                : const <String, dynamic>{};
    final s3Key = (item['s3Key'] ?? nested['s3Key'] ?? nested['key'] ?? '')
        .toString()
        .trim();
    final reference = (item['url'] ??
            item['secure_url'] ??
            item['secureUrl'] ??
            item['fileUrl'] ??
            item['pdfUrl'] ??
            item['mediaUrl'] ??
            item['path'] ??
            nested['url'] ??
            nested['secure_url'] ??
            nested['secureUrl'] ??
            nested['mediaUrl'] ??
            nested['path'] ??
            s3Key)
        .toString()
        .trim();

    String resolvedS3Key = s3Key;
    String? resolvedStorageProvider =
        (item['storageProvider'] ?? nested['storageProvider'])?.toString();

    if (resolvedS3Key.isEmpty && reference.isNotEmpty) {
      final cleanRef = reference.replaceFirst(RegExp(r'^/+'), '');
      const s3Prefixes = [
        'hls/',
        'videos/',
        'images/',
        'pdfs/',
        'documents/',
        'attachments/',
        'live_records/',
        'reviews/',
        'unani_ranks/',
        'grand_mock_questions/',
      ];
      if (s3Prefixes.any(cleanRef.startsWith)) {
        resolvedS3Key = cleanRef;
        resolvedStorageProvider ??= 's3';
      } else {
        final uri = Uri.tryParse(reference);
        if (uri != null &&
            uri.host.toLowerCase().endsWith('.amazonaws.com')) {
          final segments = uri.pathSegments;
          final prefixIndex = segments.indexWhere(
            (segment) =>
                s3Prefixes.any((prefix) => prefix.startsWith('$segment/')),
          );
          if (prefixIndex >= 0 && prefixIndex < segments.length) {
            resolvedS3Key = segments.skip(prefixIndex).join('/');
            resolvedStorageProvider ??= 's3';
          }
        }
      }
    }

    final hlsMasterUrl = (item['hlsMasterUrl'] ??
            item['hlsPlaybackUrl'] ??
            nested['hlsMasterUrl'] ??
            nested['hlsPlaybackUrl'])
        ?.toString()
        .trim();
    final hlsConversionStatus = (item['hlsConversionStatus'] ??
            nested['hlsConversionStatus'])
        ?.toString()
        .trim();
    final playbackType = (item['playbackType'] ?? nested['playbackType'])
        ?.toString()
        .trim();

    return {
      ...item,
      if (reference.isNotEmpty) 'url': reference,
      if (resolvedS3Key.isNotEmpty) 's3Key': resolvedS3Key,
      if (resolvedStorageProvider != null)
        'storageProvider': resolvedStorageProvider,
      if (hlsMasterUrl != null && hlsMasterUrl.isNotEmpty) 'hlsMasterUrl': hlsMasterUrl,
      if (hlsConversionStatus != null && hlsConversionStatus.isNotEmpty) 'hlsConversionStatus': hlsConversionStatus,
      if (playbackType != null && playbackType.isNotEmpty) 'playbackType': playbackType,
    };
  }

  static bool _isMeetingUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase().trim();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return false;
    }
    const meetingDomains = [
      'meet.google.com',
      'tel.meet',
      'meet.google',
      'zoom.us',
      'teams.microsoft.com',
      'teams.live.com',
      'meet.jit.si',
      'whereby.com',
      'webex.com',
      'gotomeeting.com',
      'bluejeans.com',
      'skype.com',
    ];
    return meetingDomains.any((d) => lower.contains(d));
  }

  @visibleForTesting
  static Map<String, dynamic> normalizeLessonMedia(Map<String, dynamic> lesson) =>
      _normalizeLessonMedia(lesson);

  static Map<String, dynamic> _normalizeLessonMedia(
    Map<String, dynamic> lesson,
  ) {
    final normalized = Map<String, dynamic>.from(lesson);
    final lessonStorageProvider = normalized['storageProvider'];

    final rawMeetingUrl = (normalized['meetingUrl'] ??
            normalized['liveLink'] ??
            normalized['meetingLink'] ??
            normalized['zoomLink'] ??
            normalized['googleMeetLink'] ??
            normalized['liveUrl'] ??
            '')
        .toString()
        .trim();
    final meetingUrl = _isMeetingUrl(rawMeetingUrl) ? rawMeetingUrl : '';
    if (meetingUrl.isNotEmpty &&
        (normalized['meetingUrl'] == null ||
            normalized['meetingUrl'].toString().trim().isEmpty)) {
      normalized['meetingUrl'] = meetingUrl;
    }

    List<Map<String, dynamic>> normalizedList(
      dynamic source, {
      bool isVideo = false,
      bool isDocument = false,
    }) =>
        _asList(source)
            .map(_normalizeMediaItem)
            .map((item) => {
                  ...item,
                  if (item['storageProvider'] == null &&
                      lessonStorageProvider != null)
                    'storageProvider': lessonStorageProvider,
                })
            .where((item) {
          final url = (item['url'] ?? '').toString().trim();
          final s3Key = (item['s3Key'] ?? '').toString().trim();
          if (url.isEmpty && s3Key.isEmpty) return false;
          if (isVideo || isDocument) {
            if (_isMeetingUrl(url) ||
                (meetingUrl.isNotEmpty && url == meetingUrl)) {
              return false;
            }
          }
          return true;
        }).toList();

    final videoKeys = [
      'videoParts',
      'videos',
      'videoList',
      'subVideos',
      'recordedVideos',
      'videoFiles',
    ];
    for (final key in videoKeys) {
      if (normalized[key] is List) {
        normalized[key] = normalizedList(normalized[key], isVideo: true);
      }
    }
    final documentKeys = [
      'pdfNotes',
      'pdfFiles',
      'pdfAttachments',
      'pdfs',
      'notes',
      'studyNotes',
      'studyDocuments',
      'studyMaterials',
      'attachments',
      'assignmentFiles',
      'assignments',
      'worksheets',
      'taskWorksheets',
      'tasks',
      'materials',
      'resources',
      'files',
      'resourceFiles',
      'documents',
    ];
    for (final key in documentKeys) {
      if (normalized[key] is List) {
        normalized[key] = normalizedList(normalized[key], isDocument: true);
      }
    }

    final contentItems = normalizedList(normalized['contentItems']);
    if (contentItems.isNotEmpty) {
      final videos = normalizedList(normalized['videoParts'], isVideo: true);
      final documents =
          normalizedList(normalized['studyMaterials'], isDocument: true);
      final attachments =
          normalizedList(normalized['attachments'], isDocument: true);
      for (final item in contentItems) {
        final url = (item['url'] ?? '').toString().toLowerCase();
        if (_isMeetingUrl(url) ||
            (meetingUrl.isNotEmpty && url == meetingUrl.toLowerCase())) {
          continue;
        }
        final type = (item['mediaType'] ??
                item['resourceType'] ??
                item['resource_type'] ??
                item['type'] ??
                item['fileType'] ??
                item['mimeType'] ??
                '')
            .toString()
            .toLowerCase();
        if (type.contains('video') ||
            type.contains('lecture') ||
            url.endsWith('.mp4') ||
            url.endsWith('.m4v') ||
            url.endsWith('.webm') ||
            url.endsWith('.mov')) {
          videos.add(item);
        } else if (type.contains('pdf') ||
            type.contains('document') ||
            type.contains('study') ||
            url.endsWith('.pdf')) {
          documents.add(item);
        } else {
          attachments.add(item);
        }
      }
      if (videos.isNotEmpty) normalized['videoParts'] = videos;
      if (documents.isNotEmpty) normalized['studyMaterials'] = documents;
      if (attachments.isNotEmpty) normalized['attachments'] = attachments;
    }

    final pdfUrlStr = (normalized['pdfUrl'] ?? '').toString().trim();
    if (pdfUrlStr.isNotEmpty &&
        (_isMeetingUrl(pdfUrlStr) ||
            (meetingUrl.isNotEmpty && pdfUrlStr == meetingUrl))) {
      normalized.remove('pdfUrl');
    }
    final docUrlStr = (normalized['documentUrl'] ?? '').toString().trim();
    if (docUrlStr.isNotEmpty &&
        (_isMeetingUrl(docUrlStr) ||
            (meetingUrl.isNotEmpty && docUrlStr == meetingUrl))) {
      normalized.remove('documentUrl');
    }

    for (final key in ['videoMedia', 'documentMedia']) {
      final source = normalized[key];
      if (source == null) continue;
      final items = source is List
          ? normalizedList(source)
          : [_normalizeMediaItem(source)];
      if (key == 'videoMedia' && normalized['videoParts'] == null) {
        normalized['videoParts'] = items;
      } else if (key == 'documentMedia' &&
          normalized['studyMaterials'] == null) {
        normalized['studyMaterials'] = items;
      }
    }

    if (normalized['videoParts'] == null && normalized['video'] != null) {
      final source = normalized['video'];
      normalized['videoParts'] = source is List
          ? normalizedList(source)
          : [_normalizeMediaItem(source)];
    }
    if (normalized['pdfNotes'] == null && normalized['pdfs'] is List) {
      normalized['pdfNotes'] = normalizedList(normalized['pdfs']);
    }

    final directMedia = normalized['mediaUrlOrPath'] ??
        normalized['mediaUrl'] ??
        normalized['videoUrl'] ??
        normalized['fileUrl'] ??
        normalized['pdfUrl'] ??
        normalized['media'];
    if (directMedia is Map) {
      final item = _normalizeMediaItem(directMedia);
      for (final key in [
        'mediaUrlOrPath',
        'mediaUrl',
        'videoUrl',
        'fileUrl',
        'pdfUrl'
      ]) {
        if (normalized[key] == directMedia) normalized[key] = item['url'] ?? '';
      }
      if (item['s3Key'] != null) normalized['s3Key'] = item['s3Key'];
      if (item['storageProvider'] != null) {
        normalized['storageProvider'] = item['storageProvider'];
      }
      for (final key in [
        'hlsUrl',
        'hls_url',
        'hlsMasterUrl',
        'hls_master_url',
        'hlsMasterPlaylistUrl',
        'hlsPlaybackUrl',
        'hls_playback_url',
        'playbackType',
        'playback_type',
        'hlsS3Key',
        'hls_s3_key',
        'hlsConversionStatus',
        'hls_conversion_status',
        'hlsStorageProvider',
        'm4vUrl',
        'iosM4vUrl',
        'iosVideoUrl',
        'm4vS3Key',
        'm4vConversionStatus',
        'm4vStorageProvider',
      ]) {
        if (item[key] != null) normalized[key] = item[key];
      }
      final mediaType = (normalized['mediaType'] ?? normalized['type'] ?? '')
          .toString()
          .toLowerCase();
      if (mediaType.contains('video') || mediaType.contains('lecture')) {
        normalized['videoParts'] ??= [item];
      } else if (mediaType.contains('pdf') || mediaType.contains('document')) {
        normalized['studyMaterials'] ??= [item];
      }
    } else if (normalized['s3Key'] != null &&
        normalized['videoUrl'] == null &&
        normalized['mediaUrlOrPath'] == null) {
      final mediaType = (normalized['mediaType'] ?? normalized['type'] ?? '')
          .toString()
          .toLowerCase();
      if (mediaType.contains('video') || mediaType.contains('lecture')) {
        normalized['videoUrl'] = normalized['s3Key'];
      } else if (mediaType.contains('pdf') || mediaType.contains('document')) {
        normalized['pdfUrl'] = normalized['s3Key'];
      }
    }
    return normalized;
  }

  Future<List<CourseModel>> getActiveCourses() async {
    final token = await _authService.getToken();
    final cacheKey = token?.hashCode.toString() ?? 'unauthenticated';
    if (_inFlightActiveCourses.containsKey(cacheKey)) {
      debugPrint(
          'CourseService: Deduplicating in-flight getActiveCourses: $cacheKey');
      return _inFlightActiveCourses[cacheKey]!;
    }

    final future = NetworkDiagnostics.retryWithBackoff(
      () => _getActiveCoursesInternal(token: token),
      maxRetries: 1,
      operationName: 'CourseService.getActiveCourses',
    );
    _inFlightActiveCourses[cacheKey] = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightActiveCourses.remove(cacheKey);
    }
  }

  Future<List<CourseModel>> _getActiveCoursesInternal({String? token}) async {
    final Uri url = Uri.parse(ApiConstants.studentCourses);

    final bool hasAuth = token != null && token.trim().isNotEmpty;

    final headers = <String, String>{
      'Accept': 'application/json',
      if (hasAuth) 'Authorization': 'Bearer $token',
    };

    NetworkDiagnostics.logRequestStart(method: 'GET', url: url);

    if (!hasAuth) {
      debugPrint(
          'CourseService.getActiveCourses: Token is missing or null. Unauthorized.');
      throw const SessionExpiredException('Session expired. Please log in again.');
    }

    final stopwatch = Stopwatch()..start();
    try {
      final response = await _client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 30));
      stopwatch.stop();

      NetworkDiagnostics.logRequestSuccess(
        method: 'GET',
        url: url,
        statusCode: response.statusCode,
        duration: stopwatch.elapsed,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = json.decode(response.body);
        final courseMaps = _extractCourseMaps(decoded);
        final courses = courseMaps
            .map(CourseModel.fromJson)
            .where((course) => course.title.trim().isNotEmpty)
            .toList();
        debugPrint('[COURSE DEBUG] Student courses count: ${courses.length}');
        debugPrint(
            '[COURSE DEBUG] Student courses: ${courses.map((c) => '${c.canonicalCourseId}/${c.title}').toList()}');
        return courses;
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        final removed = AuthService.parseAccountRemovedError(
          response.statusCode,
          response.body,
        );
        if (removed != null) {
          await _authService.handleAccountRemoved(message: removed.message);
          throw removed;
        }
        if (response.statusCode == 401) {
          debugPrint('CourseService.getActiveCourses HTTP 401');
          throw const SessionExpiredException('Session expired. Please log in again.');
        }
        debugPrint('CourseService.getActiveCourses HTTP 403');
        throw Exception('Access denied while loading your course.');
      } else if (response.statusCode >= 500 && response.statusCode < 600) {
        debugPrint(
            'CourseService.getActiveCourses HTTP ${response.statusCode}');
        throw Exception('Server error (HTTP ${response.statusCode}). Please try again.');
      } else {
        final errorMsg = _responseMessage(
          response.body,
          'Unable to load course. Please try again.',
        );
        debugPrint(
            'CourseService.getActiveCourses HTTP ${response.statusCode}: $errorMsg');
        throw Exception(errorMsg);
      }
    } catch (e) {
      if (stopwatch.isRunning) stopwatch.stop();
      NetworkDiagnostics.logRequestError(
        method: 'GET',
        url: url,
        duration: stopwatch.elapsed,
        error: e,
      );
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
        data =
            nested['courses'] ?? nested['course'] ?? nested['data'] ?? nested;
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

    final token = await _authService.getToken();
    final cacheKey = '$cleanId|${token?.hashCode ?? 'unauth'}';
    if (_inFlightCourseById.containsKey(cacheKey)) {
      debugPrint(
          'CourseService: Deduplicating in-flight getCourseById: $cacheKey');
      return _inFlightCourseById[cacheKey]!;
    }

    final future = _getCourseByIdInternal(
      primaryId: cleanId,
      token: token,
    );
    _inFlightCourseById[cacheKey] = future;
    try {
      final res = await future;
      return res;
    } finally {
      _inFlightCourseById.remove(cacheKey);
    }
  }

  Future<CourseModel?> _getCourseByIdInternal({
    required String primaryId,
    String? token,
  }) async {
    UserModel? currentUser = await _authService.getCurrentUser();

    final registeredCourseId = currentUser?.registeredCourseId ?? primaryId;
    final registeredCourseName =
        currentUser?.registeredCourseName ?? currentUser?.name ?? "Student";

    debugPrint('[COURSE DETAIL]');
    debugPrint('registeredCourseId: $registeredCourseId');
    debugPrint('registeredCourseName: $registeredCourseName');

    final candidateUrls = [
      Uri.parse(ApiConstants.studentCourseLearn(primaryId)),
      Uri.parse(ApiConstants.courseLearn(primaryId)),
      Uri.parse(ApiConstants.directCourseLearn(primaryId)),
    ];

    final headers = {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    Object? lastError;

    for (var i = 0; i < candidateUrls.length; i++) {
      final url = candidateUrls[i];
      final isLastCandidate = i == candidateUrls.length - 1;

      try {
        debugPrint('CourseService.getCourseById -> GET $url');
        final response = await _client
            .get(url, headers: headers)
            .timeout(curriculumRequestTimeout);

        debugPrint('[LEARNING API]');
        debugPrint('GET $url');
        debugPrint('status: ${response.statusCode}');

        if (response.statusCode == 200 || response.statusCode == 201) {
          final decoded = json.decode(response.body);
          debugPrint(
              'success: ${decoded is Map ? (decoded["success"] ?? true) : true}');
          if (decoded is Map && decoded['success'] == false) {
            throw Exception(
              _responseMessage(
                  response.body, 'Unable to load course curriculum.'),
            );
          }

          Map<String, dynamic>? courseData = extractCoursePayload(decoded);
          Map<String, dynamic> progressMap = {};

          if (decoded is Map) {
            final dataMap = decoded['data'];
            if (dataMap is Map && dataMap['progress'] is Map) {
              progressMap = Map<String, dynamic>.from(dataMap['progress']);
            }
            if (decoded['progress'] is Map) {
              progressMap = Map<String, dynamic>.from(decoded['progress']);
            }
            if (courseData != null && courseData['curriculum'] is Map) {
              final curriculum = Map<String, dynamic>.from(
                courseData['curriculum'] as Map,
              );
              courseData = {...curriculum, ...courseData};
            }
            if (courseData != null && courseData['modules'] == null) {
              courseData['modules'] = courseData['courseModules'];
            }
            if (courseData != null && courseData['modules'] == null) {
              final curriculum = decoded['curriculum'];
              if (curriculum is Map) {
                courseData['modules'] = curriculum['modules'];
              }
            }
            if (dataMap is Map && courseData != null) {
              courseData['totalDurationMinutes'] ??=
                  dataMap['totalDurationMinutes'] ??
                      dataMap['total_duration_minutes'] ??
                      dataMap['durationMinutes'];
            }
            if (courseData != null) {
              courseData['totalDurationMinutes'] ??=
                  decoded['totalDurationMinutes'] ??
                      decoded['total_duration_minutes'] ??
                      decoded['durationMinutes'];
            }
          }

          if (courseData != null) {
            final courseIdVal = (courseData['_id'] ??
                    courseData['id'] ??
                    courseData['courseId'] ??
                    primaryId)
                .toString();
            final courseTitleVal = (courseData['courseTitle'] ??
                    courseData['title'] ??
                    courseData['name'] ??
                    '')
                .toString();

            debugPrint('[COURSE]');
            debugPrint('courseId: $courseIdVal');
            debugPrint('courseTitle: $courseTitleVal');

            final rawModules = _asList(courseData['modules']);
            final List<Map<String, dynamic>> normalizedModules = [];

            debugPrint('[MODULES]');
            debugPrint('moduleCount: ${rawModules.length}');

            for (var i = 0; i < rawModules.length; i++) {
              final mod = rawModules[i];
              if (mod is! Map) continue;
              final modMap = Map<String, dynamic>.from(mod);

              final modId =
                  (modMap['_id'] ?? modMap['id'] ?? 'mod_$i').toString();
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

              final rawLessons =
                  _asList(modMap['lessons'] ?? modMap['courseLessons']);
              final List<Map<String, dynamic>> normalizedLessons = [];

              debugPrint('moduleId: $modId');
              debugPrint('moduleTitle: $modTitle');
              debugPrint('lessonCount: ${rawLessons.length}');

              for (var j = 0; j < rawLessons.length; j++) {
                final les = rawLessons[j];
                if (les is! Map) continue;
                final lesMap = _normalizeLessonMedia(
                  Map<String, dynamic>.from(les),
                );

                final lesId =
                    (lesMap['_id'] ?? lesMap['id'] ?? 'les_${i}_$j').toString();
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

                debugPrint('lessonId: $lesId');
                debugPrint('lessonTitle: $lesTitle');
                debugPrint('videoUrl: $videoUrlVal');
                final videoItems =
                    _asList(lesMap['videoParts'] ?? lesMap['videos']);
                final pdfItems = _asList(
                  lesMap['pdfNotes'] ?? lesMap['studyMaterials'],
                );
                debugPrint('videoCount: ${videoItems.length}');
                debugPrint('pdfCount: ${pdfItems.length}');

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
            courseData['title'] = courseTitleVal.isNotEmpty
                ? courseTitleVal
                : (courseData['title'] ?? '');
            courseData['id'] = courseIdVal;
            courseData['isEnrolled'] = true;
            debugPrint(
              'curriculum summary: courseId=$courseIdVal, '
              'modules=${normalizedModules.length}, '
              'lessons=${normalizedModules.fold<int>(0, (count, module) => count + _asList(module["lessons"]).length)}',
            );

            return CourseModel.fromJson(courseData);
          }
        } else if (response.statusCode == 404) {
          // Fall through to next candidate URL
          continue;
        } else if (response.statusCode == 401 || response.statusCode == 403) {
          final removed = AuthService.parseAccountRemovedError(
            response.statusCode,
            response.body,
          );
          if (removed != null) {
            await _authService.handleAccountRemoved(message: removed.message);
            throw removed;
          }
          if (response.statusCode == 401) {
            throw Exception('Authentication required. Please log in again.');
          }
          throw Exception('You do not have access to this course content.');
        } else if (!isLastCandidate) {
          debugPrint(
              'Non-200 status ${response.statusCode} on $url, falling through to next candidate');
          continue;
        } else {
          final message = _responseMessage(
            response.body,
            'Unable to load course curriculum (HTTP ${response.statusCode}).',
          );
          throw Exception(message);
        }
      } catch (e) {
        if (e is SessionExpiredException ||
            (e is Exception &&
                (e.toString().contains('Authentication required') ||
                    e.toString().contains('do not have access')))) {
          rethrow;
        }
        debugPrint('CourseService.getCourseById request error for $url: $e');
        lastError = e;
        if (e is TimeoutException) {
          lastError = Exception(
            'Course curriculum request timed out. Please check your connection and tap Retry.',
          );
        }
        if (isLastCandidate) {
          if (lastError is Exception) throw lastError;
          throw Exception(lastError.toString());
        }
        // Fall through to next candidate URL
        continue;
      }
    }

    if (lastError != null) {
      if (lastError is Exception) throw lastError;
      throw Exception(lastError.toString());
    }
    throw Exception('Course curriculum was not found (HTTP 404).');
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
        final response = await _client
            .get(url, headers: headers)
            .timeout(const Duration(seconds: 10));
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
    if (cleanCourseId.isEmpty ||
        cleanModuleId.isEmpty ||
        cleanLessonId.isEmpty) {
      return false;
    }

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
      Uri.parse(ApiConstants.studentPatchLessonProgress(
          cleanCourseId, cleanModuleId, cleanLessonId)),
      Uri.parse(ApiConstants.patchLessonProgress(
          cleanCourseId, cleanModuleId, cleanLessonId)),
      Uri.parse(
          '${ApiConstants.baseUrl}/student/courses/$cleanCourseId/lessons/$cleanLessonId/progress'),
      Uri.parse(
          '${ApiConstants.baseUrl}/v1/student/courses/$cleanCourseId/modules/$cleanModuleId/lessons/$cleanLessonId/progress'),
    ];

    for (final url in candidateUrls) {
      try {
        final response = await _client
            .patch(
              url,
              headers: headers,
              body: json.encode(body),
            )
            .timeout(const Duration(seconds: 10));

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
        final response = await _client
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
        debugPrint(
            'CourseService.updateContentItemProgress error for $url: $e');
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
      Uri.parse(
          '${ApiConstants.baseUrl}/student/courses/$cleanCourseId/study-time'),
      Uri.parse('${ApiConstants.baseUrl}/courses/$cleanCourseId/study-time'),
    ];

    for (final url in candidateUrls) {
      try {
        final response = await _client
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
