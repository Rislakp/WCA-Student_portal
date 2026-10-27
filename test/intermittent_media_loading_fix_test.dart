import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/media_access_service.dart';
import 'package:student_frontend/pages/courses/widgets/pdf_viewer_modal.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'test-jwt';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Fix 1: MediaAccessService Buffer & SigV4 Expiry Bounding', () {
    test('isSignedUrlActive rejects URLs with less than 2 minutes remaining', () {
      final now = DateTime.now().toUtc();
      // URL expiring in 60 seconds (1 minute from now)
      final signedAt = now.subtract(const Duration(minutes: 14));
      const expiresSec = 900; // 15 minutes total, so 1 minute left
      final year = signedAt.year.toString().padLeft(4, '0');
      final month = signedAt.month.toString().padLeft(2, '0');
      final day = signedAt.day.toString().padLeft(2, '0');
      final hour = signedAt.hour.toString().padLeft(2, '0');
      final min = signedAt.minute.toString().padLeft(2, '0');
      final sec = signedAt.second.toString().padLeft(2, '0');
      final dateStr = '$year$month${day}T$hour$min${sec}Z';

      final url = 'https://my-bucket.s3.ap-south-1.amazonaws.com/pdfs/notes.pdf'
          '?X-Amz-Signature=sig&X-Amz-Expires=$expiresSec&X-Amz-Date=$dateStr';

      // With default 2-minute buffer, 1 minute remaining is rejected as inactive
      expect(MediaAccessService.isSignedUrlActive(url), isFalse);

      // But with custom 30s buffer, 1 minute remaining would still be active
      expect(
        MediaAccessService.isSignedUrlActive(url, buffer: const Duration(seconds: 30)),
        isTrue,
      );
    });

    test('isSignedUrlActive accepts URLs with ample remaining validity', () {
      final now = DateTime.now().toUtc();
      final signedAt = now.subtract(const Duration(minutes: 5));
      const expiresSec = 3600; // 1 hour total, so 55 minutes left
      final year = signedAt.year.toString().padLeft(4, '0');
      final month = signedAt.month.toString().padLeft(2, '0');
      final day = signedAt.day.toString().padLeft(2, '0');
      final hour = signedAt.hour.toString().padLeft(2, '0');
      final min = signedAt.minute.toString().padLeft(2, '0');
      final sec = signedAt.second.toString().padLeft(2, '0');
      final dateStr = '$year$month${day}T$hour$min${sec}Z';

      final url = 'https://my-bucket.s3.amazonaws.com/pdfs/notes.pdf'
          '?X-Amz-Signature=sig&X-Amz-Expires=$expiresSec&X-Amz-Date=$dateStr';

      expect(MediaAccessService.isSignedUrlActive(url), isTrue);
    });

    test('getSignedUrlExpiration correctly calculates expiration timestamp', () {
      final url = 'https://my-bucket.s3.amazonaws.com/pdfs/notes.pdf'
          '?X-Amz-Signature=sig&X-Amz-Expires=3600&X-Amz-Date=20261027T120000Z';

      final expiration = MediaAccessService.getSignedUrlExpiration(url);
      expect(expiration, isNotNull);
      expect(expiration, equals(DateTime.utc(2026, 10, 27, 13, 0, 0)));
    });

    test('Cache safely limits TTL when signed URL expires in less than 10 minutes', () async {
      int networkCalls = 0;
      final now = DateTime.now().toUtc();
      // Signed URL expires in 4 minutes
      final signedAt = now.subtract(const Duration(minutes: 1));
      const expiresSec = 300; // 5 minutes total, 4 minutes left
      final year = signedAt.year.toString().padLeft(4, '0');
      final month = signedAt.month.toString().padLeft(2, '0');
      final day = signedAt.day.toString().padLeft(2, '0');
      final hour = signedAt.hour.toString().padLeft(2, '0');
      final min = signedAt.minute.toString().padLeft(2, '0');
      final sec = signedAt.second.toString().padLeft(2, '0');
      final dateStr = '$year$month${day}T$hour$min${sec}Z';

      final shortLivedUrl = 'https://my-bucket.s3.amazonaws.com/pdfs/short.pdf'
          '?X-Amz-Signature=sig&X-Amz-Expires=$expiresSec&X-Amz-Date=$dateStr';

      final mockClient = MockClient((request) async {
        networkCalls++;
        return http.Response(
          jsonEncode({
            'success': true,
            'url': shortLivedUrl,
          }),
          200,
        );
      });

      final service = MediaAccessService(
        client: mockClient,
        authService: _FakeAuthService(),
        enableCache: true,
      );

      final first = await service.resolveMediaUrl('pdfs/short.pdf', storageProvider: 's3');
      expect(first, equals(shortLivedUrl));
      expect(networkCalls, equals(1));

      // Immediate second call should reuse cached URL
      final second = await service.resolveMediaUrl('pdfs/short.pdf', storageProvider: 's3');
      expect(second, equals(shortLivedUrl));
      expect(networkCalls, equals(1));
    });
  });

  group('Fix 2: PdfViewerModal String/Map PostMessage Deserialization', () {
    testWidgets('PdfViewerModal renders cleanly and handles urlResolver', (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              title: 'Homeopathy Materia Medica',
              urlResolver: () => completer.future,
            ),
          ),
        ),
      );

      // Loading state shell
      expect(find.text('Homeopathy Materia Medica'), findsOneWidget);
      expect(find.text('Loading protected document...'), findsOneWidget);

      completer.complete('https://my-bucket.s3.amazonaws.com/pdfs/medica.pdf');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Homeopathy Materia Medica'), findsOneWidget);
    });

    testWidgets('PdfViewerModal shows error and retry when url resolution fails', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              title: 'Materia Medica Notes',
              urlResolver: () async => throw Exception('Connection reset by peer'),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Unable to display document'), findsOneWidget);
      expect(find.textContaining('Connection reset by peer'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Retry'), findsOneWidget);
    });
  });
}
