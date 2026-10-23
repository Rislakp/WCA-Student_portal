import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeFullscreenVideoPlatform extends VideoPlayerPlatform {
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
            duration: const Duration(minutes: 45),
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
  final fakePlatform = FakeFullscreenVideoPlatform();
  VideoPlayerPlatform.instance = fakePlatform;

  group('Cross-Platform Video Player Fullscreen Tests', () {
    testWidgets('1. Mobile Phone (iPhone 390x844): Fullscreen expands to full display and toggles cleanly',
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
              videoUrl: 'https://example.com/lecture.mp4',
              title: 'Clinical Case 1',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Initial windowed state
      final initialDialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(initialDialog.insetPadding, isNot(EdgeInsets.zero));
      expect(find.byIcon(Icons.fullscreen_rounded), findsWidgets);

      // Enter fullscreen via bottom controls or top bar
      final fullscreenBtn = find.byTooltip('Full Screen').first;
      await tester.tap(fullscreenBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Fullscreen state
      final fullDialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(fullDialog.insetPadding, EdgeInsets.zero);
      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsWidgets);

      // Exit fullscreen via exit button
      final exitBtn = find.byTooltip('Exit Full Screen').first;
      await tester.tap(exitBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Restored windowed state
      final restoredDialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(restoredDialog.insetPadding, isNot(EdgeInsets.zero));
      expect(find.byIcon(Icons.fullscreen_rounded), findsWidgets);
    });

    testWidgets('2. Tablet Portrait (iPad 768x1024): Fullscreen uses full screen area without fixed-width clipping',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(768, 1024);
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
              title: 'iPad Portrait Lecture',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byTooltip('Full Screen').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final fullDialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(fullDialog.insetPadding, EdgeInsets.zero);
      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsWidgets);
    });

    testWidgets('3. Tablet Landscape (iPad 1024x768): Fullscreen uses full landscape display',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1024, 768);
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
              title: 'iPad Landscape Lecture',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byTooltip('Full Screen').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final fullDialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(fullDialog.insetPadding, EdgeInsets.zero);
      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsWidgets);
    });

    testWidgets('4. Desktop (1440x900): Escape key reliably exits fullscreen',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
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
              title: 'Desktop Lecture',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Enter fullscreen
      await tester.tap(find.byTooltip('Full Screen').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.widget<Dialog>(find.byType(Dialog)).insetPadding, EdgeInsets.zero);
      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsWidgets);

      // Press Escape key
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Should be back to windowed mode
      expect(tester.widget<Dialog>(find.byType(Dialog)).insetPadding, isNot(EdgeInsets.zero));
      expect(find.byIcon(Icons.fullscreen_rounded), findsWidgets);
    });

    testWidgets('5. PopScope: Back navigation in fullscreen exits fullscreen without closing modal',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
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
              title: 'PopScope Test',
              initialDurationSeconds: 120,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Enter fullscreen
      await tester.tap(find.byTooltip('Full Screen').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsWidgets);

      // Simulate back invocation on PopScope
      final popScopeFinder =
          find.byWidgetPredicate((widget) => widget is PopScope);
      expect(popScopeFinder, findsOneWidget);
      final popScope = tester.widget(popScopeFinder) as PopScope;
      expect(popScope.canPop, isFalse);

      // Invoke pop callback
      popScope.onPopInvokedWithResult?.call(false, null);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Modal is still open, but restored to windowed
      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(find.byIcon(Icons.fullscreen_rounded), findsWidgets);
    });
  });
}
