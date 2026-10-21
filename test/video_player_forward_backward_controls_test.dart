import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeForwardBackwardPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration? lastSeekTarget;
  Duration simulatedDuration = const Duration(seconds: 120);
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
  late FakeForwardBackwardPlatform fakePlatform;

  setUp(() {
    fakePlatform = FakeForwardBackwardPlatform();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  Widget buildPlayer({
    required String videoUrl,
    required String title,
    int? initialDurationSeconds,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: VideoPlayerModal(
          videoUrl: videoUrl,
          title: title,
          initialDurationSeconds: initialDurationSeconds,
        ),
      ),
    );
  }

  group('Forward & Backward Controls - UI and Functional Tests', () {
    testWidgets('1. Renders backward 10s and forward 10s control buttons in controls bar',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_lecture.mp4',
          title: 'Organon Chapter 1',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Check backward 10 button
      final backwardFinder = find.byKey(const Key('video_player_backward_10_button'));
      expect(backwardFinder, findsOneWidget);
      expect(find.byIcon(Icons.replay_10_rounded), findsOneWidget);
      expect(find.byTooltip('Backward 10 seconds'), findsOneWidget);

      // Check forward 10 button
      final forwardFinder = find.byKey(const Key('video_player_forward_10_button'));
      expect(forwardFinder, findsOneWidget);
      expect(find.byIcon(Icons.forward_10_rounded), findsOneWidget);
      expect(find.byTooltip('Forward 10 seconds'), findsOneWidget);
    });

    testWidgets('2. Backward 10 seconds moves position backward by 10 seconds from normal playback position',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 40);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_lecture.mp4',
          title: 'Organon Chapter 1',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate player being at 40s
      fakePlatform.currentPosition = const Duration(seconds: 40);

      // Tap backward 10s button
      await tester.tap(find.byKey(const Key('video_player_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, 30);
    });

    testWidgets('3. Backward seeking near zero never produces a negative position (clamps to Duration.zero)',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 4);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_lecture.mp4',
          title: 'Organon Chapter 1',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate playback at 4s
      fakePlatform.currentPosition = const Duration(seconds: 4);

      // Tap backward 10s button (4s - 10s = -6s, must clamp to 0)
      await tester.tap(find.byKey(const Key('video_player_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!, Duration.zero);
      expect(fakePlatform.lastSeekTarget!.isNegative, isFalse);
    });

    testWidgets('4. Forward 10 seconds moves position forward by 10 seconds correctly',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 25);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_lecture.mp4',
          title: 'Organon Chapter 1',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate playback at 25s
      fakePlatform.currentPosition = const Duration(seconds: 25);

      // Tap forward 10s button
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, 35);
    });

    testWidgets('5. Forward seeking stops at valid video duration without overshooting',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 115);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_lecture.mp4',
          title: 'Organon Chapter 1',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Position is 115s of 120s video
      fakePlatform.currentPosition = const Duration(seconds: 115);

      // Tap forward 10s button (115 + 10 = 125s, clamped to 120s)
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, 120);
    });

    testWidgets('6. Unknown WebM duration is handled safely without crashing or negative position',
        (WidgetTester tester) async {
      // Simulate unknown / Duration.zero duration
      fakePlatform.simulatedDuration = Duration.zero;
      fakePlatform.currentPosition = Duration.zero;
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/stream_lecture.webm',
          title: 'WebM Unindexed Stream',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap forward button when duration is unknown/zero - should safely not crash
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Tap backward button when duration is unknown/zero - should safely clamp to 0
      await tester.tap(find.byKey(const Key('video_player_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      if (fakePlatform.lastSeekTarget != null) {
        expect(fakePlatform.lastSeekTarget!.isNegative, isFalse);
      }
    });

    testWidgets('7. MP4 seeking continues to work with both buttons and seekbar',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 200);
      fakePlatform.currentPosition = const Duration(seconds: 50);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/lesson_video.mp4',
          title: 'Clinical Case 1',
          initialDurationSeconds: 200,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      fakePlatform.currentPosition = const Duration(seconds: 50);

      // Forward on MP4
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 60);

      // Backward on MP4
      await tester.tap(find.byKey(const Key('video_player_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 50);
    });

    testWidgets('8. WebM seeking works with forward and backward buttons',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 150);
      fakePlatform.currentPosition = const Duration(seconds: 70);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/recorded_lesson.webm',
          title: 'Pharmacy WebM Class',
          initialDurationSeconds: 150,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      fakePlatform.currentPosition = const Duration(seconds: 70);

      // Forward on WebM
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 80);

      // Backward on WebM
      await tester.tap(find.byKey(const Key('video_player_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 70);
    });

    testWidgets('9. Seeking while paused keeps the video paused at the new position',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_video.mp4',
          title: 'Materia Medica High-Yield',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Advance position to 30s and pause
      fakePlatform.currentPosition = const Duration(seconds: 30);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byTooltip('Play'), findsOneWidget);
      expect(fakePlatform.isPlaying, isFalse);

      // 2. Seek forward while paused
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Confirm video remains paused and target updated (30 + 10 = 40)
      expect(fakePlatform.lastSeekTarget!.inSeconds, 40);
      expect(find.byTooltip('Play'), findsOneWidget);
      expect(fakePlatform.isPlaying, isFalse);

      // 3. Seek backward while paused
      await tester.tap(find.byKey(const Key('video_player_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.lastSeekTarget!.inSeconds, 30);
      expect(find.byTooltip('Play'), findsOneWidget);
      expect(fakePlatform.isPlaying, isFalse);
    });

    testWidgets('10. Resume after seeking continues from the correct position',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_video.mp4',
          title: 'Materia Medica High-Yield',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Advance position to 20s and pause
      fakePlatform.currentPosition = const Duration(seconds: 20);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 2. Seek forward to 30s
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 30);

      // 3. Resume by tapping Play
      final initialPlayCount = fakePlatform.playCount;
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.playCount, greaterThan(initialPlayCount));
      expect(find.byTooltip('Pause'), findsOneWidget);
    });

    testWidgets('11. Rapid repeated button presses advance sequentially without conflict',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 10);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_video.mp4',
          title: 'Quick Skip Test',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      fakePlatform.currentPosition = const Duration(seconds: 10);

      // Rapidly tap forward button 3 times
      final forwardFinder = find.byKey(const Key('video_player_forward_10_button'));
      await tester.tap(forwardFinder);
      await tester.pump(const Duration(milliseconds: 10));
      await tester.tap(forwardFinder);
      await tester.pump(const Duration(milliseconds: 10));
      await tester.tap(forwardFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 10 + 10 + 10 + 10 = 40 seconds
      expect(fakePlatform.lastSeekTarget!.inSeconds, 40);
    });

    testWidgets('12. Keyboard arrowLeft and arrowRight trigger backward and forward seeking',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 50);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_video.mp4',
          title: 'Keyboard Nav Test',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      fakePlatform.currentPosition = const Duration(seconds: 50);

      // ArrowRight -> Forward 10s (50 -> 60)
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 60);

      // ArrowLeft -> Backward 10s (60 -> 50)
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 50);
    });

    testWidgets('13. YouTube-style center controls appear upon interaction and fade out after inactivity',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 30);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_video.mp4',
          title: 'Center Controls Inactivity Test',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Initially center controls are not built
      expect(find.byKey(const Key('center_backward_10_button')), findsNothing);
      expect(find.byKey(const Key('center_play_pause_button')), findsNothing);
      expect(find.byKey(const Key('center_forward_10_button')), findsNothing);

      // Simulate mouse hover / tap on video surface
      await tester.tap(find.byType(VideoPlayer).first, warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Now center controls are visible
      expect(find.byKey(const Key('center_backward_10_button')), findsOneWidget);
      expect(find.byKey(const Key('center_play_pause_button')), findsOneWidget);
      expect(find.byKey(const Key('center_forward_10_button')), findsOneWidget);

      // Advance past inactivity period (1800ms) and settle fade-out animation
      await tester.pump(const Duration(milliseconds: 1900));
      await tester.pumpAndSettle();

      // Center controls fade out and are removed from tree
      expect(find.byKey(const Key('center_backward_10_button')), findsNothing);
      expect(find.byKey(const Key('center_play_pause_button')), findsNothing);
      expect(find.byKey(const Key('center_forward_10_button')), findsNothing);
    });

    testWidgets('14. Center backward 10s and forward 10s controls seek accurately',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      fakePlatform.currentPosition = const Duration(seconds: 40);
      await tester.pumpWidget(
        buildPlayer(
          videoUrl: 'https://example.com/test_video.mp4',
          title: 'Center Seek Test',
          initialDurationSeconds: 120,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap to reveal center controls
      await tester.tap(find.byType(VideoPlayer).first, warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap center forward 10s
      fakePlatform.currentPosition = const Duration(seconds: 40);
      await tester.tap(find.byKey(const Key('center_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 50);

      // Tap center backward 10s
      fakePlatform.currentPosition = const Duration(seconds: 50);
      await tester.tap(find.byKey(const Key('center_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.lastSeekTarget!.inSeconds, 40);
    });
  });
}
