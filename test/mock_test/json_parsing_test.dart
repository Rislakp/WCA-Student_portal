import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/test_result_model.dart';

void main() {
  group('JSON Parsing Tests - Safe String Casts', () {
    test('ActiveExamModel gracefully parses when type or testType is a map', () {
      final json = {
        '_id': '123',
        'title': 'Mock Exam',
        'type': {'_id': 'abc', 'name': 'course_test'},
        'durationMinutes': 60,
        'marksPerQuestion': 1.0,
      };

      final model = ActiveExamModel.fromJson(json);
      expect(model.id, '123');
      expect(model.testType, '{_id: abc, name: course_test}');
    });

    test('TestResultModel gracefully parses when nested objects are passed', () {
      final json = {
        '_id': 'res123',
        'examId': {'_id': 'exam123', 'name': 'Exam Title'},
        'title': {'_id': 'titleId'},
        'type': {'key': 'course_test'},
        'score': 10,
        'totalMarks': 100,
        'totalAttempted': 10,
        'totalCorrect': 10,
        'totalWrong': 0,
        'status': {'state': 'Completed'},
      };

      final model = TestResultModel.fromJson(json);
      expect(model.resultId, 'res123');
      expect(model.examId, 'exam123'); // Custom logic parses _id from Map
      expect(model.examTitle, '{_id: titleId}');
      expect(model.testType, '{key: course_test}');
      expect(model.status, '{state: Completed}');
    });
  });
}
