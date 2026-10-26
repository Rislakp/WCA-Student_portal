import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeInvestigatePlatform extends VideoPlayerPlatform {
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
  final fakePlatform = FakeInvestigatePlatform();
  VideoPlayerPlatform.instance = fakePlatform;

  final viewports = <String, Size>{
    'Mobile 360x800': const Size(360, 800),
    'Mobile 390x844': const Size(390, 844),
    'Tablet Portrait 768x1024': const Size(768, 1024),
    'Tablet Landscape 1024x768': const Size(1024, 768),
    'Laptop 1366x768': const Size(1366, 768),
    'Desktop 1920x1080': const Size(1920, 1080),
    'Narrow Desktop 900x700': const Size(900, 700),
    'Small Window 550x650': const Size(550, 650),
    'Intermediate 650x800': const Size(650, 800),
  };

  for (final entry in viewports.entries) {
    testWidgets('Investigate dimensions for ${entry.key}', (tester) async {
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
                      videoUrl: 'https://example.com/lecture.mp4',
                      title: 'Investigation Lecture',
                      initialDurationSeconds: 5832,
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final materialFinder = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(Material),
      ).first;
      final materialBox = tester.renderObject(materialFinder) as RenderBox;

      final sliderFinder = find.byType(Slider);
      final sliderBox = tester.renderObject(sliderFinder) as RenderBox;

      // Find bottom controls container
      final forwardBtnFinder = find.byKey(const Key('video_player_forward_10_button'));
      final forwardBtnBox = tester.renderObject(forwardBtnFinder) as RenderBox;

      // Also check video surface
      final videoPlayerFinder = find.byType(AspectRatio);
      final videoPlayerBox = tester.renderObject(videoPlayerFinder) as RenderBox;

      debugPrint('=== VIEWPORT: ${entry.key} (${entry.value.width} x ${entry.value.height}) ===');
      debugPrint('Modal Card (Material) Size: ${materialBox.size.width} x ${materialBox.size.height}');
      debugPrint('Slider Size: ${sliderBox.size.width} x ${sliderBox.size.height}');
      debugPrint('Video Surface Size: ${videoPlayerBox.size.width} x ${videoPlayerBox.size.height}');
      debugPrint('ForwardBtn Offset: ${forwardBtnBox.localToGlobal(Offset.zero)}');
    });
  }
}
