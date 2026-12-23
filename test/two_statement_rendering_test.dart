import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';
import 'package:student_frontend/widgets/mock_test/structured_question_content.dart';

void main() {
  test('SanitizedQuestionModel preserves two_statement questionData and normalizes aliases and inline fallback', () {
    final standard = SanitizedQuestionModel.fromJson({
      '_id': 'q17',
      'questionNumber': 17,
      'questionType': 'two_statement',
      'questionText': 'Given below are two statements:',
      'questionData': {
        'statement1Label': 'Statement I',
        'statement1': 'Aphorism 210 deals with mental diseases.',
        'statement2Label': 'Statement II',
        'statement2': 'Aphorism 211 emphasizes state of mind.',
      },
      'options': {'A': 'Both true', 'B': 'Both false', 'C': 'I true', 'D': 'II true'},
    });

    expect(standard.questionType, 'two_statement');
    expect(standard.questionData?['statement1'], 'Aphorism 210 deals with mental diseases.');
    expect(standard.questionData?['statement2'], 'Aphorism 211 emphasizes state of mind.');

    final aliased = SanitizedQuestionModel.fromJson({
      '_id': 'q17_alias',
      'questionType': 'two_statements',
      'questionText': 'Given below are two statements:',
      'questionData': {
        'statementI': 'First aliased statement.',
        'statementII': 'Second aliased statement.',
      },
      'options': {'A': 'A', 'B': 'B', 'C': 'C', 'D': 'D'},
    });

    expect(aliased.questionType, 'two_statement');
    expect(aliased.questionData?['statement1'], 'First aliased statement.');
    expect(aliased.questionData?['statement2'], 'Second aliased statement.');

    final inline = SanitizedQuestionModel.fromJson({
      '_id': 'q17_inline',
      'questionType': 'two_statement',
      'questionText': 'Evaluate:\nStatement I. First inline statement.\nStatement II. Second inline statement.',
      'options': {'A': 'A', 'B': 'B', 'C': 'C', 'D': 'D'},
    });

    expect(inline.questionText, 'Evaluate:');
    expect(inline.questionData?['statement1'], 'First inline statement.');
    expect(inline.questionData?['statement2'], 'Second inline statement.');
  });

  test('StudentResult.fromJson and buildAnswerKeyItems preserve two_statement questionType and questionData', () {
    final result = StudentResult.fromJson({
      '_id': 'res_1',
      'exam': {
        '_id': '6b2384237444910922f36977',
        'title': 'APHORISMS 210-294',
        'questions': [
          {
            '_id': 'q17',
            'questionNumber': 17,
            'questionType': 'two_statement',
            'questionText': 'Given below are two statements:',
            'questionData': {
              'statement1Label': 'Statement I',
              'statement1': 'Statement one text.',
              'statement2Label': 'Statement II',
              'statement2': 'Statement two text.',
            },
            'options': {'A': 'Both true', 'B': 'Both false', 'C': 'I true', 'D': 'II true'},
            'correctOption': 'A',
          },
        ],
      },
      'answers': [
        {
          'questionId': 'q17',
          'selectedOption': 'A',
          'isCorrect': true,
        },
      ],
    });

    expect(result.answers.length, 1);
    expect(result.answers.first.questionType, 'two_statement');
    expect(result.answers.first.questionData?['statement1'], 'Statement one text.');
    expect(result.answers.first.questionData?['statement2'], 'Statement two text.');

    // Simulate fallback to result.answers when rawQuestions/questions are omitted
    final resultAnswersOnly = StudentResult(
      id: result.id,
      studentId: 'stu_1',
      exam: ExamResultInfo(
        id: result.exam.id,
        title: result.exam.title,
        durationMinutes: 60,
        marksPerQuestion: 4,
        totalQuestions: 1,
      ),
      score: 4,
      totalMarks: 4,
      totalAttempted: 1,
      totalCorrect: 1,
      totalWrong: 0,
      rawPercentage: 100,
      status: 'Completed',
      answers: result.answers,
    );
    final items = buildAnswerKeyItems(result: resultAnswersOnly);
    expect(items.length, 1);
    expect(items.first.questionType, 'two_statement');
    expect(items.first.questionData?['statement1'], 'Statement one text.');
    expect(items.first.questionData?['statement2'], 'Statement two text.');
  });

  testWidgets('StructuredQuestionContent renders Statement I and Statement II for two_statement',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                StructuredQuestionContent(
                  question: {
                    'questionType': 'two_statement',
                    'questionText': 'Given below are two statements:',
                    'questionData': {
                      'statement1Label': 'Statement I',
                      'statement1': 'Mental symptoms are paramount.',
                      'statement2Label': 'Statement II',
                      'statement2': 'Local maladies require internal medicine.',
                    },
                  },
                ),
                StructuredQuestionContent(
                  question: {
                    'questionType': 'two_statement',
                    'questionText': 'Statement I. Inline dotted S1. Statement II. Inline dotted S2.',
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Statement I'), findsNWidgets(2));
    expect(find.text('Statement II'), findsNWidgets(2));
    expect(find.text('Mental symptoms are paramount.'), findsOneWidget);
    expect(find.text('Local maladies require internal medicine.'), findsOneWidget);
    expect(find.text('Inline dotted S1.'), findsOneWidget);
    expect(find.text('Inline dotted S2.'), findsOneWidget);
  });
}
