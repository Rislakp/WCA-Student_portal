import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/widgets/mock_test/student_exam_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StudentExamModel & Card Attempt Status Tests', () {
    test('Case 1: Student has never attempted (Not Started)', () {
      final json = {
        '_id': 'mock-exam-1',
        'title': 'Grand Mock Test 1',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
        'testType': 'grand_mock',
      };

      final exam = StudentExamModel.fromJson(json);

      expect(exam.isNotStarted, isTrue);
      expect(exam.isInProgress, isFalse);
      expect(exam.isCompleted, isFalse);
      expect(exam.displayAttemptStatus, equals('Not Started'));
    });

    test('Case 2: Student started but not submitted (In Progress)', () {
      // Check via attemptStatus
      final json1 = {
        '_id': 'mock-exam-2',
        'title': 'Grand Mock Test 2',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
        'attemptStatus': 'in_progress',
        'testType': 'grand_mock',
      };
      final exam1 = StudentExamModel.fromJson(json1);
      expect(exam1.isInProgress, isTrue);
      expect(exam1.isCompleted, isFalse);
      expect(exam1.displayAttemptStatus, equals('In Progress'));

      // Check via attempt nested object
      final json2 = {
        '_id': 'mock-exam-2b',
        'title': 'Grand Mock Test 2B',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
        'attempt': {
          'status': 'in_progress',
        },
        'testType': 'grand_mock',
      };
      final exam2 = StudentExamModel.fromJson(json2);
      expect(exam2.isInProgress, isTrue);
      expect(exam2.isCompleted, isFalse);
    });

    test('Case 3: Student submitted/completed via backend payload fields', () {
      // 3a. hasAttempted
      final json1 = {
        '_id': 'mock-exam-3a',
        'title': 'Grand Mock Test 3A',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
        'hasAttempted': true,
      };
      final exam1 = StudentExamModel.fromJson(json1);
      expect(exam1.isCompleted, isTrue);
      expect(exam1.displayAttemptStatus, equals('Completed'));

      // 3b. attemptStatus: 'completed'
      final json2 = {
        '_id': 'mock-exam-3b',
        'title': 'Grand Mock Test 3B',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
        'attemptStatus': 'completed',
        'score': 85.0,
        'resultId': 'res-123',
      };
      final exam2 = StudentExamModel.fromJson(json2);
      expect(exam2.isCompleted, isTrue);
      expect(exam2.resultId, equals('res-123'));
      expect(exam2.previousScore, equals(85.0));

      // 3c. result nested object
      final json3 = {
        '_id': 'mock-exam-3c',
        'title': 'Grand Mock Test 3C',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
        'result': {
          '_id': 'result-999',
          'score': 92,
          'status': 'completed',
        },
      };
      final exam3 = StudentExamModel.fromJson(json3);
      expect(exam3.isCompleted, isTrue);
      expect(exam3.resultId, equals('result-999'));
      expect(exam3.previousScore, equals(92));

      // 3d. completed boolean flag
      final json4 = {
        '_id': 'mock-exam-3d',
        'title': 'Grand Mock Test 3D',
        'totalQuestions': 100,
        'durationMinutes': 120,
        'marksPerQuestion': 1.0,
        'completed': true,
      };
      final exam4 = StudentExamModel.fromJson(json4);
      expect(exam4.isCompleted, isTrue);
    });

    test('Case 4: Grand Mock has no courseId and works correctly', () {
      final json = {
        '_id': 'grand-mock-global',
        'title': 'Curriculum-Wide Simulation',
        'totalQuestions': 200,
        'durationMinutes': 180,
        'marksPerQuestion': 4.0,
        'status': 'completed',
      };
      final exam = StudentExamModel.fromJson(json);
      expect(exam.isGrandMock, isTrue);
      expect(exam.courseId, isNull);
      expect(exam.isCompleted, isTrue);
      expect(exam.displayAttemptStatus, equals('Completed'));
    });

    test('Case 5: copyWith creates enriched instance with Result History', () {
      final initialExam = StudentExamModel(
        id: 'exam-xyz',
        title: 'demo testing',
        marksPerQuestion: 1.0,
        durationMinutes: 60,
        totalQuestions: 50,
        status: 'Not Started',
        totalMarks: 50,
      );
      expect(initialExam.isNotStarted, isTrue);

      // Enriched by Result History
      final enrichedExam = initialExam.copyWith(
        status: 'Completed',
        resultId: 'result-xyz',
        previousScore: 42,
      );

      expect(enrichedExam.isCompleted, isTrue);
      expect(enrichedExam.resultId, equals('result-xyz'));
      expect(enrichedExam.previousScore, equals(42));
      expect(enrichedExam.displayAttemptStatus, equals('Completed'));
    });

    testWidgets('Widget Test: StudentExamCard renders correct badge & button for Not Started',
        (tester) async {
      final exam = StudentExamModel(
        id: 'exam-1',
        title: 'Card Test 1',
        marksPerQuestion: 1.0,
        durationMinutes: 60,
        totalQuestions: 50,
        status: 'Not Started',
        totalMarks: 50,
      );

      bool startCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: exam,
              onStartTest: () => startCalled = true,
            ),
          ),
        ),
      );

      expect(find.text('Not Started'), findsOneWidget);
      expect(find.text('Start Test >'), findsOneWidget);

      await tester.tap(find.text('Start Test >'));
      await tester.pump();
      expect(startCalled, isTrue);
    });

    testWidgets('Widget Test: StudentExamCard renders correct badge & button for In Progress',
        (tester) async {
      final exam = StudentExamModel(
        id: 'exam-2',
        title: 'Card Test 2',
        marksPerQuestion: 1.0,
        durationMinutes: 60,
        totalQuestions: 50,
        status: 'In Progress',
        totalMarks: 50,
      );

      bool continueCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: exam,
              onContinueTest: () => continueCalled = true,
            ),
          ),
        ),
      );

      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Continue Test >'), findsOneWidget);

      await tester.tap(find.text('Continue Test >'));
      await tester.pump();
      expect(continueCalled, isTrue);
    });

    testWidgets('Widget Test: StudentExamCard renders correct badge & button for Completed',
        (tester) async {
      final exam = StudentExamModel(
        id: 'exam-3',
        title: 'Card Test 3',
        marksPerQuestion: 1.0,
        durationMinutes: 60,
        totalQuestions: 50,
        status: 'Completed',
        totalMarks: 50,
        resultId: 'res-3',
        previousScore: 45,
      );

      bool viewResultCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: exam,
              onViewResult: () => viewResultCalled = true,
            ),
          ),
        ),
      );

      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('View Result >'), findsOneWidget);
      expect(find.text('Previous Score'), findsOneWidget);
      expect(find.text('45 / 50'), findsOneWidget);

      await tester.tap(find.text('View Result >'));
      await tester.pump();
      expect(viewResultCalled, isTrue);
    });
  });
}
