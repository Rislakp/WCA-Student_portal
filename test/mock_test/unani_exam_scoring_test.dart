import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/models/test_result_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/provider/student_result_provider.dart';
import 'package:student_frontend/pages/mock_test/result_summary_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_test_unani_');
    Hive.init(tempDir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  group('Unani Student Exam Result Scoring Verification', () {
    test('Case 1 (Prompt Test Case): 15 questions, 1 mark/Q, 1 neg/Q, 5 correct, 5 wrong, 5 skipped -> Score 0/15, 0%', () {
      // Backend submission response payload
      final backendResponse = {
        '_id': 'res_unani_001',
        'examId': 'exam_unani_15q',
        'examTitle': 'Unani Grand Mock Test 1',
        'testType': 'grand_mock',
        'marksPerQuestion': 1.0,
        'negativeMark': 1.0,
        'negativeMarkPenalty': 1.0,
        'totalQuestions': 15,
        'attemptedQuestions': 10,
        'correctAnswers': 5,
        'wrongAnswers': 5,
        'unansweredQuestions': 5,
        'positiveMarks': 5.0,
        'negativeMarks': 5.0,
        'finalScore': 0.0,
        'maximumScore': 15,
        'percentage': 0.0,
        'score': 0.0,
        'totalMarks': 15,
        'totalAttempted': 10,
        'totalCorrect': 5,
        'totalWrong': 5,
        'status': 'Completed',
      };

      // 1. TestResultModel parsing
      final testResult = TestResultModel.fromJson(backendResponse);
      expect(testResult.score, 0.0);
      expect(testResult.totalMarks, 15);
      expect(testResult.totalAttempted, 10);
      expect(testResult.totalCorrect, 5);
      expect(testResult.totalWrong, 5);
      expect(testResult.totalSkipped, 5);
      expect(testResult.penalty, 5.0);
      expect(testResult.calculatedPenalty, 5.0);
      expect(testResult.percentage, 0.0);

      // 2. StudentResult parsing
      final studentResult = StudentResult.fromJson({
        ...backendResponse,
        'examId': {
          '_id': 'exam_unani_15q',
          'title': 'Unani Grand Mock Test 1',
          'testType': 'grand_mock',
          'marksPerQuestion': 1.0,
          'negativeMark': 1.0,
          'totalQuestions': 15,
        }
      });
      expect(studentResult.score, 0.0);
      expect(studentResult.totalMarks, 15);
      expect(studentResult.totalAttempted, 10);
      expect(studentResult.totalCorrect, 5);
      expect(studentResult.totalWrong, 5);
      expect(studentResult.totalSkipped, 5);
      expect(studentResult.penalty, 5.0);
      expect(studentResult.calculatedPenalty, 5.0);
      expect(studentResult.percentage, 0.0);
    });

    test('Case 1 Fallback (No pre-calculated score from backend): Fallback math must yield 0/15, 0%', () {
      final payloadWithoutBackendScore = {
        '_id': 'res_fallback_001',
        'examId': 'exam_unani_15q',
        'examTitle': 'Unani Grand Mock Test 1',
        'testType': 'grand_mock',
        'marksPerQuestion': 1.0,
        'negativeMark': 1.0,
        'totalQuestions': 15,
        'totalMarks': 15,
        'totalAttempted': 10,
        'totalCorrect': 5,
        'totalWrong': 5,
        'unansweredQuestions': 5,
        'status': 'Completed',
      };

      final testResult = TestResultModel.fromJson(payloadWithoutBackendScore);
      expect(testResult.score, 0.0);
      expect(testResult.totalMarks, 15);
      expect(testResult.percentage, 0.0);
      expect(testResult.totalSkipped, 5);

      final studentResult = StudentResult.fromJson({
        ...payloadWithoutBackendScore,
        'examId': {
          '_id': 'exam_unani_15q',
          'title': 'Unani Grand Mock Test 1',
          'testType': 'grand_mock',
          'marksPerQuestion': 1.0,
          'negativeMark': 1.0,
          'totalQuestions': 15,
        }
      });
      expect(studentResult.score, 0.0);
      expect(studentResult.totalMarks, 15);
      expect(studentResult.percentage, 0.0);
      expect(studentResult.totalSkipped, 5);
    });

    test('Case 2: 15 questions, 1 mark/Q, 1 neg/Q, 6 correct, 4 wrong, 5 skipped -> Score 2/15, 13.33%', () {
      final backendResponse = {
        '_id': 'res_unani_002',
        'examId': 'exam_unani_15q',
        'examTitle': 'Unani Grand Mock Test 2',
        'testType': 'grand_mock',
        'marksPerQuestion': 1.0,
        'negativeMark': 1.0,
        'negativeMarkPenalty': 1.0,
        'totalQuestions': 15,
        'attemptedQuestions': 10,
        'correctAnswers': 6,
        'wrongAnswers': 4,
        'unansweredQuestions': 5,
        'positiveMarks': 6.0,
        'negativeMarks': 4.0,
        'finalScore': 2.0,
        'maximumScore': 15,
        'percentage': 13.33,
        'score': 2.0,
        'totalMarks': 15,
        'totalAttempted': 10,
        'totalCorrect': 6,
        'totalWrong': 4,
        'status': 'Completed',
      };

      // 1. TestResultModel parsing
      final testResult = TestResultModel.fromJson(backendResponse);
      expect(testResult.score, 2.0);
      expect(testResult.totalMarks, 15);
      expect(testResult.totalAttempted, 10);
      expect(testResult.totalCorrect, 6);
      expect(testResult.totalWrong, 4);
      expect(testResult.totalSkipped, 5);
      expect(testResult.penalty, 4.0);
      expect(testResult.calculatedPenalty, 4.0);
      expect(testResult.percentage, 13.33);

      // 2. StudentResult parsing
      final studentResult = StudentResult.fromJson({
        ...backendResponse,
        'examId': {
          '_id': 'exam_unani_15q',
          'title': 'Unani Grand Mock Test 2',
          'testType': 'grand_mock',
          'marksPerQuestion': 1.0,
          'negativeMark': 1.0,
          'totalQuestions': 15,
        }
      });
      expect(studentResult.score, 2.0);
      expect(studentResult.totalMarks, 15);
      expect(studentResult.totalAttempted, 10);
      expect(studentResult.totalCorrect, 6);
      expect(studentResult.totalWrong, 4);
      expect(studentResult.totalSkipped, 5);
      expect(studentResult.penalty, 4.0);
      expect(studentResult.calculatedPenalty, 4.0);
      expect(studentResult.percentage, 13.33);
    });

    testWidgets('UI Widget Verification: ResultSummaryScreen renders Score 0 / 15 and 0.0% for Case 1', (WidgetTester tester) async {
      final testResult = const TestResultModel(
        resultId: 'res_ui_001',
        examId: 'exam_unani_15q',
        examTitle: 'Unani Grand Mock Test 1',
        testType: 'grand_mock',
        score: 0.0,
        totalMarks: 15,
        totalAttempted: 10,
        totalCorrect: 5,
        totalWrong: 5,
        unansweredQuestions: 5,
        status: 'Completed',
        percentage: 0.0,
        negativeMark: 1.0,
        penalty: 5.0,
        marksPerQuestion: 1.0,
        totalQuestions: 15,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<StudentResultProvider>(
            create: (_) => StudentResultProvider(),
            child: ResultSummaryScreen(
              examId: 'exam_unani_15q',
              result: testResult,
              testType: 'grand_mock',
              totalExamMarks: 15,
              negativeMark: 1.0,
            ),
          ),
        ),
      );

      await tester.pump();

      // UI must show 0 / 15 score
      expect(find.text('0 / 15'), findsOneWidget);
      // UI must show 0.0% percentage
      expect(find.text('Total Score (0.0%)'), findsOneWidget);
      // UI must show Attempted: 10
      expect(find.text('10'), findsOneWidget);
      // UI stats must show correct counts
      expect(find.text('5'), findsWidgets); // Correct: 5, Wrong: 5, Penalty: 5
    });

    testWidgets('UI Widget Verification: ResultSummaryScreen renders Score 2 / 15 and 13.3% for Case 2', (WidgetTester tester) async {
      final testResult = const TestResultModel(
        resultId: 'res_ui_002',
        examId: 'exam_unani_15q',
        examTitle: 'Unani Grand Mock Test 2',
        testType: 'grand_mock',
        score: 2.0,
        totalMarks: 15,
        totalAttempted: 10,
        totalCorrect: 6,
        totalWrong: 4,
        unansweredQuestions: 5,
        status: 'Completed',
        percentage: 13.33,
        negativeMark: 1.0,
        penalty: 4.0,
        marksPerQuestion: 1.0,
        totalQuestions: 15,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<StudentResultProvider>(
            create: (_) => StudentResultProvider(),
            child: ResultSummaryScreen(
              examId: 'exam_unani_15q',
              result: testResult,
              testType: 'grand_mock',
              totalExamMarks: 15,
              negativeMark: 1.0,
            ),
          ),
        ),
      );

      await tester.pump();

      // UI must show 2 / 15 score
      expect(find.text('2 / 15'), findsOneWidget);
      // UI must show 13.3% percentage
      expect(find.text('Total Score (13.3%)'), findsOneWidget);
      // UI stats
      expect(find.text('10'), findsOneWidget); // Attempted
      expect(find.text('6'), findsOneWidget); // Correct
      expect(find.text('4'), findsWidgets); // Wrong: 4, Penalty: 4
    });
  });
}
