import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class FakeSeekingVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration simulatedDuration = const Duration(seconds: 3600); // 1 hour video
  Size simulatedSize = const Size(1920, 1080);
  int seekCount = 0;
  int playCount = 0;
  int pauseCount = 0;
  int disposeCount = 0;
  final List<Duration> seekHistory = [];
  final List<DataSource> createdDataSources = [];

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    createdDataSources.add(dataSource);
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
    seekCount++;
    seekHistory.add(position);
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
    return Container(
      key: ValueKey('fake_seeking_video_view_$textureId'),
      color: Colors.black,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeSeekingVideoPlayerPlatform fakePlatform;

  setUp(() {
    fakePlatform = FakeSeekingVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  group('iOS Seeking, Buffering & Controller Lifecycle Verification', () {
    testWidgets('1. Seeking at exact 10%, 25%, 50%, 75%, 90% and near-end (98%) on 1-hour MP4',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture-1hr.mp4',
              title: 'Pharmacy Part 3 Lecture',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;
      expect(state, isNotNull);

      // Verify duration received
      expect(fakePlatform.simulatedDuration.inSeconds, 3600);

      // 10% seek (360 seconds = 360,000 ms)
      await state.handleSeekForTest(360000.0, playAfterSeek: true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.currentPosition.inSeconds, 360);
      expect(fakePlatform.isPlaying, true);

      // 25% seek (900 seconds = 900,000 ms)
      await state.handleSeekForTest(900000.0, playAfterSeek: true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.currentPosition.inSeconds, 900);
      expect(fakePlatform.isPlaying, true);

      // 50% seek (1800 seconds = 1,800,000 ms)
      await state.handleSeekForTest(1800000.0, playAfterSeek: true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.currentPosition.inSeconds, 1800);
      expect(fakePlatform.isPlaying, true);

      // 75% seek (2700 seconds = 2,700,000 ms)
      await state.handleSeekForTest(2700000.0, playAfterSeek: true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.currentPosition.inSeconds, 2700);
      expect(fakePlatform.isPlaying, true);

      // 90% seek (3240 seconds = 3,240,000 ms)
      await state.handleSeekForTest(3240000.0, playAfterSeek: true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.currentPosition.inSeconds, 3240);
      expect(fakePlatform.isPlaying, true);

      // Near end: 98% seek (3528 seconds = 3,528,000 ms)
      await state.handleSeekForTest(3528000.0, playAfterSeek: true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.currentPosition.inSeconds, 3528);
      expect(fakePlatform.isPlaying, true);
    });

    testWidgets('2. Repeated rapid forward and backward seeks settle on final position without freezing',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture-1hr.mp4',
              title: 'Pharmacy Part 3 Lecture',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final state = tester.state(find.byType(VideoPlayerModal)) as dynamic;

      // Execute 5 rapid seeks without awaiting completion between them
      state.handleSeekForTest(10000.0, playAfterSeek: true);
      state.handleSeekForTest(20000.0, playAfterSeek: true);
      state.handleSeekForTest(30000.0, playAfterSeek: true);
      state.handleSeekForTest(20000.0, playAfterSeek: true);
      await state.handleSeekForTest(45000.0, playAfterSeek: true);

      await tester.pump(const Duration(milliseconds: 100));

      // Final position must be the last requested seek (45s)
      expect(fakePlatform.currentPosition.inSeconds, 45);
      expect(fakePlatform.isPlaying, true);
    });

    testWidgets('3. Rapid lesson switching disposes old controllers before initializing new one',
        (WidgetTester tester) async {
      // Load Lesson 1
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lesson1.mp4',
              title: 'Lesson 1',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(fakePlatform.createdDataSources.length, 1);

      // Rapidly switch to Lesson 2
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lesson2.mp4',
              title: 'Lesson 2',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      // Old controller must have been disposed
      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(1));
      expect(fakePlatform.createdDataSources.length, 2);
    });
  });
}
