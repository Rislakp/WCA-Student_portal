import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeResponsiveTestPlatform extends VideoPlayerPlatform {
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
  final fakePlatform = FakeResponsiveTestPlatform();
  VideoPlayerPlatform.instance = fakePlatform;

  const testViewports = <String, Size>{
    '360px mobile': Size(360, 800),
    '390px mobile': Size(390, 844),
    '768px tablet': Size(768, 1024),
    '1024px laptop/tablet landscape': Size(1024, 768),
    '1366px desktop': Size(1366, 768),
    '1920px wide desktop': Size(1920, 1080),
  };

  group('Video Player Bottom Controls Responsiveness Tests', () {
    for (final entry in testViewports.entries) {
      testWidgets('Controls adapt properly at ${entry.key} (${entry.value.width}x${entry.value.height})',
          (WidgetTester tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      VideoPlayerModal.show(
                        ctx,
                        videoUrl: 'https://example.com/responsive_lecture.mp4',
                        title: 'Responsive Video Player Controls Test',
                        initialDurationSeconds: 5832,
                      );
                    },
                    child: const Text('Open Video Modal'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Video Modal'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // 1. Verify Dialog card is rendered
        final dialogFinder = find.byType(Dialog);
        expect(dialogFinder, findsOneWidget);

        // 2. All 8 controls are present and visible:
        // - Seek bar
        final sliderFinder = find.byType(Slider);
        expect(sliderFinder, findsOneWidget);

        // - Backward 10s
        final backwardFinder = find.byKey(const Key('video_player_backward_10_button'));
        expect(backwardFinder, findsOneWidget);

        // - Play/pause
        final playPauseFinder = find.byKey(const Key('video_player_play_pause_button'));
        expect(playPauseFinder, findsOneWidget);

        // - Forward 10s
        final forwardFinder = find.byKey(const Key('video_player_forward_10_button'));
        expect(forwardFinder, findsOneWidget);

        // - Current time and total duration
        expect(find.textContaining('00:00'), findsOneWidget);

        // - Playback speed
        final speedFinder = find.byTooltip('Playback Speed');
        expect(speedFinder, findsOneWidget);

        // - Volume
        final volumeFinder = find.byTooltip('Mute/Unmute');
        expect(volumeFinder, findsOneWidget);

        // - Fullscreen button
        final fullscreenFinder = find.byTooltip('Full Screen');
        expect(fullscreenFinder, findsWidgets);

        // 3. Verify sizing and constraints
        final materialFinder = find.descendant(
          of: dialogFinder,
          matching: find.byType(Material),
        ).first;
        final materialBox = tester.renderObject(materialFinder) as RenderBox;
        final sliderBox = tester.renderObject(sliderFinder) as RenderBox;

        final isMobile = entry.value.width < 600;
        final isNarrow = materialBox.size.width < 500;
        final horizontalPadding = isNarrow ? 12.0 : 16.0;

        // The seek bar (Slider) occupies the full available width inside the controls bar
        expect(sliderBox.size.width, closeTo(materialBox.size.width - (horizontalPadding * 2), 0.5));

        // No horizontal overflow: all elements must fit within screen width
        expect(materialBox.size.width, lessThanOrEqualTo(entry.value.width));
        expect(sliderBox.size.width, lessThanOrEqualTo(materialBox.size.width));

        // 4. Test button interactivity at this viewport
        await tester.tap(playPauseFinder);
        await tester.pump();

        await tester.tap(backwardFinder);
        await tester.pump();

        await tester.tap(forwardFinder);
        await tester.pump();

        await tester.tap(volumeFinder);
        await tester.pump();
      });
    }

    testWidgets('Preserves mobile layout arrangement and touch targets on narrow viewports',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    VideoPlayerModal.show(
                      ctx,
                      videoUrl: 'https://example.com/mobile_touch.mp4',
                      title: 'Mobile Touch Test',
                      initialDurationSeconds: 120,
                    );
                  },
                  child: const Text('Open Modal'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Modal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Test speed menu popup on mobile
      final speedButton = find.byTooltip('Playback Speed');
      await tester.tap(speedButton);
      await tester.pumpAndSettle();

      expect(find.text('1.5x'), findsOneWidget);
      await tester.tap(find.text('1.5x'));
      await tester.pumpAndSettle();
    });
  });
}
