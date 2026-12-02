import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/student_exam_service.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

void main() {
  const types = [
    'standard_mcq',
    'two_statement',
    'assertion_reason',
    'multiple_statement',
    'statement_assumption',
    'statement_conclusion',
    'statement_argument',
    'clinical_case',
    'image_based',
  ];

  test(
      'active model parses every supported type and strips answers recursively',
      () {
    for (final type in types) {
      final q = SanitizedQuestionModel.fromJson({
        'questionType': type,
        'questionText': 'Question',
        'imageUrl': 'https://example.invalid/question.png',
        'imageCaption': 'Question image caption',
        'passage': 'Question passage',
        'questionData': {
          'caseDescription': 'Case',
          'patientMeta': {
            'age': 'adult',
            'correctOption': 'D',
            'extractionSessionId': 'private-session',
          },
          'attachments': [
            {
              'url': 'https://example.invalid/case.png',
              'caption': 'Case image',
              'explanation': 'secret',
              'extractedQuestionId': 'private-extracted-question',
            }
          ],
          'assertion': 'A',
          'reason': 'R',
          'correctAnswer': 'C',
        },
        'options': {'A': 'a', 'C': 'c'},
        'optionImages': {
          'C': {'url': 'https://example.invalid/c.png', 'caption': 'C image'}
        },
        'tableData': {
          'headers': ['H'],
          'rows': [
            [
              'V',
              {
                'answerData': 'secret',
                'label': 'retained',
                'reviewedBy': 'private-reviewer',
                'reviewedAt': 'private-review-time',
              }
            ]
          ]
        },
        'questionNumber': 17,
        'correctOption': 'C',
        'explanation': 'secret',
        'isCorrect': true,
        'reviewedBy': 'private-root-reviewer',
        'reviewedAt': 'private-root-review-time',
        'futureOptional': {'answer': 'secret', 'safe': 'preserved'},
      });
      expect(q.questionType, type);
      expect(q.options.keys.toList(), ['A', 'C']);
      expect(q.questionNumber, 17);
      expect(q.imageUrl, 'https://example.invalid/question.png');
      expect(q.imageCaption, 'Question image caption');
      expect(q.passage, 'Question passage');
      expect(q.optionImages?['C']['caption'], 'C image');
      expect(q.questionData?['patientMeta'], {'age': 'adult'});
      expect(q.questionData?['attachments'].single['caption'], 'Case image');
      expect(q.tableData['rows'][0][1], {'label': 'retained'});
      expect(q.additionalFields['futureOptional'], {'safe': 'preserved'});
      final serialized = q.toJson();
      for (final forbidden in [
        'correctOption',
        'correctAnswer',
        'explanation',
        'isCorrect'
      ]) {
        expect(serialized.containsKey(forbidden), isFalse);
      }
      expect(serialized.toString(), isNot(contains('secret')));
      for (final provenanceField in [
        'extractionSessionId',
        'extractedQuestionId',
        'reviewedBy',
        'reviewedAt',
      ]) {
        expect(serialized.toString(), isNot(contains(provenanceField)));
      }
    }
  });

  test(
      'active model filters answer aliases recursively in lists and serialized extras',
      () {
    final q = SanitizedQuestionModel.fromJson({
      'questionText': 'Keep this question text mentioning the word answer.',
      'tableData': [
        {
          'header': 'Patient',
          'selectedOptionText': 'secret',
          'value': 'retained'
        },
        [
          {
            'answerData': {'correctAnswerText': 'secret'},
            'content': 'retained'
          }
        ],
      ],
      'questionData': {
        'assertion': 'Visible assertion',
        'meta': {'answer_id': 'secret', 'age': 42},
      },
      'optionImages': {
        'B': {
          'url': 'image.png',
          'caption': 'Visible caption',
          'selectedOption': 'secret'
        },
      },
      'futureOptional': {
        'selectedOption': 'secret',
        'inner': [
          {'answerData': 'secret', 'safe': 'retained'}
        ],
      },
    });

    final serialized = q.toJson();
    expect(q.tableData[0], {'header': 'Patient', 'value': 'retained'});
    expect(q.tableData[1][0], {'content': 'retained'});
    expect(q.questionData?['assertion'], 'Visible assertion');
    expect(q.questionData?['meta'], {'age': 42});
    expect(q.optionImages?['B'],
        {'url': 'image.png', 'caption': 'Visible caption'});
    expect(q.additionalFields['futureOptional'], {
      'inner': [
        {'safe': 'retained'}
      ],
    });
    expect(serialized.toString(), contains('Visible assertion'));
    expect(serialized.toString(), contains('Visible caption'));
    for (final forbidden in [
      'secret',
      'selectedOption',
      'answerData',
      'correctAnswerText',
      'selectedOptionText',
      'answer_id',
    ]) {
      expect(serialized.toString(), isNot(contains(forbidden)));
    }
  });

  test('active model handles null and missing structured fields', () {
    final q = SanitizedQuestionModel.fromJson({
      'questionText': 'Legacy',
      'options': {'A': 'a', 'C': 'c'},
      'questionData': null
    });
    expect(q.questionType, 'standard_mcq');
    expect(q.questionData, isNull);
    expect(q.tableData, isNull);
    expect(q.options.keys.toList(), ['A', 'C']);
  });

  test(
      'result answer preserves backend structured data and answer review fields',
      () {
    final answer = StudentAnswer.fromJson({
      'questionId': 'q1',
      'questionText': 'Q',
      'questionType': 'clinical_case',
      'questionNumber': 8,
      'questionData': {
        'caseDescription': 'Case',
        'attachments': [
          {'url': 'x', 'caption': 'y'}
        ]
      },
      'passage': 'P',
      'tableData': [
        ['a']
      ],
      'imageCaption': 'Image',
      'optionImages': {
        'A': {'url': 'a', 'caption': 'A'}
      },
      'options': {'A': 'a'},
      'selectedOption': 'A',
      'correctOption': 'A',
      'explanation': 'Because',
      'isCorrect': true,
      'status': 'correct',
    });
    expect(answer.questionType, 'clinical_case');
    expect(answer.questionNumber, 8);
    expect(answer.questionData?['attachments'].single['caption'], 'y');
    expect(answer.tableData, [
      ['a']
    ]);
    expect(answer.status, 'correct');
  });

  test('JSON answer-key contract maps structured fields', () {
    final items = buildAnswerKeyItemsFromJson({
      'questions': [
        {
          'questionNumber': 4,
          'questionType': 'assertion_reason',
          'questionText': 'Q',
          'questionData': {'assertion': 'A', 'reason': 'R'},
          'passage': 'P',
          'tableData': {'x': 'y'},
          'imageCaption': 'caption',
          'optionImages': {
            'A': {'url': 'https://example.invalid/a.png', 'caption': 'A'}
          },
          'options': {'A': 'a', 'B': 'b'},
          'selectedOption': 'B',
          'correctOption': 'A',
          'explanation': 'Reason',
          'isCorrect': false,
          'status': 'wrong',
        }
      ],
    });
    expect(items.single.questionType, 'assertion_reason');
    expect(items.single.questionNumber, 4);
    expect(items.single.correctOption, 'A');
    expect(items.single.status, 'wrong');
    expect(items.single.optionImages?['A']['caption'], 'A');
  });

  test('authorized answer-key numbering matches original paper by stable ID',
      () {
    final items = buildAnswerKeyItemsFromJson({
      'questions': [
        {
          'questionId': 'q-b',
          'questionNumber': 1,
          'questionText': 'Second paper question'
        },
        {
          'questionId': 'q-a',
          'questionNumber': 2,
          'questionText': 'First paper question'
        },
        {
          'questionId': 'unknown',
          'questionNumber': 3,
          'questionText': 'Unmatched'
        },
      ],
    }, rawQuestions: [
      {'_id': 'q-a', 'questionNumber': 20},
      {'_id': 'q-b', 'questionNumber': 10},
    ]);

    expect(items.map((item) => item.questionNumber).toList(), [10, 20, 3]);
    expect(items.map((item) => item.questionId).toList(),
        ['q-b', 'q-a', 'unknown']);
  });

  test(
      'answer-key numbering falls back to backend number when ID or paper number is absent',
      () {
    final items = buildAnswerKeyItemsFromJson({
      'questions': [
        {'questionId': 'q-a', 'questionNumber': 7},
        {'questionNumber': 8},
      ],
    }, rawQuestions: [
      {'_id': 'q-a'},
      {'_id': 'q-b', 'questionNumber': 12},
    ]);

    expect(items.map((item) => item.questionNumber).toList(), [7, 8]);
  });

  test('answer-key request is authenticated and backend 403 is surfaced',
      () async {
    http.Request? captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
          '{"success":false,"message":"A completed attempt is required."}',
          403);
    });
    final service =
        StudentExamService(client: client, authService: _TokenAuthService());
    await expectLater(service.getAnswerKey('exam-1', resultId: 'result-2'),
        throwsA(isA<Exception>()));
    expect(captured?.headers['authorization'], 'Bearer test-token');
    expect(captured?.url.path,
        contains('/student/exams/exam-1/results/result-2/answer-key'));
  });
}

class _TokenAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'test-token';
}
