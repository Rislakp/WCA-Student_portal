import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/exam_eligibility_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/auth_storage.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/widgets/mock_test/attempt_history_dialog.dart';
import 'package:student_frontend/widgets/mock_test/student_exam_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'mock-student-bearer-token-12345',
    });

    tempDir = await Directory.systemTemp.createTemp('hive_test_reattempt_');
    Hive.init(tempDir.path);
    final authBox = await Hive.openBox('authBox');
    await authBox.put('token', 'mock-student-bearer-token-12345');
    await authBox.put('auth_token', 'mock-student-bearer-token-12345');
    await AuthStorage.waitForIdle();
  });

  tearDown(() async {
    await AuthStorage.waitForIdle();
    await Hive.close();
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('Mock Test, Reattempt, and Attempt History API Integration Tests', () {
    const String examId = '660000000000000000000001';

    test('1. ExamEligibilityModel correctly parses backend eligibility response', () {
      final eligibleJson = {
        'success': true,
        'data': {
          'eligible': true,
          'isReattempt': true,
          'totalAttempts': 1,
          'maxAttempts': 3,
          'attemptsRemaining': 2,
          'hasInProgressAttempt': false,
          'latestScore': 35,
          'bestScore': 35,
          'message': 'You have 2 attempts remaining.',
        }
      };

      final eligibility = ExamEligibilityModel.fromJson(eligibleJson);
      expect(eligibility.eligible, isTrue);
      expect(eligibility.isReattempt, isTrue);
      expect(eligibility.totalAttempts, equals(1));
      expect(eligibility.maxAttempts, equals(3));
      expect(eligibility.attemptsRemaining, equals(2));
      expect(eligibility.hasInProgressAttempt, isFalse);
      expect(eligibility.latestScore, equals(35));
      expect(eligibility.bestScore, equals(35));
      expect(eligibility.displayReason, equals('You have 2 attempts remaining.'));

      final ineligibleJson = {
        'success': false,
        'data': {
          'eligible': false,
          'isReattempt': true,
          'totalAttempts': 3,
          'maxAttempts': 3,
          'attemptsRemaining': 0,
          'hasInProgressAttempt': false,
          'latestScore': 38,
          'bestScore': 40,
          'reason': 'Maximum attempt limit of 3 reached.',
        }
      };

      final ineligible = ExamEligibilityModel.fromJson(ineligibleJson);
      expect(ineligible.eligible, isFalse);
      expect(ineligible.attemptsRemaining, equals(0));
      expect(ineligible.displayReason, equals('Maximum attempt limit of 3 reached.'));
    });

    test('2. StudentExamModel parses multi-attempt and score metrics from API', () {
      final examJson = {
        '_id': examId,
        'title': 'Organon Course Exam',
        'testType': 'course_test',
        'marksPerQuestion': 1,
        'negativeMark': 0.25,
        'durationMinutes': 60,
        'totalQuestions': 50,
        'status': 'Published',
        'attemptStatus': 'Completed',
        'totalAttempts': 2,
        'latestScore': 42,
        'bestScore': 45,
        'latestResultId': 'res-002',
      };

      final exam = StudentExamModel.fromJson(examJson);
      expect(exam.id, equals(examId));
      expect(exam.isCompleted, isTrue);
      expect(exam.totalAttempts, equals(2));
      expect(exam.latestScore, equals(42));
      expect(exam.bestScore, equals(45));
      expect(exam.latestResultId, equals('res-002'));
    });

    test('3. checkReattemptEligibility issues GET /api/student/exams/:id/eligibility with Bearer token', () async {
      String? requestedUrl;
      String? authHeader;
      String? requestMethod;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        authHeader = request.headers['Authorization'];
        requestMethod = request.method;

        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'eligible': true,
              'isReattempt': true,
              'totalAttempts': 1,
              'maxAttempts': 3,
              'attemptsRemaining': 2,
              'hasInProgressAttempt': false,
              'latestScore': 40,
              'bestScore': 40,
              'message': 'Eligible for reattempt',
            }
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = StudentExamService(client: mockClient);
      final result = await service.checkReattemptEligibility(examId);

      expect(requestMethod, equals('GET'));
      expect(requestedUrl, equals(ApiConstants.studentExamEligibility(examId)));
      expect(authHeader, equals('Bearer mock-student-bearer-token-12345'));
      expect(result.eligible, isTrue);
      expect(result.attemptsRemaining, equals(2));
    });

    test('4. startExam issues POST /api/student/exams/:id/start with Bearer token and sanitized questions', () async {
      String? requestedUrl;
      String? authHeader;
      String? requestMethod;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        authHeader = request.headers['Authorization'];
        requestMethod = request.method;

        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              '_id': examId,
              'title': 'Grand Mock Test',
              'testType': 'grand_mock',
              'durationMinutes': 60,
              'totalQuestions': 1,
              'marksPerQuestion': 1,
              'questions': [
                {
                  '_id': 'q1',
                  'questionText': 'What is the simillimum?',
                  'options': {'A': 'Option 1', 'B': 'Option 2'},
                  // Notice: correctOption must NOT be exposed
                }
              ]
            }
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = StudentExamService(client: mockClient);
      final activeExam = await service.startExam(examId, testType: 'grand_mock');

      expect(requestMethod, equals('POST'));
      expect(requestedUrl, equals('${ApiConstants.studentExams}/$examId/start'));
      expect(authHeader, equals('Bearer mock-student-bearer-token-12345'));
      expect(activeExam.id, equals(examId));
      expect(activeExam.questions.length, equals(1));
      expect(activeExam.questions.first.questionText, equals('What is the simillimum?'));
    });

    test('5. submitExam issues POST /api/student/exams/:id/submit with formatted answers array', () async {
      String? requestedUrl;
      String? authHeader;
      String? requestMethod;
      Map<String, dynamic>? requestBody;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        authHeader = request.headers['Authorization'];
        requestMethod = request.method;
        requestBody = jsonDecode(request.body) as Map<String, dynamic>;

        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              '_id': 'res-123',
              'examId': examId,
              'examTitle': 'Grand Mock Test',
              'score': 45,
              'totalMarks': 50,
              'totalQuestions': 50,
              'totalCorrect': 45,
              'totalWrong': 5,
              'unanswered': 0,
              'percentage': 90.0,
              'status': 'passed',
            }
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = StudentExamService(client: mockClient);
      final answers = {
        'q1': 'A',
        'q2': 'C',
      };

      final result = await service.submitExam(examId, answers, testType: 'grand_mock');

      expect(requestMethod, equals('POST'));
      expect(requestedUrl, equals('${ApiConstants.studentExams}/$examId/submit'));
      expect(authHeader, equals('Bearer mock-student-bearer-token-12345'));
      expect(requestBody, isNotNull);
      expect(requestBody!['answers'], isA<List>());
      final formattedAnswers = requestBody!['answers'] as List;
      expect(formattedAnswers.length, equals(2));
      expect(formattedAnswers[0], equals({'questionId': 'q1', 'selectedOption': 'A'}));
      expect(formattedAnswers[1], equals({'questionId': 'q2', 'selectedOption': 'C'}));
      expect(result.score, equals(45));
    });

    test('6. ExamAttemptHistoryResolver resolves real StudentResult list without fake preview items', () {
      const exam = StudentExamModel(
        id: examId,
        title: 'Organon Course Exam',
        testType: 'course_test',
        marksPerQuestion: 1,
        durationMinutes: 60,
        totalQuestions: 50,
        totalMarks: 50,
        status: 'Completed',
        attemptStatus: 'Completed',
        totalAttempts: 2,
        latestScore: 42,
        bestScore: 45,
        latestResultId: 'res-attempt-2',
      );

      final List<StudentResult> realResults = [
        StudentResult(
          id: 'res-attempt-1',
          studentId: 'stud-1',
          exam: const ExamResultInfo(
            id: examId,
            title: 'Organon Course Exam',
            marksPerQuestion: 1,
            durationMinutes: 60,
            totalQuestions: 50,
          ),
          score: 38,
          totalMarks: 50,
          totalAttempted: 50,
          totalCorrect: 38,
          totalWrong: 12,
          status: 'passed',
          answers: const [],
          createdAt: DateTime(2026, 10, 20, 10, 0),
        ),
        StudentResult(
          id: 'res-attempt-2',
          studentId: 'stud-1',
          exam: const ExamResultInfo(
            id: examId,
            title: 'Organon Course Exam',
            marksPerQuestion: 1,
            durationMinutes: 60,
            totalQuestions: 50,
          ),
          score: 42,
          totalMarks: 50,
          totalAttempted: 50,
          totalCorrect: 42,
          totalWrong: 8,
          status: 'passed',
          answers: const [],
          createdAt: DateTime(2026, 10, 22, 14, 30),
        ),
      ];

      final resolved = ExamAttemptHistoryResolver.resolve(
        exam: exam,
        availableResults: realResults,
      );

      expect(resolved.length, equals(2));
      expect(resolved[0].attemptNumber, equals(1));
      expect(resolved[0].score, equals(38));
      expect(resolved[0].resultId, equals('res-attempt-1'));
      expect(resolved[0].isPreview, isFalse);

      expect(resolved[1].attemptNumber, equals(2));
      expect(resolved[1].score, equals(42));
      expect(resolved[1].resultId, equals('res-attempt-2'));
      expect(resolved[1].isPreview, isFalse);
    });

    testWidgets('7. StudentExamCard displays Result Overview with Latest Score, Best Score, and Reattempt button', (tester) async {
      const completedExam = StudentExamModel(
        id: examId,
        title: 'Pathology Milestone Test',
        testType: 'course_test',
        marksPerQuestion: 1,
        totalQuestions: 50,
        durationMinutes: 60,
        totalMarks: 50,
        status: 'Completed',
        attemptStatus: 'Completed',
        totalAttempts: 2,
        latestScore: 40,
        bestScore: 45,
        latestResultId: 'res-attempt-2',
      );

      bool reattemptCalled = false;
      bool viewResultCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: completedExam,
              courseLabel: 'Pathology',
              onReattempt: () {
                reattemptCalled = true;
              },
              onViewResult: () {
                viewResultCalled = true;
              },
            ),
          ),
        ),
      );

      // Verify Result Overview container
      expect(find.text('Result Overview'), findsOneWidget);
      expect(find.text('Latest Score'), findsOneWidget);
      expect(find.text('40 / 50'), findsOneWidget);
      expect(find.text('Best Score'), findsOneWidget);
      expect(find.text('45 / 50'), findsOneWidget);
      expect(find.text('Total Attempts'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      // Verify Action buttons: View Result and Reattempt
      final reattemptBtn = find.text('Reattempt');
      expect(reattemptBtn, findsOneWidget);
      await tester.tap(reattemptBtn);
      await tester.pump();
      expect(reattemptCalled, isTrue);

      final viewResultBtn = find.text('View Result >');
      expect(viewResultBtn, findsOneWidget);
      await tester.tap(viewResultBtn);
      await tester.pump();
      expect(viewResultCalled, isTrue);
    });
  });
}
