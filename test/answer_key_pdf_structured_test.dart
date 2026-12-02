import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/services/answer_key_pdf_service.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

void main() {
  test('AnswerKeyPdfService builds structured lines and generates valid PDF bytes for all 9 types + numeric/Roman labels', () async {
    final items = <AnswerKeyItem>[
      const AnswerKeyItem(
        index: 1,
        questionId: 'q1',
        questionText: 'What is the capital of India?',
        questionType: 'standard_mcq',
        options: {'A': 'Mumbai', 'B': 'New Delhi', 'C': 'Kolkata', 'D': 'Chennai'},
        optionLabels: {'A': '1', 'B': '2', 'C': '3', 'D': '4'},
        optionLabelStyle: 'numeric',
        correctOption: 'B',
        selectedOption: 'B',
        isCorrect: true,
        isAnswered: true,
      ),
      const AnswerKeyItem(
        index: 2,
        questionId: 'q2',
        questionText: 'Evaluate the two statements:',
        questionType: 'two_statement',
        questionData: {
          'statement1Label': 'Statement I',
          'statement1': 'All remedies are tested on healthy provers.',
          'statement2Label': 'Statement II',
          'statement2': 'Proving records symptoms systematically.',
        },
        options: {'A': 'Both true', 'B': 'Both false', 'C': 'Only I', 'D': 'Only II'},
        correctOption: 'A',
        selectedOption: 'A',
        isCorrect: true,
        isAnswered: true,
      ),
      const AnswerKeyItem(
        index: 3,
        questionId: 'q3',
        questionText: 'Evaluate Assertion and Reason:',
        questionType: 'assertion_reason',
        questionData: {
          'assertionLabel': 'Assertion (A)',
          'assertion': 'Bryonia is worse from motion.',
          'reasonLabel': 'Reason (R)',
          'reason': 'Rhus tox is better from motion.',
        },
        options: {'A': 'Both explain', 'B': 'Both not explain', 'C': 'A true', 'D': 'R true'},
        correctOption: 'B',
        selectedOption: 'A',
        isCorrect: false,
        isAnswered: true,
      ),
      const AnswerKeyItem(
        index: 4,
        questionId: 'q4',
        questionText: 'Consider the following statements:',
        questionType: 'multiple_statement',
        questionData: {
          'statements': [
            {'label': 'I', 'text': 'Aconite is for sudden onset.'},
            {'label': 'II', 'text': 'Belladonna has throbbing pain.'},
          ],
        },
        options: {'A': 'I only', 'B': 'II only', 'C': 'Both I and II', 'D': 'Neither'},
        correctOption: 'C',
        selectedOption: 'C',
        isCorrect: true,
        isAnswered: true,
      ),
      const AnswerKeyItem(
        index: 5,
        questionId: 'q5',
        questionText: 'Evaluate assumptions:',
        questionType: 'statement_assumption',
        questionData: {
          'mainStatement': 'Regular exercise improves cardiovascular health.',
          'subStatements': [
            {'label': 'I', 'text': 'Cardiovascular health can be influenced by lifestyle.'},
          ],
        },
        options: {'A': 'I implicit', 'B': 'II implicit', 'C': 'Both', 'D': 'Neither'},
        correctOption: 'A',
        selectedOption: '',
        isCorrect: false,
        isAnswered: false,
      ),
      const AnswerKeyItem(
        index: 6,
        questionId: 'q6',
        questionText: 'Evaluate conclusions:',
        questionType: 'statement_conclusion',
        questionData: {
          'mainStatement': 'All doctors are graduates.',
          'subStatements': [
            {'label': 'I', 'text': 'Some doctors are researchers.'},
          ],
        },
        options: {'A': 'I follows', 'B': 'II follows', 'C': 'Both', 'D': 'Neither'},
        correctOption: 'B',
        selectedOption: 'B',
        isCorrect: true,
        isAnswered: true,
      ),
      const AnswerKeyItem(
        index: 7,
        questionId: 'q7',
        questionText: 'Evaluate arguments:',
        questionType: 'statement_argument',
        questionData: {
          'mainStatement': 'Should homeopathy be integrated?',
          'subStatements': [
            {'label': 'I', 'text': 'Yes, it is cost-effective.'},
          ],
        },
        options: {'A': 'Strong I', 'B': 'Strong II', 'C': 'Both', 'D': 'Neither'},
        optionLabels: {'A': 'i', 'B': 'ii', 'C': 'iii', 'D': 'iv'},
        optionLabelStyle: 'roman',
        correctOption: 'A',
        selectedOption: 'A',
        isCorrect: true,
        isAnswered: true,
      ),
      const AnswerKeyItem(
        index: 8,
        questionId: 'q8',
        questionText: 'Identify the indicated remedy:',
        questionType: 'clinical_case',
        questionData: {
          'caseDescription': 'A 35-year-old male presents with high fever and restlessness.',
          'patientMeta': {'Age': '35', 'Gender': 'Male'},
        },
        options: {'A': 'Aconite', 'B': 'Bryonia', 'C': 'Gelsemium', 'D': 'Arsenicum'},
        correctOption: 'A',
        selectedOption: 'A',
        isCorrect: true,
        isAnswered: true,
      ),
      const AnswerKeyItem(
        index: 9,
        questionId: 'q9',
        questionText: 'Identify the organ shown:',
        questionType: 'image_based',
        imageCaption: 'Cross-section of human heart',
        options: {'A': 'Liver', 'B': 'Heart', 'C': 'Kidney', 'D': 'Lung'},
        correctOption: 'B',
        selectedOption: 'B',
        isCorrect: true,
        isAnswered: true,
      ),
    ];

    expect(
      AnswerKeyPdfService.buildStructuredPromptLines(items[1]),
      containsAll([
        'Statement I: All remedies are tested on healthy provers.',
        'Statement II: Proving records symptoms systematically.',
      ]),
    );
    expect(
      AnswerKeyPdfService.buildStructuredPromptLines(items[2]),
      containsAll([
        'Assertion (A): Bryonia is worse from motion.',
        'Reason (R): Rhus tox is better from motion.',
      ]),
    );
    expect(
      AnswerKeyPdfService.buildStructuredPromptLines(items[7]),
      containsAll([
        'Clinical Case: A 35-year-old male presents with high fever and restlessness.',
        'Patient Info: Age: 35 | Gender: Male',
      ]),
    );

    final bytes = await AnswerKeyPdfService.generateAnswerKeyPdf(
      examTitle: 'Structured Verification Exam',
      items: items,
      studentName: 'Test Student',
    );
    expect(bytes.length, greaterThan(1000));
    expect(ascii.decode(bytes.sublist(0, 4)), '%PDF');
  });
}
