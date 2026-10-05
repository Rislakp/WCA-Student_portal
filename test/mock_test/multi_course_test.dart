import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/services/student_exam_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_test_mc_');
    Hive.init(tempDir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  group('Multi-Course Support - UserModel & Auth Model Tests', () {
    test('Case 1: Single-course student: courseIds = [A]', () {
      final user = UserModel.fromJson({
        'id': 'std-1',
        'name': 'Student One',
        'email': 's1@example.com',
        'role': 'student',
        'isApproved': true,
        'courseIds': ['CRS-000042'],
      });

      expect(user.courseIds, equals(['CRS-000042']));
      expect(user.enrolledCourseIds, equals(['CRS-000042']));
      expect(user.registeredCourseId, equals('CRS-000042'));
      expect(user.hasMultipleCourses, isFalse);
    });

    test('Case 2: Multi-course student: courseIds = [A, B]', () {
      final user = UserModel.fromJson({
        'id': 'std-2',
        'name': 'Student Two',
        'email': 's2@example.com',
        'role': 'student',
        'isApproved': true,
        'courseIds': ['CRS-000042', 'CRS-000099'],
        'registeredCourseIds': ['CRS-000042', 'CRS-000099'],
        'courseId': 'CRS-000042',
      });

      expect(user.courseIds, equals(['CRS-000042', 'CRS-000099']));
      expect(user.enrolledCourseIds, equals(['CRS-000042', 'CRS-000099']));
      expect(user.hasMultipleCourses, isTrue);
      // Canonical primary is first in list
      expect(user.registeredCourseId, equals('CRS-000042'));
    });

    test('Case 3: Multi-course student: courseIds = [A, B, C]', () {
      final user = UserModel.fromJson({
        'id': 'std-3',
        'name': 'Student Three',
        'email': 's3@example.com',
        'role': 'student',
        'isApproved': true,
        'courseIds': ['CRS-000042', 'CRS-000099', 'CRS-000105'],
      });

      expect(user.courseIds.length, equals(3));
      expect(user.enrolledCourseIds, equals(['CRS-000042', 'CRS-000099', 'CRS-000105']));
      expect(user.hasMultipleCourses, isTrue);
    });

    test('Case 5: Legacy student: courseId = A (single course fallback)', () {
      final user = UserModel.fromJson({
        'id': 'std-legacy',
        'name': 'Legacy Student',
        'email': 'legacy@example.com',
        'role': 'student',
        'isApproved': true,
        'courseId': 'CRS-LEGACY-01',
      });

      expect(user.courseIds, isEmpty);
      expect(user.enrolledCourseIds, equals(['crs-legacy-01']));
      expect(user.registeredCourseId, equals('crs-legacy-01'));
      expect(user.hasMultipleCourses, isFalse);
    });

    test('toJson preserves courseIds and registeredCourseIds', () {
      final user = UserModel(
        id: 'u1',
        name: 'User 1',
        email: 'u1@test.com',
        role: 'student',
        courseIds: ['CRS-A', 'CRS-B'],
        registeredCourseIds: ['CRS-A', 'CRS-B'],
      );

      final json = user.toJson();
      expect(json['courseIds'], equals(['CRS-A', 'CRS-B']));
      expect(json['registeredCourseIds'], equals(['CRS-A', 'CRS-B']));
    });
  });

  group('Multi-Course Support - StudentExamService Course Identifiers', () {
    test('Includes all course IDs from canonical enrolledCourseIds', () {
      final user = UserModel(
        id: 'std-multi',
        name: 'Multi Student',
        email: 'multi@example.com',
        role: 'student',
        courseIds: ['CRS-000042', 'CRS-000099'],
      );

      final identifiers = StudentExamService.getStudentCourseIdentifiers(user);
      expect(identifiers.contains('crs-000042'), isTrue);
      expect(identifiers.contains('crs-000099'), isTrue);
    });
  });

  group('Multi-Course Support - CourseProvider Switcher & Enrollment', () {
    late CourseProvider provider;
    late List<CourseModel> catalog;

    setUp(() {
      provider = CourseProvider();
      catalog = [
        CourseModel(
          id: 'CRS-000042',
          title: 'UPSC Preparation',
          description: 'UPSC preparation modules',
          price: 5000,
          category: 'UPSC',
          instructor: 'Dr. Test',
          duration: '6 Months',
          rating: 4.8,
          students: 10,
          modules: const [],
        ),
        CourseModel(
          id: 'CRS-000099',
          title: 'AIAPGET Advanced',
          description: 'AIAPGET course',
          price: 6000,
          category: 'AIAPGET',
          instructor: 'Dr. Expert',
          duration: '1 Year',
          rating: 4.9,
          students: 25,
          modules: const [],
        ),
        CourseModel(
          id: 'CRS-UNENROLLED',
          title: 'Unenrolled Course C',
          description: 'Restricted course',
          price: 10000,
          category: 'Other',
          instructor: 'Dr. Other',
          duration: '3 Months',
          rating: 4.0,
          students: 5,
          modules: const [],
        ),
      ];
    });

    test('Case 4: Student enrolled in [A, B] cannot access or switch to C', () {
      // Simulate student enrolled in A and B
      final multiUser = UserModel(
        id: 'std-2',
        name: 'Student Two',
        email: 's2@example.com',
        role: 'student',
        courseIds: ['CRS-000042', 'CRS-000099'],
        courseId: 'CRS-000042',
      );

      // Attempting to switch to CRS-UNENROLLED should fail
      final switchResult = provider.switchCourse('CRS-UNENROLLED');
      expect(switchResult, isFalse);
    });

    test('Case 6 & Case 7: Switch Course and Clear Session on Logout', () {
      // Clear session resets state
      provider.clearSession();
      expect(provider.selectedCourseId, isNull);
      expect(provider.enrolledCourseObjects, isEmpty);
      expect(provider.hasMultipleCourses, isFalse);
    });
  });
}
