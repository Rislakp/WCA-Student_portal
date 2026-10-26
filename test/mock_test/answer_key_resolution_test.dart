import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/active_exam_model.dart';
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

      final userRes =
          resolveOptionTextAndKey(item.selectedOption, item.options);
      final correctRes =
          resolveOptionTextAndKey(item.correctOption, item.options);

      expect(userRes.displayText, 'Option B (lpj)');
      expect(correctRes.displayText, 'Option C (cwaecs)');
      expect(
          isAnswerCorrect(
              selectedOption: 'B', correctOption: 'C', options: optionsMap),
          isFalse);
    });

    test(
        'Scenario 2: Test with known question (A=aaa, B=bbb, C=ccc, D=ddd, correct=C)',
        () {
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
      expect(
          isAnswerCorrect(
              selectedOption: 'B', correctOption: 'C', options: options),
          isFalse);

      // Case B: Student selects C (Correct)
      final userResC = resolveOptionTextAndKey('C', options);
      expect(userResC.displayText, 'Option C (ccc)');
      expect(
          isAnswerCorrect(
              selectedOption: 'C', correctOption: 'C', options: options),
          isTrue);
    });

    test(
        'Scenario 3: Parsing Grand Mock backend response with correctOptionId and option objects',
        () {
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

      final userRes = resolveOptionTextAndKey(
          items.first.selectedOption, items.first.options);
      final correctRes = resolveOptionTextAndKey(
          items.first.correctOption, items.first.options);

      expect(userRes.displayText, 'Option B (lpj)');
      expect(correctRes.displayText, 'Option C (cwaecs)');
    });

    test(
        'Scenario 4: Submission TestResultModel parsing answers with correct answer',
        () {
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
          exam: const ExamResultInfo(
              id: 'exam_999',
              title: 'Grand Mock Submission Test',
              marksPerQuestion: 100,
              durationMinutes: 60,
              totalQuestions: 1),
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
      final correctRes = resolveOptionTextAndKey(
          items.first.correctOption, items.first.options);
      expect(correctRes.displayText, 'Option C (cwaecs)');
    });

    test('unanswered question keeps its complete-question correct answer', () {
      const result = StudentResult(
        id: 'result-unanswered',
        studentId: 'student-1',
        exam: ExamResultInfo(
          id: 'exam-1',
          title: 'Answer key test',
          marksPerQuestion: 1,
          durationMinutes: 10,
          totalQuestions: 2,
          rawQuestions: [
            {
              '_id': 'q-answered',
              'questionText': 'Answered question',
              'options': {'A': 'One', 'B': 'Two', 'C': 'Three', 'D': 'Four'},
              'correctAnswer': 'A',
            },
            {
              '_id': 'q-unanswered',
              // An empty field must not mask the populated source field.
              'correctOption': '',
              'correctAnswer': 'C',
              'questionText': 'Which element has the symbol Fe?',
              'options': {'A': 'Ag', 'B': 'Au', 'C': 'Fe', 'D': 'Pb'},
            },
          ],
        ),
        score: 1,
        totalMarks: 2,
        totalAttempted: 1,
        totalCorrect: 1,
        totalWrong: 0,
        status: 'Completed',
        answers: [
          StudentAnswer(
            questionId: 'q-answered',
            questionText: 'Answered question',
            selectedOption: 'A',
            correctAnswer: 'A',
            isCorrect: true,
          ),
        ],
      );

      final items = buildAnswerKeyItems(result: result);
      final skipped =
          items.singleWhere((item) => item.questionId == 'q-unanswered');
      expect(skipped.isAnswered, isFalse);
      expect(skipped.isCorrect, isFalse);
      expect(skipped.correctOption, 'C');
      expect(
          resolveOptionTextAndKey(skipped.correctOption, skipped.options)
              .displayText,
          'Option C (Fe)');
    });

    test(
        'unanswered question without complete-question correctness stays unspecified',
        () {
      const question = SanitizedQuestionModel(
        id: 'q-missing-correct',
        questionText: 'Question with no answer key',
        options: {'A': 'One', 'B': 'Two'},
      );

      final item =
          buildAnswerKeyItems(result: null, questions: [question]).single;
      expect(item.isAnswered, isFalse);
      expect(item.correctOption, isEmpty);
    });

    test(
        'shared correct-option resolver supports project answer representations',
        () {
      const options = {
        'A': 'Berlin',
        'B': 'London',
        'C': 'Paris',
        'D': 'Madrid'
      };
      final representations = <dynamic>[
        'C',
        'Option C',
        'Option C (Paris)',
        'Paris',
        {'key': 'C', 'text': 'Paris'},
        {'option': 'C', 'text': 'Paris'},
        {'key': 'Option C', 'text': 'Paris'},
        2,
        '2',
      ];

      for (final representation in representations) {
        expect(
          resolveOptionTextAndKey(representation, options).key,
          'C',
          reason: 'Representation: $representation',
        );
      }
    });

    test('complete-question merge exposes the first three resolved answers',
        () {
      const options = {
        'A': 'Berlin',
        'B': 'London',
        'C': 'Paris',
        'D': 'Madrid'
      };
      const result = StudentResult(
        id: 'trace-result',
        studentId: 'student-1',
        exam: ExamResultInfo(
          id: 'trace-exam',
          title: 'Runtime answer trace',
          marksPerQuestion: 1,
          durationMinutes: 10,
          totalQuestions: 3,
          rawQuestions: [
            {
              '_id': 'q1',
              'questionText': 'What is the capital of France?',
              'options': options,
              'correctAnswer': 'C',
            },
            {
              '_id': 'q2',
              'questionText': 'What is the capital of the UK?',
              'options': options,
              'correctAnswer': 'Option B (London)',
            },
            {
              '_id': 'q3',
              'questionText': 'What is the capital of Germany?',
              'options': options,
              'correctAnswer': {'key': 'A', 'text': 'Berlin'},
            },
          ],
        ),
        score: 0,
        totalMarks: 3,
        totalAttempted: 0,
        totalCorrect: 0,
        totalWrong: 0,
        status: 'Completed',
        answers: [],
      );

      final items = buildAnswerKeyItems(result: result);
      expect(items, hasLength(3));
      expect(items[0].questionText, 'What is the capital of France?');
      expect(items[0].options, options);
      expect(items[0].correctOption, 'C');
      expect(items[0].correctOptionKey, 'C');
      expect(items[1].correctOptionKey, 'B');
      expect(items[2].correctOptionKey, 'A');
    });

    test(
        'Pacific Ocean answer resolves past placeholder complete-question fields',
        () {
      const options = {
        'A': 'Atlantic Ocean',
        'B': 'Indian Ocean',
        'C': 'Arctic Ocean',
        'D': 'Pacific Ocean',
      };
      const rawQuestion = {
        '_id': 'largest-ocean',
        'questionText': 'What is the largest ocean on Earth?',
        'options': options,
        // Regression shape: an earlier placeholder/empty alias must not mask
        // the populated correct-answer field later in the complete question.
        'correctOption': 'Not Specified',
        'correctAnswer': '',
        'answerKey': 'D',
      };

      StudentResult resultWithAnswer(List<StudentAnswer> answers) =>
          StudentResult(
            id: 'ocean-result',
            studentId: 'student-1',
            exam: const ExamResultInfo(
              id: 'ocean-exam',
              title: 'Ocean question regression',
              marksPerQuestion: 1,
              durationMinutes: 10,
              totalQuestions: 1,
              rawQuestions: [rawQuestion],
            ),
            score: 0,
            totalMarks: 1,
            totalAttempted: answers.isEmpty ? 0 : 1,
            totalCorrect: 0,
            totalWrong: answers.isEmpty ? 0 : 1,
            status: 'Completed',
            answers: answers,
          );

      final answered = buildAnswerKeyItems(
        result: resultWithAnswer([
          const StudentAnswer(
            questionId: 'largest-ocean',
            questionText: 'What is the largest ocean on Earth?',
            selectedOption: 'C',
            correctAnswer: 'Not Specified',
            isCorrect: false,
          ),
        ]),
      ).single;
      expect(answered.correctOption, 'D');
      expect(answered.correctOptionKey, 'D');
      expect(answered.selectedOption, 'C');
      expect(
        resolveOptionTextAndKey(answered.selectedOption, answered.options)
            .displayText,
        'Option C (Arctic Ocean)',
      );
      expect(
        resolveOptionTextAndKey(answered.correctOption, answered.options)
            .displayText,
        'Option D (Pacific Ocean)',
      );
      expect(answered.isCorrect, isFalse);
      expect(answered.isAnswered, isTrue);

      final unanswered = buildAnswerKeyItems(
        result: resultWithAnswer(const []),
      ).single;
      expect(unanswered.correctOption, 'D');
      expect(unanswered.correctOptionKey, 'D');
      expect(unanswered.isAnswered, isFalse);
      expect(unanswered.selectedOption, isEmpty);
      expect(
        resolveOptionTextAndKey(unanswered.correctOption, unanswered.options)
            .displayText,
        'Option D (Pacific Ocean)',
      );
    });

    test('unanswered question resolves a nested complete-question answer key',
        () {
      const options = {
        'A': 'Atlantic Ocean',
        'B': 'Indian Ocean',
        'C': 'Arctic Ocean',
        'D': 'Pacific Ocean',
      };
      const result = StudentResult(
        id: 'nested-ocean-result',
        studentId: 'student-1',
        exam: ExamResultInfo(
          id: 'nested-ocean-exam',
          title: 'Nested ocean answer regression',
          marksPerQuestion: 1,
          durationMinutes: 10,
          totalQuestions: 1,
          rawQuestions: [
            {
              '_id': 'largest-ocean-nested',
              'questionText': 'What is the largest ocean on Earth?',
              'options': options,
              'correctOption': 'Not Specified',
              'answer': {'correctOption': 'D'},
            },
          ],
        ),
        score: 0,
        totalMarks: 1,
        totalAttempted: 0,
        totalCorrect: 0,
        totalWrong: 0,
        status: 'Completed',
        answers: [],
      );

      final item = buildAnswerKeyItems(result: result).single;
      expect(item.isAnswered, isFalse);
      expect(item.selectedOption, isEmpty);
      expect(item.correctOption, 'D');
      expect(item.correctOptionKey, 'D');
      expect(
        resolveOptionTextAndKey(item.correctOption, item.options).displayText,
        'Option D (Pacific Ocean)',
      );
    });

    test('Requirement 3 & 4: Robust correct-answer normalization for all required formats', () {
      const options = {
        'A': 'Berlin',
        'B': 'London',
        'C': 'Paris',
        'D': 'Madrid',
      };

      // 1. "C"
      expect(normalizeCanonicalOptionKey('C', options), equals('C'));
      // 2. "Option C"
      expect(normalizeCanonicalOptionKey('Option C', options), equals('C'));
      // 3. "Option C (Paris)"
      expect(normalizeCanonicalOptionKey('Option C (Paris)', options), equals('C'));
      // 4. "Paris"
      expect(normalizeCanonicalOptionKey('Paris', options), equals('C'));
      // 5. { "key": "C", "text": "Paris" }
      expect(normalizeCanonicalOptionKey({'key': 'C', 'text': 'Paris'}, options), equals('C'));
      // 6. { "correctOption": "C" }
      expect(normalizeCanonicalOptionKey({'correctOption': 'C'}, options), equals('C'));
      // 7. { "correctAnswer": "C" }
      expect(normalizeCanonicalOptionKey({'correctAnswer': 'C'}, options), equals('C'));
      // 8. { "answerKey": "C" }
      expect(normalizeCanonicalOptionKey({'answerKey': 'C'}, options), equals('C'));

      // Placeholders must normalize to empty string and never invent answers
      expect(normalizeCanonicalOptionKey('', options), isEmpty);
      expect(normalizeCanonicalOptionKey(null, options), isEmpty);
      expect(normalizeCanonicalOptionKey('Not Specified', options), isEmpty);
      expect(normalizeCanonicalOptionKey('Not specified', options), isEmpty);
      expect(normalizeCanonicalOptionKey('N/A', options), isEmpty);
      expect(normalizeCanonicalOptionKey('NA', options), isEmpty);
    });

    test('Requirement 8: Critical Regression Test with exactly 5 questions', () {
      const rawQuestions = [
        {
          '_id': 'q1',
          'questionText': 'Question 1',
          'options': {'A': 'Berlin', 'B': 'London', 'C': 'Paris', 'D': 'Madrid'},
          'correctOption': 'A',
        },
        {
          '_id': 'q2',
          'questionText': 'Question 2',
          'options': {'A': 'Opt A2', 'B': 'Opt B2', 'C': 'Opt C2', 'D': 'Opt D2'},
          'correctAnswer': 'Option B',
        },
        {
          '_id': 'q3',
          'questionText': 'Question 3',
          'options': {'A': 'Opt A3', 'B': 'Opt B3', 'C': 'Opt C3', 'D': 'Opt D3'},
          'correctAnswer': {'key': 'C', 'text': 'Opt C3'},
        },
        {
          '_id': 'q4',
          'questionText': 'What is the largest ocean on Earth?',
          'options': {
            'A': 'Atlantic Ocean',
            'B': 'Indian Ocean',
            'C': 'Arctic Ocean',
            'D': 'Pacific Ocean',
          },
          'correctOption': 'Pacific Ocean',
        },
        {
          '_id': 'q5',
          'questionText': 'Question 5',
          'options': {'A': 'Opt A5', 'B': 'Opt B5', 'C': 'Opt C5', 'D': 'Opt D5'},
          'correctOption': 'Not Specified',
          'answer': {'correctOption': 'A'},
        },
      ];

      final result = StudentResult(
        id: 'result-5q',
        studentId: 'student-1',
        exam: const ExamResultInfo(
          id: 'exam-5q',
          title: '5 Questions Exam',
          marksPerQuestion: 1,
          durationMinutes: 30,
          totalQuestions: 5,
          rawQuestions: rawQuestions,
        ),
        score: 2,
        totalMarks: 5,
        totalAttempted: 3,
        totalCorrect: 2,
        totalWrong: 1,
        unansweredQuestions: 2,
        status: 'Completed',
        answers: const [
          StudentAnswer(
            questionId: 'q1',
            selectedOption: 'A',
            correctAnswer: 'A',
            isCorrect: true,
          ),
          StudentAnswer(
            questionId: 'q2',
            selectedOption: 'A',
            correctAnswer: 'B',
            isCorrect: false,
          ),
          StudentAnswer(
            questionId: 'q4',
            selectedOption: 'D',
            correctAnswer: 'D',
            isCorrect: true,
          ),
        ],
      );

      final items = buildAnswerKeyItems(result: result);

      // Verify Total = 5, Correct = 2, Wrong = 1, Unanswered = 2
      expect(items.length, equals(5));

      final answered = items.where((item) => item.isAnswered).toList();
      final correct = answered.where((item) => item.isCorrect).length;
      final wrong = answered.length - correct;
      final unanswered = items.length - answered.length;

      expect(items.length, equals(5));
      expect(correct, equals(2));
      expect(wrong, equals(1));
      expect(unanswered, equals(2));

      // Q1: answered correctly
      expect(items[0].isAnswered, isTrue);
      expect(items[0].isCorrect, isTrue);
      expect(items[0].correctOptionKey, equals('A'));

      // Q2: answered incorrectly
      expect(items[1].isAnswered, isTrue);
      expect(items[1].isCorrect, isFalse);
      expect(items[1].correctOptionKey, equals('B'));

      // Q3: unanswered, but still has correctOptionKey == 'C'
      expect(items[2].isAnswered, isFalse);
      expect(items[2].correctOptionKey, equals('C'));

      // Q4: answered correctly
      expect(items[3].isAnswered, isTrue);
      expect(items[3].isCorrect, isTrue);
      expect(items[3].correctOptionKey, equals('D'));

      // Q5: unanswered, but still has correctOptionKey == 'A'
      expect(items[4].isAnswered, isFalse);
      expect(items[4].correctOptionKey, equals('A'));
    });

    test('Requirement: StudentAnswer parses image across all field aliases and formats', () {
      // 1. Direct imageUrl
      final ans1 = StudentAnswer.fromJson({
        'questionId': 'q1',
        'questionText': 'Direct imageUrl question',
        'selectedOption': 'A',
        'imageUrl': 'https://example.com/images/q1.png',
      });
      expect(ans1.imageUrl, equals('https://example.com/images/q1.png'));

      // 2. image_url alias
      final ans2 = StudentAnswer.fromJson({
        'questionId': 'q2',
        'questionText': 'image_url question',
        'selectedOption': 'B',
        'image_url': 'https://example.com/images/q2.png',
      });
      expect(ans2.imageUrl, equals('https://example.com/images/q2.png'));

      // 3. questionImage alias
      final ans3 = StudentAnswer.fromJson({
        'questionId': 'q3',
        'questionText': 'questionImage question',
        'selectedOption': 'C',
        'questionImage': 'https://example.com/images/q3.png',
      });
      expect(ans3.imageUrl, equals('https://example.com/images/q3.png'));

      // 4. Relative imagePath resolved to absolute HTTPS URL
      final ans4 = StudentAnswer.fromJson({
        'questionId': 'q4',
        'questionText': 'Relative path question',
        'selectedOption': 'D',
        'imagePath': '/uploads/questions/q4.png',
      });
      expect(ans4.imageUrl, isNotNull);
      expect(ans4.imageUrl, startsWith('https://'));
      expect(ans4.imageUrl, contains('/uploads/questions/q4.png'));

      // 5. Map object with secure_url (Cloudinary pattern)
      final ans5 = StudentAnswer.fromJson({
        'questionId': 'q5',
        'questionText': 'Cloudinary map question',
        'selectedOption': 'A',
        'imageUrl': {
          'secure_url': 'https://res.cloudinary.com/demo/image/upload/sample.jpg'
        },
      });
      expect(ans5.imageUrl, equals('https://res.cloudinary.com/demo/image/upload/sample.jpg'));

      // 6. Populated questionId map object
      final ans6 = StudentAnswer.fromJson({
        'questionId': {
          '_id': 'q6',
          'questionText': 'Populated question text',
          'imageUrl': 'https://example.com/images/populated.png',
        },
        'selectedOption': 'B',
      });
      expect(ans6.imageUrl, equals('https://example.com/images/populated.png'));

      // 7. No image -> null
      final ans7 = StudentAnswer.fromJson({
        'questionId': 'q7',
        'questionText': 'No image question',
        'selectedOption': 'C',
      });
      expect(ans7.imageUrl, isNull);
    });

    test('Requirement: StudentResult.fromJson merges question image from rawQuestions into answers', () {
      final jsonResponse = {
        '_id': 'res_img_1',
        'studentId': 'stu_1',
        'testType': 'grand_mock',
        'score': 100,
        'totalMarks': 100,
        'totalAttempted': 1,
        'totalCorrect': 1,
        'totalWrong': 0,
        'status': 'Completed',
        'exam': {
          '_id': 'exam_img_1',
          'title': 'Exam with Question Images',
          'totalQuestions': 2,
          'marksPerQuestion': 50,
          'questions': [
            {
              '_id': 'q_img_1',
              'questionText': 'Heart anatomy question',
              'imageUrl': 'https://example.com/images/heart.png',
              'options': {'A': 'Left ventricle', 'B': 'Right atrium'},
              'correctOption': 'A',
            },
            {
              '_id': 'q_img_2',
              'questionText': 'Text-only question',
              'options': {'A': 'True', 'B': 'False'},
              'correctOption': 'B',
            },
          ],
        },
        'answers': [
          {
            'questionId': 'q_img_1',
            'selectedOption': 'A',
            'isCorrect': true,
          },
          {
            'questionId': 'q_img_2',
            'selectedOption': 'B',
            'isCorrect': true,
          },
        ],
      };

      final result = StudentResult.fromJson(jsonResponse);
      expect(result.answers.length, equals(2));
      expect(result.answers[0].imageUrl, equals('https://example.com/images/heart.png'));
      expect(result.answers[1].imageUrl, isNull);

      // Verify buildAnswerKeyItems correctly extracts imageUrl into AnswerKeyItem
      final items = buildAnswerKeyItems(result: result);
      expect(items.length, equals(2));
      expect(items[0].hasImage, isTrue);
      expect(items[0].imageUrl, equals('https://example.com/images/heart.png'));
      expect(items[1].hasImage, isFalse);
      expect(items[1].imageUrl, isNull);
    });

    test('Requirement: buildAnswerKeyItems populates imageUrl from SanitizedQuestionModel list', () {
      final questions = [
        SanitizedQuestionModel(
          id: 'q_sq_1',
          questionText: 'Question with image model',
          options: {'A': 'Opt 1', 'B': 'Opt 2'},
          correctAnswer: 'A',
          imageUrl: 'https://example.com/images/diagram.png',
        ),
        SanitizedQuestionModel(
          id: 'q_sq_2',
          questionText: 'Question without image model',
          options: {'A': 'Opt 1', 'B': 'Opt 2'},
          correctAnswer: 'B',
          imageUrl: null,
        ),
      ];

      final items = buildAnswerKeyItems(
        result: null,
        questions: questions,
        selectedAnswers: {'q_sq_1': 'A', 'q_sq_2': 'A'},
      );

      expect(items.length, equals(2));
      expect(items[0].hasImage, isTrue);
      expect(items[0].imageUrl, equals('https://example.com/images/diagram.png'));
      expect(items[1].hasImage, isFalse);
      expect(items[1].imageUrl, isNull);
    });

    testWidgets('Requirement: AnswerKeyDialogContent renders Image.network for questions with images', (tester) async {
      final items = [
        AnswerKeyItem(
          index: 1,
          questionId: 'q1',
          questionText: 'Identify this structure from the image below',
          options: {'A': 'Artery', 'B': 'Vein'},
          selectedOption: 'A',
          correctOption: 'A',
          isCorrect: true,
          isAnswered: true,
          imageUrl: 'https://example.com/images/structure.png',
        ),
        AnswerKeyItem(
          index: 2,
          questionId: 'q2',
          questionText: 'Question without an image',
          options: {'A': 'Yes', 'B': 'No'},
          selectedOption: 'B',
          correctOption: 'B',
          isCorrect: true,
          isAnswered: true,
          imageUrl: null,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnswerKeyDialogContent(
              examTitle: 'Anatomy Mock Test',
              items: items,
              totalCorrect: 2,
              totalWrong: 0,
            ),
          ),
        ),
      );

      // Verify question texts are visible
      expect(find.text('Identify this structure from the image below'), findsOneWidget);
      expect(find.text('Question without an image'), findsOneWidget);

      // Verify exactly ONE Image widget is rendered for Q1, and NONE for Q2
      expect(find.byType(Image), findsOneWidget);

      final imageWidget = tester.widget<Image>(find.byType(Image));
      expect(imageWidget.image, isA<NetworkImage>());
      final networkImage = imageWidget.image as NetworkImage;
      expect(networkImage.url, equals('https://example.com/images/structure.png'));
    });
  });
}
