import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';
import 'package:student_frontend/services/http_client_factory.dart';
import 'package:student_frontend/services/media_access_service.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';

class _FakeAuthService extends AuthService {
  final String? token;
  _FakeAuthService({this.token = 'test-jwt-token-123'});

  @override
  Future<String?> getToken() async => token;
}

class MockIntegrationVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  int createCount = 0;
  int playCount = 0;
  int disposeCount = 0;
  int seekCount = 0;
  Duration currentPosition = Duration.zero;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    final textureId = _nextTextureId++;
    createCount++;
    final controller = StreamController<VideoEvent>.broadcast();
    _eventControllers[textureId] = controller;
    return textureId;
  }

  @override
  Future<void> dispose(int textureId) async {
    disposeCount++;
    await _eventControllers[textureId]?.close();
    _eventControllers.remove(textureId);
  }

  @override
  Future<void> play(int textureId) async {
    playCount++;
  }

  @override
  Future<void> pause(int textureId) async {}

  @override
  Future<void> seekTo(int textureId, Duration position) async {
    seekCount++;
    currentPosition = position;
  }

  @override
  Future<Duration> getPosition(int textureId) async {
    return currentPosition;
  }

  @override
  Future<void> setLooping(int textureId, bool looping) async {}

  @override
  Future<void> setVolume(int textureId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int textureId, double speed) async {}

  @override
  Widget buildView(int textureId) {
    return const SizedBox(width: 320, height: 180);
  }

  @override
  Stream<VideoEvent> videoEventsFor(int textureId) {
    final controller = _eventControllers[textureId]!;
    scheduleMicrotask(() {
      if (!controller.isClosed) {
        controller.add(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: const Duration(minutes: 60),
            size: const Size(1280, 720),
          ),
        );
      }
    });
    return controller.stream;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockIntegrationVideoPlayerPlatform mockPlatform;

  setUp(() {
    mockPlatform = MockIntegrationVideoPlayerPlatform();
    VideoPlayerPlatform.instance = mockPlatform;
    MediaAccessService.clearCache();
  });

  group('Fix 2: WebMediaEventTracker Resync & Credentials Support', () {
    test('resyncPlayback executes safely without throwing or mutating seek state', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://media.whitecoat.academy/hls/vid-1/master.m3u8',
        sessionId: 'test_resync',
      );

      expect(() => tracker.resyncPlayback(), returnsNormally);
      expect(tracker.isDisposed, isFalse);
      tracker.dispose();
      expect(tracker.isDisposed, isTrue);
    });
  });

  group('Fix 3 & 4: MediaAccessService HLS Cookie Refresh Integration', () {
    test('refreshHlsCookies posts to mediaRefreshCookies endpoint with credentials', () async {
      int requestCount = 0;
      Map<String, dynamic>? capturedBody;
      String? capturedAuth;

      final mockClient = MockClient((request) async {
        if (request.url.toString() == ApiConstants.mediaRefreshCookies && request.method == 'POST') {
          requestCount++;
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          capturedAuth = request.headers['Authorization'];
          return http.Response(
            jsonEncode({
              'success': true,
              'message': 'CloudFront signed cookies refreshed successfully.',
              'videoId': 'session-lecture-1',
              'expiresIn': 21600,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final authService = _FakeAuthService();
      final mediaService = MediaAccessService(
        client: mockClient,
        authService: authService,
      );

      final success = await mediaService.refreshHlsCookies(
        videoId: 'session-lecture-1',
        s3Key: 'videos/lecture-1.mp4',
        courseId: 'CRS-101',
      );

      expect(success, isTrue);
      expect(requestCount, 1);
      expect(capturedBody?['videoId'], 'session-lecture-1');
      expect(capturedBody?['s3Key'], 'videos/lecture-1.mp4');
      expect(capturedBody?['courseId'], 'CRS-101');
      expect(capturedAuth, 'Bearer test-jwt-token-123');
    });

    test('refreshHlsCookies deduplicates concurrent calls for the same videoId', () async {
      int requestCount = 0;
      final mockClient = MockClient((request) async {
        requestCount++;
        await Future.delayed(const Duration(milliseconds: 50));
        return http.Response(
          jsonEncode({'success': true}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final mediaService = MediaAccessService(
        client: mockClient,
        authService: _FakeAuthService(),
      );

      // Fire 3 simultaneous refresh requests for the same videoId
      final results = await Future.wait([
        mediaService.refreshHlsCookies(videoId: 'duplicate-vid-test'),
        mediaService.refreshHlsCookies(videoId: 'duplicate-vid-test'),
        mediaService.refreshHlsCookies(videoId: 'duplicate-vid-test'),
      ]);

      expect(results, [true, true, true]);
      expect(requestCount, 1, reason: 'Duplicate concurrent refreshes must be deduplicated into 1 request');
    });

    test('refreshHlsCookies handles server failure gracefully without throwing', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({'success': false, 'message': 'Storage temporarily unavailable'}),
          503,
          headers: {'content-type': 'application/json'},
        );
      });

      final mediaService = MediaAccessService(
        client: mockClient,
        authService: _FakeAuthService(),
      );
      final result = await mediaService.refreshHlsCookies(videoId: 'fail-vid-test');
      expect(result, isFalse);
    });

    test('platform http client factory functions exist on native platform', () {
      final client = createPlatformHttpClient();
      expect(client, isA<http.Client>());
      expect(() => configurePlatformClientWithCredentials(client), returnsNormally);
      client.close();
    });
  });

  group('Fix 5: VideoPlayerModal Soft Resync and Non-destructive Recovery', () {
    testWidgets('MP4 video does not initiate HLS cookie refresh timer', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/videos/test.mp4',
              title: 'MP4 Test Lecture',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;
      expect(state.lastCookieRefreshTime, isNull, reason: 'MP4 playback must not initiate cookie refresh');
    });

    testWidgets('HLS video initializes playback and records session start', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://media.whitecoat.academy/hls/session-999/session-999.m3u8',
              title: 'HLS Test Lecture',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;
      expect(state.lastCookieRefreshTime, isNotNull, reason: 'HLS playback must schedule cookie refresh tracking');
      expect(mockPlatform.createCount, 1);
    });
  });

  group('Fix 6: Post-Seek Video Freeze, Serialized Queue & Coalescing', () {
    test('WebMediaEventTracker.seekTo supersedes earlier active seek immediately with false', () async {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://media.whitecoat.academy/hls/test-vid/test-vid.m3u8',
        playerId: 101,
        sessionId: 'test_seek_coalesce',
      );
      tracker.initialize();

      // Launch first seek
      final future1 = tracker.seekTo(10000.0);

      // Launch second seek immediately
      final future2 = tracker.seekTo(25000.0);

      // The first seek must be superseded and completed with false immediately
      final res1 = await future1;
      expect(res1, isFalse, reason: 'Earlier pending seek must complete with false when superseded');

      tracker.dispose();
      final res2 = await future2;
      expect(res2, isFalse, reason: 'Disposed tracker must resolve pending seeks safely');
    });

    test('WebMediaEventTracker.resyncPlayback executes without throwing', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://media.whitecoat.academy/hls/test-vid/test-vid.m3u8',
        playerId: 102,
        sessionId: 'test_resync_safe',
      );
      tracker.initialize();

      expect(() => tracker.resyncPlayback(), returnsNormally);
      expect(() => tracker.forceAggressiveRecovery(), returnsNormally);
      expect(() => tracker.recoverStalledDecoder(), returnsNormally);

      tracker.dispose();
    });

    testWidgets('Rapid multiple seeks coalesce into the final requested position', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://media.whitecoat.academy/hls/session-coalesce/session-coalesce.m3u8',
              title: 'Seek Coalescing Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;

      // Fire 4 rapid seeks without awaiting between them
      state.handleSeekForTest(15000.0, playAfterSeek: true);
      state.handleSeekForTest(30000.0, playAfterSeek: true);
      state.handleSeekForTest(45000.0, playAfterSeek: true);
      await state.handleSeekForTest(60000.0, playAfterSeek: true);

      await tester.pump(const Duration(milliseconds: 100));

      expect(mockPlatform.currentPosition, const Duration(seconds: 60));
      expect(mockPlatform.seekCount, lessThanOrEqualTo(2),
          reason: 'Rapid seeks must coalesce into at most 2 operations (in-flight + destination)');
    });
  });
}
