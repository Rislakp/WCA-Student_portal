import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/core/constants/api_constants.dart';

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
    test('production API uses an explicit HTTPS AWS URL', () {
      expect(ApiConstants.isLocalDev, isFalse);
      expect(
          ApiConstants.baseUrl, 'https://api.whitecoat.academy/api');
      final Uri uri = Uri.parse(ApiConstants.login);
      expect(uri.scheme, 'https');
      expect(uri.host, 'api.whitecoat.academy');
      expect(uri.path, '/api/auth/login');
    });

    test('login allows enough time for a Render cold start', () {
      expect(AuthService.loginRequestTimeout, const Duration(seconds: 60));
    });

    test('SharedPreferences and Hive mock and timestamp recording helper',
        () async {
      SharedPreferences.setMockInitialValues({});
      final authService = AuthService();

      final now = DateTime.now();
      await authService.recordLoginTimestamp(now);

      final storedTimestamp = await authService.getLastLoginTimestamp();
      expect(storedTimestamp, equals(now.toIso8601String()));
    });
  });
}
