// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/services/auth_storage.dart';
import 'package:student_frontend/student_app.dart';

void main() {
  testWidgets('WhiteCoatStudentPortal smoke test', (WidgetTester tester) async {
    final tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'portal_widget_test_${DateTime.now().microsecondsSinceEpoch}',
    )..createSync();
    await tester.runAsync(() async {
      Hive.init(tempDir.path);
      await Hive.openBox('authBox');
    });
    SharedPreferences.setMockInitialValues({});
    addTearDown(() async {
      await tester.runAsync(() async {
        await Hive.close();
        await tempDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(const WhiteCoatStudentPortal());
    await AuthStorage.waitForIdle();
    await tester.pump();
    await AuthStorage.waitForIdle();
    expect(find.byType(WhiteCoatStudentPortal), findsOneWidget);
  });
}
