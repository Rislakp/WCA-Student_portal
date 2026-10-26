import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_frontend/pages/courses/widgets/pdf_viewer_modal.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/media_access_service.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'fake-token-123';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 4: MediaAccessService In-Flight Deduplication & Caching', () {
    setUp(() {
      MediaAccessService.clearCache();
    });

    test('Concurrent requests for same S3 key are deduplicated into single network call', () async {
      int networkCalls = 0;
      final mockClient = MockClient((request) async {
        networkCalls++;
        await Future.delayed(const Duration(milliseconds: 50));
        return http.Response(
          jsonEncode({
            'success': true,
            'url': 'https://my-bucket.s3.amazonaws.com/videos/lecture1.mp4?X-Amz-Signature=abc&X-Amz-Expires=3600&X-Amz-Date=20261026T120000Z',
          }),
          200,
        );
      });

      final service = MediaAccessService(
        client: mockClient,
        authService: _FakeAuthService(),
        enableCache: true,
      );

      // Launch 5 parallel requests simultaneously
      final futures = List.generate(
        5,
        (_) => service.resolveMediaUrl(
          'videos/lecture1.mp4',
          storageProvider: 's3',
          courseId: 'course-101',
        ),
      );

      final results = await Future.wait(futures);

      expect(networkCalls, equals(1));
      expect(results.length, equals(5));
      for (final url in results) {
        expect(url, contains('lecture1.mp4'));
      }
    });

    test('Second sequential call within TTL reuses cached signed URL without network call', () async {
      int networkCalls = 0;
      final mockClient = MockClient((request) async {
        networkCalls++;
        return http.Response(
          jsonEncode({
            'success': true,
            'url': 'https://my-bucket.s3.amazonaws.com/pdfs/notes.pdf?X-Amz-Signature=abc&X-Amz-Expires=3600&X-Amz-Date=20261026T120000Z',
          }),
          200,
        );
      });

      final service = MediaAccessService(
        client: mockClient,
        authService: _FakeAuthService(),
        enableCache: true,
      );

      final first = await service.resolveMediaUrl('pdfs/notes.pdf', storageProvider: 's3');
      final second = await service.resolveMediaUrl('pdfs/notes.pdf', storageProvider: 's3');

      expect(networkCalls, equals(1));
      expect(first, equals(second));
    });

    test('forceRefresh bypasses cache and fetches fresh signed URL', () async {
      int networkCalls = 0;
      final mockClient = MockClient((request) async {
        networkCalls++;
        return http.Response(
          jsonEncode({
            'success': true,
            'url': 'https://my-bucket.s3.amazonaws.com/pdfs/notes.pdf?call=$networkCalls&X-Amz-Signature=abc&X-Amz-Expires=3600&X-Amz-Date=20261026T120000Z',
          }),
          200,
        );
      });

      final service = MediaAccessService(
        client: mockClient,
        authService: _FakeAuthService(),
        enableCache: true,
      );

      final first = await service.resolveMediaUrl('pdfs/notes.pdf', storageProvider: 's3');
      final refreshed = await service.resolveMediaUrl(
        'pdfs/notes.pdf',
        storageProvider: 's3',
        forceRefresh: true,
      );

      expect(networkCalls, equals(2));
      expect(first, contains('call=1'));
      expect(refreshed, contains('call=2'));
    });
  });

  group('Phase 2: PdfViewerModal Immediate Shell & Async Resolution', () {
    testWidgets('PdfViewerModal immediately renders shell and loading state when urlResolver is provided', (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              title: 'Clinical Case Notes',
              urlResolver: () => completer.future,
            ),
          ),
        ),
      );

      // Verify the shell renders immediately on click without waiting for completer
      expect(find.text('Clinical Case Notes'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading protected document...'), findsOneWidget);

      // Complete the resolution
      completer.complete('https://my-bucket.s3.amazonaws.com/pdfs/notes.pdf');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Clinical Case Notes'), findsOneWidget);
    });

    testWidgets('PdfViewerModal displays error message and Retry button if URL resolution fails', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              title: 'Missing PDF',
              urlResolver: () async => throw Exception('Network timeout connecting to server'),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Unable to display document'), findsOneWidget);
      expect(find.textContaining('Network timeout connecting to server'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Retry'), findsOneWidget);
    });
  });

  group('Phase 3: VideoPlayerModal Immediate Shell & Position Restoration', () {
    testWidgets('VideoPlayerModal immediately renders player shell when opened', (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              title: 'Organon Lecture 1',
              urlResolver: () => completer.future,
              initialPosition: const Duration(seconds: 45),
            ),
          ),
        ),
      );

      // Verify the player dialog shell renders immediately
      expect(find.text('Organon Lecture 1'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete('https://example.com/videos/lecture1.mp4');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Organon Lecture 1'), findsOneWidget);
    });
  });
}
