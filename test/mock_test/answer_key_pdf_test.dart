import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/widgets.dart' as pw;
import 'package:student_frontend/services/answer_key_pdf_service.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

class _MockHttpClient extends http.BaseClient {
  final Future<http.Response> Function(http.BaseRequest request) handler;
  _MockHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await handler(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}

final Uint8List _sample1x1PngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, // IDAT
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, // IEND
  0x42, 0x60, 0x82,
]);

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

    test('Requirement: fetchImageBytes handles base64 data URLs, HTTP 200, and HTTP 404', () async {
      // 1. Data URL
      final b64 = base64Encode(_sample1x1PngBytes);
      final dataUrl = 'data:image/png;base64,$b64';
      final dataBytes = await AnswerKeyPdfService.fetchImageBytes(dataUrl);
      expect(dataBytes, isNotNull);
      expect(dataBytes, equals(_sample1x1PngBytes));

      // 2. HTTP 200 via mock client
      final mockClient = _MockHttpClient((req) async {
        if (req.url.path.contains('image_ok.png')) {
          return http.Response.bytes(_sample1x1PngBytes, 200);
        }
        return http.Response('Not Found', 404);
      });

      final netBytes = await AnswerKeyPdfService.fetchImageBytes(
        'https://example.com/image_ok.png',
        client: mockClient,
      );
      expect(netBytes, isNotNull);
      expect(netBytes, equals(_sample1x1PngBytes));

      // 3. HTTP 404 via mock client -> returns null safely
      final failBytes = await AnswerKeyPdfService.fetchImageBytes(
        'https://example.com/not_found.png',
        client: mockClient,
      );
      expect(failBytes, isNull);

      // 4. Invalid URL scheme -> returns null safely
      final invalidBytes = await AnswerKeyPdfService.fetchImageBytes('ftp://invalid.com/file.png');
      expect(invalidBytes, isNull);
    });

    test('Requirement: tryCreatePdfImage handles valid and corrupt bytes safely', () {
      final validImage = AnswerKeyPdfService.tryCreatePdfImage(_sample1x1PngBytes);
      expect(validImage, isNotNull);
      expect(validImage, isA<pw.MemoryImage>());

      final corruptBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final invalidImage = AnswerKeyPdfService.tryCreatePdfImage(corruptBytes);
      expect(invalidImage, isNull);
    });

    test('Requirement: PDF generator embeds question images and preserves all text and answers', () async {
      final sampleImage = pw.MemoryImage(_sample1x1PngBytes);
      final items = [
        AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'Identify the organ displayed in the image',
          options: {'A': 'Liver', 'B': 'Kidney'},
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
          imageUrl: 'https://example.com/organ.png',
        ),
        AnswerKeyItem(
          index: 2,
          questionId: 'q2',
          questionText: 'Which vitamin is synthesized via sunlight?',
          options: {'A': 'Vitamin A', 'B': 'Vitamin D'},
          selectedOption: 'B',
          correctOption: 'B',
          isCorrect: true,
          isAnswered: true,
          imageUrl: null,
        ),
      ];

      final bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Clinical Pathology Exam',
        items: items,
        preloadedImages: {
          'https://example.com/organ.png': sampleImage,
        },
      );

      expect(bytes, isNotEmpty);

      final rawPdf = latin1.decode(bytes);
      // PDF documents containing images define an Image XObject dictionary (/Subtype/Image)
      expect(rawPdf, contains('/Subtype/Image'));

      final renderedText = _decodedPdfText(bytes);
      expect(renderedText, contains('Identify the organ displayed in the image'));
      expect(renderedText, contains('Which vitamin is synthesized via sunlight?'));
      expect(renderedText, contains('Liver (CORRECT ANSWER)'));
      expect(renderedText, contains('Vitamin D (CORRECT ANSWER)'));
    });

    test('Requirement: PDF generation succeeds gracefully when image is unavailable or missing', () async {
      final mockClient = _MockHttpClient((req) async {
        return http.Response('Internal Server Error', 500);
      });

      final items = [
        AnswerKeyItem(
          index: 1,
          questionId: 'q_fail',
          questionText: 'Question with unreachable image',
          options: {'A': 'Alpha', 'B': 'Beta'},
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
          imageUrl: 'https://example.com/unreachable.png',
        ),
      ];

      // Must not throw an unhandled exception when image fetching fails
      final bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Resilience Test Exam',
        items: items,
        httpClient: mockClient,
      );

      expect(bytes, isNotEmpty);
      final renderedText = _decodedPdfText(bytes);
      expect(renderedText, contains('Question with unreachable image'));
      expect(renderedText, contains('Alpha (CORRECT ANSWER)'));
    });

    test('Requirement: Mixed questions with and without images render correctly across multiple PDF pages', () async {
      final sampleImage = pw.MemoryImage(_sample1x1PngBytes);
      final List<AnswerKeyItem> mixedItems = [];

      for (int i = 1; i <= 8; i++) {
        mixedItems.add(
          AnswerKeyItem(
            index: i,
            questionId: 'q_multi_$i',
            questionText: 'Multi-page question $i with comprehensive explanation and test data',
            options: {
              'A': 'Alpha for question $i',
              'B': 'Beta for question $i',
              'C': 'Gamma for question $i',
            },
            selectedOption: 'A',
            correctOption: 'B',
            isCorrect: false,
            isAnswered: true,
            explanation: 'Detailed medical rationale explaining question $i.',
            imageUrl: (i % 2 == 1) ? 'https://example.com/img_$i.png' : null,
          ),
        );
      }

      final preloaded = <String, pw.ImageProvider>{};
      for (int i = 1; i <= 8; i += 2) {
        preloaded['https://example.com/img_$i.png'] = sampleImage;
      }

      final bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
        examTitle: 'Comprehensive 8-Question Multi-Page Exam',
        items: mixedItems,
        preloadedImages: preloaded,
      );

      expect(bytes, isNotEmpty);
      final rawPdf = latin1.decode(bytes);
      expect(rawPdf, contains('/Subtype/Image'));

      final renderedText = _decodedPdfText(bytes);
      for (int i = 1; i <= 8; i++) {
        expect(renderedText, contains('Q$i. Multi-page question $i'));
        expect(renderedText, contains('Beta for question $i (CORRECT ANSWER)'));
      }
    });
  });
}
