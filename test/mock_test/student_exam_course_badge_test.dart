import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/widgets/mock_test/student_exam_card.dart';

StudentExamModel _exam({
  String testType = 'course_test',
  String? courseId,
  String? courseName,
}) =>
    StudentExamModel(
      id: 'exam-1',
      title: 'question demo',
      marksPerQuestion: 1,
      durationMinutes: 60,
      totalQuestions: 15,
      status: 'Not Started',
      totalMarks: 15,
      testType: testType,
      courseId: courseId,
      courseName: courseName,
    );

CourseModel _course({required String id, required String title}) => CourseModel(
      id: id,
      canonicalCourseId: id,
      title: title,
      instructor: '',
      price: 0,
      students: 0,
    );

void main() {
  test('uses the course name already parsed on the exam', () {
    expect(resolveStudentExamCourseLabel(_exam(courseName: 'Demo'), const []), 'Demo');
  });

  test('resolves courseId against already-loaded enrolled courses', () {
    final courses = [
      _course(id: 'CRS-000042', title: 'Demo'),
      _course(id: 'CRS-000099', title: 'AIAPGET'),
    ];

    expect(
      resolveStudentExamCourseLabel(_exam(courseId: 'crs-000042'), courses),
      'Demo',
    );
    expect(
      resolveStudentExamCourseLabel(_exam(courseId: 'CRS-000099'), courses),
      'AIAPGET',
    );
  });

  test('omits the label when course information is missing or unmatched', () {
    expect(resolveStudentExamCourseLabel(_exam(), const []), isNull);
    expect(
      resolveStudentExamCourseLabel(_exam(courseId: 'missing-id'), const []),
      isNull,
    );
  });

  testWidgets('shows course label on Course Test and hides it on Grand Mock',
      (tester) async {
    Future<void> pumpCard(StudentExamModel exam) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(exam: exam, courseLabel: 'Demo'),
          ),
        ),
      );
    }

    await pumpCard(_exam(courseName: 'Demo'));
    expect(find.text('Demo'), findsOneWidget);

    await pumpCard(_exam(testType: 'grand_mock', courseName: 'Demo'));
    expect(find.text('Demo'), findsNothing);
  });
}
