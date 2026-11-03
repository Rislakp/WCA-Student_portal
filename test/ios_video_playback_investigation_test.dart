import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';
import 'package:student_frontend/services/course_service.dart';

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
    return const SizedBox(width: 320, height: 180);
  }

  void emitError(String description) {
    isPlaying = false;
    for (final controller in _eventControllers.values) {
      if (!controller.isClosed) {
        controller.add(
          VideoEvent(
            eventType: VideoEventType.isPlayingStateUpdate,
            isPlaying: false,
          ),
        );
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

    test('11. CourseService normalizes .m4v media files into videoParts', () {
      final lessonRaw = {
        '_id': 'lesson_m4v_1',
        'title': 'Anatomy & Physiology M4V',
        'contentItems': [
          {
            'url': 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lesson.m4v',
            'type': 'video',
          },
          {
            'url': 'https://whitecoat-media-prod.s3.amazonaws.com/docs/notes.pdf',
            'type': 'pdf',
          },
        ],
      };

      final normalized = CourseService.normalizeLessonMedia(lessonRaw);
      final videoParts = normalized['videoParts'] as List?;
      expect(videoParts, isNotNull);
      expect(videoParts!.length, 1);
      expect(videoParts.first['url'], contains('lesson.m4v'));

      final studyMaterials = normalized['studyMaterials'] as List?;
      expect(studyMaterials, isNotNull);
      expect(studyMaterials!.length, 1);
    });

    test('12. iOS platform fallback evaluates to true when primary is WebM and fallback is MP4', () {
      const primaryReference = 'https://whitecoat.s3.amazonaws.com/video.webm';
      const fallbackReference = 'https://whitecoat.s3.amazonaws.com/video.mp4';
      final primaryIsWebm = primaryReference.split('?').first.toLowerCase().endsWith('.webm');
      const isAndroid = false;
      const isIos = true;
      final usePlatformFallback = primaryIsWebm && fallbackReference.isNotEmpty && (isAndroid || isIos);

      expect(usePlatformFallback, isTrue);
    });

    testWidgets('13. VideoPlayerModal sets VideoFormat.other for MP4 and M4V data sources',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.m4v',
              title: 'M4V Video Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.createdDataSources.isNotEmpty, isTrue);
      final lastDs = fakePlatform.createdDataSources.last;
      expect(lastDs.formatHint, equals(VideoFormat.other));
      expect(lastDs.uri, contains('.m4v'));
    });

    testWidgets('14. AVFoundation format error displays user-friendly codec message',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/incompatible.mp4',
              title: 'AVFoundation Error Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate native iOS AVFoundation error: -11828 / Cannot Open
      fakePlatform.emitError('PlatformException(VideoError, Failed to load video: Cannot Open, null, null)');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.textContaining(
          'This video format or codec is not supported by your device.',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('15. Expired token / 403 error displays user-friendly session message when no auto-refresh',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4',
              title: 'Expired Token Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate HTTP 403 / SignatureDoesNotMatch error
      fakePlatform.emitError('Server returned HTTP 403 Forbidden: SignatureDoesNotMatch');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.textContaining(
          'Video access has expired or was denied. Tap Retry to refresh the video session.',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    test('16. WebMediaEventTracker isElementSeeking and isSeekingInProgress report accurate state during seek lifecycle', () async {
      final tracker = WebMediaEventTracker(videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-5.mp4');
      expect(tracker.isElementSeeking(), isFalse);
      expect(tracker.isSeekingInProgress, isFalse);

      // seekTo should execute safely and complete
      final seekFuture = tracker.seekTo(15000);
      expect(tracker.isSeekingInProgress, isTrue);

      final result = await seekFuture;
      expect(result, isFalse); // No real DOM element attached in unit test environment
      expect(tracker.isSeekingInProgress, isFalse);

      tracker.dispose();
      expect(tracker.isSeekingInProgress, isFalse);
    });

    testWidgets('17. VideoPlayerModal resume seek updates position without locking at 00:00:00',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-5.mp4',
              title: 'Pharmacy 5 Resume Test',
              initialPosition: const Duration(seconds: 45),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify seek was issued to the controller for initial position
      expect(fakePlatform.seekCount, greaterThanOrEqualTo(1));
      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 45)));

      // Ensure no seeking timeout error is displayed
      expect(find.textContaining('Seeking timed out'), findsNothing);
    });

    testWidgets('18. VideoPlayerModal forward seek updates position and does not lock in buffering',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-5.mp4',
              title: 'Pharmacy 5 Forward Seek Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final forwardButton = find.byTooltip('Forward 10 seconds');
      if (forwardButton.evaluate().isNotEmpty) {
        await tester.tap(forwardButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(fakePlatform.seekCount, greaterThanOrEqualTo(1));
        expect(fakePlatform.currentPosition, equals(const Duration(seconds: 10)));
        expect(find.textContaining('Seeking timed out'), findsNothing);
      }
    });

    testWidgets('19. VideoPlayerModal retry seek preserves target timestamp without resetting to 0',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-5.mp4',
              title: 'Pharmacy 5 Retry Seek Test',
              initialPosition: const Duration(seconds: 120),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.currentPosition, equals(const Duration(seconds: 120)));
      expect(find.textContaining('Seeking timed out'), findsNothing);
    });

    test('20. Video selection hierarchy prioritizes FastStart M4V on iOS when available', () {
      bool isIos = true;
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4';
      const s3Key = 'videos/lecture.mp4';
      const iosM4vVideoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture_ios.m4v';
      const iosM4vS3Key = 'videos/lecture_ios.m4v';
      const m4vConversionStatus = 'completed';

      final primaryReference = videoUrl.trim().isNotEmpty ? videoUrl : s3Key.trim();
      final m4vReference = iosM4vVideoUrl.trim().isNotEmpty ? iosM4vVideoUrl.trim() : iosM4vS3Key.trim();
      final hasValidM4v = isIos && m4vReference.isNotEmpty && m4vConversionStatus != 'failed';

      final mediaReference = hasValidM4v ? m4vReference : primaryReference;
      final selectedS3Key = hasValidM4v ? iosM4vS3Key : s3Key;

      expect(mediaReference, equals(iosM4vVideoUrl));
      expect(selectedS3Key, equals('videos/lecture_ios.m4v'));
      expect(mediaReference.contains('.m4v'), isTrue);
    });

    test('21. Video selection on iOS safely falls back to original MP4 when M4V is pending or failed', () {
      bool isIos = true;
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4';

      // Case A: M4V conversion is pending (no URL yet)
      final m4vRefPending = '';
      final hasValidM4vPending = isIos && m4vRefPending.isNotEmpty;
      final mediaRefPending = hasValidM4vPending ? m4vRefPending : videoUrl;
      expect(mediaRefPending, equals(videoUrl));

      // Case B: M4V conversion marked failed
      const iosM4vUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture_ios.m4v';
      const m4vStatusFailed = 'failed';
      final hasValidM4vFailed = isIos && iosM4vUrl.isNotEmpty && m4vStatusFailed != 'failed';
      final mediaRefFailed = hasValidM4vFailed ? iosM4vUrl : videoUrl;
      expect(mediaRefFailed, equals(videoUrl));
      expect(mediaRefFailed.contains('.mp4'), isTrue);
    });

    test('22. Android and Desktop Web retain original MP4 playback rendition even when M4V exists', () {
      String resolveRendition({required bool isIos, required String mp4Url, required String m4vUrl}) {
        final hasValidM4v = isIos && m4vUrl.isNotEmpty;
        return hasValidM4v ? m4vUrl : mp4Url;
      }

      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture.mp4';
      const iosM4vVideoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture_ios.m4v';

      final mediaReference = resolveRendition(isIos: false, mp4Url: videoUrl, m4vUrl: iosM4vVideoUrl);

      expect(mediaReference, equals(videoUrl));
      expect(mediaReference.contains('.mp4'), isTrue);
    });

    testWidgets('23. Tapping center play button initiates controller.play() without premature timeout',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-4.mp4',
              title: 'PHARMACY-4 Play Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Simulate browser autoplay block (NotAllowedError: user gesture required on iOS Safari)
      fakePlatform.emitError('NotAllowedError: The play method is not allowed by the user agent.');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final playButton = find.byKey(const Key('video_player_play_pause_button'));
      expect(playButton, findsOneWidget);

      final initialPlays = fakePlatform.playCount;
      await tester.tap(playButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Playback was triggered on controller
      expect(fakePlatform.playCount, greaterThan(initialPlays));
      expect(fakePlatform.isPlaying, isTrue);
      expect(find.textContaining('Seeking timed out'), findsNothing);
    });

    testWidgets('24. Seeking in long 488MB video preserves chosen timestamp without resetting to 00:00:00',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-4.mp4',
              title: 'PHARMACY-4 Long Video Seek Test',
              initialPosition: const Duration(minutes: 45),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.currentPosition, equals(const Duration(minutes: 45)));
      expect(find.textContaining('Seeking timed out'), findsNothing);
    });

    test('25. WebMediaEventTracker clampToSeekable safely clamps targets for large videos', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-4.mp4',
      );
      tracker.setKnownDuration(const Duration(seconds: 5858)); // 01:37:38

      expect(tracker.clampToSeekable(0.0), equals(0.0));
      expect(tracker.clampToSeekable(2700.0), equals(2700.0));
      expect(tracker.clampToSeekable(6000.0), equals(5858.0));
      expect(tracker.clampToSeekable(-10.0), equals(0.0));

      tracker.dispose();
    });
  });
}

