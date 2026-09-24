import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/models/test_result_model.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

void main() {
  group('Exam Answer Key Option & Correct Answer Resolution Tests', () {
    test('Scenario 1: User prompt exact question (Options B, C, D)', () {
      final optionsMap = {
        'B': 'lpj',
        'C': 'cwaecs',
        'D': 'cswds',
      };

      final item = AnswerKeyItem(
        index: 1,
        questionId: 'q_1',
        questionText: 'Select the correct option',
        options: optionsMap,
        selectedOption: 'B',
        correctOption: 'C',
        isCorrect: false,
        isAnswered: true,
      );

      final userRes = resolveOptionTextAndKey(item.selectedOption, item.options);
      final correctRes = resolveOptionTextAndKey(item.correctOption, item.options);

      expect(userRes.displayText, 'Option B (lpj)');
      expect(correctRes.displayText, 'Option C (cwaecs)');
      expect(isAnswerCorrect(selectedOption: 'B', correctOption: 'C', options: optionsMap), isFalse);
    });

    test('Scenario 2: Test with known question (A=aaa, B=bbb, C=ccc, D=ddd, correct=C)', () {
      final options = {
        'A': 'aaa',
        'B': 'bbb',
        'C': 'ccc',
        'D': 'ddd',
      };

      // Case A: Student selects B (Wrong)
      final userResB = resolveOptionTextAndKey('B', options);
      final correctResC = resolveOptionTextAndKey('C', options);

      expect(userResB.displayText, 'Option B (bbb)');
      expect(correctResC.displayText, 'Option C (ccc)');
      expect(isAnswerCorrect(selectedOption: 'B', correctOption: 'C', options: options), isFalse);

      // Case B: Student selects C (Correct)
      final userResC = resolveOptionTextAndKey('C', options);
      expect(userResC.displayText, 'Option C (ccc)');
      expect(isAnswerCorrect(selectedOption: 'C', correctOption: 'C', options: options), isTrue);
    });

    test('Scenario 3: Parsing Grand Mock backend response with correctOptionId and option objects', () {
      final jsonResponse = {
        '_id': 'result_123',
        'studentId': 'stu_456',
        'testType': 'grand_mock',
        'totalMarks': 100,
        'totalAttempted': 1,
        'totalCorrect': 0,
        'totalWrong': 1,
        'status': 'Completed',
        'exam': {
          '_id': 'exam_789',
          'title': 'Grand Mock Test',
          'testType': 'grand_mock',
          'totalQuestions': 1,
          'marksPerQuestion': 100,
          'questions': [
            {
              '_id': 'q_1',
              'questionText': 'Sample Grand Mock Question',
              'options': [
                {'key': 'B', 'text': 'lpj'},
                {'key': 'C', 'text': 'cwaecs'},
                {'key': 'D', 'text': 'cswds'},
              ],
              'correctOption': 'C',
            }
          ]
        },
        'answers': [
          {
            'questionId': 'q_1',
            'questionText': 'Sample Grand Mock Question',
            'selectedOption': 'B',
            'correctOption': 'C',
            'isCorrect': false,
            'options': {
              'B': 'lpj',
              'C': 'cwaecs',
              'D': 'cswds',
            }
          }
        ]
      };

      final result = StudentResult.fromJson(jsonResponse);
      expect(result.isGrandMock, isTrue);
      expect(result.answers.length, 1);
      expect(result.answers.first.selectedOption, 'B');
      expect(result.answers.first.correctAnswer, 'C');
      expect(result.answers.first.isCorrect, isFalse);

      final items = buildAnswerKeyItems(result: result);
      expect(items.length, 1);
      expect(items.first.selectedOption, 'B');
      expect(items.first.correctOption, 'C');

      final userRes = resolveOptionTextAndKey(items.first.selectedOption, items.first.options);
      final correctRes = resolveOptionTextAndKey(items.first.correctOption, items.first.options);

      expect(userRes.displayText, 'Option B (lpj)');
      expect(correctRes.displayText, 'Option C (cwaecs)');
    });

    test('Scenario 4: Submission TestResultModel parsing answers with correct answer', () {
      final submissionData = {
        '_id': 'res_999',
        'examId': 'exam_999',
        'examTitle': 'Grand Mock Submission Test',
        'testType': 'grand_mock',
        'totalMarks': 100,
        'totalAttempted': 1,
        'totalCorrect': 0,
        'totalWrong': 1,
        'status': 'Completed',
        'answers': [
          {
            'questionId': 'q_999',
            'questionText': 'Submission question',
            'selectedOption': 'B',
            'correctOptionId': 'C',
            'isCorrect': false,
            'options': [
              {'key': 'B', 'text': 'lpj'},
              {'key': 'C', 'text': 'cwaecs'},
              {'key': 'D', 'text': 'cswds'},
            ]
          }
        ]
      };

      final result = TestResultModel.fromJson(submissionData);
      expect(result.answers, isNotNull);
      expect(result.answers!.length, 1);
      expect(result.answers!.first.selectedOption, 'B');
      expect(result.answers!.first.correctAnswer, 'C');

      final items = buildAnswerKeyItems(
        result: StudentResult(
          id: result.resultId ?? '',
          studentId: '',
          exam: const ExamResultInfo(id: 'exam_999', title: 'Grand Mock Submission Test', marksPerQuestion: 100, durationMinutes: 60, totalQuestions: 1),
          score: 0,
          totalMarks: 100,
          totalAttempted: 1,
          totalCorrect: 0,
          totalWrong: 1,
          status: 'Completed',
          answers: result.answers!,
        ),
      );

      expect(items.first.correctOption, 'C');
      final correctRes = resolveOptionTextAndKey(items.first.correctOption, items.first.options);
      expect(correctRes.displayText, 'Option C (cwaecs)');
    });
  });
}
