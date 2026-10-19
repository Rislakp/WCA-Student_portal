import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration? lastSeekTarget;
  int seekCount = 0;
  int playCount = 0;
  int pauseCount = 0;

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
    lastSeekTarget = position;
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
            duration: const Duration(seconds: 100),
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
  late FakeVideoPlayerPlatform fakePlatform;

  setUp(() {
    fakePlatform = FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  group('VideoPlayerModal - Video Playback Resume Position Tests', () {
    testWidgets('1. Initializes and starts playback normally',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/test_video.mp4',
              title: 'Organon Lecture 1',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Organon Lecture 1'), findsOneWidget);
      expect(fakePlatform.playCount, 1);
      expect(find.byTooltip('Pause'), findsOneWidget);
    });

    testWidgets(
        '2. Pausing preserves position, and resuming continues from exact paused position',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/test_video.mp4',
              title: 'Materia Medica Video',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate video playing to 15 seconds: advance timer so controller updates its position
      fakePlatform.currentPosition = const Duration(seconds: 15);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      // Click pause
      final pauseCountBefore = fakePlatform.pauseCount;
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.pauseCount, pauseCountBefore + 1);
      expect(find.byTooltip('Play'), findsOneWidget);

      // Simulate browser media element unexpectedly resetting position to 0 while paused
      fakePlatform.currentPosition = Duration.zero;
      await tester.pump(const Duration(milliseconds: 50));

      // Click resume (Play)
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Verify that playback resumed from 15 seconds (not 0:00)
      expect(fakePlatform.lastSeekTarget, const Duration(seconds: 15));
      expect(fakePlatform.playCount, 2);
    });

    testWidgets(
        '3. Pausing and resuming multiple times preserves position across every pause',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/test_video.mp4',
              title: 'Pharmacy Notes Part 1',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Cycle 1: Play to 10s, pause, resume
      fakePlatform.currentPosition = const Duration(seconds: 10);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      fakePlatform.currentPosition = Duration.zero; // Browser reset simulation
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget, const Duration(seconds: 10));

      // Cycle 2: Play to 25s, pause, resume
      fakePlatform.currentPosition = const Duration(seconds: 25);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      fakePlatform.currentPosition = Duration.zero; // Browser reset simulation
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget, const Duration(seconds: 25));

      // Cycle 3: Play to 50s, pause, resume
      fakePlatform.currentPosition = const Duration(seconds: 50);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      fakePlatform.currentPosition = Duration.zero; // Browser reset simulation
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget, const Duration(seconds: 50));
    });

    testWidgets('4. Seeking while paused updates the resume position',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/test_video.mp4',
              title: 'Repertory Lecture',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Pause at 10 seconds
      fakePlatform.currentPosition = const Duration(seconds: 10);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // User scrubs on the progress bar to 45% (45 seconds)
      final progressFinder = find.byType(VideoProgressIndicator);
      expect(progressFinder, findsOneWidget);
      final progressRect = tester.getRect(progressFinder);
      await tester.tapAt(Offset(
        progressRect.left + progressRect.width * 0.45,
        progressRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Resume playback
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Must continue from near 45 seconds (44 to 46 seconds due to pixel rounding)
      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(45, 1));
    });

    testWidgets('5. Video completion enables Replay starting from 0:00',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/test_video.mp4',
              title: 'Practice of Medicine',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate reaching the end of the video (100 seconds)
      fakePlatform.currentPosition = const Duration(seconds: 100);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      // Tooltip changes to Replay
      expect(find.byTooltip('Replay'), findsOneWidget);

      // Tap Replay
      await tester.tap(find.byTooltip('Replay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Must seek to 0:00 and play
      expect(fakePlatform.lastSeekTarget, Duration.zero);
    });

    testWidgets(
        '6. Closing modal disposes cleanly and reports preserved position',
        (WidgetTester tester) async {
      double? finalPosition;
      double? finalDuration;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  VideoPlayerModal.show(
                    ctx,
                    videoUrl: 'https://example.com/test_video.mp4',
                    title: 'Pediatrics Clinical Case',
                    onProgress: (pos, dur) {
                      finalPosition = pos;
                      finalDuration = dur;
                    },
                  );
                },
                child: const Text('Open Video'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Open Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Play to 40 seconds then pause
      fakePlatform.currentPosition = const Duration(seconds: 40);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Dismiss dialog
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify onProgress received 40 seconds (not 0)
      expect(finalPosition, 40.0);
      expect(finalDuration, 100.0);
      expect(find.text('Pediatrics Clinical Case'), findsNothing);
    });
  });
}
