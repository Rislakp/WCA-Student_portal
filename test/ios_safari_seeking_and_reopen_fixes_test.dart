import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';

class FakeSeekingFixPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration simulatedDuration = const Duration(seconds: 300);
  int playCount = 0;
  int pauseCount = 0;
  int seekCount = 0;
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
            size: const Size(1920, 1080),
          ),
        );
      }
    });
    return controller.stream;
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
}

void main() {
  late FakeSeekingFixPlatform fakePlatform;

  setUp(() {
    fakePlatform = FakeSeekingFixPlatform();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  group('WebMediaEventTracker Seeking & Readiness Fix Tests', () {
    test('WebMediaEventTracker.readyState getter returns 0 on unattached element without throwing', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://cdn.whitecoat.academy/videos/test_safari.mp4',
        playerId: 101,
        sessionId: 'test_ready_state_session',
      );
      tracker.initialize();

      expect(tracker.readyState, equals(0));
      tracker.dispose();
      expect(tracker.isDisposed, isTrue);
    });

    test('WebMediaEventTracker.clampToSeekable handles NaN, negative, and bounded ranges correctly', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://cdn.whitecoat.academy/videos/test_safari.mp4',
        playerId: 102,
        sessionId: 'test_clamp_session',
      );
      tracker.initialize();

      expect(tracker.clampToSeekable(double.nan), equals(0.0));
      expect(tracker.clampToSeekable(-15.0), equals(0.0));
      expect(tracker.clampToSeekable(120.0), equals(120.0));

      tracker.dispose();
    });
  });

  group('VideoPlayerModal Seeking & Reopening Fix Tests', () {
    testWidgets('Rapid successive skip clicks accumulate target cleanly', (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 300);
      fakePlatform.currentPosition = const Duration(seconds: 50);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Rapid Skip Test',
              initialDurationSeconds: 300,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Current position is 50s.
      fakePlatform.currentPosition = const Duration(seconds: 50);

      // Perform two rapid forward 10s taps in succession
      final forwardFinder = find.byKey(const Key('video_player_forward_10_button'));
      expect(forwardFinder, findsOneWidget);

      await tester.tap(forwardFinder);
      // Tap again without waiting for completion of first seek
      await tester.tap(forwardFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // With pending skip target accumulation, target should reach at least 70s (50 + 10 + 10)
      expect(fakePlatform.seekHistory.isNotEmpty, isTrue);
      expect(fakePlatform.seekHistory.last.inSeconds, equals(70));
    });

    testWidgets('Reopening video modal with saved progress restores position smoothly', (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 300);
      fakePlatform.currentPosition = Duration.zero;

      // Reopening video where user previously stopped at 125 seconds
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Resume Test',
              initialDurationSeconds: 300,
              initialPosition: const Duration(seconds: 125), // 125s saved resume point
            ),
          ),
        ),
      );
      await tester.pump();
      // Allow controller initialization postFrameCallback and resume seek to fire
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Resume position of 125s should be requested
      expect(fakePlatform.seekHistory, contains(const Duration(seconds: 125)));
    });

    testWidgets('Backward seeking at beginning clamps safely to 0s', (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 300);
      fakePlatform.currentPosition = const Duration(seconds: 5);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/videos/PHARMACY-4.mp4',
              title: 'PHARMACY-4 Backward Clamping Test',
              initialDurationSeconds: 300,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      fakePlatform.currentPosition = const Duration(seconds: 5);

      final backwardFinder = find.byKey(const Key('video_player_backward_10_button'));
      expect(backwardFinder, findsOneWidget);

      await tester.tap(backwardFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 5s - 10s should clamp to 0s
      expect(fakePlatform.seekHistory.last, equals(Duration.zero));
    });
  });
}

