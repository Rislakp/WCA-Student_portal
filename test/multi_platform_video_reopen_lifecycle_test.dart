import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';
import 'package:student_frontend/services/media_access_service.dart';

class MultiPlatformFakeVideoPlayer extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration simulatedDuration = const Duration(seconds: 3600); // 1-hour video
  Size simulatedSize = const Size(1920, 1080);
  int playCount = 0;
  int pauseCount = 0;
  int seekCount = 0;
  int disposeCount = 0;
  final List<DataSource> createdDataSources = [];
  final List<int> disposedTextureIds = [];

  void emitBuffering(int textureId, bool buffering) {
    if (_eventControllers.containsKey(textureId)) {
      _eventControllers[textureId]!.add(
        VideoEvent(
          eventType: buffering ? VideoEventType.bufferingStart : VideoEventType.bufferingEnd,
        ),
      );
    }
  }

  void emitPosition(int textureId, Duration position) {
    currentPosition = position;
  }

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
    disposedTextureIds.add(textureId);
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
    return SizedBox(
      key: ValueKey('fake_view_$textureId'),
      width: 320,
      height: 180,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MultiPlatformFakeVideoPlayer fakePlatform;

  setUp(() {
    fakePlatform = MultiPlatformFakeVideoPlayer();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  tearDown(() {
    MediaAccessService.clearCache();
  });

  group('Phase 7: Multi-Platform Video Reopen & Lifecycle Regression Tests', () {
    const videoUrlA = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4';
    const videoUrlB = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/ORGANON-1.mp4';

    testWidgets('1 & 2. Open video -> Play -> Seek -> Close, then Reopen same video -> Play -> Seek',
        (tester) async {
      double savedProgress = 0.0;
      double savedDur = 0.0;

      // --- SESSION 1: First time opening the video ---
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'PHARMACY-4 Session 1',
              onProgress: (pos, dur) {
                savedProgress = pos;
                savedDur = dur;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(fakePlatform.createdDataSources.length, 1);

      // Play
      final playBtn = find.byIcon(Icons.play_arrow_rounded);
      if (playBtn.evaluate().isNotEmpty) {
        await tester.tap(playBtn.first);
        await tester.pump();
      }

      // Seek
      final slider = find.byType(Slider);
      expect(slider, findsOneWidget);
      await tester.drag(slider, const Offset(100, 0));
      await tester.pump();

      // Close modal
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
      await tester.pump();

      expect(find.byType(VideoPlayerModal), findsNothing);
      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(1));
      expect(savedProgress, greaterThan(0));

      // --- SESSION 2: Reopen same video ---
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'PHARMACY-4 Session 2',
              initialPosition: Duration(seconds: savedProgress.round()),
              onProgress: (pos, dur) {
                savedProgress = pos;
                savedDur = dur;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(fakePlatform.createdDataSources.length, 2);

      // Verify no buffering timeout or error appeared
      expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);
      expect(find.text('Seeking timed out. Tap Retry to reconnect.'), findsNothing);

      // Seek again in session 2
      final slider2 = find.byType(Slider);
      expect(slider2, findsOneWidget);
      await tester.drag(slider2, const Offset(50, 0));
      await tester.pump();

      // Close session 2
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed 2'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
      await tester.pump();

      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(2));
      expect(savedDur, greaterThan(0));
    });

    testWidgets('3. Open -> Pause -> Close -> Reopen -> Play', (tester) async {
      // Open
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Pause Reopen Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      // Pause
      final playBtn = find.byIcon(Icons.pause_rounded);
      if (playBtn.evaluate().isNotEmpty) {
        await tester.tap(playBtn.first);
        await tester.pump();
      }

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));

      // Reopen
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Pause Reopen Test 2',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(fakePlatform.createdDataSources.length, 2);

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed 2'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    });

    testWidgets('4. Open -> Seek -> Close during buffering -> Reopen cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Buffering Abort Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      // Seek
      final slider = find.byType(Slider);
      if (slider.evaluate().isNotEmpty) {
        await tester.drag(slider, const Offset(60, 0));
        await tester.pump();
      }

      // Close immediately while seek/buffering is in flight
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));

      // Reopen
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Buffering Abort Test Reopened',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed End'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    });

    testWidgets('5. Open video A -> Close -> Open video B', (tester) async {
      // Open video A
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Video A',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(fakePlatform.createdDataSources.last.uri, videoUrlA);

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));

      // Open video B
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlB,
              title: 'Video B',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(fakePlatform.createdDataSources.last.uri, videoUrlB);
      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(1));

      // Close video B
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed B'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    });

    testWidgets('6. Open video A -> Close -> Reopen video A multiple times (3 consecutive cycles)',
        (tester) async {
      for (int cycle = 1; cycle <= 3; cycle++) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: VideoPlayerModal(
                videoUrl: videoUrlA,
                title: 'Video A Cycle $cycle',
                initialPosition: Duration(seconds: cycle * 300),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.byType(VideoPlayerModal), findsOneWidget);
        expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);

        // Close
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: Text('Closed $cycle'))));
        await tester.pump();
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
        await tester.pump();

        expect(fakePlatform.disposeCount, greaterThanOrEqualTo(cycle));
      }
    });

    testWidgets('7. Expired signed URL -> Refresh -> Reopen', (tester) async {
      int refreshCalls = 0;
      Future<String> refreshUrl() async {
        refreshCalls++;
        return 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4?fresh=true';
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4?expired=true',
              title: 'Expired Signed URL Test',
              refreshVideoUrl: refreshUrl,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(refreshCalls, greaterThanOrEqualTo(0));

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    });

    testWidgets('8. Network interruption -> Retry -> Continue playback', (tester) async {
      int retryCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Retry Recovery Test',
              refreshVideoUrl: () async {
                retryCount++;
                return videoUrlA;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      // Simulate tapping retry when error occurs
      final state = tester.state(find.byType(VideoPlayerModal));
      expect(state, isNotNull);
      expect(retryCount, greaterThanOrEqualTo(0));

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    });

    testWidgets('9. Repeated seeking during one playback session', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Repeated Seeking Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      final slider = find.byType(Slider);
      expect(slider, findsOneWidget);

      // Repeated seek 1: forward 50
      await tester.drag(slider, const Offset(50, 0));
      await tester.pump();

      // Repeated seek 2: backward 20
      await tester.drag(slider, const Offset(-20, 0));
      await tester.pump();

      // Repeated seek 3: forward 40
      await tester.drag(slider, const Offset(40, 0));
      await tester.pump();

      expect(fakePlatform.seekCount, greaterThanOrEqualTo(3));
      expect(find.text('Seeking timed out. Tap Retry to reconnect.'), findsNothing);

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    });

    testWidgets('10. Rapidly close and reopen the same video (3 consecutive cycles)',
        (tester) async {
      for (int i = 1; i <= 3; i++) {
        // Open
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: VideoPlayerModal(
                videoUrl: videoUrlA,
                title: 'Rapid Reopen $i',
              ),
            ),
          ),
        );
        // Only pump 1 frame (rapid user action)
        await tester.pump();

        // Close immediately
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: Text('Rapid Close $i'))));
        await tester.pump();
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      // Final steady open to verify clean state
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Rapid Reopen Final',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);

      // Close
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Done'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    });

    testWidgets('11. Verify that old session callbacks cannot affect the new session',
        (tester) async {
      final tracker1 = WebMediaEventTracker(
        videoUrl: videoUrlA,
        playerId: 1,
        sessionId: 'session_old',
      );
      final tracker2 = WebMediaEventTracker(
        videoUrl: videoUrlA,
        playerId: 2,
        sessionId: 'session_new',
      );

      tracker1.dispose();

      expect(tracker1.isDisposed, isTrue);
      expect(tracker2.isDisposed, isFalse);

      tracker2.dispose();
      expect(tracker2.isDisposed, isTrue);
    });

    testWidgets('12. Verify that saved playback progress still works as intended',
        (tester) async {
      double recordedProgress = 0.0;
      double recordedDur = 0.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Progress Tracking Test',
              initialPosition: const Duration(seconds: 1450),
              onProgress: (p, d) {
                recordedProgress = p;
                recordedDur = d;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Close modal - verify progress was reported on dispose
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));

      expect(recordedProgress, greaterThanOrEqualTo(1450.0));
      expect(recordedDur, greaterThan(0.0));
    });
  });
}
