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
import 'package:student_frontend/auth/student_portal_login_screen.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/auth_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  late Directory tempDir;
  late Box authBox;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AuthService.resetSessionGuards();
    tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'hive_unani_login_test_${DateTime.now().microsecondsSinceEpoch}',
    )..createSync(recursive: true);
    Hive.init(tempDir.path);
    authBox = Hive.isBoxOpen('authBox')
        ? Hive.box('authBox')
        : await Hive.openBox('authBox');
    await authBox.clear();
  });

  tearDown(() async {
    AuthService.resetSessionGuards();
    await authBox.clear();
    await authBox.close();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('Unani Student Login Block', () {
    test('UserModel.isUnaniStudent detects Unani markers while allowing normal WCA students and admins', () {
      final unaniByCourse = UserModel.fromJson({
        '_id': 'u1',
        'name': 'Unani Student',
        'email': 'unani@example.com',
        'role': 'student',
        'courseId': 'UNANI',
        'courseIds': ['UNANI'],
        'course': 'UNANI',
        'preferredCourse': 'UNANI',
      });
      expect(unaniByCourse.isUnaniStudent, isTrue);

      final unaniByCode = UserModel.fromJson({
        '_id': 'u2',
        'name': 'Unani Code Student',
        'email': 'unani2@example.com',
        'role': 'student',
        'courseId': 'CRS-000056',
      });
      expect(unaniByCode.isUnaniStudent, isTrue);

      final normalWcaStudent = UserModel.fromJson({
        '_id': 'w1',
        'name': 'WCA Student',
        'email': 'wca@example.com',
        'role': 'student',
        'courseId': 'CRS-000066',
        'courseIds': ['CRS-000066'],
        'course': 'MATERIA MEDICA BUJI',
      });
      expect(normalWcaStudent.isUnaniStudent, isFalse);

      final adminUser = UserModel.fromJson({
        '_id': 'a1',
        'name': 'Admin',
        'email': 'admin@example.com',
        'role': 'admin',
        'course': 'UNANI',
      });
      expect(adminUser.isUnaniStudent, isFalse);
    });

    test('AuthService.loginStudent blocks Unani student login without storing tokens or session', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'token': 'unani-jwt-token',
            'refreshToken': 'unani-refresh-token',
            'role': 'student',
            'user': {
              '_id': 'u-unani-1',
              'name': 'Unani Student',
              'email': 'testu@gmail.com',
              'role': 'student',
              'course': 'UNANI',
              'courseId': 'UNANI',
              'courseIds': ['UNANI'],
              'preferredCourse': 'UNANI',
              'isApproved': true,
              'accountStatus': 'approved',
            },
          }),
          200,
        );
      });

      final authService = AuthService(client: mockClient);

      await expectLater(
        () => authService.loginStudent(
          email: 'testu@gmail.com',
          password: 'password123',
        ),
        throwsA(
          predicate<Object>(
            (e) => e.toString().contains(AuthService.unaniAccountBlockedMessage),
          ),
        ),
      );

      expect(await authService.isLoggedIn(), isFalse);
      expect(await authService.getToken(), isNull);
      expect(await authService.getCurrentUser(), isNull);
    });

    test('AuthService.loginStudent still allows normal WCA student login cleanly', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'token': 'wca-jwt-token',
            'refreshToken': 'wca-refresh-token',
            'role': 'student',
            'user': {
              '_id': 'u-wca-1',
              'name': 'WCA Student',
              'email': 'wca@example.com',
              'role': 'student',
              'course': 'AIAPGET',
              'courseId': 'CRS-000066',
              'courseIds': ['CRS-000066'],
              'isApproved': true,
              'accountStatus': 'approved',
            },
          }),
          200,
        );
      });

      final authService = AuthService(client: mockClient);
      final res = await authService.loginStudent(
        email: 'wca@example.com',
        password: 'password123',
      );

      expect(res['token'], 'wca-jwt-token');
      expect(await authService.isLoggedIn(), isTrue);
      expect(await authService.getToken(), 'wca-jwt-token');
    });

    test('AuthService.fetchUserProfile clears session if Unani profile is detected', () async {
      await AuthStorage.writeAll({'token': 'stale-token', 'role': 'student'});
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'user': {
              '_id': 'u-unani-stale',
              'name': 'Unani Stale',
              'email': 'unani-stale@example.com',
              'role': 'student',
              'course': 'UNANI',
              'courseId': 'CRS-000056',
              'courseIds': ['UNANI'],
              'isApproved': true,
              'accountStatus': 'approved',
            },
          }),
          200,
        );
      });

      final authService = AuthService(client: mockClient);
      await expectLater(
        () => authService.fetchUserProfile(),
        throwsA(
          predicate<SessionExpiredException>(
            (e) =>
                e.code == 'UNANI_PORTAL_REQUIRED' &&
                e.message == AuthService.unaniAccountBlockedMessage,
          ),
        ),
      );

      expect(await authService.isLoggedIn(), isFalse);
      expect(AuthService.pendingAuthNotice, AuthService.unaniAccountBlockedMessage);
    });

    testWidgets(
      'StudentPortalLoginScreen shows Unani message and does not log in or navigate to dashboard',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final mockClient = MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'token': 'unani-jwt-token',
              'role': 'student',
              'user': {
                '_id': 'u-unani-ui',
                'name': 'Unani UI Student',
                'email': 'testu@gmail.com',
                'role': 'student',
                'course': 'UNANI',
                'courseId': 'UNANI',
                'courseIds': ['UNANI'],
                'preferredCourse': 'UNANI',
                'isApproved': true,
                'accountStatus': 'approved',
              },
            }),
            200,
          );
        });

        final authService = AuthService(client: mockClient);

        await tester.pumpWidget(
          ChangeNotifierProvider<CourseProvider>(
            create: (_) => CourseProvider(autoFetch: false),
            child: MaterialApp(
              home: StudentPortalLoginScreen(authService: authService),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));

        final textFields = find.byType(TextFormField);
        expect(textFields, findsNWidgets(2));

        await tester.enterText(textFields.at(0), 'testu@gmail.com');
        await tester.enterText(textFields.at(1), 'password123');
        await tester.tap(find.text('LOGIN'));
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          if (find
              .text(AuthService.unaniAccountBlockedMessage)
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }

        expect(find.text(AuthService.unaniAccountBlockedMessage), findsOneWidget);
        expect(find.text('Account Rejected'), findsNothing);
        expect(find.byType(StudentDashboardScreen), findsNothing);
        expect(find.byType(StudentPortalLoginScreen), findsOneWidget);
        final stillLoggedIn =
            await tester.runAsync(() => authService.isLoggedIn());
        expect(stillLoggedIn, isFalse);
      },
    );
  });
}
