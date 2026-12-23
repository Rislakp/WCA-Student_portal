import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/widgets/mock_test/structured_question_content.dart';

void main() {
  test('SanitizedQuestionModel extracts inline Assertion (A) and Reason (R) when questionData is missing', () {
    final model = SanitizedQuestionModel.fromJson({
      '_id': 'q_ar_1',
      'questionType': 'assertion_reason',
      'questionText':
          'Evaluate:\nAssertion (A): Bryonia is worse from motion. Reason (R): Rhus tox is better from motion.',
      'options': {'A': 'Both', 'B': 'Neither', 'C': 'A only', 'D': 'R only'},
    });

    expect(model.questionData?['assertion'], 'Bryonia is worse from motion.');
    expect(model.questionData?['reason'], 'Rhus tox is better from motion.');
    expect(model.questionText, 'Evaluate:');
  });

  test('extractAssertionReasonFromText supports shorthand A: and R:', () {
    final res = extractAssertionReasonFromText(
      'A: Sulphur is an antipsoric.\nR: It acts deeply on skin.',
    );
    expect(res['assertion'], 'Sulphur is an antipsoric.');
    expect(res['reason'], 'It acts deeply on skin.');
  });

  testWidgets('StructuredQuestionContent renders populated, inline fallback, and absent Assertion & Reason safely',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              StructuredQuestionContent(
                question: {
                  'questionType': 'assertion_reason',
                  'questionText': 'Assertion (A): Belladonna has sudden onset. Reason (R): It has throbbing pain.',
                },
              ),
              StructuredQuestionContent(
                question: {
                  'questionType': 'assertion_reason',
                  'questionText': 'Missing statements:',
                  'questionData': {},
                },
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Assertion (A)'), findsNWidgets(2));
    expect(find.text('Belladonna has sudden onset.'), findsOneWidget);
    expect(find.text('Reason (R)'), findsNWidgets(2));
    expect(find.text('It has throbbing pain.'), findsOneWidget);
    expect(find.text('Statement not provided in source question.'), findsNWidgets(2));
  });

  testWidgets('StructuredQuestionContent normalizes type aliases and renders Statement I/II and Conclusions',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                StructuredQuestionContent(
                  question: {
                    'questionType': 'Assertion & Reason',
                    'questionData': {
                      'assertion': 'Aconite acts rapidly.',
                      'reason': 'It suits acute fear.',
                    },
                  },
                ),
                StructuredQuestionContent(
                  question: {
                    'questionType': 'two-statement',
                    'questionText': 'Statement I: First truth.\nStatement II: Second truth.',
                  },
                ),
                StructuredQuestionContent(
                  question: {
                    'questionType': 'statement_conclusion',
                    'questionText': 'Statement: All remedies are proved.\nConclusions:\nI. Some remedies are polychrests.',
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Aconite acts rapidly.'), findsOneWidget);
    expect(find.text('It suits acute fear.'), findsOneWidget);
    expect(find.text('Statement I'), findsOneWidget);
    expect(find.text('First truth.'), findsOneWidget);
    expect(find.text('Statement II'), findsOneWidget);
    expect(find.text('Second truth.'), findsOneWidget);
    expect(find.text('All remedies are proved.'), findsOneWidget);
    expect(find.text('Conclusions:'), findsOneWidget);
    expect(find.text('I. Some remedies are polychrests.'), findsOneWidget);
  });

  test('SanitizedQuestionModel normalizes match-the-following options and preserves normal text', () {
    final model = SanitizedQuestionModel.fromJson({
      '_id': 'q_match_1',
      'questionType': 'standard_mcq',
      'questionText': 'Match List I with List II:',
      'options': {
        'A': 'A-I, B-II,C-III D-IV',
        'B': 'A–II; B–III; C–IV; D–I',
        'C': 'A:III, B:IV, C:I, D:II',
        'D': 'Vitamin D',
      },
    });
    expect(model.options['A'], 'A-I, B-II, C-III, D-IV');
    expect(model.options['B'], 'A-II, B-III, C-IV, D-I');
    expect(model.options['C'], 'A-III, B-IV, C-I, D-II');
    expect(model.options['D'], 'Vitamin D');
    expect(formatMatchPairOption('AJL BI, CII, DIV'), 'A-I, B-I, C-II, D-IV');
    expect(formatMatchPairOption('AI BIL CIV, D-1'), 'A-I, B-II, C-IV, D-I');
    expect(formatMatchPairOption('A B-II, CII, D-IV'), 'A-I, B-II, C-II, D-IV');
    expect(formatMatchPairOption('AI BIL, C-1IV, D-1'), 'A-I, B-II, C-IV, D-I');
    expect(formatMatchPairOption('AAI, BIL C-I, D-IV'), 'A-I, B-II, C-I, D-IV');
  });
}
