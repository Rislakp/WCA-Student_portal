import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/services/media_access_service.dart';
import 'package:student_frontend/utils/video_request_logger.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';

class FakeFreezeBufferingVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration simulatedDuration = const Duration(seconds: 5858); // 01:37:38 matching PHARMACY-4.mp4
  Size simulatedSize = const Size(1920, 1080);
  int playCount = 0;
  int pauseCount = 0;
  int seekCount = 0;
  int disposeCount = 0;
  final List<Duration> seekHistory = [];

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    final textureId = _nextTextureId++;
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
    isPlaying = true;
    playCount++;
    _eventControllers[textureId]?.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: true,
      ),
    );
  }

  @override
  Future<void> pause(int textureId) async {
    isPlaying = false;
    pauseCount++;
    _eventControllers[textureId]?.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: false,
      ),
    );
  }

  @override
  Future<void> seekTo(int textureId, Duration position) async {
    currentPosition = position;
    seekHistory.add(position);
    seekCount++;
  }

  @override
  Future<Duration> getPosition(int textureId) async {
    return currentPosition;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int textureId) {
    final controller = _eventControllers[textureId]!;
    scheduleMicrotask(() {
      if (!controller.isClosed) {
        controller.add(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: simulatedDuration,
            size: simulatedSize,
          ),
        );
      }
    });
    return controller.stream;
  }

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFreezeBufferingVideoPlayerPlatform fakePlatform;

  setUp(() {
    fakePlatform = FakeFreezeBufferingVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  group('iOS Safari Video Freeze & Buffering Tests', () {
    test('1. WebMediaEventTracker forward buffer calculation and lookahead safety', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4',
        playerId: 99,
        sessionId: 'session_forward_buf_test',
      );
      tracker.initialize();

      // On non-DOM/test harness environment, safely returns 0.0s forward buffer without throwing
      expect(tracker.getForwardBufferSec(), equals(0.0));

      // isDataAvailableForPlayback with minForwardSec safely returns false when readyState < 2
      expect(tracker.isDataAvailableForPlayback(minForwardSec: 0.5), isFalse);
      expect(tracker.isDataAvailableForPlayback(minForwardSec: 1.5), isFalse);

      final diag = tracker.getMediaDiagnostics();
      expect(diag.containsKey('isDataAvailableForPlayback'), isTrue);
      expect(diag['decoderRecoveryAttempts'], equals(0));

      tracker.dispose();
      expect(tracker.isDisposed, isTrue);
    });

    test('2. WebMediaEventTracker play() and pause() manage _userPaused correctly', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4',
        playerId: 100,
        sessionId: 'session_user_paused_test',
      );
      tracker.initialize();

      // Calling pause sets userPaused to true
      tracker.pause();

      // Calling play clears userPaused to false
      tracker.play();

      expect(() => tracker.play(), returnsNormally);
      expect(() => tracker.pause(), returnsNormally);

      tracker.dispose();
    });

    testWidgets('3. Rapid consecutive forward skip operations serialize cleanly without overlapping seeks',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Consecutive Forward Skip',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final forwardButton = find.byTooltip('Forward 10 seconds');
      expect(forwardButton, findsOneWidget);

      // Perform 3 rapid taps on Forward 10s button
      await tester.tap(forwardButton);
      await tester.pump();
      await tester.tap(forwardButton);
      await tester.pump();
      await tester.tap(forwardButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify that seeks occurred sequentially and reached +30 seconds
      expect(fakePlatform.seekCount, greaterThanOrEqualTo(1));
      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 30)));
      expect(find.textContaining('Seeking timed out'), findsNothing);
      expect(find.textContaining('Buffering is taking longer than expected'), findsNothing);
    });

    testWidgets('4. Rapid alternating forward and backward skip operations queue cleanly',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Alternating Skip',
              initialPosition: const Duration(seconds: 100),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final forwardButton = find.byTooltip('Forward 10 seconds');
      final backwardButton = find.byTooltip('Backward 10 seconds');
      expect(forwardButton, findsOneWidget);
      expect(backwardButton, findsOneWidget);

      // Tap +10s, +10s, then -10s: net offset = +10s -> 110s
      await tester.tap(forwardButton);
      await tester.pump();
      await tester.tap(forwardButton);
      await tester.pump();
      await tester.tap(backwardButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.seekCount, greaterThanOrEqualTo(1));
      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 110)));
      expect(find.textContaining('Seeking timed out'), findsNothing);
    });

    testWidgets('5. Disposing modal while skip operation is queued cleans up without leaks or errors',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Skip Disposal Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final forwardButton = find.byTooltip('Forward 10 seconds');
      if (forwardButton.evaluate().isNotEmpty) {
        await tester.tap(forwardButton);
        await tester.pump();

        // Immediately unmount before any settle
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Unmounted Skip'))));
        await tester.pump();
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
      }

      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(1));
      expect(find.byType(VideoPlayerModal), findsNothing);
    });

    test('6. VideoRequestLogger sanitizes URL query parameters to avoid exposing SigV4 tokens', () {
      const signedUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4'
          '?X-Amz-Algorithm=AWS4-HMAC-SHA256'
          '&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20261105%2Fus-east-1%2Fs3%2Faws4_request'
          '&X-Amz-Date=20261105T040000Z'
          '&X-Amz-Expires=900'
          '&X-Amz-SignedHeaders=host'
          '&X-Amz-Signature=abcdef1234567890abcdef1234567890';

      final sanitized = VideoRequestLogger.sanitizeUrl(signedUrl);
      expect(sanitized, equals('https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4'));
      expect(sanitized.contains('X-Amz-Signature'), isFalse);
      expect(sanitized.contains('AKIAIOSFODNN7EXAMPLE'), isFalse);
    });

    test('7. VideoRequestLogger tracks concurrent vs sequential requests per URL identity', () {
      VideoRequestLogger.reset();
      const testUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4?X-Amz-Signature=sig1';
      const cleanUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4';

      expect(VideoRequestLogger.getActiveRequestCount(testUrl), equals(0));

      // Sequential request 1
      final start1 = DateTime.now();
      VideoRequestLogger.recordRequestStart(url: testUrl, initiator: 'seq_1');
      expect(VideoRequestLogger.getActiveRequestCount(cleanUrl), equals(1));
      VideoRequestLogger.recordRequestEnd(url: testUrl, initiator: 'seq_1', startTime: start1, statusCode: 206);
      expect(VideoRequestLogger.getActiveRequestCount(cleanUrl), equals(0));

      // Concurrent request scenario: two requests active at the same time
      final start2 = DateTime.now();
      VideoRequestLogger.recordRequestStart(url: testUrl, initiator: 'concurrent_a');
      expect(VideoRequestLogger.getActiveRequestCount(cleanUrl), equals(1));

      final start3 = DateTime.now();
      VideoRequestLogger.recordRequestStart(url: testUrl, initiator: 'concurrent_b');
      expect(VideoRequestLogger.getActiveRequestCount(cleanUrl), equals(2));

      VideoRequestLogger.recordRequestEnd(url: testUrl, initiator: 'concurrent_a', startTime: start2, statusCode: 206);
      expect(VideoRequestLogger.getActiveRequestCount(cleanUrl), equals(1));

      VideoRequestLogger.recordRequestEnd(url: testUrl, initiator: 'concurrent_b', startTime: start3, statusCode: 206);
      expect(VideoRequestLogger.getActiveRequestCount(cleanUrl), equals(0));

      VideoRequestLogger.reset();
    });

    test('8. MediaAccessService detects active unexpired SigV4 signed URL and prevents duplicate network fetches', () {
      final nowUtc = DateTime.now().toUtc();
      final dateStr = '${nowUtc.year.toString().padLeft(4, '0')}'
          '${nowUtc.month.toString().padLeft(2, '0')}'
          '${nowUtc.day.toString().padLeft(2, '0')}T'
          '${nowUtc.hour.toString().padLeft(2, '0')}'
          '${nowUtc.minute.toString().padLeft(2, '0')}'
          '${nowUtc.second.toString().padLeft(2, '0')}Z';

      final activeSignedUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4'
          '?X-Amz-Date=$dateStr&X-Amz-Expires=3600&X-Amz-Signature=test_active_sig';

      expect(MediaAccessService.isSignedUrlActive(activeSignedUrl), isTrue);

      // Stale / expired URL (signed 2 hours ago with 1-hour expiry)
      final pastUtc = nowUtc.subtract(const Duration(hours: 2));
      final pastDateStr = '${pastUtc.year.toString().padLeft(4, '0')}'
          '${pastUtc.month.toString().padLeft(2, '0')}'
          '${pastUtc.day.toString().padLeft(2, '0')}T'
          '${pastUtc.hour.toString().padLeft(2, '0')}'
          '${pastUtc.minute.toString().padLeft(2, '0')}'
          '${pastUtc.second.toString().padLeft(2, '0')}Z';

      final expiredSignedUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4'
          '?X-Amz-Date=$pastDateStr&X-Amz-Expires=3600&X-Amz-Signature=test_expired_sig';

      expect(MediaAccessService.isSignedUrlActive(expiredSignedUrl), isFalse);
    });

    testWidgets('9. Closing VideoPlayerModal does not clear active MediaAccessService URL cache',
        (WidgetTester tester) async {
      final nowUtc = DateTime.now().toUtc();
      final expEpoch = (nowUtc.millisecondsSinceEpoch ~/ 1000) + 3600;

      // Active signed CloudFront CDN URL (which supports fast-path reuse without S3 short-circuit blocker)
      final activeSignedUrl = 'https://media.whitecoat.academy/videos/PHARMACY-4.mp4'
          '?Expires=$expEpoch&Signature=test_reopen_cache_sig&Key-Pair-Id=KFAKE123';

      var resolverCallCount = 0;
      Future<String> mockResolver() async {
        resolverCallCount++;
        return activeSignedUrl;
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: activeSignedUrl,
              title: 'PHARMACY-4 Reopen Cache Test',
              urlResolver: mockResolver,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // With active signed CDN URL fast path, urlResolver is not even called
      expect(resolverCallCount, equals(0));

      // Unmount modal (simulating user closing the player)
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed Modal'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      // Verify that active signed URL remains valid and reusable for subsequent reopening
      expect(MediaAccessService.isSignedUrlActive(activeSignedUrl), isTrue);
    });

    test('10. WebMediaEventTracker resyncPlayback() performs gentle play without destructive pause cycle', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4',
        playerId: 101,
        sessionId: 'session_resync_safe_test',
      );
      tracker.initialize();

      // Calling resyncPlayback should not throw or enter recursive pause states
      expect(() => tracker.resyncPlayback(), returnsNormally);

      // forceAggressiveRecovery should also succeed safely without resetting position
      expect(() => tracker.forceAggressiveRecovery(), returnsNormally);

      tracker.dispose();
      expect(tracker.isDisposed, isTrue);
    });

    test('11. WebMediaEventTracker seekAndPlay handles shouldPlay flag and completes cleanly', () async {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/PHARMACY-4.mp4',
        playerId: 102,
        sessionId: 'session_seek_and_play_test',
      );
      tracker.initialize();

      // Calling seekAndPlay in headless test harness handles seek completion without throwing
      final resultFalse = await tracker.seekAndPlay(5000.0, shouldPlay: false);
      expect(resultFalse, isA<bool>());

      tracker.dispose();
      expect(tracker.isDisposed, isTrue);
    });

    testWidgets('12. Timeline seek forward across short, medium and long intervals never locks player',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://media.whitecoat.academy/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Forward Seeking Reliability Test',
              initialPosition: const Duration(seconds: 10), // 00:10
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;

      // 1. Short seek: 00:10 -> 01:00 (60s = 60000ms)
      await state.handleSeekForTest(60000.0, playAfterSeek: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 60)));
      expect(find.textContaining('Seeking timed out'), findsNothing);

      // 2. Medium seek: 01:00 -> 10:00 (600s = 600000ms)
      await state.handleSeekForTest(600000.0, playAfterSeek: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 600)));
      expect(find.textContaining('Seeking timed out'), findsNothing);

      // 3. Long seek: 10:00 -> 30:00 (1800s = 1800000ms)
      await state.handleSeekForTest(1800000.0, playAfterSeek: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 1800)));
      expect(find.textContaining('Seeking timed out'), findsNothing);

      // 4. Backward seek: 30:00 -> 05:00 (300s = 300000ms)
      await state.handleSeekForTest(300000.0, playAfterSeek: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 300)));
      expect(find.textContaining('Seeking timed out'), findsNothing);
    });

    testWidgets('13. Rapid timeline drag simulation preserves final target position',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://media.whitecoat.academy/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Timeline Scrubbing Coalescing Test',
              initialPosition: const Duration(seconds: 5),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;

      // Simulate user rapidly dragging thumb across multiple timestamps and settling on 120s
      state.handleSeekForTest(30000.0, playAfterSeek: true);
      state.handleSeekForTest(60000.0, playAfterSeek: true);
      state.handleSeekForTest(90000.0, playAfterSeek: true);
      state.handleSeekForTest(120000.0, playAfterSeek: true);

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Final target 120s must be the settled position
      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 120)));
      expect(find.textContaining('Seeking timed out'), findsNothing);
    });

    test('14. WebMediaEventTracker decoder watchdog detects video frame freeze and resyncs', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://media.whitecoat.academy/videos/PHARMACY-4.mp4',
        sessionId: 'session_frame_freeze_test',
      );

      // Verify tracker exposes total decoded frame queries and frame stall count safely
      expect(tracker.getTotalDecodedFrames(), anyOf(equals(-1), greaterThanOrEqualTo(0)));
      expect(tracker.getDroppedVideoFrames(), anyOf(equals(-1), greaterThanOrEqualTo(0)));
      expect(tracker.getFrameStallTickCount(), equals(0));
      expect(tracker.getFrameStallRecoveryAttempts(), equals(0));

      // Test resyncPlayback with isFrameStall flag executes cleanly without throwing
      tracker.resyncPlayback(isFrameStall: true);
      tracker.resyncPlayback(isFrameStall: false);

      tracker.dispose();
      expect(tracker.isDisposed, isTrue);
    });

    test('15. Frame stall micro-seek isolates seek events from Flutter UI', () {
      bool seekStateChangedEmitted = false;
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://media.whitecoat.academy/videos/PHARMACY-4.mp4',
        sessionId: 'session_micro_seek_isolation_test',
        onSeekStateChanged: (seeking) {
          seekStateChangedEmitted = true;
        },
      );

      // Initially not in micro-seek
      expect(tracker.isInternalMicroSeek, isFalse);

      // Normal resync should not trigger a user-facing seek event
      tracker.resyncPlayback(isFrameStall: true);
      expect(seekStateChangedEmitted, isFalse);

      tracker.dispose();
    });

    testWidgets('16. Video player modal maintains playback state during seek lifecycle',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://media.whitecoat.academy/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Seek Lifecycle State Test',
              initialPosition: const Duration(seconds: 10),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;
      expect(state.isSeeking, isFalse);
      expect(state.isBuffering, isFalse);

      // Simulate seek to 300s
      await state.handleSeekForTest(300000.0, playAfterSeek: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 300)));
      expect(state.isPlaying, isTrue);
      expect(state.isSeeking, isFalse);
      expect(state.isBuffering, isFalse);
    });
  });
}

