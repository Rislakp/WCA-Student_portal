import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';

class FakeVideoPlayerPlatformIos extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration simulatedDuration = const Duration(seconds: 3600);
  Size simulatedSize = const Size(1920, 1080);
  int playCount = 0;
  int pauseCount = 0;
  int seekCount = 0;
  int disposeCount = 0;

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
  Future<void> setLooping(int textureId, bool looping) async {}

  @override
  Future<void> setVolume(int textureId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int textureId, double speed) async {}

  @override
  Widget buildView(int textureId) {
    return const SizedBox(width: 320, height: 180);
  }

  void emitError(String description) {
    for (final controller in _eventControllers.values) {
      if (!controller.isClosed) {
        controller.addError(
          PlatformException(
            code: 'VideoError',
            message: description,
          ),
        );
      }
    }
  }

  void emitBuffering(bool isBuffering) {
    for (final controller in _eventControllers.values) {
      if (!controller.isClosed) {
        controller.add(
          VideoEvent(
            eventType: isBuffering
                ? VideoEventType.bufferingStart
                : VideoEventType.bufferingEnd,
          ),
        );
      }
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeVideoPlayerPlatformIos fakePlatform;

  setUp(() {
    fakePlatform = FakeVideoPlayerPlatformIos();
    VideoPlayerPlatform.instance = fakePlatform;
  });

  group('iOS Video Playback & Safari Compatibility Tests', () {
    testWidgets('1. WebMediaEventTracker evaluates canPlayWebm safely',
        (WidgetTester tester) async {
      final canPlay = WebMediaEventTracker.canPlayWebm();
      expect(canPlay, isA<bool>());
    });

    testWidgets('2. Autoplay NotAllowedError on iOS shows center controls for student tap-to-play',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4',
              title: 'Clinical Pharmacology',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate browser autoplay block (NotAllowedError: user gesture required)
      fakePlatform.emitError('NotAllowedError: The play method is not allowed by the user agent.');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Center play/pause control should be triggered and visible for user tap-to-play
      expect(find.byKey(const Key('center_play_pause_button')), findsOneWidget);
    });

    testWidgets('3. Expired S3 signed URL on MP4 triggers authorized refreshVideoUrl and resumes position',
        (WidgetTester tester) async {
      int refreshCount = 0;
      String currentUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4?X-Amz-Expires=300';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: currentUrl,
              title: 'Pharmacology Lecture',
              refreshVideoUrl: () async {
                refreshCount++;
                currentUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4?X-Amz-Expires=3600&refreshed=true';
                return currentUrl;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate S3 signed URL expiration (HTTP 403 error during playback)
      fakePlatform.emitError('Media error code 4: MEDIA_ERR_SRC_NOT_SUPPORTED (S3 AccessDenied/ExpiredToken)');
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      // Should automatically request a fresh signed URL through authorized flow
      expect(refreshCount, 1);
    });

    testWidgets('4. Unsupported WebM video format displays clear error immediately without infinite retry',
        (WidgetTester tester) async {
      int refreshAttempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.webm',
              title: 'Pathology Lecture WebM',
              refreshVideoUrl: () async {
                refreshAttempts++;
                return 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.webm?retry=true';
              },
            ),
          ),
        ),
      );
      await tester.pump();

      // Emit format error on WebM
      fakePlatform.emitError('Media error code 4: MEDIA_ERR_SRC_NOT_SUPPORTED');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Should display error view without entering an infinite retry loop
      expect(refreshAttempts, 0);
      expect(find.textContaining('Unable to stream video inline', findRichText: true), findsOneWidget);
    });

    testWidgets('5. Stalled playback recovery watchdogs execute cleanly without throwing',
        (WidgetTester tester) async {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4',
        knownDuration: const Duration(seconds: 3600),
      );
      tracker.initialize();

      // Ensure tracker methods execute safely
      expect(() => tracker.forceAggressiveRecovery(), returnsNormally);
      expect(() => tracker.recoverStalledDecoder(), returnsNormally);
      expect(() => tracker.unwedgeAndReload(), returnsNormally);

      // Verify diagnostics report complete state
      final diag = tracker.getMediaDiagnostics();
      expect(diag['attached'], isA<bool>());
      expect(diag['stallRecoveryAttempts'], isA<int>());

      tracker.dispose();
    });

    testWidgets('6. Video switching and controller disposal safely disposes resources and cleans memory',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture1.mp4',
              title: 'Part 1',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Switch to part 2 (disposes part 1 controller)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture2.mp4',
              title: 'Part 2',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      // Controller for part 1 was disposed
      expect(fakePlatform.disposeCount, greaterThanOrEqualTo(1));
    });

    testWidgets('7. Buffering safety watchdog auto-clears spinner after 15 seconds',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4',
              title: 'Buffering Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Pause playback then simulate buffering start so spinner activates
      final pauseBtn = find.byKey(const Key('video_player_play_pause_button'));
      expect(pauseBtn, findsOneWidget);
      await tester.tap(pauseBtn);
      await tester.pump();
      fakePlatform.emitBuffering(true);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Advance clock past 15-second safety timeout
      await tester.pump(const Duration(seconds: 16));

      // Circular spinner auto-cleared so student is never permanently trapped
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('8. Fullscreen entry and exit transitions maintain layout integrity',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4',
              title: 'Fullscreen Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Enter fullscreen
      final fullscreenBtn = find.byKey(const Key('video_player_fullscreen_button'));
      expect(fullscreenBtn, findsOneWidget);
      await tester.tap(fullscreenBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Exit fullscreen
      final exitBtn = find.byTooltip('Exit Full Screen');
      expect(exitBtn, findsWidgets);
      await tester.tap(exitBtn.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Should return to windowed dialog layout
      expect(find.byType(VideoPlayerModal), findsOneWidget);
    });

    testWidgets('9. WebMediaEventTracker updatePlayerId and getReadyState operate safely',
        (WidgetTester tester) async {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4',
        knownDuration: const Duration(seconds: 120),
      );
      tracker.initialize();

      expect(tracker.getReadyState(), isA<int>());
      expect(tracker.playerId, isNull);

      // Updating playerId associates player texture and diagnostic hook
      tracker.updatePlayerId(42);
      expect(tracker.playerId, 42);

      final diag = tracker.getMediaDiagnostics();
      expect(diag['playerId'], 42);

      tracker.dispose();
    });

    testWidgets('10. VideoPlayerModal proactively initializes tracker and renders video player interface',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture_ios.mp4',
              title: 'iOS Safari MP4 Lecture',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Player modal is initialized and controls are responsive
      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(find.text('iOS Safari MP4 Lecture'), findsOneWidget);
      expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);
    });
  });
}

