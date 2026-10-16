import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/auth_storage.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/services/media_access_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/services/student_result_service.dart';
import 'package:student_frontend/services/subscription_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box authBox;

  setUp(() async {
    tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'auth_refresh_test_${DateTime.now().microsecondsSinceEpoch}',
    )..createSync(recursive: true);

    Hive.init(tempDir.path);
    if (Hive.isBoxOpen('authBox')) {
      authBox = Hive.box('authBox');
    } else {
      authBox = await Hive.openBox('authBox');
    }
    await authBox.clear();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await authBox.clear();
    await authBox.close();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('1. AuthResponse Model Parsing & Compatibility', () {
    test('parses full backend refresh token response', () {
      final json = {
        'success': true,
        'token': 'access_token_v1',
        'accessToken': 'access_token_v1',
        'refreshToken': 'refresh_token_v1',
        'expiresIn': '15m',
        'role': 'student',
        'user': {
          'id': 'usr_1',
          'name': 'Student One',
          'email': 'student1@example.com',
          'role': 'student',
          'courseId': 'crs_1',
          'courseIds': ['crs_1', 'crs_2'],
        },
      };

      final response = AuthResponse.fromJson(json);
      expect(response.success, isTrue);
      expect(response.token, equals('access_token_v1'));
      expect(response.accessToken, equals('access_token_v1'));
      expect(response.refreshToken, equals('refresh_token_v1'));
      expect(response.expiresIn, equals('15m'));
      expect(response.user?.name, equals('Student One'));

      final serialized = response.toJson();
      expect(serialized['token'], equals('access_token_v1'));
      expect(serialized['accessToken'], equals('access_token_v1'));
      expect(serialized['refreshToken'], equals('refresh_token_v1'));
      expect(serialized['expiresIn'], equals('15m'));
    });

    test('preserves backward compatibility when refreshToken is omitted', () {
      final legacyJson = {
        'token': 'legacy_token_abc',
        'role': 'student',
      };

      final response = AuthResponse.fromJson(legacyJson);
      expect(response.token, equals('legacy_token_abc'));
      expect(response.accessToken, equals('legacy_token_abc'));
      expect(response.refreshToken, isNull);
      expect(response.expiresIn, isNull);
    });
  });

  group('2. Token Storage & AuthService Operations', () {
    test('saveTokens persists both access and refresh tokens in Hive and SharedPreferences', () async {
      final authService = AuthService();

      await authService.saveTokens(
        accessToken: 'initial_access_token',
        refreshToken: 'initial_refresh_token',
      );

      // Verify AuthService getters
      expect(await authService.getToken(), equals('initial_access_token'));
      expect(await authService.getRefreshToken(), equals('initial_refresh_token'));
      expect(await authService.isLoggedIn(), isTrue);

      // Verify Hive directly
      expect(await AuthStorage.read<String>('token'), equals('initial_access_token'));
      expect(await AuthStorage.read<String>('refreshToken'), equals('initial_refresh_token'));

      // Verify SharedPreferences directly
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('auth_token'), equals('initial_access_token'));
      expect(prefs.getString('refresh_token'), equals('initial_refresh_token'));
    });

    test('logout clears both tokens from Hive & SharedPreferences and increments notifier', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'access_to_clear',
        refreshToken: 'refresh_to_clear',
      );

      final initialNotifyVal = CustomAppBar.authNotifier.value;
      await authService.logout(null, false);

      expect(await authService.getToken(), isNull);
      expect(await authService.getRefreshToken(), isNull);
      expect(await authService.isLoggedIn(), isFalse);

      expect(await AuthStorage.read<String>('token'), isNull);
      expect(await AuthStorage.read<String>('refreshToken'), isNull);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('auth_token'), isNull);
      expect(prefs.getString('refresh_token'), isNull);

      expect(CustomAppBar.authNotifier.value, equals(initialNotifyVal + 1));
    });
  });

  group('3. AuthenticatedHttpClient - Request Interception & Bypasses', () {
    test('automatically attaches Bearer token to API requests', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'valid_bearer_token',
        refreshToken: 'valid_refresh_token',
      );

      String? capturedAuthHeader;
      final mockInner = MockClient((request) async {
        capturedAuthHeader = request.headers['Authorization'];
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      final res = await client.get(Uri.parse('${ApiConstants.baseUrl}/student/profile'));
      expect(res.statusCode, equals(200));
      expect(capturedAuthHeader, equals('Bearer valid_bearer_token'));
    });

    test('does not attach Bearer token to login or refresh endpoints', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'token_123',
        refreshToken: 'refresh_123',
      );

      final capturedHeaders = <String, String?>{};
      final mockInner = MockClient((request) async {
        capturedHeaders[request.url.path] = request.headers['Authorization'];
        return http.Response(jsonEncode({'success': true}), 200);
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      await client.post(
        Uri.parse(ApiConstants.login),
        body: jsonEncode({'email': 'test@example.com'}),
      );
      await client.post(
        Uri.parse(ApiConstants.refresh),
        body: jsonEncode({'refreshToken': 'refresh_123'}),
      );

      expect(capturedHeaders['/api/auth/student-login'], isNull);
      expect(capturedHeaders['/api/auth/refresh'], isNull);
    });

    test('does not alter external S3 or presigned URLs', () async {
      final authService = AuthService();
      await authService.saveTokens(accessToken: 'token_123');

      String? capturedAuth;
      final mockInner = MockClient((request) async {
        capturedAuth = request.headers['Authorization'];
        return http.Response('binary_media', 200);
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      final s3Uri = Uri.parse('https://whitecoat-media-prod.s3.amazonaws.com/videos/lesson1.mp4?X-Amz-Signature=sig');
      await client.get(s3Uri);

      expect(capturedAuth, isNull);
    });
  });

  group('4. Successful Token Refresh & Single Retry Flow', () {
    test('intercepts 401, refreshes tokens via POST /api/auth/refresh, updates storage, and retries request', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'stale_access_token',
        refreshToken: 'active_refresh_token',
      );

      int protectedCallCount = 0;
      int refreshCallCount = 0;
      final List<String?> sentAuthTokens = [];

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          refreshCallCount++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refreshToken'], equals('active_refresh_token'));

          return http.Response(
            jsonEncode({
              'success': true,
              'token': 'rotated_access_token',
              'accessToken': 'rotated_access_token',
              'refreshToken': 'rotated_refresh_token',
              'expiresIn': '15m',
              'role': 'student',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.url.path.contains('/api/student/courses')) {
          protectedCallCount++;
          final auth = request.headers['Authorization'];
          sentAuthTokens.add(auth);

          if (auth == 'Bearer stale_access_token') {
            return http.Response(
              jsonEncode({'success': false, 'message': 'Token expired', 'code': 'TOKEN_EXPIRED'}),
              401,
              headers: {'content-type': 'application/json'},
            );
          } else if (auth == 'Bearer rotated_access_token') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [{'id': 'c1', 'title': 'Pediatrics'}]
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
        }

        return http.Response('Not found', 404);
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      final response = await client.get(Uri.parse('${ApiConstants.baseUrl}/student/courses'));

      expect(response.statusCode, equals(200));
      final decoded = jsonDecode(response.body);
      expect(decoded['success'], isTrue);
      expect(decoded['data'][0]['title'], equals('Pediatrics'));

      // Verify call counts and transitions
      expect(protectedCallCount, equals(2));
      expect(refreshCallCount, equals(1));
      expect(sentAuthTokens, equals(['Bearer stale_access_token', 'Bearer rotated_access_token']));

      // Verify token storage updated
      expect(await authService.getToken(), equals('rotated_access_token'));
      expect(await authService.getRefreshToken(), equals('rotated_refresh_token'));
    });
  });

  group('5. Failed Refresh & Session Revocation', () {
    test('when refresh returns 401 (REFRESH_TOKEN_EXPIRED), purges session and throws SessionExpiredException', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'expired_access_token',
        refreshToken: 'expired_refresh_token',
      );

      final initialNotifyVal = CustomAppBar.authNotifier.value;

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Refresh token has expired. Please log in again.',
              'code': 'REFRESH_TOKEN_EXPIRED',
            }),
            401,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response(
          jsonEncode({'success': false, 'message': 'Unauthorized'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      await expectLater(
        () => client.get(Uri.parse('${ApiConstants.baseUrl}/student/courses')),
        throwsA(isA<SessionExpiredException>()),
      );

      // Verify storage was purged safely
      expect(await authService.getToken(), isNull);
      expect(await authService.getRefreshToken(), isNull);
      expect(await authService.isLoggedIn(), isFalse);

      // Verify notification sent to UI
      expect(CustomAppBar.authNotifier.value, equals(initialNotifyVal + 1));
    });

    test('when refresh returns 401 SESSION_REVOKED (tokenVersion mismatch), purges session', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'access_revoked',
        refreshToken: 'refresh_revoked',
      );

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Session has been revoked or logged out.',
              'code': 'SESSION_REVOKED',
            }),
            401,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Unauthorized', 401);
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      await expectLater(
        () => client.get(Uri.parse('${ApiConstants.baseUrl}/student/courses')),
        throwsA(isA<SessionExpiredException>()),
      );

      expect(await authService.getToken(), isNull);
      expect(await authService.getRefreshToken(), isNull);
    });
  });

  group('6. Concurrent 401 Deduplication', () {
    test('deduplicates multiple simultaneous 401 requests to exactly 1 refresh call', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'concurrent_stale_token',
        refreshToken: 'concurrent_valid_refresh_token',
      );

      int refreshCalls = 0;
      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          refreshCalls++;
          // Simulate slight network delay
          await Future.delayed(const Duration(milliseconds: 50));
          return http.Response(
            jsonEncode({
              'success': true,
              'accessToken': 'concurrent_new_token',
              'refreshToken': 'concurrent_new_refresh_token',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        final auth = request.headers['Authorization'];
        if (auth == 'Bearer concurrent_stale_token') {
          return http.Response(
            jsonEncode({'message': 'Expired'}),
            401,
            headers: {'content-type': 'application/json'},
          );
        } else if (auth == 'Bearer concurrent_new_token') {
          return http.Response(
            jsonEncode({'success': true, 'path': request.url.path}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response('Forbidden', 403);
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      // Fire 5 concurrent requests
      final futures = [
        client.get(Uri.parse('${ApiConstants.baseUrl}/student/courses')),
        client.get(Uri.parse('${ApiConstants.baseUrl}/student/exams')),
        client.get(Uri.parse('${ApiConstants.baseUrl}/student/results')),
        client.get(Uri.parse('${ApiConstants.baseUrl}/student/profile')),
        client.get(Uri.parse('${ApiConstants.baseUrl}/student/study-time')),
      ];

      final responses = await Future.wait(futures);

      // Verify all 5 succeeded with 200 OK
      for (final r in responses) {
        expect(r.statusCode, equals(200));
        expect(jsonDecode(r.body)['success'], isTrue);
      }

      // CRITICAL: Exactly 1 refresh call was made
      expect(refreshCalls, equals(1));

      // Verify token updated
      expect(await authService.getToken(), equals('concurrent_new_token'));
      expect(await authService.getRefreshToken(), equals('concurrent_new_refresh_token'));
    });
  });

  group('7. Retry Limit & Error Safeguards', () {
    test('enforces retry limit of 1 when retried request still returns 401', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'stale_token',
        refreshToken: 'valid_refresh',
      );

      int refreshCalls = 0;
      int endpointCalls = 0;

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          refreshCalls++;
          return http.Response(
            jsonEncode({
              'success': true,
              'accessToken': 'new_token_but_still_unauthorized',
              'refreshToken': 'new_refresh',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        endpointCalls++;
        // Endpoint stubbornly returns 401 even with new token
        return http.Response(
          jsonEncode({'message': 'Still unauthorized'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      final response = await client.get(Uri.parse('${ApiConstants.baseUrl}/student/courses'));

      // The caller gets back the 401 response without an infinite loop
      expect(response.statusCode, equals(401));
      // First attempt (401) + retried attempt (401) = 2 calls
      expect(endpointCalls, equals(2));
      // Refresh happened exactly once
      expect(refreshCalls, equals(1));
    });

    test('does NOT trigger token refresh on ordinary 403 Forbidden', () async {
      final authService = AuthService();
      await authService.saveTokens(
        accessToken: 'valid_token_unauthorized_action',
        refreshToken: 'valid_refresh',
      );

      int refreshCalls = 0;
      int endpointCalls = 0;

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          refreshCalls++;
          return http.Response('{}', 200);
        }

        endpointCalls++;
        return http.Response(
          jsonEncode({'message': 'Access forbidden'}),
          403,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = AuthenticatedHttpClient(
        innerClient: mockInner,
        authService: authService,
      );

      final response = await client.get(Uri.parse('${ApiConstants.baseUrl}/student/admin-only'));

      expect(response.statusCode, equals(403));
      expect(endpointCalls, equals(1));
      expect(refreshCalls, equals(0));
    });
  });

  group('8. API Service Integrations with Shared Authenticated Client', () {
    test('CourseService automatically refreshes on 401', () async {
      final authService = AuthService();
      await authService.saveTokens(accessToken: 'stale_token', refreshToken: 'active_refresh');

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          return http.Response(
            jsonEncode({'success': true, 'accessToken': 'fresh_token', 'refreshToken': 'fresh_refresh'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.headers['Authorization'] == 'Bearer fresh_token') {
          return http.Response(
            jsonEncode({'success': true, 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Unauthorized', 401);
      });

      final authClient = AuthenticatedHttpClient(innerClient: mockInner, authService: authService);
      final courseService = CourseService(client: authClient, authService: authService);

      final courses = await courseService.getActiveCourses();
      expect(courses, isEmpty);
      expect(await authService.getToken(), equals('fresh_token'));
    });

    test('MediaAccessService automatically refreshes on 401', () async {
      final authService = AuthService();
      await authService.saveTokens(accessToken: 'stale_token', refreshToken: 'active_refresh');

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          return http.Response(
            jsonEncode({'success': true, 'accessToken': 'fresh_media_token', 'refreshToken': 'fresh_media_refresh'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.headers['Authorization'] == 'Bearer fresh_media_token') {
          return http.Response(
            jsonEncode({
              'success': true,
              'url': 'https://signed.s3.amazonaws.com/doc.pdf',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Unauthorized', 401);
      });

      final authClient = AuthenticatedHttpClient(innerClient: mockInner, authService: authService);
      final mediaService = MediaAccessService(client: authClient, authService: authService);

      final result = await mediaService.resolveMediaUrl('https://whitecoat.academy/uploads/doc.pdf');
      expect(result, equals('https://signed.s3.amazonaws.com/doc.pdf'));
      expect(await authService.getToken(), equals('fresh_media_token'));
    });

    test('StudentExamService automatically refreshes on 401', () async {
      final authService = AuthService();
      await authService.saveTokens(accessToken: 'stale_token', refreshToken: 'active_refresh');

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          return http.Response(
            jsonEncode({'success': true, 'accessToken': 'fresh_exam_token', 'refreshToken': 'fresh_exam_refresh'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.url.path.contains('/api/auth/me')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'user': {
                'id': 'u1',
                'name': 'Exam Student',
                'role': 'student',
                'isApproved': true,
                'status': 'Approved',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.url.path.contains('/api/student/results')) {
          return http.Response(
            jsonEncode({'success': true, 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.headers['Authorization'] == 'Bearer fresh_exam_token') {
          return http.Response(
            jsonEncode({'success': true, 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Unauthorized', 401);
      });

      final authClient = AuthenticatedHttpClient(innerClient: mockInner, authService: authService);
      AuthenticatedHttpClient.instance = authClient;
      addTearDown(() => AuthenticatedHttpClient.resetInstance());
      final examService = StudentExamService(client: authClient, authService: authService);

      final exams = await examService.getAvailableExams();
      expect(exams, isEmpty);
      expect(await authService.getToken(), equals('fresh_exam_token'));
    });

    test('StudentResultService automatically refreshes on 401', () async {
      final authService = AuthService();
      await authService.saveTokens(accessToken: 'stale_token', refreshToken: 'active_refresh');

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          return http.Response(
            jsonEncode({'success': true, 'accessToken': 'fresh_result_token', 'refreshToken': 'fresh_result_refresh'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.headers['Authorization'] == 'Bearer fresh_result_token') {
          return http.Response(
            jsonEncode({'success': true, 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Unauthorized', 401);
      });

      final authClient = AuthenticatedHttpClient(innerClient: mockInner, authService: authService);
      final resultService = StudentResultService(client: authClient, authService: authService);

      final results = await resultService.getStudentResults();
      expect(results, isEmpty);
      expect(await authService.getToken(), equals('fresh_result_token'));
    });

    test('SubscriptionService automatically refreshes on 401', () async {
      final authService = AuthService();
      await authService.saveTokens(accessToken: 'stale_token', refreshToken: 'active_refresh');

      final mockInner = MockClient((request) async {
        if (request.url.path.contains('/api/auth/refresh')) {
          return http.Response(
            jsonEncode({'success': true, 'accessToken': 'fresh_sub_token', 'refreshToken': 'fresh_sub_refresh'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.headers['Authorization'] == 'Bearer fresh_sub_token') {
          return http.Response(
            jsonEncode({'success': true, 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Unauthorized', 401);
      });

      final authClient = AuthenticatedHttpClient(innerClient: mockInner, authService: authService);
      final subService = SubscriptionService(client: authClient, authService: authService);

      final subs = await subService.getSubscriptionPlans();
      expect(subs, isEmpty);
      expect(await authService.getToken(), equals('fresh_sub_token'));
    });
  });
}
