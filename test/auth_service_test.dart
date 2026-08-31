import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_test_');
    Hive.init(tempDir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  group('AuthService Tests', () {
    test('SharedPreferences and Hive mock and timestamp recording helper', () async {
      SharedPreferences.setMockInitialValues({});
      final authService = AuthService();

      final now = DateTime.now();
      await authService.recordLoginTimestamp(now);

      final storedTimestamp = await authService.getLastLoginTimestamp();
      expect(storedTimestamp, equals(now.toIso8601String()));
    });
  });
}
