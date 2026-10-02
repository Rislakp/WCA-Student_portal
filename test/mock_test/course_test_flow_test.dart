import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/services/student_exam_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Course Tests Flow & Identification Tests', () {
    // 1. Student with course "demo"
    test('Case 1: Student registered in course "demo" matches demo Course Tests', () {
      final user = UserModel(
        id: 'student-1',
        name: 'testing',
        email: 'testing@example.com',
        role: 'student',
        course: 'demo',
        courseId: '66fa1234567890abcdef1234',
      );

      final exam1 = StudentExamModel.fromJson({
        '_id': 'exam-ct-1',
        'title': 'testing course based',
        'testType': 'course_test',
        'course': 'demo',
        'totalQuestions': 15,
        'durationMinutes': 30,
        'marksPerQuestion': 1.0,
      });

      final exam2 = StudentExamModel.fromJson({
        '_id': 'exam-ct-2',
        'title': 'question demo',
        'testType': 'course_test',
        'courseId': '66fa1234567890abcdef1234',
        'courseName': 'demo',
        'totalQuestions': 15,
        'durationMinutes': 30,
        'marksPerQuestion': 1.0,
      });

      expect(StudentExamService.isExamMatchingStudentCourse(exam1, user), isTrue);
      expect(StudentExamService.isExamMatchingStudentCourse(exam2, user), isTrue);
    });

    // 2. Student with a different course
    test('Case 2: Student with a different course does NOT match demo Course Tests', () {
      final userOther = UserModel(
        id: 'student-2',
        name: 'other student',
        email: 'other@example.com',
        role: 'student',
        course: 'unani',
        courseId: '66fa9999999999abcdef9999',
      );

      final demoExam = StudentExamModel.fromJson({
        '_id': 'exam-ct-1',
        'title': 'testing course based',
        'testType': 'course_test',
        'course': 'demo',
        'courseId': '66fa1234567890abcdef1234',
      });

      expect(StudentExamService.isExamMatchingStudentCourse(demoExam, userOther), isFalse);
    });

    // 3. Student with no courseId/course
    test('Case 3: Student with no course configured has empty identifiers and rejects access', () {
      final userNoCourse = UserModel(
        id: 'student-3',
        name: 'no course student',
        email: 'nocourse@example.com',
        role: 'student',
        course: null,
        courseId: null,
        courseRef: null,
      );

      final identifiers = StudentExamService.getStudentCourseIdentifiers(userNoCourse);
      expect(identifiers, isEmpty);

      final demoExam = StudentExamModel.fromJson({
        '_id': 'exam-ct-1',
        'title': 'testing course based',
        'testType': 'course_test',
        'course': 'demo',
      });

      expect(StudentExamService.isExamMatchingStudentCourse(demoExam, userNoCourse), isFalse);
    });

    // 4. Course Test with no result
    test('Case 4: Course Test with no result shows Not Started', () {
      final exam = StudentExamModel.fromJson({
        '_id': 'exam-ct-1',
        'title': 'testing course based',
        'testType': 'course_test',
        'course': 'demo',
        'totalQuestions': 15,
        'durationMinutes': 30,
        'marksPerQuestion': 1.0,
      });

      expect(exam.isNotStarted, isTrue);
      expect(exam.isCompleted, isFalse);
      expect(exam.displayAttemptStatus, equals('Not Started'));
      expect(exam.previousScore, isNull);
    });

    // 5. Course Test with result
    test('Case 5: Course Test with previous result displays Completed with score', () {
      final exam = StudentExamModel.fromJson({
        '_id': 'exam-ct-1',
        'title': 'testing course based',
        'testType': 'course_test',
        'course': 'demo',
        'totalQuestions': 15,
        'durationMinutes': 30,
        'marksPerQuestion': 1.0,
        'previousScore': 12.0,
        'resultId': 'res-101',
        'status': 'completed',
      });

      expect(exam.isCompleted, isTrue);
      expect(exam.isNotStarted, isFalse);
      expect(exam.displayAttemptStatus, equals('Completed'));
      expect(exam.previousScore, equals(12.0));
      expect(exam.resultId, equals('res-101'));
    });

    // 6. Grand Mock global access
    test('Case 6: Grand Mock Tests remain accessible to all students regardless of course', () {
      final user = UserModel(
        id: 'student-1',
        name: 'testing',
        email: 'testing@example.com',
        role: 'student',
        course: 'demo',
      );

      final grandMock = StudentExamModel.fromJson({
        '_id': 'grand-mock-1',
        'title': 'All-India Grand Mock',
        'testType': 'grand_mock',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
      });

      expect(grandMock.isGrandMock, isTrue);
      expect(StudentExamService.isExamMatchingStudentCourse(grandMock, user), isTrue);
      expect(StudentExamService.isExamMatchingStudentCourse(grandMock, null), isTrue);
    });

    // 7. Parsing variations for Course Exam Model
    test('Case 7: StudentExamModel handles various courseId and courseName shapes from backend', () {
      // Shape A: nested course Map
      final examA = StudentExamModel.fromJson({
        '_id': 'exam-a',
        'title': 'testing course based',
        'testType': 'course_test',
        'course': {'_id': '66fa123', 'name': 'demo'},
      });
      expect(examA.courseId, equals('66fa123'));
      expect(examA.courseName, equals('demo'));
      expect(examA.isCourseTest, isTrue);

      // Shape B: string course name
      final examB = StudentExamModel.fromJson({
        '_id': 'exam-b',
        'title': 'question demo',
        'testType': 'course_test',
        'course': 'demo',
      });
      expect(examB.courseId, equals('demo'));
      expect(examB.courseName, equals('demo'));

      // Shape C: explicit courseId + courseName
      final examC = StudentExamModel.fromJson({
        '_id': 'exam-c',
        'title': 'question demo 2',
        'testType': 'course_test',
        'courseId': '66fa123',
        'courseTitle': 'demo',
      });
      expect(examC.courseId, equals('66fa123'));
      expect(examC.courseName, equals('demo'));
    });

    // 8. Result cross-check failure or 403 does not hide Course Tests
    test('Case 8: Result failure/403 keeps Course Tests as Not Started without hiding them', () {
      final user = UserModel(
        id: 'student-1',
        name: 'testing',
        email: 'testing@example.com',
        role: 'student',
        course: 'demo',
        courseId: '66fa1234567890abcdef1234',
      );

      final exam1 = StudentExamModel.fromJson({
        '_id': 'exam-ct-1',
        'title': 'testing course based',
        'testType': 'course_test',
        'course': 'demo',
        'totalQuestions': 15,
        'durationMinutes': 30,
        'marksPerQuestion': 1.0,
      });

      final exam2 = StudentExamModel.fromJson({
        '_id': 'exam-ct-2',
        'title': 'question demo',
        'testType': 'course_test',
        'course': 'demo',
        'totalQuestions': 15,
        'durationMinutes': 30,
        'marksPerQuestion': 1.0,
      });

      // Simulating empty resultMap (e.g. from 403 results endpoint)
      final List<StudentExamModel> exams = [exam1, exam2];
      final filtered = exams.where((e) => StudentExamService.isExamMatchingStudentCourse(e, user)).toList();

      expect(filtered.length, equals(2));
      expect(filtered[0].title, equals('testing course based'));
      expect(filtered[0].displayAttemptStatus, equals('Not Started'));
      expect(filtered[1].title, equals('question demo'));
      expect(filtered[1].displayAttemptStatus, equals('Not Started'));
    });

    // 9. Unani Exam Identification across metadata fields
    test('Case 9: StudentExamModel.isUnaniExam detects Unani exams via category, stream, type, slug, isUnani flag, or course/title', () {
      final unaniByCategory = StudentExamModel.fromJson({
        '_id': 'unani-1',
        'title': 'National Mock Series',
        'category': 'unani',
        'testType': 'grand_mock',
      });
      expect(unaniByCategory.isUnaniExam, isTrue);

      final unaniByStream = StudentExamModel.fromJson({
        '_id': 'unani-2',
        'title': 'Grand Exam Drill',
        'stream': 'Unani',
        'testType': 'grand_mock',
      });
      expect(unaniByStream.isUnaniExam, isTrue);

      final unaniByExamType = StudentExamModel.fromJson({
        '_id': 'unani-3',
        'title': 'State Mock',
        'examType': 'unani_grand_mock',
        'testType': 'grand_mock',
      });
      expect(unaniByExamType.isUnaniExam, isTrue);

      final unaniByFlag = StudentExamModel.fromJson({
        '_id': 'unani-4',
        'title': 'Entrance Simulation',
        'isUnani': true,
        'testType': 'grand_mock',
      });
      expect(unaniByFlag.isUnaniExam, isTrue);

      final unaniByTitle = StudentExamModel.fromJson({
        '_id': 'unani-5',
        'title': 'Unani Grand Mock Test 1',
        'testType': 'grand_mock',
      });
      expect(unaniByTitle.isUnaniExam, isTrue);

      final academicExam = StudentExamModel.fromJson({
        '_id': 'acad-1',
        'title': 'AIAPGET 2026 Retry',
        'category': 'academic',
        'testType': 'grand_mock',
      });
      expect(academicExam.isUnaniExam, isFalse);
    });

    // 10. Academic Student Grand Mock Filtering (Unani Excluded)
    test('Case 10: Academic / demo student receives only Academic Grand Mocks (Unani Grand Mock excluded)', () {
      final academicUser = UserModel(
        id: 'student-testing',
        name: 'testing',
        email: 'testing@example.com',
        role: 'student',
        course: 'demo',
        courseId: '66fa1234567890abcdef1234',
      );
      expect(academicUser.isUnaniStudent, isFalse);

      final grandMocksFromBackend = [
        StudentExamModel.fromJson({
          '_id': 'gm-unani-01',
          'title': 'Unani Grand Mock 2026',
          'category': 'unani',
          'testType': 'grand_mock',
        }),
        StudentExamModel.fromJson({
          '_id': 'gm-acad-01',
          'title': 'AIAPGET 2026 Retry',
          'category': 'academic',
          'testType': 'grand_mock',
        }),
      ];

      // Filtering rule for Academic student
      final academicGrandMocks = grandMocksFromBackend.where((e) {
        if (!academicUser.isUnaniStudent && e.isUnaniExam) return false;
        return true;
      }).toList();

      expect(academicGrandMocks.length, equals(1));
      expect(academicGrandMocks.first.id, equals('gm-acad-01'));
      expect(academicGrandMocks.first.title, equals('AIAPGET 2026 Retry'));
    });

    // 11. Unani Student Identification
    test('Case 11: UserModel.isUnaniStudent correctly differentiates Unani vs Academic students', () {
      final unaniStudent = UserModel(
        id: 'student-unani',
        name: 'unani student',
        email: 'unani@example.com',
        role: 'student',
        course: 'Unani Medicine',
      );
      expect(unaniStudent.isUnaniStudent, isTrue);

      final demoStudent = UserModel(
        id: 'student-demo',
        name: 'testing',
        email: 'demo@example.com',
        role: 'student',
        course: 'demo',
      );
      expect(demoStudent.isUnaniStudent, isFalse);
    });
  });
}
