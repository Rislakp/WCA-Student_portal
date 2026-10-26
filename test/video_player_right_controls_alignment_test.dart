import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeAlignmentPlatform extends VideoPlayerPlatform {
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
            duration: const Duration(hours: 1, minutes: 20),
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
  final fakePlatform = FakeAlignmentPlatform();
  VideoPlayerPlatform.instance = fakePlatform;

  final viewports = <String, Size>{
    'Mobile 360': const Size(360, 800),
    'Mobile 390': const Size(390, 844),
    'Tablet Portrait 768': const Size(768, 1024),
    'Laptop/Tablet Landscape 1024': const Size(1024, 768),
    'Laptop 1366': const Size(1366, 768),
    'Desktop 1920': const Size(1920, 1080),
  };

  for (final entry in viewports.entries) {
    testWidgets('Verify right controls alignment at ${entry.key}', (tester) async {
      tester.view.physicalSize = entry.value;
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
              title: 'Alignment Test',
              initialDurationSeconds: 4800,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final speedFinder = find.byTooltip('Playback Speed');
      final volumeFinder = find.byTooltip('Mute/Unmute');
      final fullscreenFinder = find.byKey(const Key('video_player_fullscreen_button'));

      expect(speedFinder, findsOneWidget);
      expect(volumeFinder, findsOneWidget);
      expect(fullscreenFinder, findsOneWidget);

      final speedBox = tester.renderObject(speedFinder) as RenderBox;
      final volumeBox = tester.renderObject(volumeFinder) as RenderBox;
      final fsBox = tester.renderObject(fullscreenFinder) as RenderBox;

      final speedOffset = speedBox.localToGlobal(Offset.zero);
      final volumeOffset = volumeBox.localToGlobal(Offset.zero);
      final fsOffset = fsBox.localToGlobal(Offset.zero);

      // Verify speed is to the left of volume, and volume is to the left of fullscreen
      expect(speedOffset.dx, lessThan(volumeOffset.dx));
      expect(volumeOffset.dx, lessThan(fsOffset.dx));

      // Check center alignment (centers should align vertically within tolerance)
      final speedCenterY = speedOffset.dy + speedBox.size.height / 2;
      final volumeCenterY = volumeOffset.dy + volumeBox.size.height / 2;
      final fsCenterY = fsOffset.dy + fsBox.size.height / 2;

      expect((volumeCenterY - fsCenterY).abs(), lessThanOrEqualTo(1.0));
      expect((speedCenterY - volumeCenterY).abs(), lessThanOrEqualTo(4.0));

      // Verify no overflow occurred
      expect(tester.takeException(), isNull);
    });
  }
}
