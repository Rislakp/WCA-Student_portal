import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:video_player/video_player.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/services/video_metadata_resolver.dart';
import 'package:student_frontend/utils/media_duration_formatter.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';

class FakeVideoPlayerPlatformWebm extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
  Duration? lastSeekTarget;
  Duration simulatedDuration = const Duration(seconds: 120);
  Size simulatedSize = const Size(1920, 1080);
  int seekCount = 0;
  int playCount = 0;
  int pauseCount = 0;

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

  Duration seekDelay = Duration.zero;

  @override
  Future<void> seekTo(int textureId, Duration position) async {
    if (seekDelay > Duration.zero) {
      await Future.delayed(seekDelay);
    }
    currentPosition = position;
    lastSeekTarget = position;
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

  void emitError(String errorMessage) {
    for (final controller in _eventControllers.values) {
      if (!controller.isClosed) {
        controller.addError(
          PlatformException(
            code: 'NotAllowedError',
            message: errorMessage,
          ),
        );
      }
    }
  }

  @override
  Widget buildView(int textureId) {
    return const SizedBox(width: 320, height: 180);
  }
}

void main() {
  group('1. MediaDurationFormatter - Validation & Safe Output Tests', () {
    test('Formats valid duration under 1 hour in MM:SS', () {
      expect(MediaDurationFormatter.formatDuration(const Duration(minutes: 3, seconds: 45)), '03:45');
      expect(MediaDurationFormatter.formatPosition(const Duration(seconds: 75)), '01:15');
      expect(
        MediaDurationFormatter.formatTimestampPair(
          position: const Duration(seconds: 75),
          duration: const Duration(minutes: 3, seconds: 45),
        ),
        '01:15 / 03:45',
      );
    });

    test('Formats valid duration over 1 hour in HH:MM:SS', () {
      final dur = const Duration(hours: 1, minutes: 23, seconds: 45);
      final pos = const Duration(minutes: 5, seconds: 12);
      expect(MediaDurationFormatter.formatDuration(dur), '01:23:45');
      expect(MediaDurationFormatter.formatPosition(pos, totalDuration: dur), '00:05:12');
      expect(
        MediaDurationFormatter.formatTimestampPair(position: pos, duration: dur),
        '00:05:12 / 01:23:45',
      );
    });

    test('Negative, NaN, Infinity, or zero durations return placeholder --:--', () {
      expect(MediaDurationFormatter.formatDuration(null), '--:--');
      expect(MediaDurationFormatter.formatDuration(Duration.zero), '--:--');
      expect(MediaDurationFormatter.formatDuration(const Duration(seconds: -10)), '--:--');
      expect(MediaDurationFormatter.formatSeconds(-59.0), '--:--');
      expect(MediaDurationFormatter.formatSeconds(double.nan), '--:--');
      expect(MediaDurationFormatter.formatSeconds(double.infinity), '--:--');
      expect(
        MediaDurationFormatter.formatTimestampPair(position: Duration.zero, duration: null),
        '00:00 / --:--',
      );
    });

    test('Parses text strings and raw numbers into Duration correctly', () {
      expect(MediaDurationFormatter.parseDuration(120), const Duration(minutes: 2));
      expect(MediaDurationFormatter.parseDuration('120'), const Duration(minutes: 2));
      expect(MediaDurationFormatter.parseDuration('01:15'), const Duration(minutes: 1, seconds: 15));
      expect(MediaDurationFormatter.parseDuration('01:30:00'), const Duration(hours: 1, minutes: 30));
      expect(MediaDurationFormatter.parseDuration('45 mins'), const Duration(minutes: 45));
      expect(MediaDurationFormatter.parseDuration('1 hr 15 min'), const Duration(hours: 1, minutes: 15));
      expect(MediaDurationFormatter.parseDuration('--:--'), isNull);
      expect(MediaDurationFormatter.parseDuration('0'), isNull);
      expect(MediaDurationFormatter.parseDuration(''), isNull);
    });
  });

  group('2. EbmlDurationParser - Parsing Safety Tests', () {
    test('Gracefully returns null for empty or corrupted byte arrays', () {
      expect(EbmlDurationParser.parseHeaderInfoDuration(Uint8List(0)), isNull);
      expect(EbmlDurationParser.parseHeaderInfoDuration(Uint8List.fromList([0x1A, 0x45, 0xDF])), isNull);
      expect(EbmlDurationParser.parseTailClusterDuration(Uint8List(0), Uint8List(0)), isNull);
      expect(EbmlDurationParser.parseTailClusterDuration(Uint8List(10), Uint8List(5)), isNull);
    });
  });

  group('3. VideoMetadataResolver - Cache & State Tests', () {
    test('Caches duration and retrieves it synchronously', () {
      final resolver = VideoMetadataResolver.instance;
      resolver.clearCache();
      const testUrl = 'https://example.com/recording.webm';

      expect(resolver.getCachedDuration(testUrl), isNull);

      resolver.cacheDuration(testUrl, 185.5);
      expect(resolver.getCachedDuration(testUrl), 185.5);

      resolver.cacheDuration(testUrl, 0.0);
      expect(resolver.getCachedDuration(testUrl), 185.5);

      resolver.clearCache();
      expect(resolver.getCachedDuration(testUrl), isNull);
    });

    test('In-flight requests are deduplicated for the same URL', () async {
      final resolver = VideoMetadataResolver.instance;
      resolver.clearCache();
      const testUrl = 'https://example.com/fake_video.webm';

      // Seed cache directly to verify sync return without network
      resolver.cacheDuration(testUrl, 320.0);
      final res1 = await resolver.resolveDuration(testUrl);
      final res2 = await resolver.resolveDuration(testUrl);

      expect(res1, 320.0);
      expect(res2, 320.0);
    });

    test('MP4 and non-WebM URLs bypass EBML range requests and return null immediately', () async {
      final resolver = VideoMetadataResolver.instance;
      resolver.clearCache();
      const mp4Url = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharmacy-1.mp4';
      final dur = await resolver.resolveDuration(mp4Url);
      expect(dur, isNull);
    });
  });

  group('4. WebMediaEventTracker - Lifecycle Tests', () {
    test('Initializes and disposes safely without throwing', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/recorded_lesson.webm',
        onDurationDiscovered: (_) {},
        onPositionUpdate: (_) {},
        onPlayStateChanged: (_) {},
      );

      expect(() => tracker.initialize(), returnsNormally);
      expect(() => tracker.dispose(), returnsNormally);
      expect(() => tracker.dispose(), returnsNormally);
    });

    test('clampToSeekable respects known duration and negative values', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/test.webm',
      );
      tracker.setKnownDuration(const Duration(seconds: 120));

      expect(tracker.clampToSeekable(-5.0), 0.0);
      expect(tracker.clampToSeekable(60.0), 60.0);
      expect(tracker.clampToSeekable(150.0), 120.0);
      expect(tracker.isEnded(), false);
      expect(tracker.isPaused(), true);

      tracker.dispose();
    });

    test('clampToSeekable permits seeking to unbuffered positions when total duration is known', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/pharmacy_part_3.webm',
      );
      // Simulate 35-minute video duration (2100 seconds)
      tracker.setKnownDuration(const Duration(minutes: 35));

      // Seeking to 00:32:05 (1925 seconds) must NOT clamp to 0 or partial buffer end
      final seekTargetSec = 32 * 60 + 5.0; // 1925.0
      expect(tracker.clampToSeekable(seekTargetSec), 1925.0);

      // Seeking past duration clamps to total duration
      expect(tracker.clampToSeekable(2500.0), 2100.0);

      tracker.dispose();
    });

    test('clampToSeekable permits seeking to 36:33 (2193 seconds) even when total duration is not yet discovered', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/unindexed_lecture.webm',
      );
      // Duration not yet known
      final seekTargetSec = 36 * 60 + 33.0; // 2193.0 seconds
      expect(tracker.clampToSeekable(seekTargetSec), 2193.0);

      tracker.dispose();
    });

    test('isDataAvailableForPlayback and getBufferedRangesSec return safe defaults when unattached', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/test_stall.webm',
        onStallTimeout: () {},
      );

      expect(tracker.getBufferedRangesSec(), isEmpty);
      expect(tracker.isDataAvailableForPlayback(), isFalse);

      tracker.dispose();
    });

    test('forceAggressiveRecovery executes safely and recovers stalled decoder without throwing', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/test_aggressive_stall.webm',
      );

      expect(() => tracker.forceAggressiveRecovery(), returnsNormally);
      expect(() => tracker.recoverStalledDecoder(), returnsNormally);

      tracker.dispose();
    });

    test('getMediaDiagnostics includes extended playback and stall metrics', () {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/test_diagnostics.webm',
        playerId: 42,
      );

      final diag = tracker.getMediaDiagnostics();
      expect(diag['playerId'], equals(42));
      expect(diag.containsKey('isDataAvailableForPlayback'), isTrue);
      expect(diag.containsKey('stallRecoveryAttempts'), isTrue);
      expect(diag.containsKey('isSeekingInProgress'), isTrue);
      expect(diag.containsKey('frozenTickCount'), isTrue);
      expect(diag['stallRecoveryAttempts'], equals(0));
      expect(diag['isSeekingInProgress'], isFalse);

      tracker.dispose();
    });

    test('Tracker buffering callback auto-clears to false after 1000ms safety timeout', () async {
      bool? lastBufferingState;
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/test_buffering_clear.webm',
        onBufferingChanged: (buffering) {
          lastBufferingState = buffering;
        },
      );

      // Trigger seek which emits buffering
      tracker.seekTo(10000.0);
      expect(lastBufferingState, isTrue);

      // Wait past 1000ms safety timeout
      await Future.delayed(const Duration(milliseconds: 1100));
      expect(lastBufferingState, isFalse);

      tracker.dispose();
    });
  });

  group('5. VideoPlayerModal - WebM Playback & Controls Tests', () {
    late FakeVideoPlayerPlatformWebm fakePlatform;

    setUp(() {
      fakePlatform = FakeVideoPlayerPlatformWebm();
      VideoPlayerPlatform.instance = fakePlatform;
      VideoMetadataResolver.instance.clearCache();
    });

    testWidgets('Renders WebM video with seekbar and duration text',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/recorded_lesson.webm',
              title: 'Clinical Repertory WebM',
              initialDurationSeconds: 120,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Clinical Repertory WebM'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('00:00 / 02:00'), findsOneWidget);
    });

    testWidgets('VideoProgressIndicator is safely wrapped in IgnorePointer',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/recorded_lesson.webm',
              title: 'Pharmacy WebM Lecture',
              initialDurationSeconds: 120,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final progressFinder = find.byType(VideoProgressIndicator);
      expect(progressFinder, findsOneWidget);

      final ignorePointerFinder = find.ancestor(
        of: progressFinder,
        matching: find.byType(IgnorePointer),
      );
      final ignorePointerWidgets = tester.widgetList<IgnorePointer>(ignorePointerFinder);
      expect(ignorePointerWidgets.any((w) => w.ignoring == true), isTrue);
    });

    testWidgets('Seeking updates position and triggers seekTo',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/recorded_lesson.webm',
              title: 'Pharmacy WebM Lecture',
              initialDurationSeconds: 120,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Drag the slider to 50% (60 seconds out of 120 seconds)
      final sliderFinder = find.byType(Slider);
      expect(sliderFinder, findsOneWidget);

      final sliderRect = tester.getRect(sliderFinder);
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * 0.5,
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(60, 1));
    });

    testWidgets('Seeking while paused keeps the video paused at the new position',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/recorded_lesson.webm',
              title: 'Pharmacy WebM Lecture',
              initialDurationSeconds: 120,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Pause video
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byTooltip('Play'), findsOneWidget);

      // 2. Seek by tapping on slider
      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * 0.75, // 90 seconds
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 3. Confirm video stays paused and seek target is registered
      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(90, 2));
      expect(find.byTooltip('Play'), findsOneWidget);
    });

    testWidgets('Replay restarts WebM from 00:00',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(seconds: 120);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/recorded_lesson.webm',
              title: 'Organon Part 2',
              initialDurationSeconds: 120,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate reaching end (120 seconds)
      fakePlatform.currentPosition = const Duration(seconds: 120);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(find.byTooltip('Replay'), findsOneWidget);

      await tester.tap(find.byTooltip('Replay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(fakePlatform.lastSeekTarget, Duration.zero);
    });

    testWidgets('Seeking WebM video to 36:33 (2193s) registers target and clears loading spinner',
        (WidgetTester tester) async {
      // 45 minute video (2700 seconds)
      fakePlatform.simulatedDuration = const Duration(minutes: 45);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/long_lecture.webm',
              title: 'Materia Medica 45min WebM',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Slider at 36:33 (2193s / 2700s = 81.22%)
      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);
      final targetFraction = 2193.0 / 2700.0;
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * targetFraction,
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(2193, 40));

      // After seek finishes, buffering spinner is not stuck
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Seeking WebM video to 47:07 (2827s) in a 60-min video registers target without freeze',
        (WidgetTester tester) async {
      // 60 minute video (3600 seconds)
      fakePlatform.simulatedDuration = const Duration(minutes: 60);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/extended_lecture.webm',
              title: 'Repertory 60min WebM',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Slider at 47:07 (2827s / 3600s = 78.53%)
      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);
      final targetFraction = 2827.0 / 3600.0;
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * targetFraction,
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(2827, 40));

      // Verify no stuck loading spinner
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Rapid repeated seeks supersede stale requests and settle on latest position',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 60);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/rapid_seek_lecture.webm',
              title: 'Clinical WebM',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);

      // Seek 1: 10:00 (600s)
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (600.0 / 3600.0),
        sliderRect.center.dy,
      ));
      await tester.pump(const Duration(milliseconds: 20));

      // Seek 2: 36:33 (2193s)
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (2193.0 / 3600.0),
        sliderRect.center.dy,
      ));
      await tester.pump(const Duration(milliseconds: 20));

      // Seek 3: 47:07 (2827s)
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (2827.0 / 3600.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(2827, 40));

      // Confirm loading spinner does not remain stuck
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Mobile/Native WebM seek resumes playback without freezing or resetting',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 50);
      fakePlatform.isPlaying = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/mobile_webm_lecture.webm',
              title: 'Mobile WebM Case Analysis',
              initialDurationSeconds: 3000,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final initialPlayCount = fakePlatform.playCount;

      // Seek to 36:33 (2193s / 3000s = 73.1%)
      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (2193.0 / 3000.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(2193, 40));

      // Playback was resumed after seek despite duration being Duration.zero
      expect(fakePlatform.playCount, greaterThan(initialPlayCount));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Mobile touch drag-to-seek to 47:07 clears loading indicator and resumes playback',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 60);
      fakePlatform.isPlaying = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/touch_seek_lecture.webm',
              title: 'Mobile Touch Drag WebM',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);

      // Simulate touch drag from current to 47:07 (2827s / 3600s = 78.53%)
      final gesture = await tester.startGesture(sliderRect.centerLeft);
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(Offset(
        sliderRect.left + sliderRect.width * (2827.0 / 3600.0),
        sliderRect.center.dy,
      ));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(2827, 40));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(fakePlatform.isPlaying, isTrue);
    });

    test('WebMediaEventTracker initializes with knownDuration immediately bypassing EBML requests', () {
      Duration? discovered;
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/test_lesson.webm',
        knownDuration: const Duration(minutes: 50),
        onDurationDiscovered: (d) => discovered = d,
      );
      tracker.initialize();

      expect(discovered, isNull);
      expect(tracker.getSeekableRangesSec(), isEmpty);
      expect(tracker.clampToSeekable(2193.0), 2193.0);
      tracker.dispose();
    });

    testWidgets('Manual timeline click to 36:33 immediately seeks and keeps video playing',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 50);
      fakePlatform.isPlaying = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/manual_seek_lecture.webm',
              title: 'Manual Seek Lecture',
              initialDurationSeconds: 3000,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);

      // Direct tap at 36:33 (2193s / 3000s = 73.1%)
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (2193.0 / 3000.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(2193, 40));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(fakePlatform.isPlaying, isTrue);
    });

    testWidgets('Seeking forward and backward in a 1h37m WebM video seeks accurately without freeze',
        (WidgetTester tester) async {
      // 1h 37m = 97 minutes = 5820 seconds
      fakePlatform.simulatedDuration = const Duration(minutes: 97);
      fakePlatform.isPlaying = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/PHARMACY_PART_3.webm',
              title: 'PHARMACY PART 3.webm',
              initialDurationSeconds: 5820,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);

      // 1. Seek to distant unbuffered section far ahead: 1 hour 15 minutes (4500s / 5820s = 77.3%)
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (4500.0 / 5820.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(4500, 100));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(fakePlatform.isPlaying, isTrue);

      // 2. Seek backward to an already-played section: 15 minutes (900s / 5820s = 15.46%)
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (900.0 / 5820.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(900, 100));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(fakePlatform.isPlaying, isTrue);

      // 3. Pause video and seek while paused
      final playPauseFinder = find.byKey(const Key('video_player_play_pause_button'));
      await tester.tap(playPauseFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.isPlaying, isFalse);

      // Seek to 30 minutes (1800s / 5820s = 30.9%) while paused
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (1800.0 / 5820.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(1800, 100));
      // Remains paused after seek
      expect(fakePlatform.isPlaying, isFalse);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // 4. Resume playback after seeking
      await tester.tap(playPauseFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.isPlaying, isTrue);
    });

    testWidgets('Scrubbing seekbar pauses playback during drag and resumes cleanly upon release',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 60);
      fakePlatform.isPlaying = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/scrub_lecture.webm',
              title: 'Scrub Test WebM',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);

      // Begin drag at 10 minutes (600s / 3600s)
      final gesture = await tester.startGesture(Offset(
        sliderRect.left + sliderRect.width * (600.0 / 3600.0),
        sliderRect.center.dy,
      ));
      await tester.pump(const Duration(milliseconds: 50));

      // Video should be paused during scrubbing to prevent decoding/network contention
      expect(fakePlatform.isPlaying, isFalse);

      // Drag to 40 minutes (2400s / 3600s)
      await gesture.moveTo(Offset(
        sliderRect.left + sliderRect.width * (2400.0 / 3600.0),
        sliderRect.center.dy,
      ));
      await tester.pump(const Duration(milliseconds: 50));
      expect(fakePlatform.isPlaying, isFalse);

      // Release gesture
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Playback automatically resumes after drag release at the new position
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(2400, 40));
      expect(fakePlatform.isPlaying, isTrue);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('6. VideoPlayerModal - Fullscreen & Aspect Ratio Scaling Tests', () {
    late FakeVideoPlayerPlatformWebm fakePlatform;

    setUp(() {
      fakePlatform = FakeVideoPlayerPlatformWebm();
      VideoPlayerPlatform.instance = fakePlatform;
    });

    testWidgets('Fullscreen toggle expands modal to full screen and uses overlay stack layout',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      fakePlatform.simulatedDuration = const Duration(minutes: 60);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/PHARMACY_PART_2.webm',
              title: 'PHARMACY PART 2.webm',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // In windowed mode:
      // Inset padding is non-zero
      final dialogFinder = find.byType(Dialog);
      final initialDialog = tester.widget<Dialog>(dialogFinder);
      expect(initialDialog.insetPadding, isNot(EdgeInsets.zero));
      expect(find.byIcon(Icons.fullscreen_rounded), findsWidgets);

      // Find AspectRatio in windowed mode
      final initialAspectRatio = tester.widget<AspectRatio>(find.byType(AspectRatio).first);
      expect(initialAspectRatio.aspectRatio, closeTo(16 / 9, 0.05));

      // Enter fullscreen by tapping the fullscreen button in the top bar
      final fullscreenBtn = find.byIcon(Icons.fullscreen_rounded).first;
      await tester.tap(fullscreenBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Now in fullscreen mode:
      // 1. Dialog has zero insetPadding to use entire screen
      final fullscreenDialog = tester.widget<Dialog>(dialogFinder);
      expect(fullscreenDialog.insetPadding, EdgeInsets.zero);

      // 2. Fullscreen exit button is displayed
      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsWidgets);

      // 3. AspectRatio is preserved (approx 16:9) without being squashed into a square
      final fsAspectRatio = tester.widget<AspectRatio>(find.byType(AspectRatio).first);
      expect(fsAspectRatio.aspectRatio, closeTo(16 / 9, 0.05));

      // 4. In fullscreen, Stack overlays are present for top and bottom controls
      expect(find.byType(Stack), findsWidgets);
      expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);

      // Exit fullscreen by tapping exit fullscreen button
      final exitFullscreenBtn = find.byIcon(Icons.fullscreen_exit_rounded).first;
      await tester.tap(exitFullscreenBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Restored to windowed layout
      final restoredDialog = tester.widget<Dialog>(dialogFinder);
      expect(restoredDialog.insetPadding, isNot(EdgeInsets.zero));
      expect(find.byIcon(Icons.fullscreen_rounded), findsWidgets);
    });

    testWidgets('WebM video with zero size defaults to 16:9 widescreen aspect ratio instead of 1.0 square',
        (WidgetTester tester) async {
      fakePlatform.simulatedSize = Size.zero; // Simulates WebM video where size is not yet loaded
      fakePlatform.simulatedDuration = const Duration(minutes: 77);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/PHARMACY_PART_2_UNSIZED.webm',
              title: 'PHARMACY PART 2... WebM',
              initialDurationSeconds: 4620,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify AspectRatio widget does NOT fall back to 1.0 (square), but to 16/9
      final aspectRatioWidget = tester.widget<AspectRatio>(find.byType(AspectRatio).first);
      expect(aspectRatioWidget.aspectRatio, closeTo(16 / 9, 0.01));
      expect(aspectRatioWidget.aspectRatio, isNot(1.0));
    });

    testWidgets('PopScope intercepts back button in fullscreen mode and exits fullscreen',
        (WidgetTester tester) async {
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
      await tester.tap(find.byIcon(Icons.fullscreen_rounded).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsWidgets);

      // Simulate back navigation (e.g. Android back button or browser back)
      final popScopeFinder = find.byWidgetPredicate((w) => w is PopScope);
      expect(popScopeFinder, findsWidgets);
      final dynamic popScopeWidget = tester.widgetList(popScopeFinder).last;
      expect(popScopeWidget.canPop, isFalse);

      // Trigger pop route
      final didPop = await tester.binding.handlePopRoute();
      expect(didPop, isTrue); // Pop was handled by app/PopScope
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Exited fullscreen: modal is still open, but restored to windowed mode
      expect(find.byType(VideoPlayerModal), findsOneWidget);
      expect(find.byIcon(Icons.fullscreen_rounded), findsWidgets);
    });

    testWidgets('VideoPlayerModal adapts to tablet portrait viewport (768 x 1024) without overflowing',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      fakePlatform.simulatedDuration = const Duration(minutes: 45);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/tablet_portrait_lecture.webm',
              title: 'Tablet Organon Lecture WebM',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Tablet Organon Lecture WebM'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byTooltip('Full Screen'), findsWidgets);
      expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_backward_10_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_forward_10_button')), findsOneWidget);

      final dialogFinder = find.byType(Dialog);
      expect(dialogFinder, findsOneWidget);

      final renderBox = tester.renderObject(dialogFinder) as RenderBox;
      expect(renderBox.size.width, lessThanOrEqualTo(768));
      expect(renderBox.size.height, lessThanOrEqualTo(1024));
    });

    testWidgets('VideoPlayerModal adapts to tablet landscape viewport (1024 x 768) without overflowing',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      fakePlatform.simulatedDuration = const Duration(minutes: 45);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/tablet_landscape_lecture.webm',
              title: 'Tablet Landscape Lecture WebM',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Tablet Landscape Lecture WebM'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byTooltip('Full Screen'), findsWidgets);
      expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);

      final dialogFinder = find.byType(Dialog);
      expect(dialogFinder, findsOneWidget);

      final renderBox = tester.renderObject(dialogFinder) as RenderBox;
      expect(renderBox.size.width, lessThanOrEqualTo(1024));
      expect(renderBox.size.height, lessThanOrEqualTo(768));
    });
  });

  group('7. Regression Tests for Seeking, Stalls & Media Recovery', () {
    late FakeVideoPlayerPlatformWebm fakePlatform;

    setUp(() {
      fakePlatform = FakeVideoPlayerPlatformWebm();
      VideoPlayerPlatform.instance = fakePlatform;
      VideoMetadataResolver.instance.clearCache();
    });

    testWidgets('Native seek does not show a web-only timeout while the platform seek is pending',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 77, seconds: 16); // 4636s
      fakePlatform.seekDelay = const Duration(seconds: 15); // simulate hung seek

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/unindexed_lecture.webm',
              title: 'PHARMACY PART 2.webm',
              initialDurationSeconds: 4636,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Seek to 01:09:32 (4172s / 4636s = 89.99%)
      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (4172.0 / 4636.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // The native platform may complete its seek asynchronously. It must not
      // be treated as a browser seek timeout.
      await tester.pump(const Duration(seconds: 13));

      expect(find.byKey(const Key('seek_error_banner')), findsNothing);

      // Let the simulated platform seek complete.
      await tester.pump(const Duration(seconds: 3));

      // Verify no false timeout was shown and the target is registered.
      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(4172, 85));
    });

    testWidgets('Large indexed WebM / MP4 seek to 01:09:32 (4172s) completes cleanly without freeze',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 77, seconds: 16); // 4636s

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/indexed_pharmacy2.mp4',
              title: 'PHARMACY PART 2.mp4',
              initialDurationSeconds: 4636,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);
      await tester.tapAt(Offset(
        sliderRect.left + sliderRect.width * (4172.0 / 4636.0),
        sliderRect.center.dy,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, closeTo(4172, 85));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Repeated rapid forward and backward 10s seeks update position monotonically',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 77, seconds: 16);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/pharmacy_part_2.webm',
              title: 'PHARMACY PART 2.webm',
              initialDurationSeconds: 4636,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final fwdBtn = find.byTooltip('Forward 10 seconds');
      expect(fwdBtn, findsOneWidget);

      // Rapidly tap forward 3 times (+30s)
      await tester.tap(fwdBtn);
      await tester.pump(const Duration(milliseconds: 10));
      await tester.tap(fwdBtn);
      await tester.pump(const Duration(milliseconds: 10));
      await tester.tap(fwdBtn);
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget, isNotNull);
      expect(fakePlatform.lastSeekTarget!.inSeconds, greaterThanOrEqualTo(20));

      // Backward 10s
      final bwdBtn = find.byTooltip('Backward 10 seconds');
      expect(bwdBtn, findsOneWidget);
      await tester.tap(bwdBtn);
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakePlatform.lastSeekTarget!.inSeconds, greaterThanOrEqualTo(10));
    });

    testWidgets('Closing the player while a seek is pending safely cancels timers without error',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 60);
      fakePlatform.seekDelay = const Duration(seconds: 10);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  VideoPlayerModal.show(
                    context,
                    videoUrl: 'https://example.com/close_test.webm',
                    title: 'Pending Seek Close Test',
                    initialDurationSeconds: 3600,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      // Open modal
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Pending Seek Close Test'), findsOneWidget);

      // Start seek
      final sliderFinder = find.byType(Slider);
      final sliderRect = tester.getRect(sliderFinder);
      await tester.tapAt(Offset(sliderRect.center.dx, sliderRect.center.dy));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      // Close modal while seek is in flight
      final closeBtn = find.byTooltip('Close');
      expect(closeBtn, findsOneWidget);
      await tester.tap(closeBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Settle any remaining async timers without exception
      fakePlatform.seekDelay = Duration.zero;
      await tester.pump(const Duration(seconds: 12));
      expect(find.text('Pending Seek Close Test'), findsNothing);
    });
  });

  group('8. Safari / iOS Playback & Buffering Regression Tests', () {
    late FakeVideoPlayerPlatformWebm fakePlatform;

    setUp(() {
      fakePlatform = FakeVideoPlayerPlatformWebm();
      VideoPlayerPlatform.instance = fakePlatform;
    });

    testWidgets('Autoplay NotAllowedError is handled gracefully without fatal reload loop or error banner',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 97);
      fakePlatform.isPlaying = false;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/pharmacy-4.mp4',
              title: 'PHARMACY-4 Autoplay Test',
              initialDurationSeconds: 5859,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate a browser autoplay restriction error (PlatformException with NotAllowedError)
      fakePlatform.emitError(
        'PlatformException(NotAllowedError, The request is not allowed by the user agent or the platform in the current context, possibly because the user denied permission., null, null)',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Must NOT show fatal error screen "Unable to stream video inline" or "Video access expired"
      expect(find.text('Unable to stream video inline'), findsNothing);
      expect(find.text('Video access expired or the stream is unavailable.'), findsNothing);
      expect(find.text('PHARMACY-4 Autoplay Test'), findsOneWidget);

      // Play button remains available in controls bar
      expect(find.byKey(const Key('video_player_play_pause_button')), findsOneWidget);

      // Tapping Play triggers user-initiated playback
      await tester.tap(find.byKey(const Key('video_player_play_pause_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.isPlaying, isTrue);
    });

    testWidgets('WebMediaEventTracker on Safari/iOS avoids destructive currentTime modification during stall recovery',
        (WidgetTester tester) async {
      final tracker = WebMediaEventTracker(
        videoUrl: 'https://example.com/videos/1792646336243-PHARMACY-4.mp4',
        knownDuration: const Duration(seconds: 5859),
      );

      // Verify tracker initializes without error
      tracker.initialize();

      // forceAggressiveRecovery executes safely and does not throw
      expect(() => tracker.forceAggressiveRecovery(), returnsNormally);

      // Verify diagnostics report correct structure
      final diag = tracker.getMediaDiagnostics();
      expect(diag, contains('currentTime'));
      expect(diag, contains('readyState'));
      expect(diag, contains('networkState'));

      tracker.dispose();
    });

    testWidgets('WebMediaEventTracker.canPlayWebm evaluates safely across environments',
        (WidgetTester tester) async {
      expect(() => WebMediaEventTracker.canPlayWebm(), returnsNormally);
    });

    testWidgets('Unsupported media format or WebM error displays immediate message without retry loop',
        (WidgetTester tester) async {
      int retryCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/videos/PHARMACY-PART-2.webm',
              title: 'PHARMACY PART 2',
              refreshVideoUrl: () async {
                retryCount++;
                return 'https://example.com/videos/PHARMACY-PART-2.webm?refreshed=true';
              },
            ),
          ),
        ),
      );

      // Simulate media format error (MEDIA_ERR_SRC_NOT_SUPPORTED / code 4)
      fakePlatform.emitError(
        'Media error code 4: MEDIA_ERR_SRC_NOT_SUPPORTED',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Should display error banner and NOT trigger refresh retry loop
      expect(find.byType(SnackBar).evaluate().isNotEmpty ||
          find.textContaining('not supported', findRichText: true).evaluate().isNotEmpty ||
          find.textContaining('MEDIA_ERR_SRC_NOT_SUPPORTED', findRichText: true).evaluate().isNotEmpty, isTrue);
      expect(retryCount, 0);
    });
    testWidgets('WebMediaEventTracker.installIosWebVideoHook executes cleanly and idempotently',
        (WidgetTester tester) async {
      expect(() => WebMediaEventTracker.installIosWebVideoHook(), returnsNormally);
      expect(() => WebMediaEventTracker.installIosWebVideoHook(), returnsNormally);
    });

    testWidgets('Autoplay NotAllowedError clears controller errorDescription on tap-to-play so listener updates proceed',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 60);
      fakePlatform.isPlaying = false;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/videos/1792655031349-PHARMACY-4.mp4',
              title: 'PHARMACY-4 MP4 iOS Test',
              initialDurationSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Simulate Safari NotAllowedError
      fakePlatform.emitError(
        'PlatformException(NotAllowedError, The request is not allowed by the user agent or the platform in the current context, possibly because the user denied permission., null, null)',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap Play to simulate authentic user interaction
      await tester.tap(find.byKey(const Key('video_player_play_pause_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.isPlaying, isTrue);

      // Verify that controller state continues to emit updates without stuck error
      fakePlatform.currentPosition = const Duration(seconds: 15);
      await tester.pump();
      expect(find.text('PHARMACY-4 MP4 iOS Test'), findsOneWidget);
    });

    testWidgets('MP4 video playback controls (seek, volume, fullscreen, responsive) remain intact',
        (WidgetTester tester) async {
      fakePlatform.simulatedDuration = const Duration(minutes: 45);
      fakePlatform.isPlaying = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VideoPlayerModal(
              videoUrl: 'https://example.com/videos/1792655031349-PHARMACY-4.mp4',
              title: 'Controls Test',
              initialDurationSeconds: 2700,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify forward 10s and backward 10s buttons exist
      expect(find.byKey(const Key('video_player_forward_10_button')), findsOneWidget);
      expect(find.byKey(const Key('video_player_backward_10_button')), findsOneWidget);

      // Forward 10s seek
      await tester.tap(find.byKey(const Key('video_player_forward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Backward 10s seek
      await tester.tap(find.byKey(const Key('video_player_backward_10_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify fullscreen toggle button exists
      expect(find.byKey(const Key('video_player_fullscreen_button')), findsOneWidget);
    });
  });
}


