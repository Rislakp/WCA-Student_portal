import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';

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
  TestWidgetsFlutterBinding.ensureInitialized();
  final fakePlatform = FakeMobileVideoPlatform();
  VideoPlayerPlatform.instance = fakePlatform;

  group('iOS Safari Video Player Landscape & Fullscreen Regression Tests', () {
    testWidgets('1. Phone portrait viewport (390 x 844) opens in windowed mode with non-zero padding',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/lecture_ios.mp4',
              title: 'Organon Lecture iOS',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final dialogFinder = find.byType(Dialog);
      expect(dialogFinder, findsOneWidget);
      final dialog = tester.widget<Dialog>(dialogFinder);
      expect(dialog.insetPadding, isNot(EdgeInsets.zero));
      expect(find.byKey(const Key('video_player_fullscreen_button')), findsOneWidget);
    });

    testWidgets('2. Tapping fullscreen on mobile phone in portrait displays the non-intrusive rotation hint banner',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/lecture_ios.mp4',
              title: 'Organon Lecture iOS',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap fullscreen button
      final fsBtn = find.byKey(const Key('video_player_fullscreen_button')).first;
      await tester.tap(fsBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // In fullscreen: zero insetPadding
      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(dialog.insetPadding, EdgeInsets.zero);

      // Rotation hint banner should be shown to guide the user to rotate the device
      expect(find.byKey(const Key('ios_rotation_hint_banner')), findsOneWidget);
      expect(find.text('Rotate device for landscape fullscreen view'), findsOneWidget);
    });

    testWidgets('3. Rotating device to landscape (844 x 390) automatically hides the rotation hint banner',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/lecture_ios.mp4',
              title: 'Organon Lecture iOS',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Enter fullscreen in portrait
      final fsBtn = find.byKey(const Key('video_player_fullscreen_button')).first;
      await tester.tap(fsBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('ios_rotation_hint_banner')), findsOneWidget);

      // Rotate device to landscape (844 x 390)
      tester.view.physicalSize = const Size(844, 390);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Hint banner should now be hidden upon device rotation to landscape
      expect(find.byKey(const Key('ios_rotation_hint_banner')), findsNothing);
      // Dialog remains edge-to-edge
      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(dialog.insetPadding, EdgeInsets.zero);
    });

    testWidgets('4. Exiting fullscreen restores windowed mode and original portrait layout',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/lecture_ios.mp4',
              title: 'Organon Lecture iOS',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Enter fullscreen
      await tester.tap(find.byKey(const Key('video_player_fullscreen_button')).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<Dialog>(find.byType(Dialog)).insetPadding, EdgeInsets.zero);

      // Exit fullscreen (using exit fullscreen button)
      await tester.tap(find.byKey(const Key('video_player_fullscreen_button')).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Windowed mode restored with non-zero padding
      final restoredDialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(restoredDialog.insetPadding, isNot(EdgeInsets.zero));
    });

    testWidgets('5. Controls bar layout adapts responsively between narrow portrait and wide landscape',
        (WidgetTester tester) async {
      // In narrow portrait (390px): controls bar uses compact multi-row layout
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/lecture_ios.mp4',
              title: 'Organon Lecture iOS',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('video_player_backward_10_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_forward_10_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_fullscreen_button')), findsOneWidget);

      // Rotate to landscape (844 x 390) and enter fullscreen
      tester.view.physicalSize = const Size(844, 390);
      await tester.tap(find.byKey(const Key('video_player_fullscreen_button')).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify all controls remain accessible and responsive without overflow
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('video_player_fullscreen_button')), findsWidgets);
    });

    test('6. WebMediaEventTracker exposes webkit fullscreen methods safely on non-web environments', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/test.mp4',
        knownDuration: const Duration(minutes: 45),
        onWebkitFullscreenBegin: () {},
        onWebkitFullscreenEnd: () {},
      );

      // On non-web/test platforms, calls return false without throwing
      expect(tracker.enterWebkitFullscreen(), isFalse);
      expect(tracker.exitWebkitFullscreen(), isFalse);
      expect(tracker.supportsWebkitFullscreen(), isFalse);

      tracker.dispose();
    });
  });
}
