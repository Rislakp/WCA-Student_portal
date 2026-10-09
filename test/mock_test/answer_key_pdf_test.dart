import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/services/answer_key_pdf_service.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

String _decodedPdfText(Uint8List bytes) {
  final source = latin1.decode(bytes);
  final decodedStreams = <String>[];
  var searchFrom = 0;
  while (true) {
    final streamMarker = source.indexOf('stream', searchFrom);
    if (streamMarker < 0) break;
    var dataStart = streamMarker + 'stream'.length;
    if (source.startsWith('\r\n', dataStart)) {
      dataStart += 2;
    } else if (source.startsWith('\n', dataStart)) {
      dataStart++;
    }
    final streamEnd = source.indexOf('endstream', dataStart);
    if (streamEnd < 0) break;
    var dataEnd = streamEnd;
    while (dataEnd > dataStart &&
        (bytes[dataEnd - 1] == 10 || bytes[dataEnd - 1] == 13)) {
      dataEnd--;
    }
    final payload = bytes.sublist(dataStart, dataEnd);
    final dictionaryStart = source.lastIndexOf('<<', streamMarker);
    final dictionary = dictionaryStart < 0
        ? ''
        : source.substring(dictionaryStart, streamMarker);
    try {
      decodedStreams.add(
        latin1.decode(ZLibDecoder().convert(payload)),
      );
    } on FormatException {
      if (!dictionary.contains('/FlateDecode')) {
        decodedStreams.add(latin1.decode(payload));
      }
    }
    searchFrom = streamEnd + 'endstream'.length;
  }
  final pdfLiterals = RegExp(r'\((?:\\.|[^\\)])*\)')
      .allMatches(decodedStreams.join('\n'))
      .map((match) => match.group(0)!.substring(1, match.group(0)!.length - 1))
      .map((text) => text.replaceAllMapped(
            RegExp(r'\\([\\()])'),
            (match) => match.group(1)!,
          ));
  return pdfLiterals.join(' ');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AnswerKeyPdfService - Option Label & Correct Answer Tests', () {
    test(
        'Requirement 1: Dynamic Option Label Generation (0 -> Option A, 1 -> Option B, etc.)',
        () {
      expect(AnswerKeyPdfService.formatOptionLabel(0), equals('Option A'));
      expect(AnswerKeyPdfService.formatOptionLabel(1), equals('Option B'));
      expect(AnswerKeyPdfService.formatOptionLabel(2), equals('Option C'));
      expect(AnswerKeyPdfService.formatOptionLabel(3), equals('Option D'));
      expect(AnswerKeyPdfService.formatOptionLabel(4), equals('Option E'));

      // Test with raw key provided by backend
      expect(AnswerKeyPdfService.formatOptionLabel(0, 'A'), equals('Option A'));
      expect(AnswerKeyPdfService.formatOptionLabel(1, 'B'), equals('Option B'));
      expect(AnswerKeyPdfService.formatOptionLabel(2, 'C'), equals('Option C'));
      expect(AnswerKeyPdfService.formatOptionLabel(3, 'D'), equals('Option D'));
      expect(AnswerKeyPdfService.formatOptionLabel(0, 'Option A'),
          equals('Option A'));
      expect(AnswerKeyPdfService.formatOptionLabel(1, 'Option B'),
          equals('Option B'));
      expect(AnswerKeyPdfService.formatOptionLabel(0, '0'), equals('Option A'));
      expect(AnswerKeyPdfService.formatOptionLabel(1, '1'), equals('Option B'));
    });

    test('Requirement 2: Option text cleaning strips redundant prefixes', () {
      expect(AnswerKeyPdfService.cleanOptionText('Option A: mcq', 0, 'A'),
          equals('mcq'));
      expect(AnswerKeyPdfService.cleanOptionText('Option B: lpj', 1, 'B'),
          equals('lpj'));
      expect(AnswerKeyPdfService.cleanOptionText('Option C: cwaecs', 2, 'C'),
          equals('cwaecs'));
      expect(AnswerKeyPdfService.cleanOptionText('Option D: cswds', 3, 'D'),
          equals('cswds'));
      expect(AnswerKeyPdfService.cleanOptionText('lpj', 1, 'B'), equals('lpj'));
      expect(AnswerKeyPdfService.cleanOptionText('cwaecs', 2, 'C'),
          equals('cwaecs'));
    });

    test('Requirement 7: PDF Generation produces valid PDF binary document',
        () async {
      final items = [
        AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'testing courses',
          options: const {
            'A': 'mcq',
            'B': 'lpj',
            'C': 'cwaecs',
            'D': 'cswds',
          },
          selectedOption: 'B',
          correctOption: 'A',
          isCorrect: false,
          isAnswered: true,
          explanation: 'Option A is the correct answer for testing courses.',
        ),
        AnswerKeyItem(
          index: 2,
          questionId: 'q2',
          questionText:
              'Which coronary artery supplies the SA node in most individuals?',
          options: const {
            'A': 'Left circumflex artery',
            'B': 'Right coronary artery',
            'C': 'Left anterior descending artery',
            'D': 'Marginal artery',
          },
          selectedOption: 'B',
          correctOption: 'B',
          isCorrect: true,
          isAnswered: true,
        ),
      ];

      final Uint8List pdfBytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'testing courses',
        items: items,
        studentName: 'Test Student',
        totalCorrect: 1,
        totalQuestions: 2,
        score: 1.0,
        totalMarks: 2.0,
        percentage: 50.0,
      );

      expect(pdfBytes, isNotEmpty);
      expect(pdfBytes.length, greaterThan(100));

      // Validate PDF Header '%PDF-'
      final header = String.fromCharCodes(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
    });

    test(
        'summary retains all five questions while PDF uses correct-answer-only presentation',
        () async {
      const options = {
        'A': 'Option A',
        'B': 'Option B',
        'C': 'Option C',
        'D': 'Option D',
      };
      final items = [
        const AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'Correct answer',
          options: options,
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 2,
          questionId: 'q2',
          questionText: 'Wrong answer',
          options: options,
          selectedOption: 'B',
          correctOption: 'A',
          isCorrect: false,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 3,
          questionId: 'q3',
          questionText: 'Wrong answer two',
          options: options,
          selectedOption: 'C',
          correctOption: 'A',
          isCorrect: false,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 4,
          questionId: 'q4',
          questionText: 'Wrong answer three',
          options: options,
          selectedOption: 'D',
          correctOption: 'C',
          isCorrect: false,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 5,
          questionId: 'q5',
          questionText: 'Skipped answer',
          options: options,
          selectedOption: '',
          correctOption: 'D',
          isCorrect: false,
          isAnswered: false,
        ),
      ];

      final summary = AnswerKeyPdfService.summarizeItems(items);
      expect(summary.totalQuestions, 5);
      expect(summary.correct, 1);
      expect(summary.wrong, 3);
      expect(summary.unanswered, 1);

      final expectedCorrectKeys = ['A', 'A', 'A', 'C', 'D'];
      for (var i = 0; i < items.length; i++) {
        expect(items[i].correctOptionKey, expectedCorrectKeys[i]);
        final matchingOptions = items[i]
            .options
            .entries
            .where((entry) => entry.key.trim().toUpperCase() ==
                items[i].correctOptionKey);
        expect(matchingOptions, hasLength(1), reason: 'Q${i + 1}');
        expect(matchingOptions.single.key, expectedCorrectKeys[i]);
      }

      final bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Five-question validation',
        items: items,
        // Deliberately wrong legacy values must not override complete items.
        totalQuestions: 2,
        totalCorrect: 2,
      );
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
      final renderedText = _decodedPdfText(bytes);
      for (var i = 1; i <= 5; i++) {
        expect(renderedText, contains('Q$i.'));
      }
      final pdfDisplayText =
          renderedText.replaceAll(r'\(', '(').replaceAll(r'\)', ')');
      expect(
        RegExp(r'\(CORRECT ANSWER\)').allMatches(pdfDisplayText),
        hasLength(5),
      );
      expect(pdfDisplayText, isNot(contains('YOUR ANSWER')));
      expect(pdfDisplayText, isNot(contains('NOT ANSWERED')));
      expect(pdfDisplayText, isNot(contains('INCORRECTLY ANSWERED')));
    });

    test(
        'Requirement 10: Correct option C (Paris) is highlighted and unanswered question highlights D (Pacific Ocean)',
        () async {
      final items = [
        const AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'What is the capital of France?',
          options: {
            'A': 'Berlin',
            'B': 'London',
            'C': 'Paris',
            'D': 'Madrid',
          },
          selectedOption: 'B', // Student selected wrong answer
          correctOption: 'C',
          isCorrect: false,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 2,
          questionId: 'q2',
          questionText: 'What is the largest ocean on Earth?',
          options: {
            'A': 'Atlantic Ocean',
            'B': 'Indian Ocean',
            'C': 'Arctic Ocean',
            'D': 'Pacific Ocean',
          },
          selectedOption: '', // Unanswered / student answer = null
          correctOption: 'D',
          isCorrect: false,
          isAnswered: false,
        ),
      ];

      expect(items[0].correctOptionKey, equals('C'));
      expect(items[1].correctOptionKey, equals('D'));

      final Uint8List pdfBytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Answer Key Highlighting Test',
        items: items,
      );

      final renderedText = _decodedPdfText(pdfBytes);
      final pdfDisplayText =
          renderedText.replaceAll(r'\(', '(').replaceAll(r'\)', ')');

      // Question 1: Paris is marked as correct answer
      expect(pdfDisplayText, contains('Paris'));
      expect(pdfDisplayText, contains('(CORRECT ANSWER)'));
      expect(pdfDisplayText, contains('Paris (CORRECT ANSWER)'));
      // B was selected by student but must NOT be marked correct
      expect(pdfDisplayText, isNot(contains('London (CORRECT ANSWER)')));
      expect(pdfDisplayText, isNot(contains('Berlin (CORRECT ANSWER)')));
      expect(pdfDisplayText, isNot(contains('Madrid (CORRECT ANSWER)')));

      // Question 2: Pacific Ocean is marked as correct answer despite being unanswered
      expect(pdfDisplayText, contains('Pacific Ocean'));
      expect(pdfDisplayText, contains('Pacific Ocean (CORRECT ANSWER)'));
      expect(pdfDisplayText, isNot(contains('Atlantic Ocean (CORRECT ANSWER)')));
      expect(pdfDisplayText, isNot(contains('Indian Ocean (CORRECT ANSWER)')));
      expect(pdfDisplayText, isNot(contains('Arctic Ocean (CORRECT ANSWER)')));

      // Total occurrences of (CORRECT ANSWER) must equal the question count (2)
      expect(
        RegExp(r'\(CORRECT ANSWER\)').allMatches(pdfDisplayText),
        hasLength(2),
      );

      // Student answer is NOT shown
      expect(pdfDisplayText, isNot(contains('YOUR ANSWER')));
    });

    test(
        'Requirement 7: Four-question logical dataset correctly highlights Q1->C, Q2->B, Q3->C, Q4->A regardless of student answers',
        () async {
      final items = [
        const AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'What is the capital of France?',
          options: {
            'A': 'Berlin',
            'B': 'London',
            'C': 'Paris',
            'D': 'Madrid',
          },
          selectedOption: 'B', // Wrong student answer
          correctOption: 'C',
          isCorrect: false,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 2,
          questionId: 'q2',
          questionText: 'Who founded homeopathy?',
          options: {
            'A': 'Hippocrates',
            'B': 'Samuel Hahnemann',
            'C': 'Edward Bach',
            'D': 'James Kent',
          },
          selectedOption: '', // Unanswered
          correctOption: 'B',
          isCorrect: false,
          isAnswered: false,
        ),
        const AnswerKeyItem(
          index: 3,
          questionId: 'q3',
          questionText: 'Which planet is known as the Red Planet?',
          options: {
            'A': 'Venus',
            'B': 'Earth',
            'C': 'Mars',
            'D': 'Jupiter',
          },
          selectedOption: 'C', // Correct student answer
          correctOption: 'C',
          isCorrect: true,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 4,
          questionId: 'q4',
          questionText: 'Question four text',
          options: {
            'A': 'Alpha',
            'B': 'Beta',
            'C': 'Gamma',
            'D': 'Delta',
          },
          selectedOption: 'D', // Wrong student answer
          correctOption: 'A',
          isCorrect: false,
          isAnswered: true,
        ),
      ];

      expect(items[0].correctOptionKey, equals('C'));
      expect(items[1].correctOptionKey, equals('B'));
      expect(items[2].correctOptionKey, equals('C'));
      expect(items[3].correctOptionKey, equals('A'));

      final bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Logical Dataset Test',
        items: items,
      );

      final renderedText = _decodedPdfText(bytes);
      final pdfDisplayText =
          renderedText.replaceAll(r'\(', '(').replaceAll(r'\)', ')');

      // Q1 highlights C (Paris)
      expect(pdfDisplayText, contains('Paris (CORRECT ANSWER)'));
      // Q2 highlights B (Samuel Hahnemann)
      expect(pdfDisplayText, contains('Samuel Hahnemann (CORRECT ANSWER)'));
      // Q3 highlights C (Mars)
      expect(pdfDisplayText, contains('Mars (CORRECT ANSWER)'));
      // Q4 highlights A (Alpha)
      expect(pdfDisplayText, contains('Alpha (CORRECT ANSWER)'));

      // Exactly 4 occurrences
      expect(
        RegExp(r'\(CORRECT ANSWER\)').allMatches(pdfDisplayText),
        hasLength(4),
      );
      expect(pdfDisplayText, isNot(contains('YOUR ANSWER')));
    });

    test(
        'Requirement 8: Exactly 5 questions (Q1 correct, Q2 wrong, Q3 unanswered, Q4 correct, Q5 unanswered)',
        () async {
      final items = [
        const AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'Question 1',
          options: {'A': 'Berlin', 'B': 'London', 'C': 'Paris', 'D': 'Madrid'},
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 2,
          questionId: 'q2',
          questionText: 'Question 2',
          options: {'A': 'Opt A2', 'B': 'Opt B2', 'C': 'Opt C2', 'D': 'Opt D2'},
          selectedOption: 'A',
          correctOption: 'B',
          isCorrect: false,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 3,
          questionId: 'q3',
          questionText: 'Question 3',
          options: {'A': 'Opt A3', 'B': 'Opt B3', 'C': 'Opt C3', 'D': 'Opt D3'},
          selectedOption: '', // unanswered
          correctOption: 'C',
          isCorrect: false,
          isAnswered: false,
        ),
        const AnswerKeyItem(
          index: 4,
          questionId: 'q4',
          questionText: 'What is the largest ocean on Earth?',
          options: {
            'A': 'Atlantic Ocean',
            'B': 'Indian Ocean',
            'C': 'Arctic Ocean',
            'D': 'Pacific Ocean',
          },
          selectedOption: 'D',
          correctOption: 'D',
          isCorrect: true,
          isAnswered: true,
        ),
        const AnswerKeyItem(
          index: 5,
          questionId: 'q5',
          questionText: 'Question 5',
          options: {'A': 'Opt A5', 'B': 'Opt B5', 'C': 'Opt C5', 'D': 'Opt D5'},
          selectedOption: '', // unanswered
          correctOption: 'A',
          isCorrect: false,
          isAnswered: false,
        ),
      ];

      // Verification of single correctOptionKey per question
      expect(items[0].correctOptionKey, equals('A'));
      expect(items[1].correctOptionKey, equals('B'));
      expect(items[2].correctOptionKey, equals('C')); // unanswered Q3 has key 'C'
      expect(items[3].correctOptionKey, equals('D'));
      expect(items[4].correctOptionKey, equals('A')); // unanswered Q5 has key 'A'

      final summary = AnswerKeyPdfService.summarizeItems(items);
      expect(summary.totalQuestions, equals(5));
      expect(summary.correct, equals(2));
      expect(summary.wrong, equals(1));
      expect(summary.unanswered, equals(2));

      final bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Five-Question Regression Test',
        items: items,
      );

      final renderedText = _decodedPdfText(bytes);
      final pdfDisplayText =
          renderedText.replaceAll(r'\(', '(').replaceAll(r'\)', ')');

      // Exactly 5 (CORRECT ANSWER) markers
      expect(
        RegExp(r'\(CORRECT ANSWER\)').allMatches(pdfDisplayText),
        hasLength(5),
      );

      // Unanswered Q3 with Opt C3 and Q4 with Pacific Ocean must have correct answer highlighted
      expect(pdfDisplayText, contains('Opt C3 (CORRECT ANSWER)'));
      expect(pdfDisplayText, contains('Pacific Ocean (CORRECT ANSWER)'));
      expect(pdfDisplayText, contains('Opt A5 (CORRECT ANSWER)'));

      // Must NOT contain YOUR ANSWER or per-question status labels
      expect(pdfDisplayText, isNot(contains('YOUR ANSWER')));
      expect(pdfDisplayText, isNot(contains('CORRECTLY ANSWERED')));
      expect(pdfDisplayText, isNot(contains('INCORRECTLY ANSWERED')));
      expect(pdfDisplayText, isNot(contains('NOT ANSWERED')));
      expect(pdfDisplayText, isNot(contains('Not Specified')));
    });
  });
}
