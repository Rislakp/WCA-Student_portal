import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/services/answer_key_pdf_service.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AnswerKeyPdfService - Option Label & Correct Answer Tests', () {
    test('Requirement 1: Dynamic Option Label Generation (0 -> Option A, 1 -> Option B, etc.)', () {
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
      expect(AnswerKeyPdfService.formatOptionLabel(0, 'Option A'), equals('Option A'));
      expect(AnswerKeyPdfService.formatOptionLabel(1, 'Option B'), equals('Option B'));
      expect(AnswerKeyPdfService.formatOptionLabel(0, '0'), equals('Option A'));
      expect(AnswerKeyPdfService.formatOptionLabel(1, '1'), equals('Option B'));
    });

    test('Requirement 2: Option text cleaning strips redundant prefixes', () {
      expect(AnswerKeyPdfService.cleanOptionText('Option A: mcq', 0, 'A'), equals('mcq'));
      expect(AnswerKeyPdfService.cleanOptionText('Option B: lpj', 1, 'B'), equals('lpj'));
      expect(AnswerKeyPdfService.cleanOptionText('Option C: cwaecs', 2, 'C'), equals('cwaecs'));
      expect(AnswerKeyPdfService.cleanOptionText('Option D: cswds', 3, 'D'), equals('cswds'));
      expect(AnswerKeyPdfService.cleanOptionText('lpj', 1, 'B'), equals('lpj'));
      expect(AnswerKeyPdfService.cleanOptionText('cwaecs', 2, 'C'), equals('cwaecs'));
    });

    test('Requirement 3: Correct answer detection with Option A correct', () {
      final options = {'A': 'mcq', 'B': 'lpj', 'C': 'cwaecs', 'D': 'cswds'};

      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 0,
          optionKey: 'A',
          rawOptionText: 'mcq',
          correctOption: 'A',
          allOptions: options,
        ),
        isTrue,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 1,
          optionKey: 'B',
          rawOptionText: 'lpj',
          correctOption: 'A',
          allOptions: options,
        ),
        isFalse,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 2,
          optionKey: 'C',
          rawOptionText: 'cwaecs',
          correctOption: 'A',
          allOptions: options,
        ),
        isFalse,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 3,
          optionKey: 'D',
          rawOptionText: 'cswds',
          correctOption: 'A',
          allOptions: options,
        ),
        isFalse,
      );
    });

    test('Requirement 4: Correct answer detection with Option C correct', () {
      final options = {'A': 'mcq', 'B': 'lpj', 'C': 'cwaecs', 'D': 'cswds'};

      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 0,
          optionKey: 'A',
          rawOptionText: 'mcq',
          correctOption: 'C',
          allOptions: options,
        ),
        isFalse,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 1,
          optionKey: 'B',
          rawOptionText: 'lpj',
          correctOption: 'C',
          allOptions: options,
        ),
        isFalse,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 2,
          optionKey: 'C',
          rawOptionText: 'cwaecs',
          correctOption: 'C',
          allOptions: options,
        ),
        isTrue,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 3,
          optionKey: 'D',
          rawOptionText: 'cswds',
          correctOption: 'C',
          allOptions: options,
        ),
        isFalse,
      );
    });

    test('Requirement 5: Questions with 2 options (True/False)', () {
      final options = {'A': 'True', 'B': 'False'};

      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 0,
          optionKey: 'A',
          rawOptionText: 'True',
          correctOption: 'Option A',
          allOptions: options,
        ),
        isTrue,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 1,
          optionKey: 'B',
          rawOptionText: 'False',
          correctOption: 'Option A',
          allOptions: options,
        ),
        isFalse,
      );
    });

    test('Requirement 6: Questions with 3 options and Option B correct', () {
      final options = {'A': 'Low', 'B': 'Medium', 'C': 'High'};

      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 0,
          optionKey: 'A',
          rawOptionText: 'Low',
          correctOption: 'Medium',
          allOptions: options,
        ),
        isFalse,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 1,
          optionKey: 'B',
          rawOptionText: 'Medium',
          correctOption: 'Medium',
          allOptions: options,
        ),
        isTrue,
      );
      expect(
        AnswerKeyPdfService.isOptionCorrect(
          index: 2,
          optionKey: 'C',
          rawOptionText: 'High',
          correctOption: 'Medium',
          allOptions: options,
        ),
        isFalse,
      );
    });

    test('Requirement 7: PDF Generation produces valid PDF binary document', () async {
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
          questionText: 'Which coronary artery supplies the SA node in most individuals?',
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
  });
}
