import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';

void main() {
  group('Exam ID Serialization & Canonicalization Tests', () {
    const String expectedHexId = '6ac5d708e8a3829089c9ad8d';

    final Map<String, dynamic> bsonBufferMap = {
      'buffer': {
        '0': 106,
        '1': 197,
        '2': 215,
        '3': 8,
        '4': 232,
        '5': 163,
        '6': 130,
        '7': 144,
        '8': 137,
        '9': 201,
        '10': 173,
        '11': 141,
      }
    };

    final Map<String, dynamic> bsonBufferList = {
      'buffer': [106, 197, 215, 8, 232, 163, 130, 144, 137, 201, 173, 141]
    };

    const String dartStringifiedBuffer =
        '{buffer: {0: 106, 1: 197, 2: 215, 3: 8, 4: 232, 5: 163, 6: 130, 7: 144, 8: 137, 9: 201, 10: 173, 11: 141}}';

    test('extractCanonicalId handles canonical string ID', () {
      expect(extractCanonicalId(expectedHexId), equals(expectedHexId));
    });

    test('extractCanonicalId extracts 24-character hex ID from BSON buffer map', () {
      expect(extractCanonicalId(bsonBufferMap), equals(expectedHexId));
    });

    test('extractCanonicalId extracts 24-character hex ID from BSON buffer list', () {
      expect(extractCanonicalId(bsonBufferList), equals(expectedHexId));
    });

    test('extractCanonicalId parses stringified Dart buffer map representation', () {
      expect(extractCanonicalId(dartStringifiedBuffer), equals(expectedHexId));
    });

    test('extractCanonicalId parses MongoDB extended JSON \$oid', () {
      expect(extractCanonicalId({r'$oid': expectedHexId}), equals(expectedHexId));
    });

    test('extractCanonicalId does not blindly use map toString() for non-buffer maps', () {
      final unparseable = {'unknown': 'data'};
      expect(extractCanonicalId(unparseable), equals(''));
    });

    test('SanitizedQuestionModel.fromJson parses canonical ID from string', () {
      final json = {
        '_id': expectedHexId,
        'questionText': 'What is the action of Arnica montana?',
        'options': {'A': 'Trauma', 'B': 'Fever', 'C': 'Headache', 'D': 'Nausea'},
      };

      final q = SanitizedQuestionModel.fromJson(json);
      expect(q.id, equals(expectedHexId));
      expect(q.options['A'], equals('Trauma'));
    });

    test('SanitizedQuestionModel.fromJson parses canonical ID from BSON buffer map', () {
      final json = {
        '_id': bsonBufferMap,
        'questionText': 'What is the action of Arnica montana?',
        'options': {'A': 'Trauma', 'B': 'Fever', 'C': 'Headache', 'D': 'Nausea'},
      };

      final q = SanitizedQuestionModel.fromJson(json);
      expect(q.id, equals(expectedHexId));
      expect(q.id, isNot(contains('buffer')));
      expect(q.id, isNot(contains('{')));
    });

    test('ActiveExamModel.fromJson correctly resolves exam and question IDs', () {
      final examJson = {
        '_id': '6ac5d708e8a3829089c9ad8d',
        'title': 'demo questions',
        'testType': 'grand_mock',
        'marksPerQuestion': 1.0,
        'negativeMark': 0.25,
        'durationMinutes': 30,
        'totalQuestions': 1,
        'questions': [
          {
            '_id': bsonBufferMap,
            'questionText': 'Sample question',
            'options': {'A': 'Opt A', 'B': 'Opt B'},
          }
        ]
      };

      final exam = ActiveExamModel.fromJson(examJson);
      expect(exam.id, equals('6ac5d708e8a3829089c9ad8d'));
      expect(exam.questions.length, equals(1));
      expect(exam.questions[0].id, equals('6ac5d708e8a3829089c9ad8d'));
    });

    test('Frontend submission payload formatting produces canonical questionId strings', () {
      // Simulate submission assembly from ActiveExamModel
      final exam = ActiveExamModel.fromJson({
        '_id': expectedHexId,
        'title': 'demo questions',
        'marksPerQuestion': 1,
        'durationMinutes': 30,
        'totalQuestions': 1,
        'questions': [
          {
            '_id': bsonBufferMap,
            'questionText': 'Sample question',
            'options': {'A': 'Opt A', 'B': 'Opt B'},
          }
        ]
      });

      final Map<int, String> userSelections = {0: 'A'};
      final Map<String, String> submissionAnswers = {};
      for (int i = 0; i < exam.questions.length; i++) {
        if (userSelections.containsKey(i)) {
          final q = exam.questions[i];
          final String key = q.id.trim().isNotEmpty ? q.id.trim() : '$i';
          submissionAnswers[key] = userSelections[i]!;
        }
      }

      final List<Map<String, String>> formattedAnswers = submissionAnswers.entries.map((entry) {
        return {
          'questionId': entry.key,
          'selectedOption': entry.value,
        };
      }).toList();

      expect(formattedAnswers.length, equals(1));
      expect(formattedAnswers[0]['questionId'], equals(expectedHexId));
      expect(formattedAnswers[0]['questionId'], isNot(contains('{')));
      expect(formattedAnswers[0]['questionId'], isNot(contains('buffer')));
      expect(formattedAnswers[0]['selectedOption'], equals('A'));
    });

    test('StudentAnswer.fromJson handles both canonical string and buffer map IDs', () {
      final answer1 = StudentAnswer.fromJson({
        'questionId': expectedHexId,
        'questionText': 'Q1',
        'selectedOption': 'A',
        'isCorrect': true,
      });
      expect(answer1.questionId, equals(expectedHexId));

      final answer2 = StudentAnswer.fromJson({
        'questionId': bsonBufferMap,
        'questionText': 'Q2',
        'selectedOption': 'B',
        'isCorrect': false,
      });
      expect(answer2.questionId, equals(expectedHexId));
    });
  });
}
