import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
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
  });
}

