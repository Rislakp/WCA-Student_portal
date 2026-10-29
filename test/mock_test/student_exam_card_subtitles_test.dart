import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/widgets/mock_test/student_exam_card.dart';

void main() {
  group('StudentExamCard Subtitle Removal & Preservation Tests', () {
    testWidgets('1. Grand Mock Test card does not display Medical Entrance Pattern or Course Curriculum Assessment', (tester) async {
      const grandMock = StudentExamModel(
        id: 'grand-mock-101',
        title: 'All India AYUSH Grand Mock Test 1',
        marksPerQuestion: 1,
        durationMinutes: 120,
        totalQuestions: 100,
        status: 'Not Started',
        totalMarks: 100,
        testType: 'grand_mock',
      );

      bool startTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: grandMock,
              onStartTest: () {
                startTapped = true;
              },
            ),
          ),
        ),
      );

      // Verify hardcoded static subtitles are completely absent
      expect(find.text('Medical Entrance Pattern'), findsNothing);
      expect(find.text('Course Curriculum Assessment'), findsNothing);

      // Verify all essential card elements remain visible and intact
      expect(find.text('All India AYUSH Grand Mock Test 1'), findsOneWidget);
      expect(find.text('Grand Mock'), findsOneWidget);
      expect(find.text('100 Qs'), findsOneWidget);
      expect(find.text('120 mins'), findsOneWidget);
      expect(find.text('100 Marks'), findsOneWidget);
      expect(find.text('Not Started'), findsOneWidget);

      final startButton = find.widgetWithText(ElevatedButton, 'Start Test >');
      expect(startButton, findsOneWidget);
      await tester.tap(startButton);
      await tester.pump();
      expect(startTapped, isTrue);
    });

    testWidgets('2. Grand Mock Test card (Completed) preserves previous score and result button without subtitles', (tester) async {
      const completedGrandMock = StudentExamModel(
        id: 'grand-mock-102',
        title: 'Materia Medica Grand Mock Test 2',
        marksPerQuestion: 1,
        durationMinutes: 90,
        totalQuestions: 80,
        status: 'Attempted',
        previousScore: 68,
        totalMarks: 80,
        testType: 'grand_mock',
      );

      bool resultTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: completedGrandMock,
              onViewResult: () {
                resultTapped = true;
              },
            ),
          ),
        ),
      );

      // Subtitles must be absent
      expect(find.text('Medical Entrance Pattern'), findsNothing);
      expect(find.text('Course Curriculum Assessment'), findsNothing);

      // Elements preserved
      expect(find.text('Materia Medica Grand Mock Test 2'), findsOneWidget);
      expect(find.text('Grand Mock'), findsOneWidget);
      expect(find.text('80 Qs'), findsOneWidget);
      expect(find.text('90 mins'), findsOneWidget);
      expect(find.text('80 Marks'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Previous Score'), findsOneWidget);
      expect(find.text('68 / 80'), findsOneWidget);

      final resultButton = find.widgetWithText(OutlinedButton, 'View Result >');
      expect(resultButton, findsOneWidget);
      await tester.tap(resultButton);
      await tester.pump();
      expect(resultTapped, isTrue);
    });

    testWidgets('3. Course Test card does not display Course Curriculum Assessment or Medical Entrance Pattern', (tester) async {
      const courseExam = StudentExamModel(
        id: 'course-exam-201',
        title: 'Organon Chapter 1 Review Test',
        marksPerQuestion: 1,
        durationMinutes: 45,
        totalQuestions: 30,
        status: 'Not Started',
        totalMarks: 30,
        testType: 'course_test',
        courseId: 'crs-organon-101',
        courseName: 'Organon of Medicine & Philosophy',
      );

      bool startTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: courseExam,
              courseLabel: 'Organon of Medicine & Philosophy',
              onStartTest: () {
                startTapped = true;
              },
            ),
          ),
        ),
      );

      // Verify hardcoded static subtitles are completely absent
      expect(find.text('Course Curriculum Assessment'), findsNothing);
      expect(find.text('Medical Entrance Pattern'), findsNothing);

      // Verify course-name badge, title, and Course Test badge remain visible
      expect(find.text('Organon of Medicine & Philosophy'), findsOneWidget);
      expect(find.text('Organon Chapter 1 Review Test'), findsOneWidget);
      expect(find.text('Course Test'), findsOneWidget);

      // Stats and action
      expect(find.text('30 Qs'), findsOneWidget);
      expect(find.text('45 mins'), findsOneWidget);
      expect(find.text('30 Marks'), findsOneWidget);
      expect(find.text('Not Started'), findsOneWidget);

      final startButton = find.widgetWithText(ElevatedButton, 'Start Test >');
      expect(startButton, findsOneWidget);
      await tester.tap(startButton);
      await tester.pump();
      expect(startTapped, isTrue);
    });

    testWidgets('4. Course Test card (Completed) preserves previous score and result button without subtitles', (tester) async {
      const completedCourseExam = StudentExamModel(
        id: 'course-exam-202',
        title: 'Repertory Rubrics Milestone Test',
        marksPerQuestion: 1,
        durationMinutes: 60,
        totalQuestions: 50,
        status: 'Attempted',
        previousScore: 42,
        totalMarks: 50,
        testType: 'course_test',
        courseId: 'crs-rep-202',
        courseName: 'Kent & Boenninghausen Repertory',
      );

      bool resultTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: completedCourseExam,
              courseLabel: 'Kent & Boenninghausen Repertory',
              onViewResult: () {
                resultTapped = true;
              },
            ),
          ),
        ),
      );

      // Subtitles absent
      expect(find.text('Course Curriculum Assessment'), findsNothing);
      expect(find.text('Medical Entrance Pattern'), findsNothing);

      // Elements preserved
      expect(find.text('Kent & Boenninghausen Repertory'), findsOneWidget);
      expect(find.text('Repertory Rubrics Milestone Test'), findsOneWidget);
      expect(find.text('Course Test'), findsOneWidget);
      expect(find.text('50 Qs'), findsOneWidget);
      expect(find.text('60 mins'), findsOneWidget);
      expect(find.text('50 Marks'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Previous Score'), findsOneWidget);
      expect(find.text('42 / 50'), findsAtLeastNWidgets(1));

      final resultButton = find.widgetWithText(OutlinedButton, 'View Result >');
      expect(resultButton, findsOneWidget);
      await tester.tap(resultButton);
      await tester.pump();
      expect(resultTapped, isTrue);
    });
  });
}