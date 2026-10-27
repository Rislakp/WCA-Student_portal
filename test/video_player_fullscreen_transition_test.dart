import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';

class MockVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  int _nextTextureId = 0;
  bool isPlaying = false;
  Duration currentPosition = Duration.zero;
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

  @override
  Future<void> seekTo(int textureId, Duration position) async {
    currentPosition = position;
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
            duration: const Duration(seconds: 120),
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

  @override
  Widget buildView(int textureId) {
    return const SizedBox(
      key: Key('mock_video_surface_view'),
      width: 320,
      height: 180,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockVideoPlayerPlatform mockPlatform;

  setUp(() {
    mockPlatform = MockVideoPlayerPlatform();
    VideoPlayerPlatform.instance = mockPlatform;
  });

  Widget buildTestWidget({String videoUrl = 'https://example.com/test_video.mp4'}) {
    return MaterialApp(
      home: Scaffold(
        body: VideoPlayerModal(
          title: 'Test Lecture Video',
          videoUrl: videoUrl,
        ),
      ),
    );
  }

  testWidgets('Video initializes in windowed mode and renders video surface', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Test Lecture Video'), findsOneWidget);
    expect(find.byKey(const Key('active_wca_video_player')), findsOneWidget);
    expect(find.byKey(const Key('video_player_fullscreen_button')), findsOneWidget);
  });

  testWidgets('Tapping fullscreen toggles layout without recreating video element', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final fullscreenButtonFinder = find.byKey(const Key('video_player_fullscreen_button'));
    expect(fullscreenButtonFinder, findsOneWidget);

    // Initial state: Windowed mode has title in windowed top bar
    expect(find.text('Test Lecture Video'), findsOneWidget);

    // Tap fullscreen button to enter fullscreen
    await tester.tap(fullscreenButtonFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The persistent video player element with active_wca_video_player key MUST still exist
    expect(find.byKey(const Key('active_wca_video_player')), findsOneWidget);

    // Tap fullscreen button again to exit fullscreen
    await tester.tap(fullscreenButtonFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byKey(const Key('active_wca_video_player')), findsOneWidget);
    expect(find.text('Test Lecture Video'), findsOneWidget);
  });

  testWidgets('Rapid repeated fullscreen taps are safely debounced without errors', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final fullscreenButtonFinder = find.byKey(const Key('video_player_fullscreen_button'));

    // Perform 4 rapid taps in quick succession without waiting for transition duration
    await tester.tap(fullscreenButtonFinder);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(fullscreenButtonFinder);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(fullscreenButtonFinder);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(fullscreenButtonFinder);
    await tester.pump();

    // Settle transition timers
    await tester.pump(const Duration(milliseconds: 900));

    // Player state must remain consistent and not crashed
    expect(find.byKey(const Key('active_wca_video_player')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PopScope back gesture in fullscreen mode exits fullscreen first', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => const VideoPlayerModal(
                      title: 'Dialog Test Video',
                      videoUrl: 'https://example.com/test_dialog.mp4',
                    ),
                  );
                },
                child: const Text('Open Modal'),
              );
            },
          ),
        ),
      ),
    );

    // Open the modal
    await tester.tap(find.text('Open Modal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Dialog Test Video'), findsOneWidget);

    // Enter fullscreen
    final fullscreenBtn = find.byKey(const Key('video_player_fullscreen_button'));
    await tester.tap(fullscreenBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Simulate system back button / pop invocation
    final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
    await widgetsAppState.didPopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // The modal should STILL be open, but now in windowed mode (not completely closed)
    expect(find.text('Dialog Test Video'), findsOneWidget);
    expect(find.byKey(const Key('active_wca_video_player')), findsOneWidget);
  });

  testWidgets('Orientation lock failure or unsupported platform degrades gracefully without errors', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1280)); // Mobile portrait dimensions
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final fullscreenBtn = find.byKey(const Key('video_player_fullscreen_button'));
    expect(fullscreenBtn, findsOneWidget);

    // Enter fullscreen: triggers orientation locking logic safely
    await tester.tap(fullscreenBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byKey(const Key('active_wca_video_player')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Exit fullscreen: unlocks orientation safely
    await tester.tap(fullscreenBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byKey(const Key('active_wca_video_player')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
