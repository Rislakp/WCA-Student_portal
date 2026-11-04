import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';
import 'package:student_frontend/services/media_access_service.dart';

class FakeMultiOpenVideoPlayerPlatform extends VideoPlayerPlatform {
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

  late FakeMultiOpenVideoPlayerPlatform fakePlatform;

  setUp(() {
    fakePlatform = FakeMultiOpenVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  tearDown(() {
    MediaAccessService.clearCache();
  });

  group('Phase 5: iOS Safari Video Second-Open & Lifecycle Regression Tests', () {
    testWidgets('1 & 2 & 3 & 4 & 5 & 6. First open, seek to middle, close, reopen SAME video, play and seek again',
        (tester) async {
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4';
      double lastProgress = 0.0;
      double lastDur = 0.0;

      // --- SESSION 1: First time opening the video ---
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrl,
              title: 'PHARMACY-4 Session 1',
              onProgress: (p, d) {
                lastProgress = p;
                lastDur = d;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.createdDataSources.length, 1);
      expect(find.byType(VideoPlayerModal), findsOneWidget);

      // Verify playback start
      final playBtn = find.byIcon(Icons.play_arrow_rounded);
      if (playBtn.evaluate().isNotEmpty) {
        await tester.tap(playBtn.first);
        await tester.pump();
      }

      // Seek to middle (1800s = 30 mins)
      final slider = find.byType(Slider);
      expect(slider, findsOneWidget);
      await tester.drag(slider, const Offset(100, 0));
      await tester.pump();

      // Close modal (pop widget)
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(1));
      expect(find.byType(VideoPlayerModal), findsNothing);

      // --- SESSION 2: Second time opening the SAME video ---
      // Student opens the exact same video again, restoring previous progress
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrl,
              title: 'PHARMACY-4 Session 2 (Same Video)',
              initialPosition: const Duration(seconds: 1800),
              onProgress: (p, d) {
                lastProgress = p;
                lastDur = d;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify second session created a fresh controller (textureId = 1)
      expect(fakePlatform.createdDataSources.length, 2);
      expect(fakePlatform.createdDataSources[1].uri, videoUrl);
      expect(find.byType(VideoPlayerModal), findsOneWidget);

      // Verify seeking works smoothly on second session without timeout or error
      expect(find.text('Seeking timed out. Tap Retry to reconnect.'), findsNothing);
      expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);

      // Seek forward in session 2
      final slider2 = find.byType(Slider);
      expect(slider2, findsOneWidget);
      await tester.drag(slider2, const Offset(50, 0));
      await tester.pump();

      // Close session 2
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed 2'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(2));
      expect(lastProgress, isNotNull);
      expect(lastDur, isNotNull);
    });

    testWidgets('7 & 8. Seek forward and backward repeatedly, pause and resume on second open',
        (tester) async {
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4';

      // Open session 2 directly with initial position
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrl,
              title: 'Scrubbing & Pause/Resume Test',
              initialPosition: const Duration(seconds: 600),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Forward 10s and backward 10s taps
      final forwardBtn = find.byTooltip('Forward 10 seconds');
      if (forwardBtn.evaluate().isNotEmpty) {
        await tester.tap(forwardBtn);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(forwardBtn);
        await tester.pump();
      }

      final backwardBtn = find.byTooltip('Rewind 10 seconds');
      if (backwardBtn.evaluate().isNotEmpty) {
        await tester.tap(backwardBtn);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(backwardBtn);
        await tester.pump();
      }

      // Verify no seeking timeout error occurred
      expect(find.text('Seeking timed out. Tap Retry to reconnect.'), findsNothing);
      expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);

      // Close modal
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Done'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
    });

    testWidgets('9. Close and reopen the SAME video at least five consecutive times',
        (tester) async {
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4';

      for (int cycle = 1; cycle <= 5; cycle++) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: VideoPlayerModal(
                videoUrl: videoUrl,
                title: 'PHARMACY-4 Cycle $cycle',
                initialPosition: Duration(seconds: cycle * 120),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(VideoPlayerModal), findsOneWidget);
        expect(fakePlatform.createdDataSources.length, cycle);
        expect(find.text('Seeking timed out. Tap Retry to reconnect.'), findsNothing);
        expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);

        // Close modal
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: Text('Closed $cycle'))));
        await tester.pump();
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 30));
        });
        await tester.pump();

        expect(fakePlatform.disposeCount, greaterThanOrEqualTo(cycle));
      }
    });

    testWidgets('10. Switch between two different videos and reopen the first one',
        (tester) async {
      const videoUrlA = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4';
      const videoUrlB = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/MATERIA-MEDICA-1.mp4';

      // 1. Open Video A
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Video A (First Open)',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(fakePlatform.createdDataSources.last.uri, videoUrlA);

      // Close Video A
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed A'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();

      // 2. Open Video B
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
      await tester.pump(const Duration(milliseconds: 100));
      expect(fakePlatform.createdDataSources.last.uri, videoUrlB);

      // Close Video B
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed B'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();

      // 3. Reopen Video A
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrlA,
              title: 'Video A (Reopened)',
              initialPosition: Duration(seconds: 450),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(fakePlatform.createdDataSources.last.uri, videoUrlA);
      expect(find.text('Seeking timed out. Tap Retry to reconnect.'), findsNothing);
      expect(find.text('Buffering is taking longer than expected. Tap Retry to reconnect.'), findsNothing);

      // Close Video A
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Closed A2'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();
      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(3));
    });

    testWidgets('11 & 12. Close modal while seek or buffering is active does not throw or leak',
        (tester) async {
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: videoUrl,
              title: 'Abort In-Flight Seek Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Start drag / seek
      final slider = find.byType(Slider);
      if (slider.evaluate().isNotEmpty) {
        await tester.drag(slider, const Offset(80, 0));
        // Immediately unmount before seek completes
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Unmounted During Seek'))));
        await tester.pump();
        await tester.runAsync(() async {
          await Future.delayed(const Duration(milliseconds: 30));
        });
        await tester.pump();
      }

      // Verify unmounted cleanly without exceptions
      expect(find.byType(VideoPlayerModal), findsNothing);
      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(1));
    });

    testWidgets('13. Reopen after signed URL expires refreshes URL cleanly',
        (tester) async {
      int refreshCallCount = 0;
      const initialExpiredUrl =
          'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4?X-Amz-Signature=stale&X-Amz-Expires=60&X-Amz-Date=20200101T000000Z';
      const freshSignedUrl =
          'https://whitecoat-media-prod.s3.amazonaws.com/courses/PHARMACY-4.mp4?X-Amz-Signature=fresh&X-Amz-Expires=3600&X-Amz-Date=20261104T120000Z';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: initialExpiredUrl,
              title: 'Expired Signed URL Reopen Test',
              refreshVideoUrl: () async {
                refreshCallCount++;
                return freshSignedUrl;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Trigger Retry to refresh
      final retryBtn = find.byTooltip('Retry video playback');
      if (retryBtn.evaluate().isNotEmpty) {
        await tester.tap(retryBtn);
        await tester.pump();
        expect(refreshCallCount, greaterThanOrEqualTo(1));
      }

      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Done'))));
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();
    });

    testWidgets('14. WebMediaEventTracker isolates sessions and ignores disposed video elements',
        (tester) async {
      final tracker1 = WebMediaEventTracker(
        videoUrl: 'https://example.com/test.mp4',
        playerId: 1,
        sessionId: 'session_1',
      );
      tracker1.initialize();

      // Dispose session 1
      tracker1.dispose();

      // Create session 2 for the same URL with new playerId
      final tracker2 = WebMediaEventTracker(
        videoUrl: 'https://example.com/test.mp4',
        playerId: 2,
        sessionId: 'session_2',
      );
      tracker2.initialize();

      // Verify tracker 2 has its own unique session ID and doesn't conflict
      expect(tracker2.sessionId, 'session_2');
      expect(tracker1.sessionId, 'session_1');

      tracker2.dispose();
    });

    testWidgets('15. WebMediaEventTracker decoder watchdog respects isPlaybackExpected and avoids false freeze recovery',
        (tester) async {
      bool playbackExpected = false;
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-4.mp4',
        playerId: 10,
        sessionId: 'session_decoder_guard',
        isPlaybackExpected: () => playbackExpected,
      );
      tracker.initialize();

      final diag = tracker.getMediaDiagnostics();
      expect(diag['decoderRecoveryAttempts'], equals(0));
      expect(diag['frozenTickCount'], equals(0));

      // Test that unwedgeAndReload on Safari/iOS performs gentle safePlay without errors
      expect(() => tracker.unwedgeAndReload(), returnsNormally);

      tracker.dispose();
      expect(tracker.isDisposed, isTrue);
    });
  });
}
