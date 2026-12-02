import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/models/active_exam_model.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';
import 'package:student_frontend/widgets/mock_test/structured_question_content.dart';

void main() {
  testWidgets('renders labeled statements, passage and map table', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: StructuredQuestionContent(question: {
      'questionType': 'two_statement', 'passage': 'Shared passage',
      'questionData': {'statement1Label': 'I', 'statement1': 'First', 'statement2Label': 'II', 'statement2': 'Second'},
      'tableData': {'headers': ['Left', 'Right'], 'rows': [['One', 'Two']]},
    })))));
    expect(find.textContaining('Shared passage'), findsOneWidget);
    expect(find.textContaining('I: First'), findsOneWidget);
    expect(find.textContaining('II: Second'), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
  });

  testWidgets('renders case attachment and visible image failure state', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: StructuredQuestionContent(question: {
      'questionType': 'clinical_case',
      'questionData': {'caseDescription': 'Case detail', 'patientMeta': {'age': 'Adult'}, 'attachments': [{'url': 'https://bad.invalid/image.png', 'caption': 'Attachment caption'}]},
    })))));
    expect(find.textContaining('Case detail'), findsOneWidget);
    expect(find.textContaining('age: Adult'), findsOneWidget);
    expect(find.text('Attachment caption'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Unable to load image'), findsOneWidget);
  });

  testWidgets('renders List table data and image-based caption', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: StructuredQuestionContent(question: {
      'questionType': 'image_based',
      'imageUrl': 'https://example.com/main.png',
      'imageCaption': 'Main caption',
      'tableData': [['x', 'y'], ['1', '2']],
    })))));
    expect(find.text('Main caption'), findsOneWidget);
    expect(find.text('Column 1'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  test('preserves numeric/roman optionLabels on SanitizedQuestionModel, StudentAnswer, and AnswerKeyItem', () {
    final sanitized = SanitizedQuestionModel.fromJson({
      '_id': 'q1',
      'questionType': 'two_statement',
      'questionText': 'Consider statements:',
      'options': {'A': 'Both true', 'B': 'Both false', 'C': 'I true', 'D': 'II true'},
      'optionLabels': {'A': 'i', 'B': 'ii', 'C': 'iii', 'D': 'iv'},
      'optionLabelStyle': 'roman',
    });
    expect(sanitized.displayLabelFor('C'), 'iii');

    final ans = StudentAnswer.fromJson({
      'questionId': 'q1',
      'questionText': 'Consider statements:',
      'selectedOption': 'C',
      'correctAnswer': 'A',
      'isCorrect': false,
      'optionLabels': {'A': 'i', 'B': 'ii', 'C': 'iii', 'D': 'iv'},
      'optionLabelStyle': 'roman',
    });
    expect(ans.displayLabelFor(ans.selectedOption), 'iii');
    expect(ans.toJson()['optionLabels'], {'A': 'i', 'B': 'ii', 'C': 'iii', 'D': 'iv'});

    final item = AnswerKeyItem(
      index: 1,
      questionId: 'q1',
      questionText: 'Consider statements:',
      options: const {'A': 'Both true', 'B': 'Both false', 'C': 'I true', 'D': 'II true'},
      optionLabels: const {'A': 'i', 'B': 'ii', 'C': 'iii', 'D': 'iv'},
      optionLabelStyle: 'roman',
      selectedOption: 'C',
      correctOption: 'A',
      isCorrect: false,
      isAnswered: true,
    );
    expect(item.displayLabelFor('A'), 'i');
    expect(item.displayLabelFor('C'), 'iii');
  });
}
