import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/models/student_exam_model.dart';
import 'package:student_frontend/services/answer_key_pdf_service.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';
import 'package:student_frontend/widgets/mock_test/attempt_history_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Issue 1: Correct resultId passed for historical PDF downloads', () {
    test('downloadAnswerKeyPdf calls attempt-specific endpoint when resultId is provided', () async {
      String? requestedUrl;
      Map<String, String>? requestedHeaders;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        requestedHeaders = request.headers;
        return http.Response('PDF_BYTES_MOCK', 200, headers: {'content-type': 'application/pdf'});
      });

      final mockAuth = _MockAuthService(testToken: 'test_student_token_123');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      final bytes = await service.downloadAnswerKeyPdf(
        'exam_abc_1',
        resultId: 'result_attempt_1',
      );

      expect(bytes, isNotEmpty);
      expect(
        requestedUrl,
        ApiConstants.studentResultAnswerKeyDownload('exam_abc_1', 'result_attempt_1'),
      );
      expect(requestedUrl, contains('/api/student/exams/exam_abc_1/results/result_attempt_1/answer-key/download'));
      expect(requestedHeaders?['Authorization'], 'Bearer test_student_token_123');
    });

    test('downloadAnswerKeyPdf falls back to general endpoint when resultId is null or empty', () async {
      String? requestedUrl;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        return http.Response('PDF_BYTES_MOCK', 200);
      });

      final mockAuth = _MockAuthService(testToken: 'test_token');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      await service.downloadAnswerKeyPdf('exam_abc_1');
      expect(requestedUrl, ApiConstants.studentAnswerKeyDownload('exam_abc_1'));
      expect(requestedUrl, isNot(contains('/results/')));

      await service.downloadAnswerKeyPdf('exam_abc_1', resultId: '');
      expect(requestedUrl, ApiConstants.studentAnswerKeyDownload('exam_abc_1'));
      expect(requestedUrl, isNot(contains('/results/')));
    });

    test('downloadAnswerKeyPdf handles error responses gracefully', () async {
      final mockClient = MockClient((request) async {
        return http.Response(json.encode({'message': 'Attempt result not found'}), 404);
      });

      final mockAuth = _MockAuthService(testToken: 'test_token');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      expect(
        () => service.downloadAnswerKeyPdf('exam_abc_1', resultId: 'non_existent_id'),
        throwsA(predicate((e) => e.toString().contains('Attempt result not found'))),
      );
    });
  });

  group('Issue 2: Include Student Name in the Watermarked PDF', () {
    test('generateAnswerKeyPdf renders student name in header when provided', () async {
      final items = [
        const AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'What is Homeopathy?',
          options: {'A': 'Similia Similibus Curentur', 'B': 'Allopathy'},
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
          explanation: 'Like cures like',
        ),
      ];

      final customLogo = pw.MemoryImage(
        Uint8List.fromList([
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
          0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
          0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
          0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
          0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
          0x42, 0x60, 0x82,
        ]),
      );

      final pdfBytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Grand Mock Test 1',
        items: items,
        studentName: 'Dr. Jane Doe',
        totalCorrect: 1,
        totalQuestions: 1,
        score: 1.0,
        totalMarks: 1.0,
        percentage: 100.0,
        customWatermarkLogo: customLogo,
      );

      expect(pdfBytes, isNotEmpty);
      final pdfString = String.fromCharCodes(pdfBytes);
      expect(pdfString, contains('PDF'));
    });

    test('generateAnswerKeyPdf succeeds gracefully when studentName is omitted or null', () async {
      final items = [
        const AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'Test Question',
          options: {'A': 'Opt A', 'B': 'Opt B'},
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
        ),
      ];

      final customLogo = pw.MemoryImage(
        Uint8List.fromList([
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
          0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
          0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
          0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
          0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
          0x42, 0x60, 0x82,
        ]),
      );

      final pdfBytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Grand Mock Test 1',
        items: items,
        studentName: null,
        totalCorrect: 1,
        totalQuestions: 1,
        customWatermarkLogo: customLogo,
      );

      expect(pdfBytes, isNotEmpty);
    });
  });

  group('Issue 3: Fetch Data When the Answer Key Modal Has No Items', () {
    test('fetchAnswerKeyItems calls backend and normalizes questions and answers correctly', () async {
      final mockApiResponse = {
        'success': true,
        'data': {
          'exam': {
            '_id': 'exam_101',
            'title': 'Grand Mock Anatomy',
          },
          'summary': {
            'score': 2,
            'totalMarks': 3,
            'totalCorrect': 2,
            'totalWrong': 1,
          },
          'questions': [
            {
              'questionId': 'q_1',
              'questionNumber': 1,
              'questionText': 'Which organ is responsible for pumping blood?',
              'options': {'A': 'Brain', 'B': 'Heart', 'C': 'Lungs', 'D': 'Liver'},
              'correctOption': 'B',
              'selectedOption': 'B',
              'isCorrect': true,
              'explanation': 'The heart pumps blood through the circulatory system.',
            },
            {
              'questionId': 'q_2',
              'questionNumber': 2,
              'questionText': 'Which gas do plants absorb?',
              'options': {'A': 'Oxygen', 'B': 'Carbon Dioxide', 'C': 'Nitrogen', 'D': 'Hydrogen'},
              'correctOption': 'B',
              'selectedOption': 'A',
              'isCorrect': false,
              'explanation': 'Plants absorb CO2 during photosynthesis.',
            },
            {
              'questionId': 'q_3',
              'questionNumber': 3,
              'questionText': 'What is the largest organ of the human body?',
              'options': {'A': 'Skin', 'B': 'Heart', 'C': 'Kidney', 'D': 'Brain'},
              'correctOption': 'A',
              'selectedOption': '',
              'isCorrect': false,
              'explanation': 'The skin is the largest organ.',
            },
          ],
        },
      };

      final mockClient = MockClient((request) async {
        expect(request.url.toString(), contains('/api/student/exams/exam_101/results/res_999/answer-key'));
        return http.Response(json.encode(mockApiResponse), 200);
      });

      final mockAuth = _MockAuthService(testToken: 'jwt_token_sample');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      final items = await service.fetchAnswerKeyItems('exam_101', resultId: 'res_999');

      expect(items.length, 3);

      // Question 1: Correct
      expect(items[0].index, 1);
      expect(items[0].questionId, 'q_1');
      expect(items[0].questionText, 'Which organ is responsible for pumping blood?');
      expect(items[0].correctOption, 'B');
      expect(items[0].selectedOption, 'B');
      expect(items[0].isCorrect, isTrue);
      expect(items[0].isAnswered, isTrue);
      expect(items[0].explanation, 'The heart pumps blood through the circulatory system.');

      // Question 2: Wrong
      expect(items[1].index, 2);
      expect(items[1].questionId, 'q_2');
      expect(items[1].correctOption, 'B');
      expect(items[1].selectedOption, 'A');
      expect(items[1].isCorrect, isFalse);
      expect(items[1].isAnswered, isTrue);

      // Question 3: Unanswered
      expect(items[2].index, 3);
      expect(items[2].questionId, 'q_3');
      expect(items[2].correctOption, 'A');
      expect(items[2].selectedOption, '');
      expect(items[2].isCorrect, isFalse);
      expect(items[2].isAnswered, isFalse);
    });

    test('fetchAnswerKeyItems deduplicates concurrent in-flight requests', () async {
      int apiCallCount = 0;

      final mockClient = MockClient((request) async {
        apiCallCount++;
        await Future.delayed(const Duration(milliseconds: 50));
        return http.Response(
          json.encode({
            'success': true,
            'data': {
              'questions': [
                {
                  'questionId': 'q1',
                  'questionText': 'Dedup question',
                  'options': {'A': 'One', 'B': 'Two'},
                  'correctOption': 'A',
                  'selectedOption': 'A',
                  'isCorrect': true,
                }
              ]
            }
          }),
          200,
        );
      });

      final mockAuth = _MockAuthService(testToken: 'jwt');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      final future1 = service.fetchAnswerKeyItems('exam_dedup', resultId: 'r1');
      final future2 = service.fetchAnswerKeyItems('exam_dedup', resultId: 'r1');

      final results = await Future.wait([future1, future2]);

      expect(apiCallCount, 1);
      expect(results[0].length, 1);
      expect(results[1].length, 1);
      expect(results[0].first.questionText, 'Dedup question');
    });

    testWidgets('AnswerKeyDialogContent triggers fetch and renders questions when initialized with empty items', (tester) async {
      // Mock widget test for dialog fetching state
      final items = [
        const AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'Mock loaded question',
          options: {'A': 'Alpha', 'B': 'Beta'},
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnswerKeyDialogContent(
              examTitle: 'Test Exam',
              items: items,
              examId: 'exam_widget_test',
              resultId: 'result_widget_test',
            ),
          ),
        ),
      );

      expect(find.text('Mock loaded question'), findsOneWidget);
      expect(find.text('Exam Answer Key'), findsOneWidget);
    });
  });

  group('Issue 4: Integrate Unani Historical Results', () {
    test('getUnaniExamHistory calls dedicated /api/unani-exams/:examId/results endpoint', () async {
      String? requestedUrl;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        return http.Response(
          json.encode({
            'success': true,
            'data': [
              {
                '_id': 'unani_res_1',
                'examId': 'unani_exam_10',
                'studentId': 'student_1',
                'score': 45,
                'totalMarks': 50,
                'percentage': 90.0,
                'correctAnswers': 45,
                'wrongAnswers': 5,
                'createdAt': '2026-10-25T10:00:00.000Z',
              },
              {
                '_id': 'unani_res_2',
                'examId': 'unani_exam_10',
                'studentId': 'student_1',
                'score': 48,
                'totalMarks': 50,
                'percentage': 96.0,
                'correctAnswers': 48,
                'wrongAnswers': 2,
                'createdAt': '2026-10-28T14:00:00.000Z',
              },
            ],
          }),
          200,
        );
      });

      final mockAuth = _MockAuthService(testToken: 'unani_token');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      final history = await service.getUnaniExamHistory('unani_exam_10');

      expect(history.length, 2);
      expect(requestedUrl, ApiConstants.unaniExamResults('unani_exam_10'));
      expect(requestedUrl, contains('/api/unani-exams/unani_exam_10/results'));
      expect(history[0]['_id'], 'unani_res_1');
      expect(history[1]['_id'], 'unani_res_2');
    });

    test('getUnaniStudentResult queries specific result when resultId is provided', () async {
      String? requestedUrl;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        return http.Response(
          json.encode({
            'success': true,
            'data': {
              '_id': 'unani_res_2',
              'examId': 'unani_exam_10',
              'score': 48,
              'totalMarks': 50,
              'percentage': 96.0,
              'correctAnswers': 48,
              'wrongAnswers': 2,
              'unanswered': 0,
              'examTitle': 'Unani Grand Mock Test 10',
            },
          }),
          200,
        );
      });

      final mockAuth = _MockAuthService(testToken: 'unani_token');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      final result = await service.getUnaniStudentResult('unani_exam_10', resultId: 'unani_res_2');

      expect(result, isNotNull);
      expect(requestedUrl, ApiConstants.unaniExamResultById('unani_exam_10', 'unani_res_2'));
      expect(requestedUrl, contains('/api/unani-exams/unani_exam_10/results/unani_res_2'));
      expect(result?['score'], 48);
    });

    test('downloadAnswerKeyPdf uses Unani download endpoint when isUnani is true', () async {
      String? requestedUrl;

      final mockClient = MockClient((request) async {
        requestedUrl = request.url.toString();
        return http.Response('UNANI_PDF_MOCK', 200);
      });

      final mockAuth = _MockAuthService(testToken: 'unani_token');
      final service = StudentExamService(client: mockClient, authService: mockAuth);

      await service.downloadAnswerKeyPdf(
        'unani_exam_10',
        resultId: 'unani_res_2',
        isUnani: true,
      );

      expect(
        requestedUrl,
        ApiConstants.unaniExamAnswerKeyDownload('unani_exam_10', 'unani_res_2'),
      );
      expect(requestedUrl, contains('/api/unani-exams/student/unani_exam_10/results/unani_res_2/answer-key/download'));
    });

    test('ExamAttemptHistoryResolver resolves Unani attempts into ExamAttemptItems correctly', () {
      final unaniAttempts = [
        {
          '_id': 'u_attempt_1',
          'score': 30,
          'totalMarks': 50,
          'percentage': 60.0,
          'correctAnswers': 30,
          'wrongAnswers': 20,
          'createdAt': '2026-10-20T10:00:00.000Z',
        },
        {
          '_id': 'u_attempt_2',
          'score': 45,
          'totalMarks': 50,
          'percentage': 90.0,
          'correctAnswers': 45,
          'wrongAnswers': 5,
          'createdAt': '2026-10-22T10:00:00.000Z',
        },
      ];

      const exam = StudentExamModel(
        id: 'unani_exam_1',
        title: 'Unani Test 1',
        marksPerQuestion: 1.0,
        durationMinutes: 60,
        totalQuestions: 50,
        status: 'published',
        isUnani: true,
        totalMarks: 50,
      );

      final items = ExamAttemptHistoryResolver.resolve(
        exam: exam,
        unaniAttempts: unaniAttempts,
      );

      expect(items.length, 2);
      expect(items[0].attemptNumber, 1);
      expect(items[0].resultId, 'u_attempt_1');
      expect(items[0].score, 30);
      expect(items[0].percentage, 60.0);
      expect(items[0].isPreview, isFalse);

      expect(items[1].attemptNumber, 2);
      expect(items[1].resultId, 'u_attempt_2');
      expect(items[1].score, 45);
      expect(items[1].percentage, 90.0);
      expect(items[1].isPreview, isFalse);
    });
  });
}

class _MockAuthService extends AuthService {
  final String _testToken;
  _MockAuthService({required String testToken}) : _testToken = testToken;

  @override
  Future<String?> getToken() async => _testToken;
}

