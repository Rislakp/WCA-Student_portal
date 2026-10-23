import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeMobileVideoPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;

  @override
  Future<void> init() async {}

  @override
  Widget buildView(int textureId) => const SizedBox();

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
  Future<void> play(int textureId) async {}
  @override
  Future<void> pause(int textureId) async {}
  @override
  Future<void> seekTo(int textureId, Duration position) async {}
  @override
  Future<Duration> getPosition(int textureId) async => Duration.zero;

  @override
  Stream<VideoEvent> videoEventsFor(int textureId) {
    final controller = _eventControllers[textureId]!;
    scheduleMicrotask(() {
      if (!controller.isClosed) {
        controller.add(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: const Duration(hours: 1, minutes: 37, seconds: 12),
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
}

void main() {
  final fakePlatform = FakeMobileVideoPlatform();
  VideoPlayerPlatform.instance = fakePlatform;

  group('Mobile Video Player Bottom Controls Responsiveness Tests', () {
    for (final width in [320.0, 360.0, 390.0, 430.0]) {
      testWidgets('renders cleanly without overflow at width $width',
          (WidgetTester tester) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: VideoPlayerModal(
                videoUrl: 'https://example.com/lecture.mp4',
                title: 'Mobile Video Responsiveness Lecture',
                initialDurationSeconds: 5832,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(Slider), findsOneWidget);
        expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);
        expect(find.byKey(const Key('video_player_backward_10_button')), findsOneWidget);
        expect(find.byKey(const Key('video_player_forward_10_button')), findsOneWidget);
        expect(find.byTooltip('Playback Speed'), findsOneWidget);
        expect(find.byTooltip('Mute/Unmute'), findsOneWidget);
        expect(find.byTooltip('Full Screen'), findsWidgets);
      });
    }

    testWidgets('mobile controls are interactive and functional at width 360',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360.0, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/lecture.mp4',
              title: 'Mobile Interaction Test',
              initialDurationSeconds: 120,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Test play/pause toggle
      final playPauseButton = find.byKey(const Key('video_player_play_pause_button'));
      expect(playPauseButton, findsOneWidget);
      await tester.tap(playPauseButton);
      await tester.pump();

      // Test backward 10
      final backwardButton = find.byKey(const Key('video_player_backward_10_button'));
      expect(backwardButton, findsOneWidget);
      await tester.tap(backwardButton);
      await tester.pump();

      // Test forward 10
      final forwardButton = find.byKey(const Key('video_player_forward_10_button'));
      expect(forwardButton, findsOneWidget);
      await tester.tap(forwardButton);
      await tester.pump();

      // Test mute/unmute
      final muteButton = find.byTooltip('Mute/Unmute');
      expect(muteButton, findsOneWidget);
      await tester.tap(muteButton);
      await tester.pump();

      // Test playback speed menu
      final speedButton = find.byTooltip('Playback Speed');
      expect(speedButton, findsOneWidget);
      await tester.tap(speedButton);
      await tester.pumpAndSettle();

      // Expect speed options to be shown
      expect(find.text('1.5x'), findsOneWidget);
      await tester.tap(find.text('1.5x'));
      await tester.pumpAndSettle();
    });

    testWidgets('desktop/tablet layout renders cleanly at width 800',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800.0, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/lecture.mp4',
              title: 'Desktop Layout Test',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(Slider), findsOneWidget);
      expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_backward_10_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_forward_10_button')), findsOneWidget);
      expect(find.byTooltip('Playback Speed'), findsOneWidget);
      expect(find.byTooltip('Mute/Unmute'), findsOneWidget);
      expect(find.byTooltip('Full Screen'), findsWidgets);
    });
  });
}
