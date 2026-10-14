import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/services/auth_storage.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

class MockCourseProvider extends CourseProvider {
  final List<CourseModel> _mockCourses;

  MockCourseProvider(this._mockCourses);

  @override
  List<CourseModel> get enrolledCourseObjects => _mockCourses;

  @override
  bool get isLoading => false;

  @override
  bool get hasMultipleCourses => _mockCourses.length > 1;
}

void main() {
  testWidgets(
      'Profile dropdown displays student name, all assigned courses as read-only, and Logout',
      (WidgetTester tester) async {
    final tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'profile_dropdown_test_${DateTime.now().microsecondsSinceEpoch}',
    )..createSync();

    late Box authBox;
    await tester.runAsync(() async {
      Hive.init(tempDir.path);
      authBox = await Hive.openBox('authBox');
    });

    final studentData = {
      'id': 'std-001',
      'name': 'Dr. Test Student',
      'email': 'student@example.com',
      'role': 'student',
      'isApproved': true,
      'courseIds': ['CRS-01', 'CRS-02'],
    };

    SharedPreferences.setMockInitialValues({
      'user_data': json.encode(studentData),
      'auth_token': 'mock-valid-jwt-token',
      'user_role': 'student',
    });

    await tester.runAsync(() async {
      await authBox.put('user', studentData);
      await authBox.put('token', 'mock-valid-jwt-token');
      await authBox.put('role', 'student');
    });

    addTearDown(() async {
      await tester.runAsync(() async {
        await Hive.close();
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      });
    });

    final course1 = const CourseModel(
      id: 'course-1-id',
      canonicalCourseId: 'CRS-01',
      title: 'COMBO COURSE',
      instructor: 'Dr. Faculty A',
      price: 1000,
      students: 50,
    );

    final course2 = const CourseModel(
      id: 'course-2-id',
      canonicalCourseId: 'CRS-02',
      title: 'demo adding',
      instructor: 'Dr. Faculty B',
      price: 1500,
      students: 30,
    );

    final mockProvider = MockCourseProvider([course1, course2]);

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ChangeNotifierProvider<CourseProvider>.value(
        value: mockProvider,
        child: const MaterialApp(
          home: Scaffold(
            appBar: CustomAppBar(),
            body: Center(child: Text('Content')),
          ),
        ),
      ),
    );

    await AuthStorage.waitForIdle();
    await tester.pump();
    await AuthStorage.waitForIdle();
    await tester.pump();

    // Collapsed profile trigger verification:
    // 1. Student name should be rendered on the profile button
    expect(find.text('Dr. Test Student'), findsOneWidget);

    // 2. Course names must NOT be visible on the collapsed trigger
    expect(find.text('COMBO COURSE'), findsNothing);
    expect(find.text('demo adding'), findsNothing);
    expect(find.text('COMBO COURSE, demo adding'), findsNothing);
    expect(find.text('Courses:'), findsNothing);

    // Tap the profile button to open PopupMenuButton
    await tester.tap(find.text('Dr. Test Student'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Expanded dropdown verification:
    // 1. Student name appears in dropdown
    expect(
        find.text('Dr. Test Student'), findsNWidgets(2)); // trigger + dropdown

    // 2. All assigned courses appear as read-only text in dropdown
    expect(find.text('Courses:'), findsOneWidget);
    expect(find.text('COMBO COURSE'), findsOneWidget);
    expect(find.text('demo adding'), findsOneWidget);

    // 3. Logout option appears
    expect(find.text('Logout'), findsOneWidget);

    // 4. "Switch Course" heading is NOT visible
    expect(find.text('Switch Course'), findsNothing);
    expect(find.text('SWITCH COURSE'), findsNothing);

    // 5. Radio buttons are NOT visible
    expect(find.byType(Radio), findsNothing);
    expect(find.byIcon(Icons.radio_button_checked_rounded), findsNothing);
    expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNothing);
  });
}
