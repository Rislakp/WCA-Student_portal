import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/foundation.dart';
import 'package:universal_html/html.dart' as html;
import 'package:universal_html/js.dart' as js;
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/services/media_access_service.dart';
import 'package:student_frontend/services/video_metadata_resolver.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'package:student_frontend/utils/media_duration_formatter.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';
import 'package:student_frontend/utils/video_request_logger.dart';

enum _SkipFeedback { none, backward, forward }

class VideoPlayerModal extends StatefulWidget {
  final String videoUrl;
  final String title;
  final int? initialDurationSeconds;
  final Duration? initialPosition;
  final Future<String> Function()? refreshVideoUrl;
  final Future<String> Function()? urlResolver;
  final void Function(double progressSeconds, double durationSeconds)? onProgress;

  const VideoPlayerModal({
    super.key,
    this.videoUrl = '',
    required this.title,
    this.initialDurationSeconds,
    this.initialPosition,
    this.refreshVideoUrl,
    this.urlResolver,
    this.onProgress,
  });

  static Future<void> show(
    BuildContext context, {
    String videoUrl = '',
    required String title,
    int? initialDurationSeconds,
    Duration? initialPosition,
    Future<String> Function()? refreshVideoUrl,
    Future<String> Function()? urlResolver,
    void Function(double progressSeconds, double durationSeconds)? onProgress,
  }) {
    final resolved = videoUrl.isNotEmpty ? DocumentViewerUtils.resolveUrl(videoUrl) : '';
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => VideoPlayerModal(
        videoUrl: resolved,
        title: title,
        initialDurationSeconds: initialDurationSeconds,
        initialPosition: initialPosition,
        refreshVideoUrl: refreshVideoUrl,
        urlResolver: urlResolver,
        onProgress: onProgress,
      ),
    );
  }

  static String resolveRenditionUrl(String baseUrl, String quality) =>
      _VideoPlayerModalState.resolveRenditionUrl(baseUrl, quality);

  @override
  State<VideoPlayerModal> createState() => _VideoPlayerModalState();
}

