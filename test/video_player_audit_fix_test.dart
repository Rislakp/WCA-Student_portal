import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';

class MockAuditVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration simulatedDuration = const Duration(seconds: 3600); // 1 hour
  Size simulatedSize = const Size(1920, 1080);
  int playCount = 0;
  int pauseCount = 0;
  int seekCount = 0;
  int disposeCount = 0;
  final List<Duration> seekHistory = [];
  final List<DataSource> createdDataSources = [];

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    final textureId = _nextTextureId++;
    createdDataSources.add(dataSource);
    final controller = StreamController<VideoEvent>.broadcast();
    _eventControllers[textureId] = controller;
    return textureId;
  }

  @override
  Future<void> dispose(int textureId) async {
    disposeCount++;
    _eventControllers[textureId]?.close();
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
    seekHistory.add(position);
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockAuditVideoPlayerPlatform mockPlatform;

  setUp(() {
    mockPlatform = MockAuditVideoPlayerPlatform();
    VideoPlayerPlatform.instance = mockPlatform;
  });

  group('Requirement 1 & 2: Single Play API Request Contract & Zero Play Requests on Seeking', () {
    testWidgets('Initial video load executes exactly ONE urlResolver / Play API request',
        (WidgetTester tester) async {
      int urlResolverCalls = 0;
      int refreshCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              title: 'Play API Single Request Verification',
              urlResolver: () async {
                urlResolverCalls++;
                return 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture-1.mp4';
              },
              refreshVideoUrl: () async {
                refreshCalls++;
                return 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture-1-refreshed.mp4';
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Must have invoked urlResolver exactly ONCE
      expect(urlResolverCalls, equals(1));
      expect(refreshCalls, equals(0));
      expect(mockPlatform.createdDataSources.length, equals(1));
      expect(mockPlatform.createdDataSources.first.uri,
          equals('https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture-1.mp4'));
    });

    testWidgets('Multiple forward and backward seeks do NOT invoke urlResolver or refreshVideoUrl',
        (WidgetTester tester) async {
      int urlResolverCalls = 0;
      int refreshCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              title: 'Seek Without Play API Request Verification',
              urlResolver: () async {
                urlResolverCalls++;
                return 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture-1.mp4';
              },
              refreshVideoUrl: () async {
                refreshCalls++;
                return 'https://whitecoat-media-prod.s3.amazonaws.com/videos/lecture-1-refreshed.mp4';
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(urlResolverCalls, equals(1));
      expect(refreshCalls, equals(0));

      final forwardButton = find.byTooltip('Forward 10 seconds');
      final backwardButton = find.byTooltip('Backward 10 seconds');
      expect(forwardButton, findsOneWidget);
      expect(backwardButton, findsOneWidget);

      // Perform 5 forward seeks and 2 backward seeks
      for (int i = 0; i < 5; i++) {
        await tester.tap(forwardButton);
        await tester.pump(const Duration(milliseconds: 50));
      }
      for (int i = 0; i < 2; i++) {
        await tester.tap(backwardButton);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 200));

      // Seek requests were processed at controller level
      expect(mockPlatform.seekCount, greaterThanOrEqualTo(5));
      expect(mockPlatform.currentPosition, equals(const Duration(seconds: 30)));

      // CRITICAL CONTRACT: urlResolver and refreshVideoUrl MUST NOT have been invoked again!
      expect(urlResolverCalls, equals(1),
          reason: 'Play API urlResolver must not be called during seeking');
      expect(refreshCalls, equals(0),
          reason: 'refreshVideoUrl must not be called during ordinary seeking');
    });
  });

  group('Requirement 5: HLS Master Playlist & MP4 VideoFormat hints', () {
    testWidgets('HLS .m3u8 URL sets formatHint to VideoFormat.hls',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/hls/master.m3u8?token=xyz123',
              title: 'HLS Master Playlist Hint Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(mockPlatform.createdDataSources.length, equals(1));
      final ds = mockPlatform.createdDataSources.first;
      expect(ds.formatHint, equals(VideoFormat.hls),
          reason: '.m3u8 URLs must specify VideoFormat.hls for native Safari HLS and AVPlayer');
    });

    testWidgets('MP4 and M4V URLs set formatHint to VideoFormat.other',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/videos/lecture.mp4?auth=123',
              title: 'MP4 VideoFormat.other Hint Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(mockPlatform.createdDataSources.length, equals(1));
      final ds = mockPlatform.createdDataSources.first;
      expect(ds.formatHint, equals(VideoFormat.other),
          reason: 'MP4/M4V URLs must specify VideoFormat.other');
    });
  });

  group('Requirement 6: Quality Selection & UI Controls', () {
    testWidgets('Quality menu button appears in the playback control bar',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/hls/master.m3u8',
              title: 'Quality Button UI Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final qualityBtn = find.byTooltip('Video Quality');
      expect(qualityBtn, findsOneWidget);
      expect(find.text('Auto'), findsWidgets);
    });

    testWidgets('Mobile responsive layout includes Quality menu button',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/videos/lecture.mp4',
              title: 'Mobile Quality Button Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final qualityBtn = find.byTooltip('Video Quality');
      expect(qualityBtn, findsOneWidget);
    });

    test('Rendition URL resolver converts HLS master.m3u8 to variant playlists preserving query params', () {
      const baseHls = 'https://s3.amazonaws.com/bucket/stream/master.m3u8?X-Amz-Signature=abcd123';
      expect(
        VideoPlayerModal.resolveRenditionUrl(baseHls, 'Auto'),
        equals(baseHls),
      );
      expect(
        VideoPlayerModal.resolveRenditionUrl(baseHls, '360p'),
        equals('https://s3.amazonaws.com/bucket/stream/360p.m3u8?X-Amz-Signature=abcd123'),
      );
      expect(
        VideoPlayerModal.resolveRenditionUrl(baseHls, '480p'),
        equals('https://s3.amazonaws.com/bucket/stream/480p.m3u8?X-Amz-Signature=abcd123'),
      );
    });

    test('Rendition URL resolver converts MP4 to _360p and _480p variants', () {
      const baseMp4 = 'https://s3.amazonaws.com/bucket/videos/lecture.mp4?token=xyz';
      expect(
        VideoPlayerModal.resolveRenditionUrl(baseMp4, 'Auto'),
        equals(baseMp4),
      );
      expect(
        VideoPlayerModal.resolveRenditionUrl(baseMp4, '360p'),
        equals('https://s3.amazonaws.com/bucket/videos/lecture_360p.mp4?token=xyz'),
      );
      expect(
        VideoPlayerModal.resolveRenditionUrl(baseMp4, '480p'),
        equals('https://s3.amazonaws.com/bucket/videos/lecture_480p.mp4?token=xyz'),
      );
    });

    testWidgets('Tapping Quality button reveals quality choices (Auto, 480p, 360p)',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://cdn.whitecoat.academy/hls/master.m3u8',
              title: 'Quality Menu Item Interaction Test',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final qualityBtn = find.byTooltip('Video Quality');
      expect(qualityBtn, findsOneWidget);

      await tester.tap(qualityBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Auto'), findsWidgets);
      expect(find.text('480p'), findsOneWidget);
      expect(find.text('360p'), findsOneWidget);

      // Tap 360p
      await tester.tap(find.text('360p'));
      // Allow popup route to dismiss and quality switch re-initialization to complete
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Controller should re-initialize with 360p rendition without failing
      expect(mockPlatform.createdDataSources.length, greaterThanOrEqualTo(2));
      expect(mockPlatform.createdDataSources.last.uri, contains('360p.m3u8'));
    });
  });

  group('Requirement 1 & 3 & 4: WebMediaEventTracker Frame Freeze & Lifecycle', () {
    test('Tracker initializes and disposes cleanly without leaking listeners or timers', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://cdn.whitecoat.academy/videos/test.mp4',
        playerId: 42,
        sessionId: 'audit_test_session_1',
      );

      tracker.initialize();
      expect(tracker.isDisposed, isFalse);

      final diag = tracker.getMediaDiagnostics();
      expect(diag.containsKey('frameStallRecoveryAttempts'), isTrue);
      expect(diag.containsKey('decoderRecoveryAttempts'), isTrue);
      expect(diag['frameStallRecoveryAttempts'], equals(0));

      tracker.dispose();
      expect(tracker.isDisposed, isTrue);

      // Subsequent calls on disposed tracker must not throw
      expect(() => tracker.play(), returnsNormally);
      expect(() => tracker.pause(), returnsNormally);
      expect(() => tracker.dispose(), returnsNormally);
    });

    test('Tracker provides diagnostics and safe fallback when frame count APIs are absent', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://cdn.whitecoat.academy/videos/test.mp4',
        playerId: 43,
        sessionId: 'audit_test_session_2',
      );
      tracker.initialize();

      // Diagnostics reflect safe defaults on non-web test harness
      final diag = tracker.getMediaDiagnostics();
      expect(diag['forwardBufferSec'], equals(0.0));
      expect(diag['isDataAvailableForPlayback'], isFalse);

      tracker.dispose();
    });

    test('Tracker clampToSeekable safely respects bounds without throwing', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://cdn.whitecoat.academy/videos/test.mp4',
        playerId: 44,
        sessionId: 'audit_test_session_3',
      );
      tracker.initialize();

      expect(tracker.clampToSeekable(-10.0), equals(0.0));
      expect(tracker.clampToSeekable(double.nan), equals(0.0));
      expect(tracker.clampToSeekable(50.0), equals(50.0));

      tracker.dispose();
    });

    test('Tracker seekAndPlay executes safely and awaits seek resolution', () async {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://cdn.whitecoat.academy/videos/test.mp4',
        playerId: 45,
        sessionId: 'audit_test_session_4',
      );
      tracker.initialize();

      // Calling seekAndPlay on mock environment safely returns without unhandled exceptions
      final result = await tracker.seekAndPlay(15000.0);
      expect(result, isNotNull);

      tracker.dispose();
    });
  });
}
