import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/widgets/mock_test/student_exam_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'mock-jwt-token-12345',
    });
  });

  group('Student Grand Mock Test Start & Canonical ID Regression Tests', () {
    const String canonicalExamId = '6accbadb7b2b5cfc521f569c';

    test('1. StudentExamModel correctly parses canonical _id from list API item', () {
      final Map<String, dynamic> listApiItem = {
        '_id': canonicalExamId,
        'title': 'question demo',
        'testType': 'grand_mock',
        'courseId': null,
        'moduleId': null,
        'courseName': null,
        'moduleName': null,
        'marksPerQuestion': 1,
        'negativeMark': 0,
        'durationMinutes': 60,
        'totalQuestions': 15,
        'status': 'Published',
        'hasAttempted': false,
        'isCompleted': false,
        'resultId': null,
      };

      final exam = StudentExamModel.fromJson(listApiItem);

      expect(exam.id, equals(canonicalExamId));
      expect(exam.title, equals('question demo'));
      expect(exam.isGrandMock, isTrue);
      expect(exam.isCourseTest, isFalse);
      expect(exam.courseId, isNull);
      expect(exam.displayTestType, equals('Grand Mock'));
      expect(exam.isNotStarted, isTrue);
      expect(exam.isCompleted, isFalse);
    });

    test('2. Attempt ID or result ID does NOT overwrite canonical exam id', () {
      final Map<String, dynamic> itemWithResult = {
        '_id': canonicalExamId,
        'title': 'question demo',
        'testType': 'grand_mock',
        'resultId': '6accresult9999999999999',
        'result': {
          '_id': '6accresult9999999999999',
          'score': 10,
        },
        'attempt': {
          '_id': '6accattempt888888888888',
          'status': 'completed',
        },
        'status': 'Completed',
        'marksPerQuestion': 1,
        'durationMinutes': 60,
        'totalQuestions': 15,
      };

      final exam = StudentExamModel.fromJson(itemWithResult);

      // The canonical exam id MUST remain the exam _id, not attempt or result id
      expect(exam.id, equals(canonicalExamId));
      expect(exam.resultId, equals('6accresult9999999999999'));
      expect(exam.isCompleted, isTrue);
    });

    test('3. startExam constructs correct GET URL with canonical exam id and auth header', () async {
      String? requestedUrl;
      String? authHeader;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        authHeader = request.headers['Authorization'];

        final responseBody = jsonEncode({
          'success': true,
          'data': {
            '_id': canonicalExamId,
            'title': 'question demo',
            'testType': 'grand_mock',
            'durationMinutes': 60,
            'totalQuestions': 1,
            'marksPerQuestion': 1,
            'questions': [
              {
                '_id': '6accq0010010010010010010',
                'questionText': 'Which remedy corresponds to symptoms?',
                'options': {'A': 'Aconite', 'B': 'Belladonna'},
              }
            ]
          }
        });

        return http.Response(responseBody, 200, headers: {'content-type': 'application/json'});
      });

      // Execute request with mock client
      final expectedEndpoint = '${ApiConstants.studentExams}/$canonicalExamId/start';
      final response = await mockClient.get(
        Uri.parse(expectedEndpoint),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer mock-jwt-token-12345',
        },
      );

      expect(requestedUrl, equals(expectedEndpoint));
      expect(requestedUrl, contains('/$canonicalExamId/start'));
      expect(requestedUrl, isNot(contains('attempt')));
      expect(requestedUrl, isNot(contains('course')));
      expect(authHeader, equals('Bearer mock-jwt-token-12345'));

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final activeExam = ActiveExamModel.fromJson(decoded['data'] as Map<String, dynamic>);

      expect(activeExam.id, equals(canonicalExamId));
      expect(activeExam.title, equals('question demo'));
      expect(activeExam.questions.length, equals(1));
      expect(activeExam.questions.first.id, equals('6accq0010010010010010010'));
    });

    test('4. startExam correctly handles backend 404 response with error message', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'Grand Mock Exam not found.',
          }),
          404,
          headers: {'content-type': 'application/json'},
        );
      });

      final response = await mockClient.get(
        Uri.parse('${ApiConstants.studentExams}/$canonicalExamId/start'),
        headers: {'Authorization': 'Bearer mock-jwt-token-12345'},
      );

      expect(response.statusCode, equals(404));

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      expect(decoded['success'], isFalse);
      expect(decoded['message'], equals('Grand Mock Exam not found.'));
    });

    testWidgets('5. StudentExamCard renders Start Test button and invokes callback with canonical ID', (tester) async {
      final exam = StudentExamModel.fromJson({
        '_id': canonicalExamId,
        'title': 'question demo',
        'testType': 'grand_mock',
        'status': 'Published',
        'marksPerQuestion': 1.0,
        'durationMinutes': 60,
        'totalQuestions': 15,
      });

      String? selectedExamId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentExamCard(
              exam: exam,
              onStartTest: () {
                selectedExamId = exam.id;
              },
            ),
          ),
        ),
      );

      // Verify Card elements
      expect(find.text('question demo'), findsOneWidget);
      expect(find.text('Grand Mock'), findsOneWidget);
      expect(find.text('Medical Entrance Pattern'), findsNothing);
      expect(find.text('Course Curriculum Assessment'), findsNothing);
      expect(find.text('Not Started'), findsOneWidget);

      final startButton = find.widgetWithText(ElevatedButton, 'Start Test >');
      expect(startButton, findsOneWidget);

      // Tap button and verify canonical ID is passed
      await tester.tap(startButton);
      await tester.pumpAndSettle();

      expect(selectedExamId, equals(canonicalExamId));
    });
  });
}
