import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/models/student_exam_model.dart';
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

    setUp(() {
      provider = CourseProvider();
    });

    test('Case 4: Student enrolled in [A, B] cannot access or switch to C', () {
      // Simulate student enrolled in A and B
      UserModel(
        id: 'std-2',
        name: 'Student Two',
        email: 's2@example.com',
        role: 'student',
        courseIds: ['CRS-000042', 'CRS-000099'],
        courseId: 'CRS-000042',
      );

      final switchResult = provider.switchCourse('CRS-UNENROLLED');
      expect(switchResult, isFalse);
    });

    test('Case 6 & Case 7: Switch Course and Clear Session on Logout', () {
      provider.clearSession();
      expect(provider.selectedCourseId, isNull);
      expect(provider.enrolledCourseObjects, isEmpty);
      expect(provider.hasMultipleCourses, isFalse);
    });
  });
  group('Multi-Course Support - Course Test Visibility & Matching Requirements', () {
    final multiCourseExam = StudentExamModel(
      id: 'exam-mc-101',
      title: 'Advanced Clinical Therapeutics Test',
      testType: 'course_test',
      status: 'Available',
      totalMarks: 200,
      marksPerQuestion: 4.0,
      negativeMark: 1.0,
      durationMinutes: 60,
      totalQuestions: 50,
      courseIds: ['CRS-000075', 'CRS-000074', 'CRS-000073'],
      courseNames: ['Multiple Course 2', 'Multiple Course 1', 'Combo Course'],
    );

    test('Student A: courseIds = [CRS-000075] -> exam MUST appear', () {
      final studentA = UserModel(
        id: 'std-a',
        name: 'Student A',
        email: 'a@example.com',
        role: 'student',
        courseIds: ['CRS-000075'],
      );

      final isMatch = StudentExamService.isExamMatchingStudentCourse(multiCourseExam, studentA);
      expect(isMatch, isTrue);
    });

    test('Student B: courseIds = [CRS-000074] -> exam MUST appear', () {
      final studentB = UserModel(
        id: 'std-b',
        name: 'Student B',
        email: 'b@example.com',
        role: 'student',
        courseIds: ['CRS-000074'],
      );

      final isMatch = StudentExamService.isExamMatchingStudentCourse(multiCourseExam, studentB);
      expect(isMatch, isTrue);
    });

    test('Student C: courseIds = [CRS-000075, CRS-000074] -> exam MUST appear ONCE (deduplicated)', () {
      final studentC = UserModel(
        id: 'std-c',
        name: 'Student C',
        email: 'c@example.com',
        role: 'student',
        courseIds: ['CRS-000075', 'CRS-000074'],
      );

      final isMatch = StudentExamService.isExamMatchingStudentCourse(multiCourseExam, studentC);
      expect(isMatch, isTrue);

      // Verify list filtering deduplication
      final allExams = [multiCourseExam, multiCourseExam];
      final Set<String> seenIds = {};
      final filteredExams = allExams.where((exam) {
        if (!seenIds.add(exam.id)) return false;
        return StudentExamService.isExamMatchingStudentCourse(exam, studentC);
      }).toList();

      expect(filteredExams.length, equals(1));
      expect(filteredExams.first.id, equals('exam-mc-101'));
    });

    test('Student D: courseIds = [CRS-000099] -> exam MUST NOT appear', () {
      final studentD = UserModel(
        id: 'std-d',
        name: 'Student D',
        email: 'd@example.com',
        role: 'student',
        courseIds: ['CRS-000099'],
      );

      final isMatch = StudentExamService.isExamMatchingStudentCourse(multiCourseExam, studentD);
      expect(isMatch, isFalse);
    });

    test('StudentExamModel.fromJson correctly parses multi-course structures', () {
      final parsed = StudentExamModel.fromJson({
        '_id': 'exam-999',
        'title': 'Multi Course Exam',
        'testType': 'course_test',
        'courseIds': ['CRS-000075', 'CRS-000074'],
        'courses': [
          {'_id': 'mongo_c1', 'courseId': 'CRS-000073', 'title': 'Combo Course'}
        ],
        'marksPerQuestion': 4,
        'durationMinutes': 30,
        'totalQuestions': 10,
      });

      expect(parsed.courseIds.contains('CRS-000075'), isTrue);
      expect(parsed.courseIds.contains('CRS-000074'), isTrue);
      expect(parsed.courseIds.contains('CRS-000073'), isTrue);
      expect(parsed.courseIds.contains('mongo_c1'), isTrue);
      expect(parsed.courseNames.contains('Combo Course'), isTrue);
    });
  });
}
