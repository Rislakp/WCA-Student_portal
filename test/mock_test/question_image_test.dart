import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/test_question_model.dart';
import 'package:student_frontend/pages/mock_test/active_exam_screen.dart';

void main() {
  group('Question Image URL Propagation & Model Tests', () {
    test('SanitizedQuestionModel parses imageUrl from standard imageUrl field', () {
      final json = {
        '_id': '6acc772d27bf6b533356eb6c',
        'questionText': 'Which planet is known as the Red Planet?',
        'imageUrl':
            'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/grand_mock_questions/banner.png',
        'options': {'A': 'Venus', 'B': 'Mars', 'C': 'Jupiter', 'D': 'Saturn'},
      };

      final model = SanitizedQuestionModel.fromJson(json);
      expect(model.id, equals('6acc772d27bf6b533356eb6c'));
      expect(model.questionText, equals('Which planet is known as the Red Planet?'));
      expect(
        model.imageUrl,
        equals(
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/grand_mock_questions/banner.png',
        ),
      );
    });

    test('SanitizedQuestionModel handles question without an image', () {
      final json = {
        '_id': '6acc772d27bf6b533356eb6d',
        'questionText': 'What is H2O?',
        'options': {'A': 'Water', 'B': 'Gas'},
      };

      final model = SanitizedQuestionModel.fromJson(json);
      expect(model.id, equals('6acc772d27bf6b533356eb6d'));
      expect(model.imageUrl, isNull);
    });

    test('SanitizedQuestionModel flexibly extracts image from multiple alias keys and nested maps', () {
      // 1. image_url
      final model1 = SanitizedQuestionModel.fromJson({
        '_id': 'q1',
        'questionText': 'Q1',
        'image_url': 'https://example.com/img1.png',
        'options': {'A': 'Opt 1'},
      });
      expect(model1.imageUrl, equals('https://example.com/img1.png'));

      // 2. questionImage
      final model2 = SanitizedQuestionModel.fromJson({
        '_id': 'q2',
        'questionText': 'Q2',
        'questionImage': 'https://example.com/img2.png',
        'options': {'A': 'Opt 1'},
      });
      expect(model2.imageUrl, equals('https://example.com/img2.png'));

      // 3. Map representation { url: ... }
      final model3 = SanitizedQuestionModel.fromJson({
        '_id': 'q3',
        'questionText': 'Q3',
        'imageUrl': {'url': 'https://example.com/nested.png'},
        'options': {'A': 'Opt 1'},
      });
      expect(model3.imageUrl, equals('https://example.com/nested.png'));
    });

    test('ActiveExamModel parses questions with and without images', () {
      final examJson = {
        '_id': '6acc772d27bf6b533356eb6b',
        'title': 'Course Test with Images',
        'testType': 'course_test',
        'marksPerQuestion': 1.0,
        'durationMinutes': 30,
        'totalQuestions': 2,
        'questions': [
          {
            '_id': 'q-img',
            'questionText': 'Question with image',
            'imageUrl': 'https://example.com/specimen.png',
            'options': {'A': 'A', 'B': 'B'},
          },
          {
            '_id': 'q-no-img',
            'questionText': 'Question without image',
            'options': {'A': 'A', 'B': 'B'},
          },
        ],
      };

      final exam = ActiveExamModel.fromJson(examJson);
      expect(exam.questions.length, equals(2));
      expect(exam.questions[0].imageUrl, equals('https://example.com/specimen.png'));
      expect(exam.questions[1].imageUrl, isNull);

      final serialized = exam.toJson();
      final serializedQuestions = serialized['questions'] as List;
      expect(serializedQuestions[0]['imageUrl'], equals('https://example.com/specimen.png'));
      expect(serializedQuestions[1].containsKey('imageUrl'), isFalse);
    });

    test('TestQuestionModel preserves and serializes imageUrl', () {
      final q = TestQuestionModel.fromJson({
        'id': 'tq1',
        'question': 'Sample anatomy question',
        'optionA': 'A',
        'optionB': 'B',
        'optionC': 'C',
        'optionD': 'D',
        'correctAnswer': 'A',
        'imageUrl': 'https://example.com/anatomy.png',
      });

      expect(q.imageUrl, equals('https://example.com/anatomy.png'));

      final json = q.toJson();
      expect(json['imageUrl'], equals('https://example.com/anatomy.png'));

      final copied = q.copyWith(question: 'Updated');
      expect(copied.imageUrl, equals('https://example.com/anatomy.png'));
    });
  });

  group('ActiveExamScreen Question Image Widget Rendering Tests', () {
    testWidgets('ActiveExamScreen displays question text and image widget', (tester) async {
      final exam = ActiveExamModel(
        id: 'exam-widget-test',
        title: 'Image Test Exam',
        testType: 'course_test',
        marksPerQuestion: 1,
        durationMinutes: 10,
        totalQuestions: 1,
        questions: [
          const SanitizedQuestionModel(
            id: 'q1',
            questionText: 'Identify the specimen below',
            imageUrl: 'https://example.com/test-image.png',
            options: {'A': 'Option A', 'B': 'Option B'},
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveExamScreen(
            activeExam: exam,
            testType: 'course_test',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Q1. Identify the specimen below'), findsOneWidget);
      // Image.network widget should be present in the tree
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('ActiveExamScreen does NOT render Image widget when question has no image', (tester) async {
      final exam = ActiveExamModel(
        id: 'exam-no-image-test',
        title: 'No Image Exam',
        testType: 'course_test',
        marksPerQuestion: 1,
        durationMinutes: 10,
        totalQuestions: 1,
        questions: [
          const SanitizedQuestionModel(
            id: 'q1',
            questionText: 'Text only question',
            options: {'A': 'Option A', 'B': 'Option B'},
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ActiveExamScreen(
            activeExam: exam,
            testType: 'course_test',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Q1. Text only question'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });
}
