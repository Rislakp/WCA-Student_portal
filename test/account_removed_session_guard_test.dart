import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/auth/auth_wrapper.dart';
import 'package:student_frontend/auth/student_portal_login_screen.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/core/utils/network_diagnostics.dart';
import 'package:student_frontend/pages/courses/courses_screen.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/provider/faculty_provider.dart';
import 'package:student_frontend/provider/pricing_provider.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/auth_storage.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

class _StubFacultyProvider extends ChangeNotifier implements FacultyProvider {
  @override
  Future<void> fetchFaculties({bool forceRefresh = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubPricingProvider extends ChangeNotifier implements PricingProvider {
  @override
  Future<void> fetchPlans({bool forceRefresh = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  late Directory tempDir;
  late Box authBox;

  Future<void> seedActiveSession() async {
    await AuthStorage.writeAll({
      'token': 'valid_access_token',
      'refreshToken': 'valid_refresh_token',
      'role': 'student',
      'isLoggedIn': true,
      'isApproved': true,
      'accountStatus': 'approved',
      'studentId': 'stu_123',
      'userEmail': 'student@example.com',
      'user': jsonEncode({
        'id': 'stu_123',
        'name': 'Dr. Removed Student',
        'email': 'student@example.com',
        'role': 'student',
        'courseId': 'CRS-0001',
        'courseIds': ['CRS-0001'],
        'isApproved': true,
        'status': 'Approved',
      }),
    });
    SharedPreferences.setMockInitialValues({
      'auth_token': 'valid_access_token',
      'refresh_token': 'valid_refresh_token',
      'user_role': 'student',
      'isApproved': true,
      'accountStatus': 'approved',
      'studentId': 'stu_123',
      'userEmail': 'student@example.com',
    });
  }

  setUp(() async {
    AuthService.resetSessionGuards();
    tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'account_removed_test_${DateTime.now().microsecondsSinceEpoch}',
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
    AuthService.resetSessionGuards();
    AuthenticatedHttpClient.resetInstance();
    await authBox.clear();
    await authBox.close();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('parseAccountRemovedError recognizes 401/403 ACCOUNT_REMOVED and ignores normal 403', () {
    final removed403 = AuthService.parseAccountRemovedError(
      403,
      jsonEncode({
        'success': false,
        'code': 'ACCOUNT_REMOVED',
        'message': 'Your account has been removed by admin.',
      }),
    );
    expect(removed403, isNotNull);
    expect(removed403!.isAccountRemoved, isTrue);
    expect(removed403.message, 'Your account has been removed by admin.');

    final removed401 = AuthService.parseAccountRemovedError(
      401,
      jsonEncode({'code': 'ACCOUNT_REMOVED'}),
    );
    expect(removed401, isNotNull);
    expect(removed401!.isAccountRemoved, isTrue);

    final normal403 = AuthService.parseAccountRemovedError(
      403,
      jsonEncode({'success': false, 'message': 'Forbidden'}),
    );
    expect(normal403, isNull);
  });

  test('AuthenticatedHttpClient clears tokens on 403 ACCOUNT_REMOVED without refresh and passes normal 403 through', () async {
    await seedActiveSession();
    int refreshCalls = 0;

    final client = AuthenticatedHttpClient(
      innerClient: MockClient((request) async {
        if (request.url.path.contains('/auth/refresh')) {
          refreshCalls++;
          return http.Response(jsonEncode({'success': false}), 401);
        }
        return http.Response(
          jsonEncode({
            'success': false,
            'code': 'ACCOUNT_REMOVED',
            'message': 'Student account removed.',
          }),
          403,
        );
      }),
    );

    await expectLater(
      () => client.get(Uri.parse('https://api.whitecoat.academy/api/student/courses')),
      throwsA(
        predicate<SessionExpiredException>(
          (e) => e.isAccountRemoved && e.message == 'Student account removed.',
        ),
      ),
    );
    expect(refreshCalls, 0);
    expect(await AuthService().isLoggedIn(), isFalse);
    expect(await AuthService().getToken(), isNull);
    expect(await AuthService().getRefreshToken(), isNull);

    // Normal 403 without ACCOUNT_REMOVED still returns response body unchanged
    final normalClient = AuthenticatedHttpClient(
      innerClient: MockClient((_) async => http.Response('{"message":"Denied"}', 403)),
    );
    final resp = await normalClient.get(
      Uri.parse('https://api.whitecoat.academy/api/student/courses/crs-1'),
    );
    expect(resp.statusCode, 403);
    expect(jsonDecode(resp.body)['message'], 'Denied');
  });

  test('fetchUserProfile throws ACCOUNT_REMOVED instead of marking student rejected', () async {
    await seedActiveSession();
    final mockClient = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'success': false,
          'code': 'ACCOUNT_REMOVED',
          'message': 'This student profile no longer exists.',
        }),
        403,
      );
    });
    final authService = AuthService(client: mockClient);

    await expectLater(
      () => authService.fetchUserProfile(),
      throwsA(predicate<SessionExpiredException>((e) => e.isAccountRemoved)),
    );

    expect(await authService.isLoggedIn(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('accountStatus'), isNull);
    expect(prefs.getString('auth_token'), isNull);
  });

  test('CourseProvider wipes cached courses on ACCOUNT_REMOVED and does not loop on logout notifier', () async {
    await seedActiveSession();
    int coursesEndpointCalls = 0;

    final mockClient = MockClient((request) async {
      if (request.url.path.contains('/student/courses')) {
        coursesEndpointCalls++;
        return http.Response(
          jsonEncode({
            'success': false,
            'code': 'ACCOUNT_REMOVED',
            'message': 'Your student account was removed.',
          }),
          401,
        );
      }
      if (request.url.path.contains('/auth/me') ||
          request.url.path.contains('/student/profile')) {
        return http.Response(
          jsonEncode({
            'success': false,
            'code': 'ACCOUNT_REMOVED',
            'message': 'Your student account was removed.',
          }),
          401,
        );
      }
      return http.Response('{}', 404);
    });

    final authService = AuthService(client: mockClient);
    final courseService = CourseService(client: mockClient, authService: authService);
    final provider = CourseProvider(
      courseService: courseService,
      authService: authService,
      autoFetch: false,
    );

    // Seed stale cached user before network response
    await provider.initializeFromCache();
    expect(provider.currentUser, isNotNull);

    await provider.fetchCourses(forceRefresh: true);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.isSessionExpired, isTrue);
    expect(provider.lastErrorCategory, NetworkErrorCategory.sessionExpired);
    expect(provider.currentUser, isNull);
    expect(provider.allCourses, isEmpty);
    expect(provider.courses, isEmpty);
    expect(provider.hasUsableData, isFalse);
    expect(await authService.isLoggedIn(), isFalse);

    final callsAfterRemoval = coursesEndpointCalls;
    // Bumping authNotifier after session cleared must NOT fetch courses again
    CustomAppBar.authNotifier.value++;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(coursesEndpointCalls, callsAfterRemoval);
    provider.dispose();
  });

  testWidgets('Removed student viewing CoursesScreen clears session and redirects cleanly to Login once',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.runAsync(() => seedActiveSession());
    int authCalls = 0;

    final client = MockClient((request) async {
      authCalls++;
      return http.Response(
        jsonEncode({
          'success': false,
          'code': 'ACCOUNT_REMOVED',
          'message': 'Your account was removed by admin.',
        }),
        403,
      );
    });

    final authService = AuthService(client: client);
    final courseService = CourseService(client: client, authService: authService);
    final courseProvider = CourseProvider(
      authService: authService,
      courseService: courseService,
      autoFetch: false,
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CourseProvider>.value(value: courseProvider),
          ChangeNotifierProvider<FacultyProvider>(
            create: (_) => _StubFacultyProvider(),
          ),
          ChangeNotifierProvider<PricingProvider>(
            create: (_) => _StubPricingProvider(),
          ),
        ],
        child: MaterialApp(
          navigatorKey: AuthService.navigatorKey,
          initialRoute: '/dashboard/courses',
          routes: {
            '/': (_) => const AuthWrapper(child: CoursesScreen()),
            '/dashboard/courses': (_) => const AuthWrapper(child: CoursesScreen()),
            '/login': (_) => const StudentPortalLoginScreen(),
          },
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    await tester.pump();

    // Trigger course/profile refresh while mounted on /dashboard/courses
    await tester.runAsync(() async {
      await courseProvider.fetchCourses(forceRefresh: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byType(StudentPortalLoginScreen), findsOneWidget);
    expect(find.byType(CoursesScreen), findsNothing);
    expect(find.text('Your account was removed by admin.'), findsOneWidget);
    expect(await tester.runAsync(() => authService.isLoggedIn()), isFalse);
    expect(authCalls, greaterThan(0));

    // Additional frames do not loop or re-request endpoints
    final stabilizedCalls = authCalls;
    await tester.pump(const Duration(milliseconds: 100));
    expect(authCalls, stabilizedCalls);
    courseProvider.dispose();
  });
}