class _VideoPlayerModalState extends State<VideoPlayerModal>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static int _sessionCounter = 0;
  late final String _sessionId;
  VideoPlayerController? _controller;
  WebMediaEventTracker? _webTracker;
  Timer? _initTimeoutTimer;
  Timer? _seekSafetyTimer;
  Timer? _bufferingWatchdogTimer;
  Timer? _cookieRefreshTimer;
  DateTime? _lastCookieRefreshTime;
  int _softStallRecoveryAttempts = 0;
  final MediaAccessService _mediaAccessService = MediaAccessService();
  @visibleForTesting
  DateTime? get lastCookieRefreshTime => _lastCookieRefreshTime;

  bool _isInitialized = false;
  bool _hasError = false;
  String _errorMessage = '';
  bool _isRetrying = false;
  int _runtimeRetryCount = 0;
  DateTime? _bufferingStartedAt;
  bool _isFullScreen = false;
  final GlobalKey _videoSurfaceKey = GlobalKey(debugLabel: 'wca_video_surface_key');
  bool _isTogglingFullScreen = false;
  Timer? _fullscreenDebounceTimer;
  Timer? _playbackVerificationTimer;
  StreamSubscription<html.Event>? _fullscreenSubscription;
  StreamSubscription<html.Event>? _visibilitySubscription;
  // iOS Safari only: subscription for webkitendfullscreen on the <video> element
  StreamSubscription<html.Event>? _iosWebkitFullscreenSubscription;
  bool _showRotationHintBanner = false;
  Timer? _rotationHintTimer;

  void _showRotationHint() {
    _rotationHintTimer?.cancel();
    if (mounted) {
      setState(() => _showRotationHintBanner = true);
      _rotationHintTimer = Timer(const Duration(milliseconds: 3200), () {
        if (mounted && _showRotationHintBanner) {
          setState(() => _showRotationHintBanner = false);
        }
      });
    }
  }

  // Playback & duration state
  Duration? _duration;
  Duration _position = Duration.zero;
  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _isSeeking = false;

  // Drag-to-seek state
  bool _isDragging = false;
  double _dragPositionMs = 0.0;
  bool _wasPlayingBeforeDrag = false;

  // Preserved playback position & concurrency tracking
  Duration? _savedPlaybackPosition;
  bool _isTogglingPlayPause = false;
  bool _downloadRestrictionsApplied = false;
  DateTime? _lastProgressSent;
  int _activeSeekId = 0;
  int _activeInitId = 0;
  double? _discoveredAspectRatio;
  String? _seekErrorMessage;
  double? _lastAttemptedSeekMs;
  double? _settlingSeekTargetMs;
  Timer? _nativeSeekSettleTimer;
  bool _isPlayerInitializing = false;
  String _selectedQuality = 'Auto';
  String _currentResolvedUrl = '';

  // Centralized serialized seek queue state (coalesces rapid seeks & skips)
  bool _isSeekExecuting = false;
  double? _pendingSeekTargetMs;
  bool? _pendingSeekPlayAfter;
  Duration? _pendingSkipTarget;
  bool? _skipWasPlaying;

  // Skip feedback overlay animation
  _SkipFeedback _skipFeedback = _SkipFeedback.none;
  late final AnimationController _skipFadeController;
  late final Animation<double> _skipFadeAnimation;
  Timer? _skipFeedbackTimer;

  // YouTube-style center playback controls (Backward 10s, Play/Pause, Forward 10s)
  bool _showCenterControls = false;
  late final AnimationController _centerControlsFadeController;
  late final Animation<double> _centerControlsFadeAnimation;
  Timer? _centerControlsInactivityTimer;

  @override
  void initState() {
    super.initState();
    _sessionId = 'vsession_${++_sessionCounter}_${DateTime.now().millisecondsSinceEpoch}';
    debugPrint('[VideoPlayerModal][$_sessionId] Opening video modal for "${widget.title}"');
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb) {
      WebMediaEventTracker.installIosWebVideoHook();
      _visibilitySubscription = html.document.onVisibilityChange.listen((_) {
        _handleVisibilityChanged();
      });
    }
    if (widget.initialDurationSeconds != null &&
        widget.initialDurationSeconds! > 0) {
      _duration = Duration(seconds: widget.initialDurationSeconds!);
    } else {
      final cachedSec =
          VideoMetadataResolver.instance.getCachedDuration(widget.videoUrl);
      if (cachedSec != null && cachedSec > 0) {
        _duration = Duration(milliseconds: (cachedSec * 1000).round());
      }
    }

    if (widget.initialPosition != null && widget.initialPosition! > Duration.zero) {
      _savedPlaybackPosition = widget.initialPosition;
      _position = widget.initialPosition!;
    }

    _initPlayer();
    if (kIsWeb) {
      _fullscreenSubscription = html.document.onFullscreenChange.listen((_) {
        if (!mounted) return;
        final isBrowserFullscreen = html.document.fullscreenElement != null;
        if (isBrowserFullscreen) {
          _lockOrientationLandscapeSafe();
        } else {
          _unlockOrientationSafe();
        }

        if (_isFullScreen != isBrowserFullscreen) {
          final wasPlaying = _isPlaying || (_controller?.value.isPlaying ?? false);
          setState(() {
            _isFullScreen = isBrowserFullscreen;
          });
          _applyFullScreenState(isBrowserFullscreen, fromBrowserEvent: true);
          if (wasPlaying) {
            _playbackVerificationTimer?.cancel();
            _playbackVerificationTimer = Timer(const Duration(milliseconds: 80), () {
              if (mounted && wasPlaying && _controller != null && !_controller!.value.isPlaying) {
                _controller!.play();
                _webTracker?.play();
              }
            });
          }
        }
      });
    }

    _skipFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _skipFadeAnimation = CurvedAnimation(
      parent: _skipFadeController,
      curve: Curves.easeOut,
    );

    _centerControlsFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _centerControlsFadeAnimation = CurvedAnimation(
      parent: _centerControlsFadeController,
      curve: Curves.easeOut,
    );
  }

  @override
  void didUpdateWidget(VideoPlayerModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _controller?.removeListener(_playerListener);
      _controller?.dispose();
      _controller = null;
      _webTracker?.dispose();
      _webTracker = null;
      _savedPlaybackPosition = null;
      _position = Duration.zero;
      _duration = null;
      _isInitialized = false;
      _hasError = false;
      _errorMessage = '';
      _runtimeRetryCount = 0;
      _cookieRefreshTimer?.cancel();
      _cookieRefreshTimer = null;
      _softStallRecoveryAttempts = 0;
      _initPlayer();
    }
  }

  /// Manages buffering spinner state with a 15-second safety failsafe
  /// to ensure the student is never permanently trapped behind an orphaned spinner.
  void _setBuffering(bool buffering) {
    if (!mounted) return;
    if (buffering) {
      if (!_isBuffering) {
        setState(() => _isBuffering = true);
        _bufferingStartedAt = DateTime.now();
      }
      _bufferingWatchdogTimer?.cancel();
      final elapsed = _bufferingStartedAt != null
          ? DateTime.now().difference(_bufferingStartedAt!).inSeconds
          : 0;
      final remaining = (15 - elapsed).clamp(1, 15);
      _bufferingWatchdogTimer = Timer(Duration(seconds: remaining), () {
        if (mounted && _isBuffering) {
          setState(() {
            _isBuffering = false;
            if (_isPlaying && !_hasError) {
              _seekErrorMessage = 'Buffering is taking longer than expected. Tap Retry to reconnect.';
            }
          });
        }
      });
    } else {
      _bufferingStartedAt = null;
      _bufferingWatchdogTimer?.cancel();
      if (_isBuffering) {
        setState(() => _isBuffering = false);
      }
    }
  }

  bool _isMobileEnv() {
    if (mounted) {
      try {
        if (MediaQuery.of(context).size.width <= 1024) return true;
      } catch (_) {}
    }
    if (kIsWeb) {
      try {
        final ua = html.window.navigator.userAgent.toLowerCase();
        if (ua.contains('mobile') ||
            ua.contains('android') ||
            ua.contains('iphone') ||
            ua.contains('ipad') ||
            ua.contains('tablet') ||
            ((html.window.navigator.maxTouchPoints ?? 0) > 0 &&
                (html.window.innerWidth ?? 1200) <= 1024)) {
          return true;
        }
        final w = html.window.innerWidth;
        if (w != null && w <= 1024) return true;
      } catch (_) {}
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  static bool _isWebmUrl(String url) {
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.webm') || url.toLowerCase().contains('.webm');
  }

  static bool _isMp4Url(String url) {
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.mp4') || url.toLowerCase().contains('.mp4');
  }

  static bool _isM4vUrl(String url) {
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.m4v') || url.toLowerCase().contains('.m4v');
  }

  static bool _isHlsUrl(String url) {
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.m3u8') || clean.contains('.m3u8');
  }

  static String resolveRenditionUrl(String baseUrl, String quality) {
    if (quality == 'Auto') return baseUrl;
    final clean = baseUrl.split('?').first.toLowerCase();
    // If HLS master playlist with variant playlists (e.g., master.m3u8 -> 360p.m3u8 / 480p.m3u8)
    if (clean.endsWith('master.m3u8')) {
      final q = quality.toLowerCase();
      final qIndex = baseUrl.indexOf('master.m3u8');
      if (qIndex != -1) {
        return baseUrl.replaceRange(qIndex, qIndex + 'master.m3u8'.length, '$q.m3u8');
      }
    }
    // If multi-rendition MP4 pattern (_360p, _480p)
    final uri = Uri.tryParse(baseUrl);
    if (uri != null) {
      final path = uri.path;
      final q = quality.toLowerCase();
      if (path.toLowerCase().endsWith('.mp4') && !path.contains('_360p') && !path.contains('_480p')) {
        final newPath = '${path.substring(0, path.length - 4)}_$q.mp4';
        return uri.replace(path: newPath).toString();
      }
    }
    return baseUrl;
  }

  String _resolveRenditionUrl(String baseUrl, String quality) =>
      resolveRenditionUrl(baseUrl, quality);

  Future<void> _switchQuality(String quality) async {
    if (_selectedQuality == quality || _controller == null) return;
    final oldQuality = _selectedQuality;
    final savedPos = _position;
    final wasPlaying = _isPlaying;
    setState(() {
      _selectedQuality = quality;
    });

    final currentResolved = _currentResolvedUrl.isNotEmpty ? _currentResolvedUrl : widget.videoUrl;
    final newUrl = _resolveRenditionUrl(currentResolved, quality);
    if (newUrl == currentResolved) {
      debugPrint('[VideoPlayerModal][$_sessionId] Quality $quality selected (single stream / auto ABR managed)');
      return;
    }

    try {
      debugPrint('[VideoPlayerModal][$_sessionId] Switching quality to $quality (preserving pos: ${savedPos.inSeconds}s)');
      final uri = Uri.parse(newUrl);
      final isHls = _isHlsUrl(newUrl);
      final isMp4 = _isMp4Url(newUrl);
      final isM4v = _isM4vUrl(newUrl);
      final formatHint = isHls ? VideoFormat.hls : (isMp4 || isM4v) ? VideoFormat.other : null;

      _controller?.removeListener(_playerListener);
      final oldCtrl = _controller;
      _controller = null;
      oldCtrl?.pause().catchError((_) {});
      oldCtrl?.dispose();

      _currentResolvedUrl = newUrl;
      _controller = VideoPlayerController.networkUrl(
        uri,
        formatHint: formatHint,
      );
      await _controller!.initialize();
      if (kIsWeb) {
        // ignore: invalid_use_of_visible_for_testing_member
        _setupWebTracker(newUrl, playerId: _controller!.playerId);
      }
      _controller!.addListener(_playerListener);
      await _seekTo(savedPos);
      if (wasPlaying) {
        await _controller!.play();
        if (mounted) setState(() => _isPlaying = true);
      }
    } catch (e) {
      debugPrint('[VideoPlayerModal][$_sessionId] Quality switch error: $e – reverting to $oldQuality');
      if (mounted) setState(() => _selectedQuality = oldQuality);
    }
  }

  void _scheduleHlsCookieRefresh(String resolvedUrl) {
    _cookieRefreshTimer?.cancel();
    _cookieRefreshTimer = null;

    final isHls = resolvedUrl.contains('.m3u8') || resolvedUrl.contains('/hls/');
    if (!isHls) return;

    final match = RegExp(r'/hls/([^/?#]+)').firstMatch(resolvedUrl);
    final videoId = match?.group(1);
    if (videoId == null || videoId.isEmpty) return;

    // Refresh cookies at 75% of 6-hour TTL (4.5 hours = 16200 seconds)
    const refreshInterval = Duration(hours: 4, minutes: 30);
    _lastCookieRefreshTime = DateTime.now();

    _cookieRefreshTimer = Timer.periodic(refreshInterval, (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final success = await _mediaAccessService.refreshHlsCookies(videoId: videoId);
      if (success) {
        _lastCookieRefreshTime = DateTime.now();
        debugPrint('[VideoPlayerModal] Successfully refreshed HLS signed cookies for $videoId');
      } else {
        debugPrint('[VideoPlayerModal] Cookie refresh failed for $videoId; playback continues on active session');
      }
    });
  }

  void _setupWebTracker(String resolved, {int? playerId}) {
    if (!kIsWeb) return;
    _webTracker?.dispose();
    // ignore: invalid_use_of_visible_for_testing_member
    final effectivePlayerId = playerId ?? _controller?.playerId;
    _webTracker = WebMediaEventTracker(
      videoUrl: resolved,
      playerId: effectivePlayerId,
      sessionId: _sessionId,
      knownDuration: _duration,
      isPlaybackExpected: () => _isPlaying,
      onDimensionsDiscovered: (w, h) {
        if (!mounted) return;
        if (w > 0 && h > 0) {
          final ratio = w / h;
          if (_discoveredAspectRatio != ratio) {
            setState(() {
              _discoveredAspectRatio = ratio;
            });
          }
        }
      },
      onDurationDiscovered: (discovered) {
        if (!mounted) return;
        if (MediaDurationFormatter.isValidDuration(discovered)) {
          setState(() {
            _duration = discovered;
          });
          _webTracker?.setKnownDuration(discovered);
          VideoMetadataResolver.instance.cacheDuration(
            resolved,
            discovered.inMilliseconds / 1000.0,
          );
        }
      },
      onPositionUpdate: (pos) {
        if (!mounted || _isDragging || _isSeeking) return;
        final changed = pos.inMilliseconds >= 0 && pos != _position;
        final dataReady = _webTracker?.isDataAvailableForPlayback() == true;
        if (changed || (_isBuffering && dataReady)) {
          setState(() {
            if (changed) _position = pos;
            if (dataReady || changed) _isBuffering = false;
          });
          if (pos > Duration.zero) {
            _savedPlaybackPosition = pos;
          }
          if (changed) {
            _maybeSendProgress(pos, _duration ?? _controller?.value.duration ?? Duration.zero);
          }
        }
      },
      onSeekStateChanged: (seeking) {
        if (!mounted) return;
        if (!seeking) {
          _seekSafetyTimer?.cancel();
          setState(() {
            _isSeeking = false;
            _isBuffering = false;
          });
        } else {
          setState(() => _isSeeking = true);
        }
      },
      onPlayStateChanged: (playing) {
        if (!mounted) return;
        if (_isPlaying != playing) {
          setState(() {
            _isPlaying = playing;
            if (playing) _isBuffering = false;
          });
        }
      },
      onCanPlay: () {
        if (!mounted) return;
        _initTimeoutTimer?.cancel();
        _seekSafetyTimer?.cancel();
        setState(() {
          _isInitialized = true;
          _isBuffering = false;
        });
      },
      onMediaError: (err) {
        if (!mounted) return;
        if (_isAutoplayNotAllowedError(err)) {
          debugPrint('[VideoPlayerModal] onMediaError: Autoplay NotAllowedError. Awaiting user tap.');
          setState(() {
            _isPlaying = false;
            _isBuffering = false;
          });
          _triggerCenterControls();
          return;
        }
        final isWebm = _isWebmUrl(resolved) || _isWebmUrl(widget.videoUrl);
        final isSafari = kIsWeb && WebMediaEventTracker.isSafariOrIos();
        final isIosPlatform = (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) || isSafari;
        final isSafariWebm = isIosPlatform && isWebm;
        final isFormatError = isSafariWebm ||
            (isWebm && (err.contains('code 4') || err.contains('MEDIA_ERR_SRC_NOT_SUPPORTED'))) ||
            (!isWebm && (err.contains('code 4') || err.contains('MEDIA_ERR_SRC_NOT_SUPPORTED')) &&
                widget.refreshVideoUrl == null);
        if (isFormatError) {
          _initTimeoutTimer?.cancel();
          setState(() {
            _hasError = true;
            _isRetrying = false;
            _errorMessage = isSafariWebm
                ? 'WebM video format is not supported on iOS devices. Please view on Chrome/Desktop or use an MP4 version.'
                : _formatFriendlyErrorMessage(err, isWebm: isWebm, isSafariOrIos: isIosPlatform);
          });
          return;
        }
        if (widget.refreshVideoUrl != null && _runtimeRetryCount < 2) {
          _runtimeRetryCount++;
          final curPos = _savedPlaybackPosition ?? _position;
          if (curPos > Duration.zero) {
            _savedPlaybackPosition = curPos;
          }
          setState(() {
            _isRetrying = true;
          });
          _initPlayer(refresh: true);
          return;
        }
        _initTimeoutTimer?.cancel();
        setState(() {
          _hasError = true;
          _isRetrying = false;
          _errorMessage = _formatFriendlyErrorMessage(
            err,
            isWebm: isWebm,
            isSafariOrIos: isIosPlatform,
          );
        });
      },
      onBufferingChanged: (buffering) {
        _setBuffering(buffering);
      },
      onEnded: () {
        if (!mounted) return;
        setState(() {
          _isPlaying = false;
          if (MediaDurationFormatter.isValidDuration(_duration)) {
            _position = _duration!;
          }
        });
      },
      onStallTimeout: () {
        if (!mounted) return;
        debugPrint('[VideoPlayerModal] Playback stall timeout reached. Checking recovery...');

        // 1. Never interfere with user scrubbing, seeking, or intentional pause
        if (_isSeeking || _isDragging || !_isPlaying) {
          return;
        }

        // 2. Check if playback has resumed or is progressing normally
        final isAdvancing = _controller != null &&
            _controller!.value.isPlaying &&
            !_controller!.value.isBuffering;
        if (isAdvancing) {
          _softStallRecoveryAttempts = 0;
          return;
        }

        final isWebm = _isWebmUrl(resolved) || _isWebmUrl(widget.videoUrl);
        final isSafariWebm = WebMediaEventTracker.isSafariOrIos() && isWebm;
        if (isSafariWebm) {
          setState(() {
            _hasError = true;
            _isRetrying = false;
            _errorMessage = 'WebM video format is not supported on iPhone Safari. Please view on Chrome/Desktop or use an MP4 version.';
          });
          return;
        }

        // 3. Attempt safe soft resynchronization before destructive controller recreation
        if (_softStallRecoveryAttempts < 2) {
          _softStallRecoveryAttempts++;
          debugPrint('[VideoPlayerModal] Attempting soft stall resynchronization ($_softStallRecoveryAttempts/2)...');
          _webTracker?.resyncPlayback();
          _controller?.play().catchError((_) {});
          return;
        }

        // 4. Escalate to controller recreation only as a last resort
        if (widget.refreshVideoUrl != null && _runtimeRetryCount < 2) {
          _runtimeRetryCount++;
          _softStallRecoveryAttempts = 0;
          final curPos = _savedPlaybackPosition ?? _position;
          if (curPos > Duration.zero) {
            _savedPlaybackPosition = curPos;
          }
          setState(() {
            _isRetrying = true;
          });
          _initPlayer(refresh: true);
        } else {
          _webTracker?.unwedgeAndReload();
          _controller?.play().catchError((_) {});
          if (_isBuffering) {
            setState(() {
              _isBuffering = false;
              _seekErrorMessage = 'Video playback stalled. Tap Retry to reconnect.';
            });
          }
        }
      },
      onWebkitFullscreenBegin: () {
        if (!mounted) return;
        if (!_isFullScreen) {
          setState(() => _isFullScreen = true);
        }
      },
      onWebkitFullscreenEnd: () {
        if (!mounted) return;
        if (_isFullScreen) {
          setState(() => _isFullScreen = false);
          _applyFullScreenState(false);
        }
      },
    )..initialize();
  }

  Future<void> _initPlayer({bool refresh = false}) async {
    if (_isPlayerInitializing && !refresh) {
      debugPrint('[VideoPlayerModal][$_sessionId] Skipping duplicate _initPlayer call: initialization already active');
      return;
    }
    _isPlayerInitializing = true;
    final int initId = ++_activeInitId;
    String resolved = '';
    try {
      if (_controller != null) {
        _controller?.removeListener(_playerListener);
        await _controller?.dispose();
        _controller = null;
      }
      if (_webTracker != null) {
        _webTracker?.dispose();
        _webTracker = null;
      }
      _downloadRestrictionsApplied = false;

      final refUri = Uri.tryParse(widget.videoUrl);
      final bool isDirectS3Host = refUri != null &&
          refUri.host.toLowerCase().endsWith('.amazonaws.com') &&
          (refUri.host.toLowerCase().contains('.s3.') ||
              refUri.host.toLowerCase().startsWith('s3.') ||
              refUri.host.toLowerCase().contains('s3-'));

      resolved = '';
      if (refresh && widget.refreshVideoUrl != null) {
        debugPrint('[VideoPlayerModal][$_sessionId] Refreshing signed URL');
        resolved = await widget.refreshVideoUrl!();
      } else if (!refresh &&
          widget.videoUrl.isNotEmpty &&
          !isDirectS3Host &&
          MediaAccessService.isSignedUrlActive(widget.videoUrl)) {
        // Fast path: reuse already active, valid signed CDN URL without extra network hop
        resolved = widget.videoUrl;
      } else if (widget.urlResolver != null) {
        resolved = await widget.urlResolver!();
      } else if (widget.videoUrl.isNotEmpty) {
        resolved = DocumentViewerUtils.resolveUrl(widget.videoUrl);
      }
      if (!mounted || initId != _activeInitId) return;
      if (resolved.isEmpty) {
        throw Exception('Video link is missing or empty.');
      }
      if (!resolved.startsWith('https://') && !resolved.startsWith('http://')) {
        throw Exception('Invalid media URL: Expected an absolute cloud URL (https://...).');
      }

      // Check for WebM on iOS / Safari early to prevent 30s-60s infinite loading loops
      final isWebm = _isWebmUrl(resolved) || _isWebmUrl(widget.videoUrl);
      final isIosPlatform = (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ||
          (kIsWeb && WebMediaEventTracker.isSafariOrIos());
      if (isIosPlatform && isWebm) {
        _initTimeoutTimer?.cancel();
        setState(() {
          _hasError = true;
          _isRetrying = false;
          _isInitialized = false;
          _errorMessage =
              'WebM video format is not supported on iOS devices. Please view on Chrome/Desktop or use an MP4 version.';
        });
        debugPrint(
            '[VideoPlayerModal] Unsupported WebM video blocked on iOS for lesson: "${widget.title}"');
        return;
      }

      // Check cached duration if available
      final cachedSec =
          VideoMetadataResolver.instance.getCachedDuration(resolved) ??
              VideoMetadataResolver.instance.getCachedDuration(widget.videoUrl);
      if (cachedSec != null &&
          cachedSec > 0 &&
          !MediaDurationFormatter.isValidDuration(_duration)) {
        _duration = Duration(milliseconds: (cachedSec * 1000).round());
      }

      final isMobile = _isMobileEnv();
      final initTimeoutDuration =
          isMobile ? const Duration(seconds: 30) : const Duration(seconds: 30);
      final safetyTimeoutDuration =
          isMobile ? const Duration(seconds: 35) : const Duration(seconds: 35);

      // Start safety timeout to prevent infinite loading spinner
      _initTimeoutTimer?.cancel();
      _initTimeoutTimer = Timer(safetyTimeoutDuration, () {
        if (mounted && !_isInitialized && !_hasError) {
          final isSafari = WebMediaEventTracker.isSafariOrIos();
          final isWebmTimeout = _isWebmUrl(resolved) || _isWebmUrl(widget.videoUrl);
          setState(() {
            _hasError = true;
            _isRetrying = false;
            _errorMessage = (isSafari && isWebmTimeout)
                ? 'WebM video format is not supported on iPhone Safari. Please view on Chrome/Desktop or use an MP4 version.'
                : 'Video loading timed out. The server or network may be slow. Tap Retry to reconnect.';
          });
        }
      });

      _currentResolvedUrl = resolved;
      final uri = Uri.parse(resolved);
      final isHls = _isHlsUrl(resolved) || _isHlsUrl(widget.videoUrl);
      final isMp4 = _isMp4Url(resolved) || _isMp4Url(widget.videoUrl);
      final isM4v = _isM4vUrl(resolved) || _isM4vUrl(widget.videoUrl);
      final VideoFormat? formatHint = isHls
          ? VideoFormat.hls
          : (isM4v || isMp4)
              ? VideoFormat.other
              : null;
      final initRequestStart = DateTime.now();
      VideoRequestLogger.recordRequestStart(
        url: resolved,
        initiator: refresh ? 'url_refresh' : 'initial_load',
        rangeHeader: 'bytes=0-',
      );
      debugPrint('[VideoPlayerModal][$_sessionId] Initializing controller (initId: $initId, formatHint: ${formatHint ?? "auto"})');
      _controller = VideoPlayerController.networkUrl(
        uri,
        formatHint: formatHint,
      );
      await _controller!.initialize().timeout(initTimeoutDuration);

      VideoRequestLogger.recordRequestEnd(
        url: resolved,
        initiator: refresh ? 'url_refresh' : 'initial_load',
        startTime: initRequestStart,
        statusCode: 200,
        details: 'duration=${_controller?.value.duration}',
      );

      if (!mounted || initId != _activeInitId) {
        _controller?.removeListener(_playerListener);
        await _controller?.dispose();
        _controller = null;
        return;
      }
      debugPrint('[VideoPlayerModal][$_sessionId] Controller initialized successfully (duration: ${_controller!.value.duration})');

      if (kIsWeb && _controller != null) {
        // Setup web tracker with the confirmed playerId so it attaches exclusively to this session's videoElement
        // ignore: invalid_use_of_visible_for_testing_member
        _setupWebTracker(resolved, playerId: _controller!.playerId);
      }
      _scheduleHlsCookieRefresh(resolved);

      if (mounted) {
        _initTimeoutTimer?.cancel();
        final ctrlDur = _controller!.value.duration;
        final bool isSafari = kIsWeb && WebMediaEventTracker.isSafariOrIos();
        setState(() {
          _isInitialized = true;
          _isRetrying = false;
          _hasError = false;
          _errorMessage = '';
          _isPlaying = !isSafari;
          _isBuffering = false;
          if (MediaDurationFormatter.isValidDuration(ctrlDur)) {
            _duration = ctrlDur;
          }
        });

        if (_duration != null) {
          _webTracker?.setKnownDuration(_duration!);
        }

        final bool isResuming = _savedPlaybackPosition != null && _savedPlaybackPosition! > Duration.zero;
        if (isResuming) {
          final resumePos = _savedPlaybackPosition!;
          if (kIsWeb) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (!mounted || initId != _activeInitId) return;
              await _webTracker?.waitForAttachment(timeout: const Duration(seconds: 3));
              if (mounted && initId == _activeInitId) {
                // Ensure media metadata and duration are ready before seeking on reopening
                if ((_webTracker?.readyState ?? 0) < 1) {
                  final deadline = DateTime.now().add(const Duration(seconds: 4));
                  while (mounted &&
                      initId == _activeInitId &&
                      (_webTracker?.readyState ?? 0) < 1 &&
                      DateTime.now().isBefore(deadline)) {
                    await Future.delayed(const Duration(milliseconds: 50));
                  }
                }
                if (mounted && initId == _activeInitId) {
                  debugPrint('[VideoPlayerModal][$_sessionId] Seeking to resume position ${resumePos.inSeconds}s after element mount and metadata readiness');
                  await _seekTo(resumePos);
                }
              }
            });
          } else {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (!mounted || initId != _activeInitId) return;
              if (_controller != null && (_controller!.value.duration <= Duration.zero)) {
                final deadline = DateTime.now().add(const Duration(seconds: 4));
                while (mounted &&
                    initId == _activeInitId &&
                    _controller != null &&
                    (_controller!.value.duration <= Duration.zero) &&
                    DateTime.now().isBefore(deadline)) {
                  await Future.delayed(const Duration(milliseconds: 50));
                }
              }
              if (mounted && initId == _activeInitId && _controller != null) {
                debugPrint('[VideoPlayerModal][$_sessionId] Seeking to resume position ${resumePos.inSeconds}s on native controller');
                await _seekTo(resumePos);
              }
            });
          }
        }

        _controller!.addListener(_playerListener);

        if (kIsWeb) {
          final bool isSafari = WebMediaEventTracker.isSafariOrIos();
          if (!isSafari && !isResuming &&
              MediaDurationFormatter.isValidDuration(_controller!.value.duration) &&
              _controller!.value.duration > Duration.zero &&
              _controller!.value.position != _controller!.value.duration) {
            _controller!.play().catchError((e) {
              debugPrint('[VideoPlayerModal] web play error: $e');
              if (_isAutoplayNotAllowedError(e.toString())) {
                if (mounted) {
                  final restoredDur = _duration ?? (_controller!.value.duration > Duration.zero ? _controller!.value.duration : null);
                  try {
                    _controller?.value = _controller!.value.copyWith(
                      errorDescription: null,
                      isPlaying: false,
                      isInitialized: true,
                      duration: restoredDur,
                    );
                  } catch (_) {}
                  setState(() {
                    _isPlaying = false;
                    _isBuffering = false;
                  });
                  _triggerCenterControls();
                }
              }
            });
          } else if (isSafari) {
            _isPlaying = false;
            _triggerCenterControls();
          }
        } else {
          if (!isResuming) {
            _controller!.play().catchError((e) {
              debugPrint('[VideoPlayerModal] native play error: $e');
            });
          }
        }
        if (kIsWeb) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _applyNoDownloadRestrictions();
          });
          Future.delayed(
              const Duration(milliseconds: 300), _applyNoDownloadRestrictions);
        }
      }
    } catch (e) {
      debugPrint("VideoPlayer error: $e");
      _initTimeoutTimer?.cancel();
      final isWebm = _isWebmUrl(widget.videoUrl) || _isWebmUrl(resolved);
      final isSafari = kIsWeb && WebMediaEventTracker.isSafariOrIos();
      final isIosDevice = (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) || isSafari;
      final errStr = e.toString();
      final isFormatError = errStr.contains('MEDIA_ERR_SRC_NOT_SUPPORTED') ||
          errStr.contains('code 4') ||
          errStr.contains('Failed to load') ||
          errStr.contains('Cannot Open') ||
          errStr.contains('-11828') ||
          errStr.contains('-11821') ||
          (isIosDevice && isWebm);

      if (isIosDevice && isWebm) {
        await _controller?.dispose();
        _controller = null;
        _webTracker?.dispose();
        _webTracker = null;
        if (mounted) {
          setState(() {
            _hasError = true;
            _isRetrying = false;
            _errorMessage =
                'WebM video format is not supported on iOS devices. Please view on Chrome/Desktop or use an MP4 version.';
          });
        }
        return;
      }

      // If on Safari / iOS, the video element may have loaded metadata while the browser suspended
      // further buffering until a student user gesture. Treat as ready with user interaction required.
      if (kIsWeb && isSafari && !isWebm && _controller != null && _webTracker != null) {
        final readyState = _webTracker!.getReadyState();
        final knownDur = _duration ?? _controller?.value.duration;
        if (readyState >= 1 || (knownDur != null && knownDur > Duration.zero)) {
          if (mounted) {
            setState(() {
              _isInitialized = true;
              _hasError = false;
              _isRetrying = false;
              _isPlaying = false;
              _isBuffering = false;
              _errorMessage = '';
              if (knownDur != null && MediaDurationFormatter.isValidDuration(knownDur)) {
                _duration = knownDur;
              }
            });
            _controller?.addListener(_playerListener);
            _triggerCenterControls();
            return;
          }
        }
      }

      await _controller?.dispose();
      _controller = null;
      _webTracker?.dispose();
      _webTracker = null;

      if (!refresh && widget.refreshVideoUrl != null && mounted && !isFormatError) {
        setState(() {
          _isRetrying = true;
          _isInitialized = false;
        });
        await _initPlayer(refresh: true);
        return;
      }
      if (mounted) {
        final friendlyMsg = _formatFriendlyErrorMessage(
          e.toString(),
          isWebm: isWebm,
          isSafariOrIos: isIosDevice,
        );
        setState(() {
          _hasError = true;
          _isRetrying = false;
          _errorMessage = friendlyMsg;
        });
      }
    } finally {
      _isPlayerInitializing = false;
    }
  }

  void _playerListener() {
    if (!mounted || _controller == null) return;
    final controller = _controller!;
    final value = controller.value;

    if (value.hasError && !_hasError) {
      if (_isAndroidNativePlayer || _isIosNativePlayer) {
        debugPrint(
          '[VideoPlayerModal][${_isIosNativePlayer ? "iOS" : "Android"}] player_error '
          'category=${_playerErrorCategory(value.errorDescription)} '
          'descriptionLength=${value.errorDescription?.length ?? 0} '
          'positionMs=${value.position.inMilliseconds} '
          'isPlaying=${value.isPlaying} isBuffering=${value.isBuffering} '
          '${_androidMediaDiagnosticLabel()}',
        );
      }
      if (_isAutoplayNotAllowedError(value.errorDescription)) {
        debugPrint('[VideoPlayerModal] Browser autoplay blocked (NotAllowedError). Awaiting user gesture.');
        final restoredDur = _duration ?? (value.duration > Duration.zero ? value.duration : null);
        try {
          controller.value = controller.value.copyWith(
            errorDescription: null,
            isPlaying: false,
            isInitialized: true,
            duration: restoredDur,
          );
        } catch (_) {}
        setState(() {
          _isPlaying = false;
          _isBuffering = false;
        });
        _triggerCenterControls();
        return;
      }
      final errDesc = value.errorDescription ?? '';
      final isWebm = _isWebmUrl(widget.videoUrl);
      final isSafari = kIsWeb && WebMediaEventTracker.isSafariOrIos();
      final isIosPlatform = (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) || isSafari;
      final isSafariWebm = isIosPlatform && isWebm;
      final isFormatError = isSafariWebm ||
          (isWebm && (errDesc.contains('code 4') || errDesc.contains('MEDIA_ERR_SRC_NOT_SUPPORTED'))) ||
          (!isWebm && (errDesc.contains('code 4') || errDesc.contains('MEDIA_ERR_SRC_NOT_SUPPORTED') || errDesc.contains('Cannot Open') || errDesc.contains('-11828')) &&
              widget.refreshVideoUrl == null);
      if (isFormatError) {
        setState(() {
          _hasError = true;
          _isRetrying = false;
          _errorMessage = isSafariWebm
              ? 'WebM video format is not supported on iOS devices. Please view on Chrome/Desktop or use an MP4 version.'
              : _formatFriendlyErrorMessage(errDesc, isWebm: isWebm, isSafariOrIos: isIosPlatform);
        });
        return;
      }
      if (widget.refreshVideoUrl != null && _runtimeRetryCount < 2) {
        _runtimeRetryCount++;
        final curPos = _savedPlaybackPosition ?? _position;
        if (curPos > Duration.zero) {
          _savedPlaybackPosition = curPos;
        }
        setState(() {
          _isRetrying = true;
        });
        _initPlayer(refresh: true);
        return;
      }
      setState(() {
        _hasError = true;
        _isRetrying = false;
        _errorMessage = _formatFriendlyErrorMessage(
          value.errorDescription,
          isWebm: isWebm,
          isSafariOrIos: isIosPlatform,
        );
      });
      return;
    }

    final isPlaying = value.isPlaying;
    final isBuffering = value.isBuffering;
    final pos = value.position;
    final dur = value.duration;

    if (kIsWeb && _webTracker != null) {
      final webPlaying = !_webTracker!.isPaused() && !_webTracker!.isEnded();
      if (webPlaying && !_isPlaying) {
        _isPlaying = true;
      } else if (!webPlaying && isPlaying != _isPlaying) {
        _isPlaying = isPlaying;
      }
    } else {
      if (isPlaying != _isPlaying) {
        _isPlaying = isPlaying;
      }
    }

    if (isPlaying && pos.inSeconds > 10 && _runtimeRetryCount > 0) {
      _runtimeRetryCount = 0;
    }
    if (isPlaying && !_isBuffering && _softStallRecoveryAttempts > 0) {
      _softStallRecoveryAttempts = 0;
    }

    // On native platforms, check if an asynchronous seek has settled
    if (!kIsWeb || _webTracker == null) {
      if (_settlingSeekTargetMs != null) {
        final diff = (pos.inMilliseconds - _settlingSeekTargetMs!).abs();
        if (diff <= 1500 || (pos.inMilliseconds >= _settlingSeekTargetMs! && pos.inMilliseconds > 0)) {
          _settlingSeekTargetMs = null;
          _nativeSeekSettleTimer?.cancel();
          _isSeeking = false;
        }
      }
    }

    final isActivelySeeking = _isSeeking || _settlingSeekTargetMs != null;

    if (kIsWeb) {
      // On Web, WebMediaEventTracker is authoritative for buffering state based on
      // actual readyState and buffered ranges, avoiding video_player_web's stale waiting state.
      if (_webTracker != null && _webTracker!.isDataAvailableForPlayback()) {
        if (_isBuffering) {
          _setBuffering(false);
        }
      } else if (isBuffering && (isPlaying || _isPlaying)) {
        _setBuffering(false);
      }
    } else {
      // Only show buffering spinner if video is NOT actively playing and not settling an active seek
      if (isBuffering && (isPlaying || _isPlaying || isActivelySeeking)) {
        _setBuffering(false);
      } else if (isBuffering != _isBuffering) {
        _setBuffering(isBuffering);
      }
    }

    // Position update (ignore if user is scrubbing or actively seeking/settling)
    if (!kIsWeb || _webTracker == null) {
      if (!_isDragging && !isActivelySeeking && pos.inMilliseconds >= 0 && pos != _position) {
        _position = pos;
        if (_isBuffering) _isBuffering = false;
        if (pos > Duration.zero) {
          _savedPlaybackPosition = pos;
        }
      } else if (!_isDragging && !isActivelySeeking && isPlaying && pos.inMilliseconds < 0) {
        // For WebM with Infinity duration, value.position might be negative.
        controller.position.then((actualPos) {
          if (mounted &&
              actualPos != null &&
              actualPos.inMilliseconds >= 0 &&
              !_isDragging &&
              !_isSeeking) {
            if (actualPos != _position) {
              setState(() {
                _position = actualPos;
                _isBuffering = false;
              });
              if (actualPos > Duration.zero) {
                _savedPlaybackPosition = actualPos;
              }
            }
          }
        });
      }
    }

    // Update duration if finite and valid
    if (MediaDurationFormatter.isValidDuration(dur) && dur != _duration) {
      _duration = dur;
      _webTracker?.setKnownDuration(dur);
      VideoMetadataResolver.instance.cacheDuration(
        widget.videoUrl,
        dur.inMilliseconds / 1000.0,
      );
    }

    setState(() {});

    _maybeSendProgress(
      _savedPlaybackPosition ?? _position,
      _duration ?? dur,
    );
  }

  void _maybeSendProgress(Duration pos, Duration dur) {
    final posSec = pos.inSeconds.toDouble();
    final durSec = dur.inSeconds.toDouble();
    if (durSec <= 0) return;

    final now = DateTime.now();
    final bool is90Percent = (posSec / durSec) >= 0.9;
    if (_lastProgressSent == null ||
        now.difference(_lastProgressSent!).inSeconds >= 15 ||
        is90Percent) {
      _lastProgressSent = now;
      widget.onProgress?.call(posSec, durSec);
    }
  }

  Future<void> _pauseVideo() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final curSec = _webTracker?.getCurrentTimeSec();
    if (curSec != null && curSec > 0 && curSec.isFinite) {
      _savedPlaybackPosition = Duration(milliseconds: (curSec * 1000).round());
      _position = _savedPlaybackPosition!;
    } else if (controller.value.position > Duration.zero) {
      _savedPlaybackPosition = controller.value.position;
      _position = _savedPlaybackPosition!;
    }

    if (kIsWeb) {
      _webTracker?.pause();
    }
    await controller.pause();

    _isPlaying = false;
    if (mounted) setState(() {});
  }

  Future<void> _resumeVideo({bool isReplay = false}) async {
    final controller = _controller;
    if (controller == null) return;
    if (!_isInitialized && !controller.value.isInitialized) return;

    final effectiveDur = _duration ?? controller.value.duration;
    final hasValidDur = MediaDurationFormatter.isValidDuration(effectiveDur);
    final isEnded = isReplay ||
        (hasValidDur &&
            effectiveDur > const Duration(seconds: 1) &&
            _position >= effectiveDur - const Duration(milliseconds: 300) &&
            (_webTracker?.isEnded() == true || controller.value.isCompleted));

    if (isEnded) {
      _savedPlaybackPosition = Duration.zero;
      _position = Duration.zero;
      await _seekTo(Duration.zero);
      if (kIsWeb) {
        _webTracker?.play();
        if (MediaDurationFormatter.isValidDuration(controller.value.duration) &&
            controller.value.duration > Duration.zero &&
            controller.value.position != controller.value.duration) {
          await controller.play();
        }
      } else {
        await controller.play();
      }
      _isPlaying = true;
      if (mounted) setState(() {});
      return;
    }

    try {
      controller.value = controller.value.copyWith(errorDescription: null);
    } catch (_) {}

    final Duration targetPos = (_savedPlaybackPosition != null &&
            _savedPlaybackPosition! > Duration.zero)
        ? _savedPlaybackPosition!
        : _position;

    if (kIsWeb) {
      final curSec = _webTracker?.getCurrentTimeSec();
      final targetSec = targetPos.inMilliseconds / 1000.0;
      final bool needsSeek = curSec != null && (curSec - targetSec).abs() > 2.0 && targetSec > 0;

      if (WebMediaEventTracker.isSafariOrIos()) {
        // On iOS Safari / WebKit: User gesture activation tokens expire rapidly across async gaps.
        // Synchronously initiate play() within the user tap event turn to unlock the media pipeline,
        // then seek to target timestamp without losing gesture permission.
        _webTracker?.play();
        controller.play().catchError((e) {
          debugPrint('[VideoPlayerModal] Safari controller play error (handled): $e');
        });
        if (needsSeek) {
          _webTracker?.seekTo(targetPos.inMilliseconds.toDouble());
        }
      } else {
        if (needsSeek) {
          await _webTracker?.seekTo(targetPos.inMilliseconds.toDouble());
        }
        _webTracker?.play();
        if (MediaDurationFormatter.isValidDuration(controller.value.duration) &&
            controller.value.duration > Duration.zero &&
            controller.value.position != controller.value.duration) {
          await controller.play().catchError((e) {
            debugPrint('[VideoPlayerModal] web play error (handled): $e');
          });
        }
      }
    } else {
      if (targetPos > Duration.zero) {
        await controller.seekTo(targetPos);
      }
      await controller.play();
    }

    _isPlaying = true;
    if (mounted) setState(() {});
  }

  Future<void> _togglePlayPause() async {
    if (_isTogglingPlayPause) return;
    final controller = _controller;
    if (controller == null) return;
    if (!_isInitialized && !controller.value.isInitialized) return;

    _triggerCenterControls();

    _isTogglingPlayPause = true;
    try {
      final effectiveDur = _duration ?? controller.value.duration;
      final hasValidDur = MediaDurationFormatter.isValidDuration(effectiveDur);
      final isEnded = hasValidDur &&
          effectiveDur > const Duration(seconds: 1) &&
          _position >= effectiveDur - const Duration(milliseconds: 300) &&
          (_webTracker?.isEnded() == true || controller.value.isCompleted);
      final currentlyPlaying = _isPlaying || controller.value.isPlaying;

      if (isEnded) {
        await _resumeVideo(isReplay: true);
      } else if (currentlyPlaying) {
        await _pauseVideo();
      } else {
        await _resumeVideo();
      }
    } catch (e) {
      debugPrint('Error toggling video play/pause: $e');
    } finally {
      _isTogglingPlayPause = false;
    }
  }

  void _onSeekStart(double val) {
    if (_controller == null) return;
    _pendingSkipTarget = null;
    _skipWasPlaying = null;
    _isSeekExecuting = false;
    _pendingSeekTargetMs = null;
    _pendingSeekPlayAfter = null;
    if (!_isDragging) {
      _wasPlayingBeforeDrag = _isPlaying || (_controller != null && _controller!.value.isPlaying);
    }
    // Note on iOS Safari / Web: DO NOT call pause() on seek start if the video is playing.
    // Calling pause() inside touch gesture loses transient user activation (gesture token)
    // and causes Safari's autoplay/gesture gate to reject subsequent play() calls upon seek completion.
    // On non-Web platforms, pause playback while scrubbing so decoding does not waste bandwidth.
    if (_wasPlayingBeforeDrag && !kIsWeb) {
      _controller?.pause();
    }
    setState(() {
      _isDragging = true;
      _dragPositionMs = val;
    });
  }

  void _onSeekChanged(double val) {
    setState(() {
      _dragPositionMs = val;
    });
  }

  void _onSeekEnd(double val) async {
    final wasPlaying = _wasPlayingBeforeDrag;
    _wasPlayingBeforeDrag = false;
    setState(() {
      _isDragging = false;
    });
    // Do not call _webTracker?.play() here before seeking; playback will resume cleanly
    // in _handleSeek once the target position has been reached and data is ready
    await _handleSeek(val, playAfterSeek: wasPlaying);
  }

  Duration _getCurrentPosition() {
    if (_isDragging) {
      return Duration(milliseconds: _dragPositionMs.round());
    }
    if (_pendingSeekTargetMs != null) {
      return Duration(milliseconds: _pendingSeekTargetMs!.round());
    }
    if (_pendingSkipTarget != null) {
      return _pendingSkipTarget!;
    }
    if (_settlingSeekTargetMs != null) {
      return Duration(milliseconds: _settlingSeekTargetMs!.round());
    }
    if (_isSeeking) {
      return _position;
    }
    if (kIsWeb && _webTracker != null) {
      final sec = _webTracker!.getCurrentTimeSec();
      if (sec >= 0 && sec.isFinite) {
        final trackerPos = Duration(milliseconds: (sec * 1000).round());
        if (trackerPos >= Duration.zero) {
          return trackerPos;
        }
      }
    }
    if (_position >= Duration.zero) {
      return _position;
    }
    if (_controller != null && _controller!.value.position >= Duration.zero) {
      return _controller!.value.position;
    }
    return Duration.zero;
  }

  Duration _getSeekableMaxDuration() {
    final effectiveDur = _duration ?? _controller?.value.duration;
    if (effectiveDur != null &&
        effectiveDur > Duration.zero &&
        MediaDurationFormatter.isValidDuration(effectiveDur)) {
      return effectiveDur;
    }
    if (kIsWeb && _webTracker != null) {
      final seekable = _webTracker!.getSeekableRangeMs();
      if (seekable != null && seekable.length >= 2 && seekable[1] > 0) {
        return Duration(milliseconds: seekable[1].round());
      }
      final buffered = _webTracker!.getBufferedRangesSec();
      if (buffered.isNotEmpty && buffered.last[1] > 0) {
        return Duration(milliseconds: (buffered.last[1] * 1000).round());
      }
    }
    return Duration.zero;
  }

  double _getVideoAspectRatio() {
    if (_controller != null) {
      final size = _controller!.value.size;
      if (size.width > 0 && size.height > 0) {
        return size.width / size.height;
      }
    }
    if (_discoveredAspectRatio != null && _discoveredAspectRatio! > 0) {
      return _discoveredAspectRatio!;
    }
    if (kIsWeb && _webTracker != null) {
      final intrinsic = _webTracker!.getIntrinsicAspectRatio();
      if (intrinsic != null && intrinsic > 0) {
        return intrinsic;
      }
    }
    if (_controller != null) {
      final ar = _controller!.value.aspectRatio;
      if (ar > 0 && ar != 1.0 && ar.isFinite) {
        return ar;
      }
    }
    return 16.0 / 9.0;
  }

  void _triggerCenterControls() {
    _centerControlsInactivityTimer?.cancel();
    if (!_showCenterControls) {
      if (mounted) {
        setState(() => _showCenterControls = true);
      }
    }
    _centerControlsFadeController.forward();
    _resetCenterControlsInactivityTimer();
  }

  void _resetCenterControlsInactivityTimer() {
    _centerControlsInactivityTimer?.cancel();
    _centerControlsInactivityTimer =
        Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _showCenterControls) {
        _centerControlsFadeController.reverse().then((_) {
          if (mounted && _centerControlsFadeController.value == 0.0) {
            setState(() => _showCenterControls = false);
          }
        });
      }
    });
  }

  void _showSkipFeedback(_SkipFeedback type) {
    _skipFeedbackTimer?.cancel();
    setState(() => _skipFeedback = type);
    _skipFadeController.forward(from: 0.0);
    _skipFeedbackTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _skipFeedback = _SkipFeedback.none);
    });
  }

  Future<void> _performSkip(Duration Function(Duration current) calculateTarget) async {
    if (_controller == null || !_isInitialized) return;

    final baseMs = _pendingSeekTargetMs ??
        _pendingSkipTarget?.inMilliseconds.toDouble() ??
        _getCurrentPosition().inMilliseconds.toDouble();
    final current = Duration(milliseconds: baseMs.round());
    final target = calculateTarget(current);
    final wasPlaying = _skipWasPlaying ?? (_isPlaying || (_controller != null && _controller!.value.isPlaying));
    _skipWasPlaying = wasPlaying;
    _pendingSkipTarget = target;

    await _handleSeek(target.inMilliseconds.toDouble(), playAfterSeek: wasPlaying);
    if (_pendingSeekTargetMs == null) {
      _skipWasPlaying = null;
      _pendingSkipTarget = null;
    }
  }

  Future<void> _seekBackward10() async {
    if (_controller == null || !_isInitialized) return;
    _triggerCenterControls();
    _showSkipFeedback(_SkipFeedback.backward);
    await _performSkip((current) {
      final newPos = current - const Duration(seconds: 10);
      return newPos < Duration.zero ? Duration.zero : newPos;
    });
  }

  Future<void> _seekForward10() async {
    if (_controller == null || !_isInitialized) return;
    final maxDur = _getSeekableMaxDuration();
    _triggerCenterControls();
    _showSkipFeedback(_SkipFeedback.forward);
    await _performSkip((current) {
      if (maxDur > Duration.zero) {
        final newPos = current + const Duration(seconds: 10);
        return newPos > maxDur ? maxDur : newPos;
      } else {
        return current + const Duration(seconds: 10);
      }
    });
  }

  Future<void> _handleSeek(double targetMs, {bool? playAfterSeek}) async {
    if (_controller == null) {
      setState(() => _isDragging = false);
      return;
    }

    final bool shouldPlay = playAfterSeek ??
        (_isPlaying || (_controller != null && _controller!.value.isPlaying));

    final effectiveDur = _duration ?? _controller!.value.duration;
    final maxDurMs = MediaDurationFormatter.isValidDuration(effectiveDur)
        ? effectiveDur.inMilliseconds.toDouble()
        : 0.0;

    final effectiveMax = maxDurMs > 0 ? maxDurMs : double.infinity;
    final double clampedMs = targetMs.clamp(0.0, effectiveMax);
    final targetDuration = Duration(milliseconds: clampedMs.round());

    // Update UI immediately for instant responsive feedback
    setState(() {
      _position = targetDuration;
      _savedPlaybackPosition = targetDuration;
      _isDragging = false;
      _isSeeking = true;
      _isBuffering = true;
      _seekErrorMessage = null;
      _lastAttemptedSeekMs = clampedMs;
    });

    _pendingSeekTargetMs = clampedMs;
    _pendingSeekPlayAfter = shouldPlay;

    if (_isSeekExecuting) {
      // Coalescing: an asynchronous seek is already in flight.
      // The pending target is recorded; the running loop will pick it up
      // immediately after the current seek finishes, preventing overlapping
      // requests and network pipeline aborts on iOS Safari.
      debugPrint('[VideoPlayerModal][$_sessionId] Coalescing seek to ${clampedMs}ms while seek in flight');
      return;
    }

    _isSeekExecuting = true;
    try {
      while (_pendingSeekTargetMs != null && mounted) {
        final targetToExecute = _pendingSeekTargetMs!;
        _pendingSeekTargetMs = null;
        final playAfter = _pendingSeekPlayAfter ?? shouldPlay;
        _pendingSeekPlayAfter = null;

        await _executeSerializedSeek(targetToExecute, shouldPlay: playAfter);
      }
    } finally {
      _isSeekExecuting = false;
      _skipWasPlaying = null;
      _pendingSkipTarget = null;
    }
  }

  Future<void> _executeSerializedSeek(double clampedMs, {required bool shouldPlay}) async {
    final seekId = ++_activeSeekId;
    final seekClock = Stopwatch()..start();
    var safetyTimerFired = false;
    final targetDuration = Duration(milliseconds: clampedMs.round());

    debugPrint('[SeekLifecycle][$seekId] seek_start targetMs=$clampedMs shouldPlay=$shouldPlay');

    if (_isAndroidNativePlayer) {
      final value = _controller!.value;
      debugPrint(
        '[VideoPlayerModal][Android] seek_start id=$seekId '
        'targetMs=${targetDuration.inMilliseconds} '
        'positionMs=${value.position.inMilliseconds} '
        'durationMs=${value.duration.inMilliseconds} '
        'isPlaying=${value.isPlaying} isBuffering=${value.isBuffering} '
        'hasError=${value.hasError} ${_androidMediaDiagnosticLabel()}',
      );
    }

    _seekSafetyTimer?.cancel();
    // Safety timer: releases the browser UI if seek lifecycle does not settle within 10s
    if (kIsWeb) {
      _seekSafetyTimer = Timer(const Duration(seconds: 10), () {
        if (mounted && _activeSeekId == seekId) {
          safetyTimerFired = true;
          final isSeeking = _webTracker?.isElementSeeking() ?? false;
          if (isSeeking || _isSeeking) {
            setState(() {
              _isSeeking = false;
              _isBuffering = false;
              _seekErrorMessage = 'Seeking timed out. Tap Retry to reconnect.';
            });
          }
        }
      });
    }

    // Failsafe buffering watchdog: auto-clear _isBuffering after 12s max
    // to ensure spinner never traps user if network request completely drops.
    _bufferingWatchdogTimer?.cancel();
    _bufferingWatchdogTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && _isBuffering) {
        setState(() => _isBuffering = false);
      }
    });

    bool seekSuccess = false;
    try {
      if (kIsWeb && _webTracker != null) {
        // Avoid double-seek on Web: only perform seek via tracker to prevent duplicate currentTime
        // mutations which cause WebKit/Safari to abort in-flight HTTP 206 Range requests.
        seekSuccess = await _webTracker!.seekAndPlay(clampedMs, shouldPlay: shouldPlay);
      } else {
        _settlingSeekTargetMs = clampedMs;
        _nativeSeekSettleTimer?.cancel();
        _nativeSeekSettleTimer = Timer(const Duration(seconds: 10), () {
          if (mounted && _activeSeekId == seekId) {
            _settlingSeekTargetMs = null;
            if (_isSeeking) {
              setState(() => _isSeeking = false);
            }
          }
        });
        await _controller!.seekTo(targetDuration);
        seekSuccess = true;
      }
    } catch (e) {
      if (_isAndroidNativePlayer) {
        debugPrint(
          '[VideoPlayerModal][Android] seek_exception id=$seekId '
          'elapsedMs=${seekClock.elapsedMilliseconds} '
          'errorType=${e.runtimeType}',
        );
      } else {
        debugPrint('[VideoPlayerModal] seek error: $e');
      }
      seekSuccess = false;
    } finally {
      final endValue = _controller?.value;
      debugPrint(
        '[SeekLifecycle][$seekId] seek_end elapsedMs=${seekClock.elapsedMilliseconds} '
        'success=$seekSuccess uiTimeoutFired=$safetyTimerFired '
        'controllerPosMs=${endValue?.position.inMilliseconds} '
        'isPlaying=${endValue?.isPlaying} isBuffering=${endValue?.isBuffering} '
        'hasError=${endValue?.hasError}',
      );
      if (mounted && _activeSeekId == seekId) {
        _seekSafetyTimer?.cancel();

        // Fallback check: if seekSuccess is false, check if the media element actually
        // reached the target position (e.g. within 2 seconds tolerance)
        if (!seekSuccess && kIsWeb && _webTracker != null) {
          final trackerSec = _webTracker!.getCurrentTimeSec();
          final diffSec = (trackerSec - (clampedMs / 1000.0)).abs();
          if (diffSec <= 2.0 && (trackerSec > 0 || clampedMs == 0)) {
            seekSuccess = true;
          }
        }

        // Only finalize playback state if no newer seek was queued
        if (_pendingSeekTargetMs == null) {
          if (seekSuccess) {
            setState(() {
              if (kIsWeb) {
                _isSeeking = false;
              }
              _isBuffering = false;
              _seekErrorMessage = null;
              if (!shouldPlay) {
                _isPlaying = false;
              }
            });

            if (shouldPlay) {
              final isAtEnd = MediaDurationFormatter.isValidDuration(_controller!.value.duration) &&
                  _controller!.value.duration > Duration.zero &&
                  _position >= _controller!.value.duration;
              // On Web, seekAndPlay() initiates play() safely on the HTML5 element once decodable data is ready.
              // Avoid duplicate synchronous _controller.play() calls on Web which trigger WebKit AbortError
              // and interrupt in-flight media loading on iOS Safari.
              if (!isAtEnd) {
                if (!kIsWeb) {
                  await _controller?.play();
                } else if (_isPlaying != true) {
                  // Ensure webTracker / controller state consistency if needed
                  _webTracker?.play();
                }
              }
              if (mounted) setState(() => _isPlaying = !isAtEnd);
            } else {
              // Paused case – seekAndPlay() already called pause() on the tracker.
              // Mirror state to native controller for consistency.
              if (!kIsWeb) {
                await _controller?.pause();
              } else {
                _controller?.pause().catchError((_) {});
              }
              if (mounted) {
                setState(() {
                  _isPlaying = false;
                  _isBuffering = false;
                });
                _triggerCenterControls();
              }
            }
          } else {
            // Seek failed or timed out: never mask failure as a successful seek
            setState(() {
              _isSeeking = false;
              _isBuffering = false;
              _seekErrorMessage = 'Seeking timed out. Tap Retry to reconnect.';
              _lastAttemptedSeekMs = clampedMs;
            });
          }
        }
      }
    }
  }

  Future<void> _retrySeek() async {
    final retryMs = _lastAttemptedSeekMs ?? _position.inMilliseconds.toDouble();

    setState(() {
      _seekErrorMessage = null;
      _isBuffering = true;
      _isSeeking = true;
    });

    try {
      await _handleSeek(retryMs, playAfterSeek: _isPlaying);
    } catch (e) {
      debugPrint('[VideoPlayerModal] _retrySeek error: $e');
      if (mounted) {
        setState(() {
          _isSeeking = false;
          _isBuffering = false;
          _seekErrorMessage = 'Retry seek failed. Tap to reconnect.';
        });
      }
    }
  }

  Future<void> _seekTo(Duration target) async {
    await _handleSeek(target.inMilliseconds.toDouble());
  }

  @visibleForTesting
  Future<void> handleSeekForTest(double targetMs, {bool? playAfterSeek}) async {
    await _handleSeek(targetMs, playAfterSeek: playAfterSeek);
  }

  @visibleForTesting
  bool get isSeekExecuting => _isSeekExecuting;

  @visibleForTesting
  double? get pendingSeekTargetMs => _pendingSeekTargetMs;

  @visibleForTesting
  bool get isSeeking => _isSeeking;

  @visibleForTesting
  bool get isBuffering => _isBuffering;

  @visibleForTesting
  bool get isPlaying => _isPlaying;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _handleAppResumed();
    }
  }

  void _handleVisibilityChanged() {
    if (!mounted || !kIsWeb) return;
    if (html.document.visibilityState == 'visible') {
      _handleAppResumed();
    }
  }

  void _handleAppResumed() {
    if (!mounted || !_isInitialized) return;
    // Dismiss any stuck buffering spinner from backgrounding
    if (_isBuffering) {
      setState(() => _isBuffering = false);
    }
    // Reconcile playback position and state
    if (kIsWeb && _webTracker != null) {
      final curSec = _webTracker!.getCurrentTimeSec();
      if (curSec.isFinite && curSec > 0) {
        final pos = Duration(milliseconds: (curSec * 1000).round());
        if (pos != _position) {
          setState(() {
            _position = pos;
            _savedPlaybackPosition = pos;
          });
        }
      }
      final paused = _webTracker!.isPaused();
      if (paused && _isPlaying) {
        setState(() => _isPlaying = false);
        _triggerCenterControls();
      }
    } else if (_controller != null) {
      final cur = _controller!.value.position;
      if (cur > Duration.zero && cur != _position) {
        setState(() {
          _position = cur;
          _savedPlaybackPosition = cur;
        });
      }
      if (!_controller!.value.isPlaying && _isPlaying) {
        setState(() => _isPlaying = false);
        _triggerCenterControls();
      }
    }
  }

  @override
  void dispose() {
    debugPrint('[VideoPlayerModal][$_sessionId] Modal dispose called');
    _activeInitId++;
    WidgetsBinding.instance.removeObserver(this);
    _visibilitySubscription?.cancel();
    _activeSeekId++;
    _initTimeoutTimer?.cancel();
    _seekSafetyTimer?.cancel();
    _bufferingWatchdogTimer?.cancel();
    _skipFeedbackTimer?.cancel();
    _pendingSkipTarget = null;
    _skipWasPlaying = null;
    _isSeekExecuting = false;
    _pendingSeekTargetMs = null;
    _pendingSeekPlayAfter = null;
    _centerControlsInactivityTimer?.cancel();
    _rotationHintTimer?.cancel();
    _fullscreenDebounceTimer?.cancel();
    _playbackVerificationTimer?.cancel();
    _nativeSeekSettleTimer?.cancel();
    _settlingSeekTargetMs = null;
    _centerControlsFadeController.dispose();
    _skipFadeController.dispose();
    _fullscreenSubscription?.cancel();
    _iosWebkitFullscreenSubscription?.cancel();
    if (kIsWeb) {
      try {
        js.context.deleteProperty('__wca_on_ios_fullscreen_exit');
      } catch (_) {}
    }
    _cookieRefreshTimer?.cancel();
    _cookieRefreshTimer = null;
    _webTracker?.dispose();
    _webTracker = null;
    try {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
    if (kIsWeb && _isFullScreen) {
      try {
        if (html.document.fullscreenElement != null) {
          html.document.exitFullscreen();
        }
        html.window.screen?.orientation?.unlock();
      } catch (_) {}
    }
    final effectiveDur = _duration ?? _controller?.value.duration ?? Duration.zero;
    final pos = (_position > Duration.zero)
        ? _position.inSeconds.toDouble()
        : (_savedPlaybackPosition != null && _savedPlaybackPosition! > Duration.zero
            ? _savedPlaybackPosition!.inSeconds.toDouble()
            : 0.0);
    final dur = effectiveDur.inSeconds.toDouble();
    if (dur > 0) {
      widget.onProgress?.call(pos, dur);
    }
    if (_controller != null) {
      _controller?.removeListener(_playerListener);
      _controller?.pause().catchError((_) {});
      _controller?.dispose();
      _controller = null;
    }
    VideoRequestLogger.recordRequestEnd(
      url: widget.videoUrl,
      initiator: 'modal_dispose',
      details: 'modal_closed',
    );
    super.dispose();
  }

  static bool _isIPhoneWeb() {
    if (!kIsWeb) return false;
    try {
      final ua = html.window.navigator.userAgent.toLowerCase();
      return ua.contains('iphone') || ua.contains('ipod');
    } catch (_) {
      return false;
    }
  }

  static void _lockOrientationLandscapeSafe() {
    if (!kIsWeb) return;
    try {
      final orientationObj = html.window.screen?.orientation;
      if (orientationObj != null) {
        orientationObj.lock('landscape').catchError((err) {
          debugPrint('[VideoPlayerModal] screen.orientation.lock error: $err');
        });
      }
    } catch (_) {}
    try {
      js.context.callMethod('eval', [
        r'''
        (function() {
          try {
            if (screen.orientation && typeof screen.orientation.lock === 'function') {
              screen.orientation.lock('landscape').catch(function(e) {});
            } else if (screen.lockOrientation) {
              screen.lockOrientation('landscape');
            } else if (screen.mozLockOrientation) {
              screen.mozLockOrientation('landscape');
            } else if (screen.msLockOrientation) {
              screen.msLockOrientation('landscape');
            }
          } catch(e) {}
        })()
        '''
      ]);
    } catch (_) {}
  }

  static void _unlockOrientationSafe() {
    if (!kIsWeb) return;
    try {
      html.window.screen?.orientation?.unlock();
    } catch (_) {}
    try {
      js.context.callMethod('eval', [
        r'''
        (function() {
          try {
            if (screen.orientation && typeof screen.orientation.unlock === 'function') {
              screen.orientation.unlock();
            } else if (screen.unlockOrientation) {
              screen.unlockOrientation();
            } else if (screen.mozUnlockOrientation) {
              screen.mozUnlockOrientation();
            } else if (screen.msUnlockOrientation) {
              screen.msUnlockOrientation();
            }
          } catch(e) {}
        })()
        '''
      ]);
    } catch (_) {}
  }

  static void _requestFullscreenWithLandscapeOrientation() {
    if (!kIsWeb) return;
    try {
      js.context.callMethod('eval', [
        r'''
        (function() {
          var elem = document.documentElement;
          if (!elem) return;
          var lockOrientation = function() {
            try {
              if (screen.orientation && typeof screen.orientation.lock === 'function') {
                screen.orientation.lock('landscape').catch(function(err) {
                  console.debug('[VideoPlayerModal] orientation.lock error:', err);
                });
              } else if (screen.lockOrientation) {
                screen.lockOrientation('landscape');
              } else if (screen.mozLockOrientation) {
                screen.mozLockOrientation('landscape');
              } else if (screen.msLockOrientation) {
                screen.msLockOrientation('landscape');
              }
            } catch (e) {
              console.debug('[VideoPlayerModal] orientation lock exception:', e);
            }
          };

          var req = elem.requestFullscreen ||
                    elem.webkitRequestFullscreen ||
                    elem.mozRequestFullScreen ||
                    elem.msRequestFullscreen;

          if (typeof req === 'function') {
            try {
              var p = req.call(elem);
              if (p && typeof p.then === 'function') {
                p.then(function() {
                  lockOrientation();
                }).catch(function(err) {
                  console.debug('[VideoPlayerModal] requestFullscreen rejected:', err);
                });
              } else {
                setTimeout(lockOrientation, 150);
              }
            } catch (err) {
              console.debug('[VideoPlayerModal] requestFullscreen exception:', err);
            }
          }
        })()
        '''
      ]);
    } catch (_) {
      try {
        html.document.documentElement?.requestFullscreen();
      } catch (_) {}
    }
  }

  void _toggleFullScreen() {
    if (_isTogglingFullScreen) return;
    _isTogglingFullScreen = true;

    final targetFullScreen = !_isFullScreen;
    final wasPlaying = _isPlaying || (_controller?.value.isPlaying ?? false);

    setState(() {
      _isFullScreen = targetFullScreen;
    });
    _triggerCenterControls();
    _applyFullScreenState(targetFullScreen, fromBrowserEvent: false);

    // Verify and resume playback if it was interrupted by browser fullscreen transition
    _playbackVerificationTimer?.cancel();
    _playbackVerificationTimer = Timer(const Duration(milliseconds: 80), () {
      if (mounted) {
        if (wasPlaying && _controller != null && !_controller!.value.isPlaying) {
          _controller!.play();
          _webTracker?.play();
        }
      }
    });

    // Safety timer to clear debounce flag
    _fullscreenDebounceTimer?.cancel();
    _fullscreenDebounceTimer = Timer(const Duration(milliseconds: 50), () {
      _isTogglingFullScreen = false;
    });
  }

  /// Calls webkitEnterFullscreen() on the underlying <video> element for iOS Safari.
  /// Returns true if the call was attempted (element found and API available).
  bool _tryIosWebkitEnterFullscreen() {
    if (!kIsWeb) return false;
    final trackerSuccess = _webTracker?.enterWebkitFullscreen() ?? false;
    if (trackerSuccess) return true;
    try {
      final result = js.context.callMethod('eval', [
        r'''
        (function() {
          // Search shadow DOM inside flutter-view first, then whole document
          function findVideo() {
            var fvs = document.querySelectorAll('flutter-view');
            for (var i = 0; i < fvs.length; i++) {
              var sr = fvs[i].shadowRoot;
              if (sr) {
                var vids = sr.querySelectorAll('video');
                for (var j = 0; j < vids.length; j++) {
                  var v = vids[j];
                  if (v.getAttribute && v.getAttribute('data-probe') === 'true') continue;
                  if (v.style && (v.style.display === 'none' || v.style.width === '0px')) continue;
                  return v;
                }
              }
            }
            var all = document.querySelectorAll('video');
            for (var k = 0; k < all.length; k++) {
              var av = all[k];
              if (av.getAttribute && av.getAttribute('data-probe') === 'true') continue;
              if (av.style && (av.style.display === 'none' || av.style.width === '0px')) continue;
              return av;
            }
            return null;
          }
          var v = findVideo();
          if (!v) return false;
          // webkitEnterFullscreen is the only supported fullscreen method on iPhone Safari
          if (typeof v.webkitEnterFullscreen === 'function') {
            try { v.webkitEnterFullscreen(); } catch(e) {}
            return true;
          } else if (typeof v.webkitEnterFullScreen === 'function') {
            try { v.webkitEnterFullScreen(); } catch(e) {}
            return true;
          }
          return false;
        })()
        '''
      ]);
      if (result is bool) return result;
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Sets up a listener for webkitendfullscreen on the iOS <video> element.
  /// When fired, restores _isFullScreen = false so Flutter UI syncs with iOS exit.
  void _listenForIosWebkitFullscreenEnd() {
    if (!kIsWeb) return;
    _iosWebkitFullscreenSubscription?.cancel();
    _iosWebkitFullscreenSubscription = null;
    try {
      final jsListener = js.context.callMethod('eval', [
        r'''
        (function(callback) {
          function findVideo() {
            var fvs = document.querySelectorAll('flutter-view');
            for (var i = 0; i < fvs.length; i++) {
              var sr = fvs[i].shadowRoot;
              if (sr) {
                var vids = sr.querySelectorAll('video');
                for (var j = 0; j < vids.length; j++) {
                  var v = vids[j];
                  if (v.getAttribute && v.getAttribute('data-probe') === 'true') continue;
                  if (v.style && (v.style.display === 'none' || v.style.width === '0px')) continue;
                  return v;
                }
              }
            }
            var all = document.querySelectorAll('video');
            for (var k = 0; k < all.length; k++) {
              var av = all[k];
              if (av.getAttribute && av.getAttribute('data-probe') === 'true') continue;
              if (av.style && (av.style.display === 'none' || av.style.width === '0px')) continue;
              return av;
            }
            return null;
          }
          var v = findVideo();
          if (v && v.addEventListener) {
            var onEnd = function() {
              v.removeEventListener('webkitendfullscreen', onEnd);
              if (typeof callback === 'function') callback();
            };
            v.addEventListener('webkitendfullscreen', onEnd);
            return true;
          }
          return false;
        })
        '''
      ]);
      if (jsListener != null) {
        jsListener.apply([
          () {
            if (mounted && _isFullScreen) {
              final wasPlaying = _isPlaying || (_controller?.value.isPlaying ?? false);
              setState(() => _isFullScreen = false);
              _applyFullScreenState(false, fromBrowserEvent: true);
              if (wasPlaying) {
                Future.delayed(const Duration(milliseconds: 150), () {
                  if (mounted && wasPlaying && _controller != null && !_controller!.value.isPlaying) {
                    _controller!.play();
                    _webTracker?.play();
                  }
                });
              }
            }
          }
        ]);
      }
      js.context['__wca_on_ios_fullscreen_exit'] = () {
        if (mounted && _isFullScreen) {
          final wasPlaying = _isPlaying || (_controller?.value.isPlaying ?? false);
          setState(() => _isFullScreen = false);
          _applyFullScreenState(false, fromBrowserEvent: true);
          if (wasPlaying) {
            Future.delayed(const Duration(milliseconds: 150), () {
              if (mounted && wasPlaying && _controller != null && !_controller!.value.isPlaying) {
                _controller!.play();
                _webTracker?.play();
              }
            });
          }
        }
      };

      js.context.callMethod('eval', [
        r'''
        (function() {
          function findVideo() {
            var fvs = document.querySelectorAll('flutter-view');
            for (var i = 0; i < fvs.length; i++) {
              var sr = fvs[i].shadowRoot;
              if (sr) {
                var vids = sr.querySelectorAll('video');
                for (var j = 0; j < vids.length; j++) {
                  var v = vids[j];
                  if (v.getAttribute && v.getAttribute('data-probe') === 'true') continue;
                  if (v.style && (v.style.display === 'none' || v.style.width === '0px')) continue;
                  return v;
                }
              }
            }
            var all = document.querySelectorAll('video');
            for (var k = 0; k < all.length; k++) {
              var av = all[k];
              if (av.getAttribute && av.getAttribute('data-probe') === 'true') continue;
              if (av.style && (av.style.display === 'none' || av.style.width === '0px')) continue;
              return av;
            }
            return null;
          }
          var v = findVideo();
          if (v && v.addEventListener) {
            var onExit = function() {
              if (v.removeEventListener) {
                v.removeEventListener('webkitendfullscreen', onExit);
              }
              if (window.__wca_on_ios_fullscreen_exit) {
                window.__wca_on_ios_fullscreen_exit();
              }
            };
            v.addEventListener('webkitendfullscreen', onExit);
          }
        })()
        '''
      ]);
    } catch (_) {}
  }

  void _applyFullScreenState(bool isFull, {bool fromBrowserEvent = false}) {
    try {
      if (isFull) {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        if (mounted) {
          final mq = MediaQuery.of(context);
          if (mq.orientation == Orientation.portrait && mq.size.shortestSide < 600) {
            _showRotationHint();
          }
        }
      } else {
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }
    } catch (_) {}

    if (!kIsWeb) return;

    try {
      if (isFull) {
        if (_isIPhoneWeb()) {
          // iPhone Safari does not support requestFullscreen() on non-<video> elements.
          // Use webkitEnterFullscreen() on the actual <video> element instead.
          if (!fromBrowserEvent) {
            final entered = _tryIosWebkitEnterFullscreen();
            if (entered) {
              _listenForIosWebkitFullscreenEnd();
            }
          }
          _lockOrientationLandscapeSafe();
        } else {
          // Desktop / Android Chrome / iPad Safari: use standard Fullscreen API with landscape lock
          if (!fromBrowserEvent && html.document.fullscreenElement == null) {
            _requestFullscreenWithLandscapeOrientation();
          } else if (html.document.fullscreenElement != null) {
            _lockOrientationLandscapeSafe();
          }
        }
      } else {
        // Exiting fullscreen
        _iosWebkitFullscreenSubscription?.cancel();
        _iosWebkitFullscreenSubscription = null;
        if (_isIPhoneWeb() && !fromBrowserEvent) {
          _webTracker?.exitWebkitFullscreen();
        }
        if (!fromBrowserEvent && html.document.fullscreenElement != null) {
          html.document.exitFullscreen();
        }
        _unlockOrientationSafe();
      }
    } catch (e) {
      debugPrint('[VideoPlayerModal] _applyFullScreenState error: $e');
    }
  }

  /// Returns the effective viewport width for the fullscreen overlay.
  /// On iOS Safari, MediaQuery.size.width reflects the layout viewport which
  /// may be narrower than window.innerWidth when browser chrome is visible.
  /// Using window.innerWidth ensures the overlay fills the actual visual viewport.
  double _viewportWidth(double fallback) {
    if (!kIsWeb) return fallback;
    try {
      final w = html.window.innerWidth;
      if (w != null && w > 0) return w.toDouble();
    } catch (_) {}
    return fallback;
  }

  /// Returns the effective viewport height for the fullscreen overlay.
  /// On iOS Safari, using window.innerHeight gives the visual viewport height
  /// (between the URL bar and bottom toolbar), which is what the user sees.
  double _viewportHeight(double fallback) {
    if (!kIsWeb) return fallback;
    try {
      final h = html.window.innerHeight;
      if (h != null && h > 0) return h.toDouble();
    } catch (_) {}
    return fallback;
  }

  void _applyNoDownloadRestrictions() {
    if (!kIsWeb || _downloadRestrictionsApplied) return;
    try {
      void applyTo(dynamic node) {
        if (node == null) return;
        try {
          if (node is html.Element) {
            node.setAttribute('controlsList', 'nodownload');
            node.setAttribute('disablePictureInPicture', 'true');
            node.style.objectFit = 'contain';
            if (node.getAttribute('data-context-blocked') != 'true') {
              node.setAttribute('data-context-blocked', 'true');
              node.onContextMenu.listen((e) => e.preventDefault());
            }
          }
        } catch (_) {}
      }

      final videoElements = html.document.getElementsByTagName('video');
      for (final node in videoElements) {
        applyTo(node);
      }
      final flutterViews = html.document.querySelectorAll('flutter-view');
      for (final fv in flutterViews) {
        final sr = fv.shadowRoot;
        if (sr != null) {
          final shadowVideos = sr.querySelectorAll('video');
          for (final sv in shadowVideos) {
            applyTo(sv);
          }
        }
      }
      _downloadRestrictionsApplied = true;
    } catch (_) {}
  }

  bool get _isIosNativePlayer =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  bool get _isAndroidNativePlayer =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String _androidMediaDiagnosticLabel() {
    final uri = Uri.tryParse(widget.videoUrl);
    final path = uri?.path.toLowerCase() ?? '';
    final extension = path.endsWith('.webm')
        ? 'webm'
        : path.endsWith('.mp4')
            ? 'mp4'
            : path.endsWith('.m4v')
                ? 'm4v'
            : 'unknown';
    final signedQuery = uri?.queryParameters.keys.any(
          (key) => key.toLowerCase().contains('signature') ||
              key.toLowerCase().contains('credential'),
        ) ??
        false;
    final scheme = uri?.scheme.isNotEmpty == true ? uri!.scheme : 'unknown';
    final host = uri?.host.isNotEmpty == true ? uri!.host : 'unknown';
    return 'scheme=$scheme host=$host format=$extension '
        'signedQuery=$signedQuery';
  }

  String _playerErrorCategory(String? description) {
    final value = (description ?? '').toLowerCase();
    if (value.contains('code 4') ||
        value.contains('not_supported') ||
        value.contains('cannot open') ||
        value.contains('-11828') ||
        value.contains('-11821') ||
        value.contains('media_err_src_not_supported') ||
        value.contains('media_err_decode')) {
      return 'unsupported_format';
    }
    if (value.contains('timeout') || value.contains('timed out')) {
      return 'timeout';
    }
    if (value.contains('http') || value.contains('network') ||
        value.contains('connection')) {
      return 'network';
    }
    return value.isEmpty ? 'empty' : 'platform_error';
  }

  static String _formatFriendlyErrorMessage(
    String? rawError, {
    bool isWebm = false,
    bool isSafariOrIos = false,
  }) {
    if (isWebm && isSafariOrIos) {
      return 'WebM video format is not supported on iOS devices. Please view on Chrome/Desktop or use an MP4 version.';
    }
    final raw = (rawError ?? '').replaceAll('Exception: ', '').trim();
    final lower = raw.toLowerCase();

    if (lower.isEmpty) {
      return 'Unable to play video. Tap Retry to reconnect.';
    }

    if (isWebm &&
        (lower.contains('code 4') ||
            lower.contains('not_supported') ||
            lower.contains('src_not_supported'))) {
      return 'WebM video format is not supported on iOS devices. Please view on Chrome/Desktop or use an MP4 version.';
    }

    if (lower.contains('cannot open') ||
        lower.contains('format unsupported') ||
        lower.contains('media_err_decode') ||
        lower.contains('media_err_src_not_supported') ||
        lower.contains('not_supported') ||
        lower.contains('-11828') ||
        lower.contains('-11821') ||
        lower.contains('-11850') ||
        lower.contains('-12847') ||
        lower.contains('unsupported codec') ||
        lower.contains('unsupported format') ||
        lower.contains('code 4') ||
        lower.contains('code 3')) {
      return 'This video format or codec is not supported by your device. Please contact support or try a compatible MP4 video.';
    }

    if (lower.contains('403') ||
        lower.contains('forbidden') ||
        lower.contains('signaturedoesnotmatch') ||
        lower.contains('accessdenied') ||
        lower.contains('expired')) {
      return 'Video access has expired or was denied. Tap Retry to refresh the video session.';
    }

    if (lower.contains('timeoutexception') ||
        lower.contains('timed out') ||
        lower.contains('timeout')) {
      return 'Video initialization timed out. The network connection may be slow. Tap Retry to reconnect.';
    }

    if (lower.contains('http') ||
        lower.contains('network') ||
        lower.contains('connection') ||
        lower.contains('offline') ||
        lower.contains('failed host lookup') ||
        lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('-1009') ||
        lower.contains('-1001')) {
      return 'Network connection is unavailable or unstable. Please check your internet connection and tap Retry.';
    }

    if (_isAutoplayNotAllowedError(lower)) {
      return 'Autoplay was restricted by the browser. Tap Play to start video.';
    }

    if (lower.contains('416') || lower.contains('range not satisfiable')) {
      return 'The video server does not support byte-range streaming for this device. Please report this to support.';
    }

    return raw;
  }

  static bool _isAutoplayNotAllowedError(String? errorDescription) {
    if (errorDescription == null) return false;
    final lower = errorDescription.toLowerCase();
    return lower.contains('notallowederror') ||
        lower.contains('not allowed') ||
        lower.contains('user denied permission') ||
        lower.contains('gesture') ||
        lower.contains('autoplay');
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final isMobile = mediaQuery.size.shortestSide < 600 || screenSize.width < 600;
    final isTablet = !isMobile && screenSize.width < 1024;
    final isPhoneLandscape = isMobile && mediaQuery.orientation == Orientation.landscape;
    final double horizPadding = _isFullScreen
        ? 0.0
        : (isMobile ? (isPhoneLandscape ? 8.0 : 12.0) : (isTablet ? 16.0 : 24.0));
    final double vertPadding = _isFullScreen
        ? 0.0
        : (isMobile ? (isPhoneLandscape ? 6.0 : 16.0) : (isTablet ? 20.0 : 24.0));

    final double availableWidth = (screenSize.width - (horizPadding * 2)).clamp(280.0, screenSize.width);
    final double availableHeight = (screenSize.height - (vertPadding * 2)).clamp(260.0, screenSize.height);

    if (mediaQuery.orientation == Orientation.landscape && _showRotationHintBanner) {
      _showRotationHintBanner = false;
      _rotationHintTimer?.cancel();
    }

    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_isFullScreen ? 0 : 16),
      ),
      clipBehavior: Clip.antiAlias,
      insetPadding: _isFullScreen
          ? EdgeInsets.zero
          : EdgeInsets.symmetric(horizontal: horizPadding, vertical: vertPadding),
      child: PopScope(
        canPop: !_isFullScreen,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_isFullScreen) {
            _toggleFullScreen();
          }
        },
        child: Focus(
          autofocus: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) {
              if (event.logicalKey == LogicalKeyboardKey.space ||
                  event.logicalKey == LogicalKeyboardKey.keyK) {
                _togglePlayPause();
                return KeyEventResult.handled;
              } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                _seekForward10();
                return KeyEventResult.handled;
              } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _seekBackward10();
                return KeyEventResult.handled;
              } else if (event.logicalKey == LogicalKeyboardKey.keyM) {
                if (_controller != null) {
                  setState(() {
                    _controller!.setVolume(_controller!.value.volume > 0 ? 0.0 : 1.0);
                  });
                }
                return KeyEventResult.handled;
              }
            }
            return KeyEventResult.ignored;
          },
          child: ConstrainedBox(
            constraints: _isFullScreen
                ? const BoxConstraints(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                  )
                : BoxConstraints(
                    maxWidth: availableWidth.clamp(280.0, 960.0),
                    maxHeight: availableHeight.clamp(isPhoneLandscape ? 260.0 : 360.0, 680.0),
                  ),
            child: SizedBox(
              width: _isFullScreen ? _viewportWidth(screenSize.width) : null,
              height: _isFullScreen ? _viewportHeight(screenSize.height) : null,
              child: _isFullScreen
                  ? _buildFullScreenLayout()
                  : _buildWindowedLayout(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar({bool isOverlay = false}) {
    return Container(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: isOverlay ? (MediaQuery.of(context).padding.top + 8) : 14,
        bottom: 14,
      ),
      decoration: BoxDecoration(
        color: isOverlay ? null : const Color(0xFF1E293B),
        gradient: isOverlay
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.85),
                  Colors.transparent,
                ],
              )
            : null,
        border: isOverlay
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFF334155))),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.play_circle_fill_rounded,
            color: AppColors.primary,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.title,
              style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // IconButton(
          //   icon: Icon(
          //     _isFullScreen
          //         ? Icons.fullscreen_exit_rounded
          //         : Icons.fullscreen_rounded,
          //     color: Colors.white70,
          //     size: 22,
          //   ),
          //   tooltip: _isFullScreen ? 'Exit Full Screen' : 'Full Screen',
          //   onPressed: _toggleFullScreen,
          // ),
          IconButton(
            icon: const Icon(Icons.close_rounded,
                color: Colors.white70, size: 22),
            tooltip: 'Close',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildFullScreenLayout() {
    final hasError = _hasError;
    final isInit = _isInitialized && _controller != null;

    return Container(
      color: Colors.black,
      width: double.infinity,
      height: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background tap surface to reveal controls when clicking outside video in pillarbox/letterbox areas
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _triggerCenterControls,
            child: const SizedBox.expand(),
          ),

          // Edge-to-edge video layer, fitted via aspect ratio without layout squashing
          Center(
            child: hasError
                ? _buildErrorView()
                : !isInit
                    ? _buildLoadingView()
                    : _buildVideoSurface(),
          ),

          // Floating Top Bar Overlay
          _buildControlsOverlay(
            isTop: true,
            child: _buildTopBar(isOverlay: true),
          ),

          // Floating Bottom Controls Bar Overlay
          if (isInit)
            _buildControlsOverlay(
              isTop: false,
              child: _buildControlsBar(isOverlay: true),
            ),

          // Non-intrusive rotation hint banner for iOS Safari / mobile portrait users
          if (_showRotationHintBanner)
            Positioned(
              top: MediaQuery.of(context).padding.top + 60,
              left: 16,
              right: 16,
              child: Center(
                child: Container(
                  key: const Key('ios_rotation_hint_banner'),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.8)),
                    boxShadow: const [
                      BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 3)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.screen_rotation_rounded, color: Colors.amberAccent, size: 18),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Rotate device for landscape fullscreen view',
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWindowedLayout() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopBar(isOverlay: false),
        Expanded(
          child: Container(
            color: Colors.black,
            child: Center(
              child: _hasError
                  ? _buildErrorView()
                  : !_isInitialized || _controller == null
                      ? _buildLoadingView()
                      : _buildVideoSurface(),
            ),
          ),
        ),
        if (_isInitialized && _controller != null)
          _buildControlsBar(isOverlay: false),
      ],
    );
  }

  Widget _buildControlsOverlay({required Widget child, required bool isTop}) {
    return Positioned(
      top: isTop ? 0 : null,
      bottom: isTop ? null : 0,
      left: 0,
      right: 0,
      child: AnimatedBuilder(
        animation: _centerControlsFadeAnimation,
        builder: (context, _) {
          final bool shouldShow = _showCenterControls ||
              _centerControlsFadeAnimation.value > 0.0 ||
              _isDragging;
          final double opacity =
              _isDragging ? 1.0 : _centerControlsFadeAnimation.value;
          if (!shouldShow && opacity == 0.0) {
            return const SizedBox.shrink();
          }
          return IgnorePointer(
            ignoring: !shouldShow,
            child: Opacity(
              opacity: opacity.clamp(0.0, 1.0),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Widget _buildLoadingView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 44,
          height: 44,
          child: CircularProgressIndicator(
            color: AppColors.primary,
            strokeWidth: 3.5,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _isRetrying ? 'Video access expired. Retrying...' : 'Loading video...',
          style: GoogleFonts.inter(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildErrorView() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded,
              color: Colors.redAccent, size: 48),
          const SizedBox(height: 12),
          Text(
            'Unable to stream video inline',
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _errorMessage.isNotEmpty
                ? _errorMessage
                : 'The media format, server file path, or browser security policy prevented direct playback.',
            style: GoogleFonts.inter(
              color: Colors.white60,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _hasError = false;
                    _isInitialized = false;
                    _isRetrying = true;
                    _runtimeRetryCount = 0;
                  });
                  _initPlayer(refresh: true);
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.textOnPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCenterCircularButton({
    Key? key,
    required IconData icon,
    required double iconSize,
    required double buttonSize,
    required VoidCallback onPressed,
  }) {
    return Material(
      key: key,
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        splashColor: Colors.white24,
        highlightColor: Colors.white10,
        child: Ink(
          width: buttonSize,
          height: buttonSize,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Icon(
              icon,
              color: Colors.white,
              size: iconSize,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCenterControls(bool isEnded, bool currentlyPlaying) {
    return FadeTransition(
      opacity: _centerControlsFadeAnimation,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 10-second backward control
          _buildCenterCircularButton(
            key: const Key('center_backward_10_button'),
            icon: Icons.replay_10_rounded,
            iconSize: 32,
            buttonSize: 52,
            onPressed: () {
              _triggerCenterControls();
              _seekBackward10();
            },
          ),
          const SizedBox(width: 44),
          // Center Play/Pause/Replay control
          _buildCenterCircularButton(
            key: const Key('center_play_pause_button'),
            icon: isEnded
                ? Icons.replay_rounded
                : (currentlyPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded),
            iconSize: 42,
            buttonSize: 68,
            onPressed: () {
              _triggerCenterControls();
              _togglePlayPause();
            },
          ),
          const SizedBox(width: 44),
          // 10-second forward control
          _buildCenterCircularButton(
            key: const Key('center_forward_10_button'),
            icon: Icons.forward_10_rounded,
            iconSize: 32,
            buttonSize: 52,
            onPressed: () {
              _triggerCenterControls();
              _seekForward10();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildVideoSurface() {
    return KeyedSubtree(
      key: _videoSurfaceKey,
      child: _buildVideoSurfaceContent(),
    );
  }

  Widget _buildVideoSurfaceContent() {
    final controller = _controller!;
    final effectiveDur = _duration ?? controller.value.duration;
    final hasValidDur = MediaDurationFormatter.isValidDuration(effectiveDur);
    final isEnded = hasValidDur &&
        _position >= effectiveDur - const Duration(milliseconds: 300);
    final currentlyPlaying = _isPlaying || controller.value.isPlaying;

    return MouseRegion(
      onHover: (_) => _triggerCenterControls(),
      onEnter: (_) => _triggerCenterControls(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _triggerCenterControls();
          _togglePlayPause();
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            AspectRatio(
              aspectRatio: _getVideoAspectRatio(),
              child: VideoPlayer(controller, key: const Key('active_wca_video_player')),
            ),
            // Buffering spinner: shown when genuinely buffering and not ended (never blocks interaction)
            if (_isBuffering && !isEnded)
              const IgnorePointer(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: CircularProgressIndicator(
                    color: AppColors.primary,
                    strokeWidth: 3.5,
                  ),
                ),
              ),
            // YouTube-style center playback controls (Backward 10s, Play/Pause, Forward 10s)
            if (!_isBuffering &&
                (_showCenterControls ||
                    _centerControlsFadeAnimation.value > 0.0))
              _buildCenterControls(isEnded, currentlyPlaying),
            // Skip feedback overlay (YouTube-style): fades out after ~900ms
            if (_skipFeedback != _SkipFeedback.none)
              IgnorePointer(
                child: FadeTransition(
                  opacity: Tween<double>(begin: 1.0, end: 0.0)
                      .animate(_skipFadeAnimation),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _skipFeedback == _SkipFeedback.backward
                              ? Icons.replay_10_rounded
                              : Icons.forward_10_rounded,
                          color: Colors.white,
                          size: 38,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '10 seconds',
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Seek timeout error banner with Retry option
            if (_seekErrorMessage != null)
              Positioned(
                bottom: 20,
                child: Container(
                  key: const Key('seek_error_banner'),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.8)),
                    boxShadow: const [
                      BoxShadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 4)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.info_outline_rounded, color: Colors.amberAccent, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        _seekErrorMessage!,
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        key: const Key('seek_retry_button'),
                        onPressed: _retrySeek,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Retry', style: TextStyle(fontSize: 11)),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        key: const Key('seek_error_close_button'),
                        icon: const Icon(Icons.close, color: Colors.white60, size: 16),
                        onPressed: () => setState(() => _seekErrorMessage = null),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlsBar({bool isOverlay = false}) {
    final controller = _controller!;
    final effectiveDur = _duration ?? controller.value.duration;
    final hasValidDur = MediaDurationFormatter.isValidDuration(effectiveDur);
    final maxDurMs = hasValidDur
        ? effectiveDur.inMilliseconds.toDouble()
        : (controller.value.duration.inMilliseconds > 0
            ? controller.value.duration.inMilliseconds.toDouble()
            : 1.0);
    final safeMax = maxDurMs > 0 ? maxDurMs : 1.0;

    final displayPosMs = _isDragging
        ? _dragPositionMs
        : _position.inMilliseconds.toDouble();
    final double currentSliderVal = displayPosMs.clamp(0.0, safeMax);

    final displayPos = _isDragging
        ? Duration(milliseconds: _dragPositionMs.round())
        : _position;

    final isEnded = hasValidDur &&
        _position >= effectiveDur - const Duration(milliseconds: 300);
    final currentlyPlaying = _isPlaying || controller.value.isPlaying;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 500;
        final horizontalPadding = isNarrow ? 12.0 : 16.0;

        final backwardButton = IconButton(
          key: const Key('video_player_backward_10_button'),
          icon: const Icon(
            Icons.replay_10_rounded,
            color: Colors.white,
            size: 22,
          ),
          tooltip: 'Backward 10 seconds',
          onPressed: _seekBackward10,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          visualDensity: VisualDensity.compact,
        );

        final playPauseButton = IconButton(
          key: const Key('video_player_play_pause_button'),
          icon: Icon(
            isEnded
                ? Icons.replay_rounded
                : (currentlyPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded),
            color: Colors.white,
            size: 24,
          ),
          tooltip: isEnded
              ? 'Replay'
              : (currentlyPlaying ? 'Pause' : 'Play'),
          onPressed: _togglePlayPause,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          visualDensity: VisualDensity.compact,
        );

        final forwardButton = IconButton(
          key: const Key('video_player_forward_10_button'),
          icon: const Icon(
            Icons.forward_10_rounded,
            color: Colors.white,
            size: 22,
          ),
          tooltip: 'Forward 10 seconds',
          onPressed: _seekForward10,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          visualDensity: VisualDensity.compact,
        );

        final durationText = Text(
          MediaDurationFormatter.formatTimestampPair(
            position: displayPos,
            duration: hasValidDur ? effectiveDur : null,
          ),
          style: GoogleFonts.inter(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        );

        final speedButton = PopupMenuButton<double>(
          initialValue: controller.value.playbackSpeed,
          tooltip: 'Playback Speed',
          onSelected: (speed) {
            controller.setPlaybackSpeed(speed);
            setState(() {});
          },
          itemBuilder: (context) => [
            for (final speed in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
              PopupMenuItem(
                value: speed,
                child: Text('${speed}x',
                    style: GoogleFonts.inter(fontSize: 12)),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 4.0),
            child: Text(
              '${controller.value.playbackSpeed}x',
              style: GoogleFonts.inter(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );

        final qualityButton = PopupMenuButton<String>(
          initialValue: _selectedQuality,
          tooltip: 'Video Quality',
          onSelected: _switchQuality,
          itemBuilder: (context) => [
            for (final q in ['Auto', '480p', '360p'])
              PopupMenuItem(
                value: q,
                child: Row(
                  children: [
                    if (_selectedQuality == q) ...[
                      const Icon(Icons.check, size: 14, color: AppColors.primary),
                      const SizedBox(width: 6),
                    ] else ...[
                      const SizedBox(width: 20),
                    ],
                    Text(
                      q,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: _selectedQuality == q ? FontWeight.w700 : FontWeight.w500,
                        color: _selectedQuality == q ? AppColors.primary : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 4.0),
            child: Text(
              _selectedQuality,
              style: GoogleFonts.inter(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );

        final volumeButton = IconButton(
          icon: Icon(
            controller.value.volume > 0
                ? Icons.volume_up_rounded
                : Icons.volume_off_rounded,
            color: Colors.white70,
            size: 20,
          ),
          onPressed: () {
            setState(() {
              if (controller.value.volume > 0) {
                controller.setVolume(0.0);
              } else {
                controller.setVolume(1.0);
              }
            });
          },
          tooltip: 'Mute/Unmute',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          visualDensity: VisualDensity.compact,
        );

        final fullscreenButton = IconButton(
          key: const Key('video_player_fullscreen_button'),
          icon: Icon(
            _isFullScreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
            color: Colors.white70,
            size: 20,
          ),
          onPressed: _toggleFullScreen,
          tooltip: _isFullScreen ? 'Exit Full Screen' : 'Full Screen',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          visualDensity: VisualDensity.compact,
        );

        return Container(
          padding: EdgeInsets.only(
            left: horizontalPadding,
            right: horizontalPadding,
            top: 10,
            bottom: isOverlay ? (MediaQuery.of(context).padding.bottom + 10) : 10,
          ),
          decoration: BoxDecoration(
            color: isOverlay ? null : const Color(0xFF1E293B),
            gradient: isOverlay
                ? LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.85),
                      Colors.transparent,
                    ],
                  )
                : null,
            border: isOverlay
                ? null
                : const Border(top: BorderSide(color: Color(0xFF334155))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Seek / Progress bar Stack
              Stack(
                alignment: Alignment.center,
                children: [
                  // Underneath: VideoProgressIndicator (keeps controller-level compatibility & test discovery)
                  // Wrapped in IgnorePointer so it cannot intercept gestures or trigger unwanted controller.seekTo calls
                  IgnorePointer(
                    child: Opacity(
                      opacity: 0.0,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: VideoProgressIndicator(
                          controller,
                          allowScrubbing: false,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                        ),
                      ),
                    ),
                  ),
                  // Draggable seek bar with clearly visible thumb
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      trackShape: const RectangularSliderTrackShape(),
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                      activeTrackColor: AppColors.primary,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: AppColors.primary,
                      overlayColor: AppColors.primary.withValues(alpha: 0.2),
                    ),
                    child: Slider(
                      value: currentSliderVal,
                      min: 0.0,
                      max: safeMax,
                      onChangeStart: _onSeekStart,
                      onChanged: hasValidDur ? _onSeekChanged : null,
                      onChangeEnd: _onSeekEnd,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (isNarrow) ...[
                // Mobile responsive layout
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: durationText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    speedButton,
                    const SizedBox(width: 4),
                    qualityButton,
                    const SizedBox(width: 4),
                    volumeButton,
                    const SizedBox(width: 4),
                    fullscreenButton,
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    backwardButton,
                    const SizedBox(width: 20),
                    playPauseButton,
                    const SizedBox(width: 20),
                    forwardButton,
                  ],
                ),
              ] else ...[
                // Desktop / wide screen layout
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Left-side controls occupying available space
                    Expanded(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          backwardButton,
                          playPauseButton,
                          forwardButton,
                          const SizedBox(width: 8),
                          Flexible(
                            child: durationText,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Extreme right-side controls group (Playback Speed, Volume, Fullscreen)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        speedButton,
                        const SizedBox(width: 4),
                        qualityButton,
                        const SizedBox(width: 4),
                        volumeButton,
                        const SizedBox(width: 4),
                        fullscreenButton,
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
