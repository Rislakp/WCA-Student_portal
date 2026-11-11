import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:universal_html/html.dart' as html;
import 'package:universal_html/js.dart' as js;
import 'package:student_frontend/services/video_metadata_resolver.dart';
import 'package:student_frontend/utils/video_request_logger.dart';

/// Callback signatures for WebMediaEventTracker
typedef OnDurationDiscovered = void Function(Duration duration);
typedef OnPositionUpdate = void Function(Duration position);
typedef OnSeekStateChanged = void Function(bool isSeeking);
typedef OnPlayStateChanged = void Function(bool isPlaying);
typedef OnMediaError = void Function(String errorMessage);
typedef OnCanPlay = void Function();
typedef OnBufferingChanged = void Function(bool isBuffering);
typedef OnEnded = void Function();
typedef OnDimensionsDiscovered = void Function(int width, int height);

/// Connects directly to the underlying browser HTML5 VideoElement for
/// reliable metadata discovery, seeking, and media lifecycle events on Web.
///
/// Features:
/// - Fast direct reference binding (zero recursive DOM traversal or eval in poll loop)
/// - Safe WebM duration resolution (uses pure-Dart Range requests, never secondary 1e9 probe decoders)
/// - Genuine buffering detection (waiting, playing, canplay, timeupdate)
/// - Real seekable range verification to prevent black-screen seeking stalls
/// - Asynchronous seek lifecycle management with automatic decoder recovery
/// - Full media state diagnostics for browser verification
class WebMediaEventTracker {
  final String videoUrl;
  int? playerId;
  final String? sessionId;
  final OnDurationDiscovered? onDurationDiscovered;
  final OnPositionUpdate? onPositionUpdate;
  final OnSeekStateChanged? onSeekStateChanged;
  final OnPlayStateChanged? onPlayStateChanged;
  final OnCanPlay? onCanPlay;
  final OnMediaError? onMediaError;
  final OnBufferingChanged? onBufferingChanged;
  final OnEnded? onEnded;
  final OnDimensionsDiscovered? onDimensionsDiscovered;
  final VoidCallback? onStallTimeout;
  final VoidCallback? onWebkitFullscreenBegin;
  final VoidCallback? onWebkitFullscreenEnd;
  final bool Function()? isPlaybackExpected;

  html.VideoElement? _attachedElement;
  dynamic _attachedJsElement;
  Completer<bool>? _attachmentCompleter;
  final List<StreamSubscription> _subscriptions = [];
  Timer? _searchTimer;
  Timer? _pollTimer;
  bool _isDisposed = false;
  bool get isDisposed => _isDisposed;
  bool _userPaused = false;
  Duration? _knownDuration;
  bool _isResolvingDuration = false;
  bool _isSeekingInProgress = false;
  double _lastReportedTime = -1.0;
  String? _jsCallbackKey;
  int _lastDiscoveredWidth = 0;
  int _lastDiscoveredHeight = 0;

  double _lastAdvancingTime = -1.0;
  DateTime _lastAdvancingTimestamp = DateTime.now();
  int _stallRecoveryAttempts = 0;
  DateTime? _lastStallRecoveryAttempt;
  int _fastRecoveryAttempts = 0;
  DateTime? _lastFastRecoveryAttempt;

  // Dedicated decoder freeze watchdog state
  Timer? _decoderWatchdogTimer;
  int _frozenTickCount = 0;
  int _decoderRecoveryAttempts = 0;
  DateTime? _lastSeekCompletionTime;
  double _watchdogLastTime = -1.0;
  Timer? _bufferingAutoClearTimer;
  Timer? _safariDebouncedBufferingTimer;

  // Video frame stall watchdog state (audio continues, video image frozen)
  int _lastTotalDecodedFrames = -1;
  int _frameStallTickCount = 0;
  int _frameStallRecoveryAttempts = 0;
  DateTime? _lastFrameRecoveryAttempt;
  bool _listenersAttached = false;
  bool _isInternalMicroSeek = false;

  int _getTotalDecodedFrames() {
    if (_attachedElement != null) {
      try {
        final dynamic jsEl = _attachedElement;
        // 1. Check requestVideoFrameCallback count (actual presented frames)
        if (jsEl.__wca_rvfc_count != null) {
          final dynamic rvfc = jsEl.__wca_rvfc_count;
          if (rvfc is num) return rvfc.toInt();
        }
        if (jsEl.getVideoPlaybackQuality != null) {
          final dynamic q = jsEl.getVideoPlaybackQuality();
          if (q != null && q.totalVideoFrames != null) {
            return (q.totalVideoFrames as num).toInt();
          }
        }
        if (jsEl.webkitDecodedFrameCount != null) {
          return (jsEl.webkitDecodedFrameCount as num).toInt();
        }
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        if (_attachedJsElement.__wca_rvfc_count != null) {
          final dynamic rvfc = _attachedJsElement.__wca_rvfc_count;
          if (rvfc is num) return rvfc.toInt();
        }
        final dynamic q = _attachedJsElement.getVideoPlaybackQuality?.call();
        if (q != null && q.totalVideoFrames != null) {
          return (q.totalVideoFrames as num).toInt();
        }
        if (_attachedJsElement.webkitDecodedFrameCount != null) {
          return (_attachedJsElement.webkitDecodedFrameCount as num).toInt();
        }
      } catch (_) {}
    }
    return -1;
  }

  int _getDroppedVideoFrames() {
    if (_attachedElement != null) {
      try {
        final dynamic jsEl = _attachedElement;
        if (jsEl.getVideoPlaybackQuality != null) {
          final dynamic q = jsEl.getVideoPlaybackQuality();
          if (q != null && q.droppedVideoFrames != null) {
            return (q.droppedVideoFrames as num).toInt();
          }
        }
        if (jsEl.webkitDroppedFrameCount != null) {
          return (jsEl.webkitDroppedFrameCount as num).toInt();
        }
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic q = _attachedJsElement.getVideoPlaybackQuality?.call();
        if (q != null && q.droppedVideoFrames != null) {
          return (q.droppedVideoFrames as num).toInt();
        }
        if (_attachedJsElement.webkitDroppedFrameCount != null) {
          return (_attachedJsElement.webkitDroppedFrameCount as num).toInt();
        }
      } catch (_) {}
    }
    return -1;
  }

  int getTotalDecodedFrames() => _getTotalDecodedFrames();
  int getDroppedVideoFrames() => _getDroppedVideoFrames();
  int getFrameStallTickCount() => _frameStallTickCount;
  int getFrameStallRecoveryAttempts() => _frameStallRecoveryAttempts;
  bool get isInternalMicroSeek => _isInternalMicroSeek;
  int getActiveSubscriptionCount() => _subscriptions.length;

  void _emitBuffering(bool buffering) {
    if (_isDisposed) return;
    _safariDebouncedBufferingTimer?.cancel();
    _bufferingAutoClearTimer?.cancel();
    if (buffering) {
      onBufferingChanged?.call(true);
      // Failsafe safety timeout: auto-clear buffering after 15s so student is never
      // blocked behind a stuck buffering spinner if the browser fails to emit canplay/playing.
      _bufferingAutoClearTimer = Timer(const Duration(seconds: 15), () {
        if (!_isDisposed) {
          onBufferingChanged?.call(false);
        }
      });
    } else {
      onBufferingChanged?.call(false);
    }
  }

  void _scheduleSafariDebouncedBuffering() {
    if (_isDisposed) return;
    _safariDebouncedBufferingTimer?.cancel();
    _safariDebouncedBufferingTimer = Timer(const Duration(milliseconds: 350), () {
      if (!_isDisposed && !isPaused() && !isEnded() && !isDataAvailableForPlayback()) {
        _emitBuffering(true);
      }
    });
  }

  WebMediaEventTracker({
    required this.videoUrl,
    this.playerId,
    this.sessionId,
    Duration? knownDuration,
    this.onDurationDiscovered,
    this.onPositionUpdate,
    this.onSeekStateChanged,
    this.onPlayStateChanged,
    this.onCanPlay,
    this.onMediaError,
    this.onBufferingChanged,
    this.onEnded,
    this.onDimensionsDiscovered,
    this.onStallTimeout,
    this.onWebkitFullscreenBegin,
    this.onWebkitFullscreenEnd,
    this.isPlaybackExpected,
  }) : _knownDuration = (knownDuration != null && knownDuration > Duration.zero)
            ? knownDuration
            : null;

  /// Awaits until an active HTML5 video element is found and attached.
  Future<bool> waitForAttachment({Duration timeout = const Duration(seconds: 3)}) async {
    if (_isDisposed) return false;
    if (_attachedElement != null || _attachedJsElement != null) return true;
    _attachmentCompleter ??= Completer<bool>();
    try {
      return await _attachmentCompleter!.future.timeout(
        timeout,
        onTimeout: () {
          final attached = _attachedElement != null || _attachedJsElement != null;
          return attached;
        },
      );
    } catch (_) {
      return false;
    }
  }

  /// Starts listening to DOM video element events on Flutter Web.
  void initialize() {
    if (!kIsWeb) return;
    installIosWebVideoHook();

    if (_knownDuration == null) {
      final cachedSec = VideoMetadataResolver.instance.getCachedDuration(videoUrl);
      if (cachedSec != null && cachedSec > 0) {
        final d = Duration(milliseconds: (cachedSec * 1000).round());
        _knownDuration = d;
        onDurationDiscovered?.call(d);
      }
    }

    _findAndAttachVideoElement();
  }

  void _findAndAttachVideoElement() {
    if (_isDisposed) return;

    final video = _locateActiveVideo();
    if (video != null) {
      _attach(video);
      return;
    }

    int attempts = 0;
    _searchTimer?.cancel();
    _searchTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      attempts++;
      final found = _locateActiveVideo();
      if (found != null) {
        timer.cancel();
        _attach(found);
      } else if (attempts > 80) {
        timer.cancel();
      }
    });
  }

  static bool _isProbeElement(dynamic el) {
    if (el == null) return false;
    try {
      if (el is html.Element) {
        if (el.getAttribute('data-probe') == 'true') return true;
        if (el.style.display == 'none' ||
            el.style.width == '0px' ||
            el.style.left == '-9999px') {
          return true;
        }
      } else {
        final dynamic dyn = el;
        if (dyn.getAttribute != null && dyn.getAttribute('data-probe') == 'true') {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  dynamic _locateActiveVideo() {
    if (!kIsWeb) return null;

    final expectedId = (playerId != null && playerId! >= 0)
        ? 'videoElement-$playerId'
        : null;

    // 1. Direct document check (fastest path)
    if (expectedId != null) {
      try {
        final el = html.document.getElementById(expectedId);
        if (el != null && !_isProbeElement(el)) return el;
      } catch (_) {}
    }

    // 2. JS locator for Shadow DOM inside flutter-view elements
    try {
      final jsFinder = js.context.callMethod('eval', [
        '''
        (function(expectedId, targetUrl) {
          function isProbe(v) {
            if (!v) return true;
            try {
              if (v.__wca_disposed === true || (v.getAttribute && v.getAttribute('data-wca-disposed') === 'true')) return true;
              if (v.getAttribute && v.getAttribute('data-probe') === 'true') return true;
              if (v.style && (v.style.display === 'none' || v.style.width === '0px' || v.style.left === '-9999px')) return true;
            } catch(e) {}
            return false;
          }

          function urlMatches(src, target) {
            if (!src || !target) return false;
            var s = ('' + src).trim().split('?')[0];
            var t = ('' + target).trim().split('?')[0];
            if (s === t) return true;
            if (s.endsWith(t) || t.endsWith(s)) return true;
            var sf = s.split('/').pop();
            var tf = t.split('/').pop();
            return (sf && tf && sf === tf);
          }

          // Search ShadowRoot of flutter-view
          var fvs = document.querySelectorAll('flutter-view');
          for (var i = 0; i < fvs.length; i++) {
            var sr = fvs[i].shadowRoot;
            if (sr) {
              if (expectedId) {
                var el = sr.getElementById ? sr.getElementById(expectedId) : sr.querySelector('#' + expectedId);
                if (el && !isProbe(el)) return el;
                var vids = sr.querySelectorAll('video');
                for (var j = vids.length - 1; j >= 0; j--) {
                  var v = vids[j];
                  if (isProbe(v)) continue;
                  if (v.id === expectedId || (v.id && v.id.indexOf(expectedId) !== -1)) return v;
                }
              } else {
                var vids = sr.querySelectorAll('video');
                for (var j = vids.length - 1; j >= 0; j--) {
                  var v = vids[j];
                  if (isProbe(v)) continue;
                  if (targetUrl && (urlMatches(v.src, targetUrl) || urlMatches(v.currentSrc, targetUrl))) return v;
                  if (!targetUrl) return v;
                }
              }
            }
          }

          // Search whole document
          if (expectedId) {
            var q = document.querySelector('#' + expectedId);
            if (q && !isProbe(q)) return q;
            var all = document.querySelectorAll('video');
            for (var k = all.length - 1; k >= 0; k--) {
              var av = all[k];
              if (isProbe(av)) continue;
              if (av.id === expectedId || (av.id && av.id.indexOf(expectedId) !== -1)) return av;
            }
          } else {
            var all = document.querySelectorAll('video');
            for (var k = all.length - 1; k >= 0; k--) {
              var av = all[k];
              if (isProbe(av)) continue;
              if (targetUrl && (urlMatches(av.src, targetUrl) || urlMatches(av.currentSrc, targetUrl))) return av;
              if (!targetUrl) return av;
            }
          }
          return null;
        })
        '''
      ]);

      if (jsFinder != null) {
        final dynamic found = jsFinder.apply([expectedId, videoUrl]);
        if (found != null) return found;
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] Locator error: $e');
    }

    return null;
  }

  /// Installs global iOS Safari WebKit helper to ensure inline playback attributes,
  /// automatic byte-range preloading, and bridging loadedmetadata -> canplay for video_player_web.
  static void installIosWebVideoHook() {
    if (!kIsWeb) return;
    try {
      final installed = js.context['__wcaIosVideoHookInstalled'];
      if (installed == true) return;
      js.context.callMethod('eval', [
        r'''
        (function() {
          if (window.__wcaIosVideoHookInstalled) return;
          window.__wcaIosVideoHookInstalled = true;

          function enhanceVideo(video) {
            if (!video || video.nodeName !== 'VIDEO') return;

            try {
              if (video.crossOrigin !== 'anonymous') {
                video.crossOrigin = 'anonymous';
              }
              if (video.getAttribute('crossorigin') !== 'anonymous') {
                video.setAttribute('crossorigin', 'anonymous');
              }
              if (video.getAttribute('playsinline') !== 'true') {
                video.setAttribute('playsinline', 'true');
              }
              if (video.getAttribute('webkit-playsinline') !== 'true') {
                video.setAttribute('webkit-playsinline', 'true');
              }
              video.playsInline = true;
              video.webkitPlaysInline = true;
              if (!video.preload || video.preload === 'none') {
                video.preload = 'auto';
              }
            } catch (e) {}

            if (video.__wcaEnhanced) return;
            video.__wcaEnhanced = true;

            function cleanUrl(src) {
              if (!src) return '';
              var s = ('' + src).trim();
              var q = s.indexOf('?');
              return q >= 0 ? s.substring(0, q) : s;
            }

            video.addEventListener('loadstart', function() {
              console.log('[VideoHttpLog][DOM] URL: ' + cleanUrl(video.currentSrc || video.src) + ' | Initiator: dom_loadstart | Element: ' + (video.id || 'anonymous'));
            });
            video.addEventListener('seeking', function() {
              console.log('[VideoHttpLog][DOM] URL: ' + cleanUrl(video.currentSrc || video.src) + ' | Initiator: dom_seeking | Target: ' + (video.currentTime ? video.currentTime.toFixed(2) : '0') + 's');
            });
            video.addEventListener('seeked', function() {
              console.log('[VideoHttpLog][DOM] URL: ' + cleanUrl(video.currentSrc || video.src) + ' | Initiator: dom_seeked | Position: ' + (video.currentTime ? video.currentTime.toFixed(2) : '0') + 's');
            });

            var canPlayFired = false;
            video.addEventListener('canplay', function() {
              canPlayFired = true;
            });

            // Modern iOS Safari (iOS 15.4+) support for requestVideoFrameCallback:
            // Tracks actual decoded and rendered video frames presented to the compositor.
            if (typeof video.requestVideoFrameCallback === 'function') {
              video.__wca_rvfc_count = 0;
              function onFrameRendered(now, metadata) {
                video.__wca_rvfc_count = (video.__wca_rvfc_count || 0) + 1;
                if (!video.paused && !video.ended) {
                  try {
                    video.requestVideoFrameCallback(onFrameRendered);
                  } catch (e) {}
                }
              }
              video.addEventListener('play', function() {
                try {
                  video.requestVideoFrameCallback(onFrameRendered);
                } catch (e) {}
              });
              video.addEventListener('playing', function() {
                try {
                  video.requestVideoFrameCallback(onFrameRendered);
                } catch (e) {}
              });
              video.addEventListener('seeked', function() {
                try {
                  video.requestVideoFrameCallback(onFrameRendered);
                } catch (e) {}
              });
              try {
                video.requestVideoFrameCallback(onFrameRendered);
              } catch (e) {}
            }
          }

          try {
            var desc = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
            if (desc && desc.set) {
              var origSet = desc.set;
              desc.set = function(val) {
                if (this.nodeName === 'VIDEO') {
                  enhanceVideo(this);
                }
                origSet.call(this, val);
              };
              Object.defineProperty(HTMLMediaElement.prototype, 'src', desc);
            }
          } catch (e) {}

          try {
            var observer = new MutationObserver(function(mutations) {
              for (var i = 0; i < mutations.length; i++) {
                var m = mutations[i];
                for (var j = 0; j < m.addedNodes.length; j++) {
                  var node = m.addedNodes[j];
                  if (node.nodeName === 'VIDEO') {
                    enhanceVideo(node);
                  } else if (node.querySelectorAll) {
                    var vids = node.querySelectorAll('video');
                    for (var k = 0; k < vids.length; k++) {
                      enhanceVideo(vids[k]);
                    }
                  }
                  if (node.shadowRoot) {
                    try {
                      observer.observe(node.shadowRoot, { childList: true, subtree: true });
                    } catch (e) {}
                  }
                }
              }
            });

            if (document.documentElement) {
              observer.observe(document.documentElement, { childList: true, subtree: true });
            }
            var fvs = document.querySelectorAll('flutter-view');
            for (var f = 0; f < fvs.length; f++) {
              if (fvs[f].shadowRoot) {
                try {
                  observer.observe(fvs[f].shadowRoot, { childList: true, subtree: true });
                } catch (e) {}
              }
            }
          } catch (e) {}

          try {
            var existing = document.querySelectorAll('video');
            for (var e = 0; e < existing.length; e++) {
              enhanceVideo(existing[e]);
            }
          } catch (e) {}
        })();
        '''
      ]);
    } catch (e) {
      debugPrint('[WebMediaEventTracker] installIosWebVideoHook error: $e');
    }
  }

  /// Detects whether running inside Apple Safari or mobile iOS WebKit
  static bool isSafariOrIos() {
    if (!kIsWeb) return false;
    try {
      final ua = html.window.navigator.userAgent.toLowerCase();
      return ua.contains('iphone') ||
          ua.contains('ipad') ||
          ua.contains('ipod') ||
          (ua.contains('macintosh') && (html.window.navigator.maxTouchPoints ?? 0) > 0) ||
          (ua.contains('safari') && !ua.contains('chrome') && !ua.contains('android'));
    } catch (_) {
      return false;
    }
  }

  /// Checks if the current browser environment can play WebM containers.
  /// On iOS Safari, WebM with Opus/Vorbis audio or older WebKit is unsupported.
  static bool canPlayWebm() {
    if (!kIsWeb) return true;
    if (isSafariOrIos()) {
      try {
        final el = html.VideoElement();
        final canVp8Opus = el.canPlayType('video/webm; codecs="vp8, opus"');
        final canVp9Opus = el.canPlayType('video/webm; codecs="vp9, opus"');
        if (canVp8Opus.isEmpty && canVp9Opus.isEmpty) {
          return false;
        }
      } catch (_) {
        return false;
      }
    }
    try {
      final el = html.VideoElement();
      final res = el.canPlayType('video/webm');
      return res.isNotEmpty;
    } catch (_) {
      return true;
    }
  }

  void _attach(dynamic video) {
    if (_isDisposed || _attachedElement != null || _attachedJsElement != null) return;

    if (video is html.VideoElement) {
      _attachedElement = video;
    }
    _attachedJsElement = video;

    final String elId = _getAttachedElementId() ?? 'unknown';
    debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] Attached to element $elId for player $playerId');
    if (_attachmentCompleter != null && !_attachmentCompleter!.isCompleted) {
      _attachmentCompleter!.complete(true);
      _attachmentCompleter = null;
    }

    // Register global diagnostic hook for verification & subagent testing
    try {
      final diagKey = '__wca_video_diag_${playerId ?? 0}';
      js.context[diagKey] = () {
        return js.JsObject.jsify(getMediaDiagnostics());
      };
      js.context['__getWcaVideoDiagnostics'] = (dynamic pId) {
        final key = '__wca_video_diag_${pId ?? playerId ?? 0}';
        final dynamic fn = js.context[key];
        if (fn is Function) return (fn as Function)();
        return js.JsObject.jsify(getMediaDiagnostics());
      };
    } catch (_) {}

    // Preload configuration:
    // In the active playback modal, preload='auto' ensures immediate initial byte-range
    // buffering, slashing time-to-first-frame across desktop, Android, and iOS Safari.
    try {
      const String desiredPreload = 'auto';
      if (_attachedElement != null) {
        if (_attachedElement!.preload != desiredPreload) {
          _attachedElement!.preload = desiredPreload;
        }
        try {
          _attachedElement!.crossOrigin = 'anonymous';
          _attachedElement!.setAttribute('crossorigin', 'anonymous');
        } catch (_) {}
        // Ensure inline playback on iOS / mobile WebKit
        _attachedElement!.setAttribute('playsinline', 'true');
        _attachedElement!.setAttribute('webkit-playsinline', 'true');
        try {
          (_attachedElement as dynamic).playsInline = true;
          (_attachedElement as dynamic).webkitPlaysInline = true;
        } catch (_) {}
      } else if (_attachedJsElement != null) {
        final dynamic dyn = _attachedJsElement;
        if (dyn.preload != desiredPreload) {
          dyn.preload = desiredPreload;
        }
        try {
          dyn.crossOrigin = 'anonymous';
          dyn.setAttribute('crossorigin', 'anonymous');
        } catch (_) {}
        try {
          dyn.setAttribute('playsinline', 'true');
          dyn.setAttribute('webkit-playsinline', 'true');
          dyn.playsInline = true;
          dyn.webkitPlaysInline = true;
        } catch (_) {}
      }
    } catch (_) {}

    // Attach listeners
    if (_attachedElement != null) {
      _attachDartListeners(_attachedElement!);
    } else if (_attachedJsElement != null) {
      _attachJsListeners(_attachedJsElement);
    }


    // Start lightweight 250ms polling loop using direct property accesses
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }

      // Check if attached element has become disconnected from DOM
      if (!_isElementConnected()) {
        _cleanupAttachment();
        _findAndAttachVideoElement();
        return;
      }

      _emitPosition();
      _checkAndUpdateDuration();
      _checkDimensions();
      _checkPlayingState();
      _checkBufferingAndStallWatchdog();
    });

    // Start dedicated 1-second decoder freeze watchdog
    _startDecoderWatchdog();

    if (_getReadyState() >= 1) {
      _dispatchCanPlayIfReady(_attachedElement ?? _attachedJsElement);
      _handleMetadataLoaded();
      _checkDimensions();
    }
    // readyState >= 2 (HAVE_CURRENT_DATA) means the first frame has been decoded and is renderable
    if (_getReadyState() >= 2) {
      onCanPlay?.call();
      _emitBuffering(false);
    }
  }

  void _dispatchCanPlayIfReady(dynamic el) {
    if (!kIsWeb || !isSafariOrIos()) return;
    try {
      final readyState = _getReadyState();
      final durSec = _getDurationSec();
      if (readyState >= 1 && durSec.isFinite && durSec > 0) {
        if (el is html.VideoElement) {
          el.dispatchEvent(html.Event('canplay'));
        } else if (el != null) {
          js.context.callMethod('eval', [
            '''(function(v) {
              if (v && v.dispatchEvent) {
                try {
                  v.dispatchEvent(new Event('canplay'));
                } catch(e) {}
              }
            })'''
          ])?.apply([el]);
        }
      }
    } catch (_) {}
  }

  bool _isElementConnected() {
    if (_attachedElement != null) {
      try {
        final isConn = _attachedElement!.isConnected;
        if (isConn != null) return isConn;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic isConn = _attachedJsElement.isConnected;
        if (isConn is bool) return isConn;
      } catch (_) {}
    }
    return true;
  }

  DateTime _lastNetworkProgressTime = DateTime.now();

  void _recordNetworkProgress() {
    _lastNetworkProgressTime = DateTime.now();
  }

  double _calculateTotalBufferedSec() {
    final ranges = getBufferedRangesSec();
    double total = 0.0;
    for (final r in ranges) {
      total += (r[1] - r[0]);
    }
    return total;
  }

  void _attachDartListeners(html.VideoElement el) {
    if (_listenersAttached) return;
    _listenersAttached = true;
    _subscriptions.add(el.onLoadedMetadata.listen((_) {
      _handleMetadataLoaded();
      _checkDimensions();
    }));
    _subscriptions.add(el.on['resize'].listen((_) => _checkDimensions()));
    _subscriptions.add(el.onDurationChange.listen((_) => _handleDurationChanged()));
    _subscriptions.add(el.onTimeUpdate.listen((_) {
      if (!_isDisposed) _emitPosition();
    }));
    _subscriptions.add(el.onCanPlay.listen((_) {
      if (!_isDisposed) {
        onCanPlay?.call();
        _emitBuffering(false);
      }
    }));
    _subscriptions.add(el.onSeeking.listen((_) {
      if (!_isDisposed && !_isInternalMicroSeek) onSeekStateChanged?.call(true);
    }));
    _subscriptions.add(el.onSeeked.listen((_) {
      if (!_isDisposed) {
        if (_isInternalMicroSeek) {
          _isInternalMicroSeek = false;
          return;
        }
        _recordNetworkProgress();
        _notifyActiveSeekFrameReady(force: true);
        if (!_isSeekingInProgress) {
          onSeekStateChanged?.call(false);
          _emitBuffering(false);
        }
        _handleDurationChanged();
      }
    }));
    _subscriptions.add(el.on['progress'].listen((_) {
      if (!_isDisposed) _recordNetworkProgress();
    }));
    _subscriptions.add(el.onError.listen((_) {
      if (!_isDisposed) {
        final err = el.error;
        final msg = err != null
            ? 'Media error code ${err.code}: ${err.message ?? "Playback failed"}'
            : 'Unknown media playback error';
        onMediaError?.call(msg);
      }
    }));
    _subscriptions.add(el.on['waiting'].listen((_) {
      if (!_isDisposed) {
        if (isSafariOrIos()) {
          _scheduleSafariDebouncedBuffering();
        } else {
          _emitBuffering(true);
        }
      }
    }));
    _subscriptions.add(el.on['stalled'].listen((_) {
      if (!_isDisposed) _handleStallEvent();
    }));
    _subscriptions.add(el.onPlaying.listen((_) {
      if (!_isDisposed) {
        _userPaused = false;
        _emitBuffering(false);
        onPlayStateChanged?.call(true);
      }
    }));
    _subscriptions.add(el.onPause.listen((_) {
      if (!_isDisposed) onPlayStateChanged?.call(false);
    }));
    _subscriptions.add(el.onEnded.listen((_) {
      if (!_isDisposed) {
        onEnded?.call();
        onPlayStateChanged?.call(false);
      }
    }));
    _subscriptions.add(el.on['webkitbeginfullscreen'].listen((_) {
      if (!_isDisposed) onWebkitFullscreenBegin?.call();
    }));
    _subscriptions.add(el.on['webkitendfullscreen'].listen((_) {
      if (!_isDisposed) onWebkitFullscreenEnd?.call();
    }));
  }

  void _attachJsListeners(dynamic video) {
    if (_listenersAttached) return;
    _listenersAttached = true;
    _jsCallbackKey = '__wca_student_media_evt_${sessionId ?? playerId ?? "default"}';
    try {
      js.context[_jsCallbackKey!] = (dynamic evtName) {
        if (_isDisposed) return;
        final name = evtName?.toString() ?? '';
        switch (name) {
          case 'timeupdate':
            _emitPosition();
            break;
          case 'loadedmetadata':
            _handleMetadataLoaded();
            _checkDimensions();
            break;
          case 'resize':
            _checkDimensions();
            break;
          case 'durationchange':
            _handleDurationChanged();
            break;
          case 'progress':
            _recordNetworkProgress();
            break;
          case 'canplay':
            _notifyActiveSeekFrameReady(force: true);
            onCanPlay?.call();
            _emitBuffering(false);
            break;
          case 'seeking':
            if (!_isInternalMicroSeek) onSeekStateChanged?.call(true);
            break;
          case 'seeked':
            if (_isInternalMicroSeek) {
              _isInternalMicroSeek = false;
              break;
            }
            _recordNetworkProgress();
            _notifyActiveSeekFrameReady(force: true);
            if (!_isSeekingInProgress) {
              onSeekStateChanged?.call(false);
              _emitBuffering(false);
            }
            _handleDurationChanged();
            break;
          case 'waiting':
            if (isSafariOrIos()) {
              _scheduleSafariDebouncedBuffering();
            } else {
              _emitBuffering(true);
            }
            break;
          case 'stalled':
            _handleStallEvent();
            break;
          case 'playing':
            _userPaused = false;
            _notifyActiveSeekFrameReady();
            _emitBuffering(false);
            onPlayStateChanged?.call(true);
            break;
          case 'pause':
            onPlayStateChanged?.call(false);
            break;
          case 'ended':
            onEnded?.call();
            onPlayStateChanged?.call(false);
            break;
          case 'webkitbeginfullscreen':
            onWebkitFullscreenBegin?.call();
            break;
          case 'webkitendfullscreen':
            onWebkitFullscreenEnd?.call();
            break;
          case 'error':
            onMediaError?.call('Media playback error');
            break;
        }
      };

      final jsHook = js.context.callMethod('eval', [
        '''
        (function(video, key) {
          if (!video || !video.addEventListener) return;
          var events = ['loadedmetadata', 'resize', 'durationchange', 'timeupdate', 'canplay', 'seeking', 'seeked', 'waiting', 'stalled', 'playing', 'pause', 'ended', 'error', 'webkitbeginfullscreen', 'webkitendfullscreen', 'progress'];
          for (var i = 0; i < events.length; i++) {
            (function(evt) {
              video.addEventListener(evt, function(e) {
                var handler = window[key];
                if (handler) handler(evt);
              });
            })(events[i]);
          }
        })
        '''
      ]);
      if (jsHook != null) {
        jsHook.apply([video, _jsCallbackKey]);
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] Hook JS listeners error: $e');
    }
  }

  // --- Direct Property Accessors (Zero eval, zero DOM search) ---

  double _getCurrentTimeSec() {
    if (_attachedElement != null) {
      try {
        final t = _attachedElement!.currentTime.toDouble();
        if (t.isFinite && !t.isNaN && t >= 0) return t;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic t = _attachedJsElement.currentTime;
        if (t is num && t.isFinite && !t.isNaN && t >= 0) return t.toDouble();
      } catch (_) {}
    }
    return 0.0;
  }

  double _getDurationSec() {
    if (_attachedElement != null) {
      try {
        final d = _attachedElement!.duration.toDouble();
        if (d.isFinite && !d.isNaN && d > 0) return d;
        if (d.isInfinite) return double.infinity;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic d = _attachedJsElement.duration;
        if (d is num) {
          if (d.isFinite && !d.isNaN && d > 0) return d.toDouble();
          if (d.isInfinite) return double.infinity;
        }
      } catch (_) {}
    }
    return double.nan;
  }

  int _getReadyState() {
    if (_attachedElement != null) {
      try {
        return _attachedElement!.readyState;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic r = _attachedJsElement.readyState;
        if (r is num) return r.toInt();
      } catch (_) {}
    }
    return 0;
  }

  int _getNetworkState() {
    if (_attachedElement != null) {
      try {
        return _attachedElement!.networkState ?? 0;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic n = _attachedJsElement.networkState;
        if (n is num) return n.toInt();
      } catch (_) {}
    }
    return 0;
  }

  bool _isElementSeeking() {
    if (_attachedElement != null) {
      try {
        final dynamic s = (_attachedElement as dynamic).seeking;
        if (s is bool) return s;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic s = _attachedJsElement.seeking;
        if (s is bool) return s;
      } catch (_) {}
      try {
        final dynamic s = _attachedJsElement['seeking'];
        if (s is bool) return s;
      } catch (_) {}
    }
    return false;
  }

  /// Public getter to inspect whether the underlying element is currently seeking
  bool isElementSeeking() => _isElementSeeking();

  /// Public getter to inspect whether an asynchronous seek operation is currently tracked
  bool get isSeekingInProgress => _isSeekingInProgress;

  void _notifyActiveSeekFrameReady({bool force = false}) {
    if (_isSeekingInProgress &&
        _pendingSeekCompleter != null &&
        !_pendingSeekCompleter!.isCompleted) {
      if (force) {
        _activeSeekCleanup?.call();
        _activeSeekCleanup = null;
        _pendingSeekCompleter!.complete(true);
        return;
      }
      final rs = _getReadyState();
      final isSeeking = _isElementSeeking();
      // On iOS Safari / WebKit or when paused, readyState may remain at 1 (HAVE_METADATA)
      // until playback actually resumes. If seeking is complete (!isSeeking), complete the seek.
      if (!isSeeking && (rs >= 2 || isDataAvailableForPlayback() || isSafariOrIos() || isPaused() || rs >= 1)) {
        _activeSeekCleanup?.call();
        _activeSeekCleanup = null;
        _pendingSeekCompleter!.complete(true);
      }
    }
  }

  void _setCurrentTimeSec(double sec) {
    if (_attachedElement != null) {
      try {
        _attachedElement!.currentTime = sec;
        return;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        _attachedJsElement['currentTime'] = sec;
        return;
      } catch (_) {}
      try {
        _attachedJsElement.currentTime = sec;
        return;
      } catch (_) {}
      try {
        js.context.callMethod('eval', [
          '(function(v, t) { if (v) v.currentTime = t; })'
        ])?.apply([_attachedJsElement, sec]);
      } catch (_) {}
    }
  }

  bool _isDocumentHidden() {
    try {
      if (html.document.hidden == true) return true;
    } catch (_) {}
    try {
      final dynamic doc = js.context['document'];
      if (doc != null && doc['hidden'] == true) return true;
    } catch (_) {}
    return false;
  }

  void _checkPlayingState() {
    bool? paused;
    bool? ended;
    if (_attachedElement != null) {
      try {
        paused = _attachedElement!.paused;
        ended = _attachedElement!.ended;
      } catch (_) {}
    }
    if (paused == null && _attachedJsElement != null) {
      try {
        final dynamic p = _attachedJsElement.paused;
        final dynamic e = _attachedJsElement.ended;
        if (p is bool) paused = p;
        if (e is bool) ended = e;
      } catch (_) {}
    }

    if (paused != null && ended != null) {
      if (!paused && !ended) {
        onPlayStateChanged?.call(true);
      } else if (paused) {
        onPlayStateChanged?.call(false);
      }
    }
  }

  void _emitPosition() {
    if (_isSeekingInProgress) return;
    final curSec = _getCurrentTimeSec();
    if (curSec.isFinite && !curSec.isNaN && curSec >= 0) {
      if (curSec != _lastReportedTime) {
        _lastReportedTime = curSec;
        // As long as currentTime is advancing, frames are actively playing:
        // ensure any stale buffering indicator is dismissed immediately.
        _emitBuffering(false);
      }
      final pos = Duration(milliseconds: (curSec * 1000).round());
      onPositionUpdate?.call(pos);
    }
  }

  void _checkAndUpdateDuration() {
    final durSec = _getDurationSec();
    if (durSec.isFinite && !durSec.isNaN && durSec > 0) {
      final d = Duration(milliseconds: (durSec * 1000).round());
      if (_knownDuration != d) {
        _knownDuration = d;
        onDurationDiscovered?.call(d);
      }
      return;
    }

    // If duration is infinite, check seekable range on active video element
    if (_knownDuration == null) {
      final seekable = getSeekableRangeMs();
      if (seekable != null && seekable.length >= 2 && seekable[1] > 0) {
        final d = Duration(milliseconds: seekable[1].round());
        if (d > Duration.zero) {
          _knownDuration = d;
          onDurationDiscovered?.call(d);
        }
      }
    }
  }

  void _handleMetadataLoaded() {
    if (_isDisposed) return;
    _dispatchCanPlayIfReady(_attachedElement ?? _attachedJsElement);
    final durSec = _getDurationSec();

    if (durSec.isFinite && !durSec.isNaN && durSec > 0) {
      final d = Duration(milliseconds: (durSec * 1000).round());
      _knownDuration = d;
      onDurationDiscovered?.call(d);
      return;
    }

    if (durSec.isInfinite || durSec.isNaN) {
      _resolveWebmDurationSafely();
    }
  }

  void _handleDurationChanged() {
    if (_isDisposed) return;
    final durSec = _getDurationSec();
    if (durSec.isFinite && !durSec.isNaN && durSec > 0) {
      final d = Duration(milliseconds: (durSec * 1000).round());
      if (_knownDuration != d) {
        _knownDuration = d;
        onDurationDiscovered?.call(d);
      }
    }
  }

  /// Resolves WebM duration safely using non-interfering HTTP Range request EBML parsing.
  /// Never spawns secondary video elements with currentTime = 1e9, preserving active playback.
  void _resolveWebmDurationSafely() {
    if (_isResolvingDuration || _knownDuration != null) return;
    _isResolvingDuration = true;

    // Check seekable range first
    final seekable = getSeekableRangeMs();
    if (seekable != null && seekable.length >= 2 && seekable[1] > 0) {
      final d = Duration(milliseconds: seekable[1].round());
      _knownDuration = d;
      onDurationDiscovered?.call(d);
      _isResolvingDuration = false;
      return;
    }

    VideoMetadataResolver.instance.resolveDuration(videoUrl).then((sec) {
      if (!_isDisposed && sec != null && sec > 0) {
        final d = Duration(milliseconds: (sec * 1000).round());
        if (_knownDuration != d) {
          _knownDuration = d;
          onDurationDiscovered?.call(d);
        }
      }
      _isResolvingDuration = false;
    }).catchError((_) {
      _isResolvingDuration = false;
    });
  }

  /// Returns seekable range in milliseconds [startMs, endMs], or null if unavailable.
  List<double>? getSeekableRangeMs() {
    try {
      dynamic seekable;
      if (_attachedElement != null) {
        seekable = _attachedElement!.seekable;
      } else if (_attachedJsElement != null) {
        seekable = _attachedJsElement.seekable;
      }
      if (seekable != null && seekable.length > 0) {
        final start = (seekable.start(0) as num).toDouble();
        final end = (seekable.end(seekable.length - 1) as num).toDouble();
        if (start.isFinite && end.isFinite && end > start) {
          return [start * 1000.0, end * 1000.0];
        }
      }
    } catch (_) {}
    return null;
  }

  double getCurrentTimeSec() => _getCurrentTimeSec();

  void setKnownDuration(Duration duration) {
    if (duration.inMilliseconds > 0) {
      _knownDuration = duration;
    }
  }

  /// Returns the intrinsic width of the video element in pixels, or 0 if unknown.
  int getVideoWidth() {
    try {
      dynamic el = _attachedElement ?? _attachedJsElement;
      if (el != null && el.videoWidth is num) {
        return (el.videoWidth as num).toInt();
      }
    } catch (_) {}
    return 0;
  }

  /// Returns the intrinsic height of the video element in pixels, or 0 if unknown.
  int getVideoHeight() {
    try {
      dynamic el = _attachedElement ?? _attachedJsElement;
      if (el != null && el.videoHeight is num) {
        return (el.videoHeight as num).toInt();
      }
    } catch (_) {}
    return 0;
  }

  /// Returns the intrinsic aspect ratio (width / height) if known, or null.
  double? getIntrinsicAspectRatio() {
    final w = getVideoWidth();
    final h = getVideoHeight();
    if (w > 0 && h > 0) {
      return w / h;
    }
    return null;
  }

  void _checkDimensions() {
    final w = getVideoWidth();
    final h = getVideoHeight();
    if (w > 0 && h > 0 && (w != _lastDiscoveredWidth || h != _lastDiscoveredHeight)) {
      _lastDiscoveredWidth = w;
      _lastDiscoveredHeight = h;
      onDimensionsDiscovered?.call(w, h);
    }
  }

  /// Returns all buffered ranges in seconds [[start, end], ...].
  List<List<double>> getBufferedRangesSec() {
    final List<List<double>> ranges = [];
    try {
      dynamic el = _attachedElement ?? _attachedJsElement;
      if (el != null) {
        final dynamic buffered = el.buffered;
        if (buffered != null && buffered.length != null && buffered.length > 0) {
          final int len = buffered.length as int;
          for (int i = 0; i < len; i++) {
            final s = (buffered.start(i) as num).toDouble();
            final e = (buffered.end(i) as num).toDouble();
            if (s.isFinite && e.isFinite && e >= s) {
              ranges.add([s, e]);
            }
          }
        }
      }
    } catch (_) {}
    return ranges;
  }

  /// Returns the seconds of buffered media available ahead of current playback position.
  double getForwardBufferSec() {
    final curSec = _getCurrentTimeSec();
    final ranges = getBufferedRangesSec();
    for (final r in ranges) {
      if (r[0] <= curSec + 0.25 && r[1] >= curSec) {
        return (r[1] - curSec).clamp(0.0, double.infinity);
      }
    }
    return 0.0;
  }

  /// Determines if data is available for current playback position.
  /// If [minForwardSec] is specified (> 0), requires at least that many seconds
  /// of forward buffer beyond currentTime.
  bool isDataAvailableForPlayback({double minForwardSec = 0.0}) {
    final readyState = _getReadyState();
    if (readyState < 2) return false;

    final curSec = _getCurrentTimeSec();
    final ranges = getBufferedRangesSec();
    for (final r in ranges) {
      final forwardTarget = minForwardSec > 0.0 ? curSec + minForwardSec : curSec + 0.05;
      if (r[0] <= curSec + 0.1 && r[1] >= forwardTarget) {
        return true;
      }
    }

    // iOS Safari / WebKit native HLS:
    // AVPlayer manages HLS demuxing/buffering pipelines internally.
    // DOM `buffered` ranges update lazily (often empty or lagging behind playback),
    // and readyState frequently stays at 2 (HAVE_CURRENT_DATA) during normal playback.
    // If readyState >= 2 and element is not seeking, Safari has decodable data.
    final bool isSeeking = _isSeekingInProgress || _isElementSeeking();
    if (isSafariOrIos() && !isSeeking) {
      if (minForwardSec <= 0.0) {
        return true;
      }
      if (readyState >= 3) {
        return true;
      }
      for (final r in ranges) {
        if (r[0] <= curSec + 0.25 && r[1] >= curSec) {
          return true;
        }
      }
      if (ranges.isEmpty) {
        return true;
      }
    }

    // If no explicit forward buffer was requested and readyState >= 3,
    // HTML5 standard states HAVE_FUTURE_DATA is available.
    if (minForwardSec <= 0.0 && readyState >= 3) {
      return true;
    }
    return false;
  }

  void _handleStallEvent() {
    if (_isDisposed) return;
    if (!isPaused() && !isEnded() && !isDataAvailableForPlayback()) {
      _emitBuffering(true);
    }
  }

  /// Watchdog that clears stale buffering spinners when data arrives,
  /// and detects/recovers from hung HTTP Range connections on S3/CloudFront.
  void _checkBufferingAndStallWatchdog() {
    if (_isDisposed) return;

    final curSec = _getCurrentTimeSec();
    final paused = isPaused();
    final ended = isEnded();
    final readyState = _getReadyState();
    final dataAvailable = isDataAvailableForPlayback();

    // 1. Clear stale buffering state if data is ready for playback
    if (dataAvailable || (readyState >= 3 && !_isSeekingInProgress)) {
      _emitBuffering(false);
    }

    final now = DateTime.now();

    // 2. Playback progress detection:
    if (curSec != _lastAdvancingTime && (curSec - _lastAdvancingTime).abs() >= 0.04) {
      _lastAdvancingTime = curSec;
      _lastAdvancingTimestamp = now;
      _stallRecoveryAttempts = 0;
      _fastRecoveryAttempts = 0;
      _lastFastRecoveryAttempt = null;
      _emitBuffering(false);
      return;
    }

    final isSeeking = _isSeekingInProgress || _isElementSeeking();
    final netState = _getNetworkState();
    final stallMs = now.difference(_lastAdvancingTimestamp).inMilliseconds;

    // If ended, actively seeking, or page/screen hidden, reset timestamp and exit
    if (ended || isSeeking || _isDocumentHidden()) {
      _lastAdvancingTimestamp = now;
      return;
    }

    // Intentionally paused check:
    // If playback is not expected (e.g. user pressed Pause), reset the advancing timestamp and exit immediately.
    final bool playbackExpected = isPlaybackExpected?.call() ?? !_userPaused;
    if (paused && !playbackExpected) {
      _lastAdvancingTimestamp = now;
      return;
    }

    // 3. Fast-recovery watchdog (1.0 s):
    //    If the element is paused, has decodable data (readyState >= 2), but
    //    playback was expected (the modal thinks we're playing), nudge play().
    //    This catches the case where a seek completed and the browser paused
    //    the element while play() was swallowed by a DOMException.
    if (paused && playbackExpected && dataAvailable && readyState >= 2 && stallMs >= 1000) {
      final canFastRecover = _lastFastRecoveryAttempt == null ||
          now.difference(_lastFastRecoveryAttempt!).inMilliseconds >= 2500;
      if (canFastRecover && _fastRecoveryAttempts < 2) {
        _lastFastRecoveryAttempt = now;
        _fastRecoveryAttempts++;
        debugPrint('[WebMediaEventTracker] Fast-recovery nudge play() attempt $_fastRecoveryAttempts (readyState: $readyState, curSec: ${curSec.toStringAsFixed(2)})');
        _safePlay();
        _emitBuffering(false);
      }
      return;
    }

    // For intentionally paused video, just reset the advancing timestamp
    if (paused) {
      _lastAdvancingTimestamp = now;
      return;
    }

    // 4. Playback stall detection (5-second threshold):
    // Video is supposed to be playing (!paused && !ended), but currentTime hasn't moved for >= 5.0s (5000ms).
    // Note: Legitimate HTTP Range requests on S3/CloudFront across regions take 1.0 - 3.0s to deliver and decode.
    // Triggering recovery at 1s aborts healthy in-flight Range requests repeatedly.
    // When an HTTP Range connection genuinely dies on S3/CloudFront, the browser sits in
    // netState == 2 (NETWORK_LOADING) until Chrome's 60-second TCP socket timeout expires.
    // By detecting a stall at 5s, we intercept and resolve the 60-second stall 12x faster without
    // thrashing normal buffering.
    if (stallMs >= 5000 && (!dataAvailable || readyState < 3)) {
      _emitBuffering(true);

      // On Safari / iOS, never aggressively mutate pipeline during VFR keyframe transitions,
      // but trigger stall recovery timeout after persistent stall (3 attempts ~ 15s)
      if (isSafariOrIos()) {
        if (stallMs >= 6000 && !dataAvailable && readyState < 3) {
          _emitBuffering(true);
          // If the network is actively downloading data (NETWORK_LOADING == 2),
          // allow the network to deliver data without calling _safePlay() which aborts in-flight HTTP 206 requests.
          if (netState == 2 && stallMs < 15000) {
            return;
          }
          if (_lastStallRecoveryAttempt == null ||
              now.difference(_lastStallRecoveryAttempt!).inMilliseconds >= 5000) {
            _lastStallRecoveryAttempt = now;
            _stallRecoveryAttempts++;
            _safePlay();
          }
        }
        if (_stallRecoveryAttempts >= 3 || stallMs >= 20000) {
          onStallTimeout?.call();
        }
        return;
      }

      if (_lastStallRecoveryAttempt == null ||
          now.difference(_lastStallRecoveryAttempt!).inMilliseconds >= 5000) {
        _lastStallRecoveryAttempt = now;
        _stallRecoveryAttempts++;

        debugPrint('[WebMediaEventTracker] Playback stall detected at ${curSec.toStringAsFixed(2)}s '
            '(stallMs: $stallMs, readyState: $readyState, netState: $netState, attempt: $_stallRecoveryAttempts)');

        forceAggressiveRecovery();

        if (_stallRecoveryAttempts >= 4) {
          onStallTimeout?.call();
        }
      }
    }
  }

  /// Dedicated decoder freeze watchdog — runs every 1 second.
  ///
  /// Distinguishes between network buffering and decoder freezes:
  /// - If data is NOT yet buffered (readyState < 3 and !dataAvailable), it is network buffering,
  ///   so we let the network download without destructive aborts (handled by _checkBufferingAndStallWatchdog at 5s).
  /// - If data IS buffered (readyState >= 3 or dataAvailable == true) but currentTime is stuck on a frame
  ///   boundary for >= 3 seconds, the decoder is frozen. Recovery retries `play()` without changing position.
  void _startDecoderWatchdog() {
    _decoderWatchdogTimer?.cancel();
    _decoderRecoveryAttempts = 0;
    _lastSeekCompletionTime = null;
    _frozenTickCount = 0;
    _frameStallTickCount = 0;
    _frameStallRecoveryAttempts = 0;
    _lastFrameRecoveryAttempt = null;
    _lastTotalDecodedFrames = -1;
    _watchdogLastTime = -1.0;

    _decoderWatchdogTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }

      final curSec = _getCurrentTimeSec();
      final paused = isPaused();
      final ended = isEnded();
      final seeking = _isSeekingInProgress || _isElementSeeking();

      final bool playbackExpected = isPlaybackExpected?.call() ?? !_userPaused;

      // Only monitor while the video is supposed to be playing
      if (paused || ended || seeking || _isDocumentHidden() || !playbackExpected) {
        _frozenTickCount = 0;
        _frameStallTickCount = 0;
        _watchdogLastTime = curSec;
        _lastTotalDecodedFrames = _getTotalDecodedFrames();
        return;
      }

      // Grace period after seeking completes: allow hardware decoder time to pre-roll
      // and synchronize audio-video clocks for large videos before counting frozen ticks.
      // Shortened from 6s to 2s on iOS Safari to rapidly catch desynchronized video frame stalls.
      final int seekGraceSec = isSafariOrIos() ? 2 : 4;
      if (_lastSeekCompletionTime != null &&
          DateTime.now().difference(_lastSeekCompletionTime!).inSeconds < seekGraceSec) {
        _frozenTickCount = 0;
        _frameStallTickCount = 0;
        _watchdogLastTime = curSec;
        _lastTotalDecodedFrames = _getTotalDecodedFrames();
        return;
      }

      // 1. Check video frame progression via getVideoPlaybackQuality() / webkitDecodedFrameCount
      // Detects video image freezes when audio continues to advance the media clock
      final int totalFrames = _getTotalDecodedFrames();
      final bool hasFrameCountApi = totalFrames >= 0;
      final bool isTimeAdvancing = _watchdogLastTime >= 0 && (curSec - _watchdogLastTime) >= 0.5;

      if (hasFrameCountApi) {
        if (_lastTotalDecodedFrames >= 0) {
          if (isTimeAdvancing && totalFrames == _lastTotalDecodedFrames) {
            // Audio/media clock is advancing, but 0 new video frames were rendered
            _frameStallTickCount++;
          } else if (totalFrames > _lastTotalDecodedFrames) {
            _frameStallTickCount = 0;
            _frameStallRecoveryAttempts = 0;
          }
        }
        _lastTotalDecodedFrames = totalFrames;
      }

      // 2. Check if currentTime has advanced since last tick (media clock freeze)
      if (_watchdogLastTime >= 0 &&
          (curSec - _watchdogLastTime).abs() < 0.01) {
        // currentTime did NOT advance for this second
        _frozenTickCount++;
      } else {
        // Playback is progressing normally
        _frozenTickCount = 0;
        _decoderRecoveryAttempts = 0;
      }
      _watchdogLastTime = curSec;

      // If the browser is actively downloading data (NETWORK_LOADING == 2) and
      // forward buffer is small (< 1.5s), this is legitimate network buffering,
      // NOT a decoder freeze. Do NOT trigger recovery; allow network to buffer.
      final netState = _getNetworkState();
      final forwardSec = getForwardBufferSec();
      if (netState == 2 && forwardSec < 1.5) {
        _frozenTickCount = 0;
        _frameStallTickCount = 0;
        return;
      }

      final hasDecodableData = isDataAvailableForPlayback(minForwardSec: 0.5);
      final now = DateTime.now();
      final recoveryCooldownMs = isSafariOrIos() ? 4000 : 3000;

      // Video frame freeze recovery (Audio playing, video frame rendering frozen):
      // On Safari / iOS HLS, GOP intervals can be up to 2s-6s and frame counts update on vsync/intervals;
      // use a threshold of 3 ticks on iOS Safari (3s audio with 0 frames rendered) to rapidly restore playback.
      final int frameFreezeThreshold = isSafariOrIos() ? 3 : 4;
      final canAttemptFrameRecovery = _lastFrameRecoveryAttempt == null ||
          now.difference(_lastFrameRecoveryAttempt!).inMilliseconds >= recoveryCooldownMs;

      if (hasDecodableData &&
          _frameStallTickCount >= frameFreezeThreshold &&
          canAttemptFrameRecovery &&
          _frameStallRecoveryAttempts < 2) {
        _lastFrameRecoveryAttempt = now;
        _frameStallRecoveryAttempts++;
        final dropped = _getDroppedVideoFrames();
        debugPrint(
          '[WebMediaEventTracker] Video frame freeze detected at '
          '${curSec.toStringAsFixed(2)}s '
          '(audio advancing, 0 frames decoded in $_frameStallTickCount ticks, totalFrames: $totalFrames, dropped: $dropped, readyState: ${_getReadyState()}, attempt: $_frameStallRecoveryAttempts) '
          '– triggering safe resync',
        );
        _frameStallTickCount = 0;
        // On iOS Safari / WebKit: perform safe play resynchronization with video pipeline nudge
        resyncPlayback(isFrameStall: true);
      }

      // Decoder clock freeze threshold: allow adequate pre-roll margin for large videos on mobile Safari (8s vs 4s)
      final canAttemptClockRecovery = _lastStallRecoveryAttempt == null ||
          now.difference(_lastStallRecoveryAttempt!).inMilliseconds >= recoveryCooldownMs;
      final int freezeThreshold = isSafariOrIos() ? 8 : 4;
      if (hasDecodableData && _frozenTickCount >= freezeThreshold && canAttemptClockRecovery && _decoderRecoveryAttempts < 2) {
        _lastStallRecoveryAttempt = now;
        _decoderRecoveryAttempts++;
        debugPrint(
          '[WebMediaEventTracker] Decoder freeze detected at '
          '${curSec.toStringAsFixed(2)}s '
          '(frozen $_frozenTickCount tick(s), readyState: ${_getReadyState()}, attempt: $_decoderRecoveryAttempts) '
          '– triggering recovery',
        );
        _frozenTickCount = 0;
        if (isSafariOrIos()) {
          // On Safari / iOS, gentle play nudge without mutating pipeline
          resyncPlayback();
        } else {
          forceAggressiveRecovery();
        }
      }
    });
  }

  /// Returns all seekable ranges in seconds [[start, end], ...].
  List<List<double>> getSeekableRangesSec() {
    final List<List<double>> ranges = [];
    try {
      dynamic seekable;
      if (_attachedElement != null) {
        seekable = _attachedElement!.seekable;
      } else if (_attachedJsElement != null) {
        seekable = _attachedJsElement.seekable;
      }
      if (seekable != null && seekable.length > 0) {
        final int len = seekable.length as int;
        for (int i = 0; i < len; i++) {
          final s = (seekable.start(i) as num).toDouble();
          final e = (seekable.end(i) as num).toDouble();
          if (s.isFinite && e.isFinite && e >= s) {
            ranges.add([s, e]);
          }
        }
      }
    } catch (_) {}
    return ranges;
  }

  /// Clamps targetSec to valid boundaries without incorrectly truncating to partial buffered ranges.
  /// When total duration is known, the full range [0, duration] is valid for WebM seeking via HTTP Range requests.
  double clampToSeekable(double targetSec) {
    if (targetSec.isNaN || targetSec < 0.0) return 0.0;

    if (_knownDuration != null && _knownDuration! > Duration.zero) {
      final knownSec = _knownDuration!.inMilliseconds / 1000.0;
      return targetSec.clamp(0.0, knownSec);
    }

    final durSec = _getDurationSec();
    if (durSec.isFinite && !durSec.isNaN && durSec > 0) {
      return targetSec.clamp(0.0, durSec);
    }

    // Do NOT restrict seeking to currently downloaded ranges;
    // servers supporting HTTP Range requests allow seeking anywhere in the file.
    return targetSec;
  }

  int _activeSeekGeneration = 0;
  Completer<bool>? _pendingSeekCompleter;
  VoidCallback? _activeSeekCleanup;

  /// Seeks the active video element to the specified position in milliseconds asynchronously.
  /// Handles unbuffered target ranges, supersedes stale pending requests, monitors readyState,
  /// and maintains genuine buffering state until the target frame is rendered.
  Future<bool> seekTo(double targetMs) async {
    if (_isDisposed) return false;

    // Newer seek requests supersede any stale pending requests
    _activeSeekCleanup?.call();
    _activeSeekCleanup = null;
    if (_pendingSeekCompleter != null && !_pendingSeekCompleter!.isCompleted) {
      _pendingSeekCompleter!.complete(false);
    }

    final seekGen = ++_activeSeekGeneration;
    _isSeekingInProgress = true;
    onSeekStateChanged?.call(true);
    _emitBuffering(true);

    final completer = Completer<bool>();
    _pendingSeekCompleter = completer;
    final seekStartTime = DateTime.now();
    _lastNetworkProgressTime = seekStartTime;
    double lastBufferedSec = _calculateTotalBufferedSec();

    try {
      final targetSec = clampToSeekable(targetMs / 1000.0);
      VideoRequestLogger.logRequest(
        url: videoUrl,
        initiator: 'seek_start',
        rangeHeader: 'target_timestamp=${targetSec.toStringAsFixed(2)}s',
        startTime: seekStartTime,
      );
      StreamSubscription? seekSub;
      StreamSubscription? canPlaySub;
      StreamSubscription? playingSub;
      StreamSubscription? progressSub;
      Timer? pollTimer;
      Timer? safetyTimer;

      void cleanup() {
        seekSub?.cancel();
        seekSub = null;
        canPlaySub?.cancel();
        canPlaySub = null;
        playingSub?.cancel();
        playingSub = null;
        progressSub?.cancel();
        progressSub = null;
        pollTimer?.cancel();
        pollTimer = null;
        safetyTimer?.cancel();
        safetyTimer = null;
      }
      _activeSeekCleanup = cleanup;

      void finish(bool success) {
        cleanup();
        if (_activeSeekCleanup == cleanup) {
          _activeSeekCleanup = null;
        }
        if (!completer.isCompleted) {
          VideoRequestLogger.logRequest(
            url: videoUrl,
            initiator: 'seek_end',
            rangeHeader: 'target_timestamp=${targetSec.toStringAsFixed(2)}s',
            startTime: seekStartTime,
            completionTime: DateTime.now(),
            details: 'success=$success',
          );
          completer.complete(success);
        }
      }

      dynamic el = _attachedElement ?? _attachedJsElement;
      if (el == null) {
        if (!_isDisposed) {
          debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] seekTo: element not yet attached, awaiting attachment...');
          await waitForAttachment(timeout: const Duration(milliseconds: 1500));
          el = _attachedElement ?? _attachedJsElement;
        }
      }
      if (el == null) {
        debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] seekTo failed: no attached media element found');
        finish(false);
      } else {
        // Ensure metadata is loaded before mutating currentTime to prevent WebKit InvalidStateError
        if (_getReadyState() < 1 && !_isDisposed) {
          debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] seekTo: waiting for metadata readiness before setting currentTime...');
          final metaCompleter = Completer<void>();
          StreamSubscription? metaSub;
          Timer? metaPoll;
          if (_attachedElement != null) {
            metaSub = _attachedElement!.on['loadedmetadata'].listen((_) {
              if (!metaCompleter.isCompleted) metaCompleter.complete();
            });
          }
          metaPoll = Timer.periodic(const Duration(milliseconds: 50), (t) {
            if (_isDisposed || metaCompleter.isCompleted || _getReadyState() >= 1) {
              t.cancel();
              if (!metaCompleter.isCompleted) metaCompleter.complete();
            }
          });
          await metaCompleter.future.timeout(
            const Duration(seconds: 4),
            onTimeout: () {},
          );
          metaSub?.cancel();
          metaPoll.cancel();
        }

        final String elId = _getAttachedElementId() ?? 'unknown';
        debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] seek_start targetMs=$targetMs targetSec=$targetSec element=$elId rs=${_getReadyState()}');
        bool seekStarted = false;
        void checkFrameReady() {
          if (seekGen != _activeSeekGeneration) {
            finish(false);
            return;
          }
          final rs = _getReadyState();
          final isSeeking = _isElementSeeking();
          final currentSec = getCurrentTimeSec();
          final targetDelta = (currentSec - targetSec).abs();
          final elapsedMs = DateTime.now().difference(seekStartTime).inMilliseconds;

          if (isSeeking) {
            seekStarted = true;
          }

          // A seek must not resolve at 0ms before the browser has even registered the currentTime change.
          // Wait until either seeking has been reported or at least 80ms has elapsed.
          if (!seekStarted && elapsedMs < 80 && !isSeeking) {
            return;
          }

          // Target reached: position is close to target timestamp
          final bool isPositionNearTarget = targetDelta <= 1.5 ||
              (targetSec <= 1.0 && currentSec <= 1.5) ||
              (targetSec >= (_knownDuration?.inSeconds ?? 999999) - 1.0);

          // Frame is ready when the element is no longer seeking,
          // currentTime has arrived near target, and decodable data is present (HAVE_CURRENT_DATA)
          if (!isSeeking && isPositionNearTarget && (rs >= 2 || isDataAvailableForPlayback())) {
            finish(true);
            return;
          }

          // Paused element in Safari WebKit:
          // In Safari WebKit, when an element is paused, readyState may remain at 1 until
          // either decodable data is available or the user triggers playback.
          // However, we must ensure seeking is NOT marked complete before the element stops seeking,
          // and either decodable data is verified (readyState >= 2 or isDataAvailableForPlayback)
          // or elapsed time has given the network enough time (>= 400ms) with currentTime at target.
          if (isSafariOrIos() && isPaused() && !isSeeking && isPositionNearTarget && (rs >= 2 || isDataAvailableForPlayback() || (rs >= 1 && elapsedMs >= 400))) {
            finish(true);
            return;
          }
        }

        if (_attachedElement != null) {
          seekSub = _attachedElement!.onSeeked.listen((_) {
            _recordNetworkProgress();
            checkFrameReady();
          });
          canPlaySub = _attachedElement!.onCanPlay.listen((_) => finish(true));
          playingSub = _attachedElement!.onPlaying.listen((_) => finish(true));
          progressSub = _attachedElement!.on['progress'].listen((_) => _recordNetworkProgress());
        }

        // Apply currentTime to active element safely across direct DOM & JS wrappers
        _setCurrentTimeSec(targetSec);

        // Poll every 80ms to detect frame availability, buffer progress, and dynamic timeout
        pollTimer = Timer.periodic(const Duration(milliseconds: 80), (t) {
          if (seekGen != _activeSeekGeneration || completer.isCompleted) {
            t.cancel();
            return;
          }
          final currentBuf = _calculateTotalBufferedSec();
          if (currentBuf > lastBufferedSec + 0.05) {
            lastBufferedSec = currentBuf;
            _recordNetworkProgress();
          }
          checkFrameReady();

          // Dynamic seek watchdog:
          // Allow up to 10s total, or stalled with no network progress for >= 6s
          final elapsed = DateTime.now().difference(seekStartTime);
          final idleTime = DateTime.now().difference(_lastNetworkProgressTime);
          if (idleTime.inSeconds >= 6 || elapsed.inSeconds >= 10) {
            final rs = _getReadyState();
            final isSeeking = _isElementSeeking();
            final currentSec = getCurrentTimeSec();
            final targetDelta = (currentSec - targetSec).abs();
            final ready = (!isSeeking && (rs >= 1 || targetDelta <= 2.0 || isDataAvailableForPlayback())) ||
                (isSafariOrIos() && targetDelta <= 2.0 && rs >= 1);
            finish(ready);
          }
        });

        // Fail-safe outer timer (10s) ensuring UI is always released even on dead connections
        safetyTimer = Timer(const Duration(seconds: 10), () {
          if (!completer.isCompleted) {
            final rs = _getReadyState();
            final isSeeking = _isElementSeeking();
            final currentSec = getCurrentTimeSec();
            final targetDelta = (currentSec - targetSec).abs();
            final ready = (!isSeeking && (rs >= 1 || targetDelta <= 2.0 || isDataAvailableForPlayback())) ||
                (isSafariOrIos() && targetDelta <= 2.0 && rs >= 1);
            finish(ready);
          }
        });
      }

      final success = await completer.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          final isSeeking = _isElementSeeking();
          final rs = _getReadyState();
          final currentSec = getCurrentTimeSec();
          final targetDelta = (currentSec - targetSec).abs();
          return (!isSeeking && (rs >= 1 || isSafariOrIos())) ||
              (isSafariOrIos() && targetDelta <= 2.0 && rs >= 1);
        },
      );

      return success;
    } catch (e) {
      debugPrint('[WebMediaEventTracker] seekTo error: $e');
      return false;
    } finally {
      if (seekGen == _activeSeekGeneration) {
        _isSeekingInProgress = false;
        _lastAdvancingTimestamp = DateTime.now();
        _lastStallRecoveryAttempt = null;
        _stallRecoveryAttempts = 0;
        _lastSeekCompletionTime = DateTime.now();
        _decoderRecoveryAttempts = 0;
        _frozenTickCount = 0;
        onSeekStateChanged?.call(false);
        if (isPaused() || isSafariOrIos() || isDataAvailableForPlayback() || _getReadyState() >= 2) {
          _emitBuffering(false);
        }
        _emitPosition();
      }
    }
  }

  /// Unwedges a stalled HTML5 media element (e.g. when an unindexed WebM seek stalls Chrome's demuxer).
  /// Aborts any hung byte-range network sockets and restores the pipeline.
  void unwedgeAndReload() {
    try {
      if (isSafariOrIos()) {
        // On Safari / iOS, never invoke element.load() on an active MP4 video
        // as it resets the entire AVPlayer pipeline, aborts active HTTP 206 byte ranges,
        // and purges memory buffers. Instead perform gentle playback resynchronization.
        _safePlay();
        return;
      }
      if (_attachedElement != null) {
        _attachedElement!.pause();
        _attachedElement!.load();
      } else if (_attachedJsElement != null) {
        try { _attachedJsElement.pause(); } catch (_) {}
        try { _attachedJsElement.load(); } catch (_) {}
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] unwedgeAndReload error: $e');
    }
    _stallRecoveryAttempts = 0;
    _lastStallRecoveryAttempt = null;
    _lastAdvancingTimestamp = DateTime.now();
  }

  /// Seeks to [targetMs] and then—only once the browser has a decodable frame
  /// ready (readyState ≥ 2 / canplay event)—calls play() if [shouldPlay] is true.
  ///
  /// Returns `true` if seek completed and playback readiness was confirmed;
  /// returns `false` if seeking timed out, stalled, or failed.
  Future<bool> seekAndPlay(double targetMs, {bool shouldPlay = true}) async {
    if (_isDisposed) return false;

    // 1. Perform the seek and wait for the element to stop seeking.
    final seekSuccess = await seekTo(targetMs);

    if (_isDisposed) return false;
    if (!seekSuccess) {
      debugPrint('[WebMediaEventTracker] seekTo failed or timed out for ${targetMs}ms');
      return false;
    }

    // 2. If playback is not requested, just ensure the element is paused.
    if (!shouldPlay) {
      pause();
      return true;
    }

    // 3. Trigger playback
    _safePlay();

    // 4. On iOS Safari and WebKit, native HLS and MP4 playback are managed by AVPlayer.
    // However, when seeking on large MP4 files across HTTP 206 ranges, AVPlayer may need a brief
    // moment to receive the first byte-range slice before playback actively transitions to playing.
    // If the element remains paused after seeking, register a one-time listener to canplay/playing/timeupdate
    // to nudge _safePlay() as soon as data arrives, ensuring the player never gets stuck in a paused state.
    if (isSafariOrIos()) {
      if (isPaused() && !isEnded()) {
        StreamSubscription? canPlaySub;
        StreamSubscription? playingSub;
        StreamSubscription? timeUpdateSub;
        Timer? nudgeTimer;

        void onDataReadyAndPlay() {
          canPlaySub?.cancel();
          playingSub?.cancel();
          timeUpdateSub?.cancel();
          nudgeTimer?.cancel();
          if (!_isDisposed && isPaused() && !isEnded()) {
            _safePlay();
          }
        }

        if (_attachedElement != null) {
          canPlaySub = _attachedElement!.onCanPlay.listen((_) => onDataReadyAndPlay());
          playingSub = _attachedElement!.onPlaying.listen((_) {
            canPlaySub?.cancel();
            playingSub?.cancel();
            timeUpdateSub?.cancel();
            nudgeTimer?.cancel();
          });
          timeUpdateSub = _attachedElement!.onTimeUpdate.listen((_) {
            if (_getReadyState() >= 2 || isDataAvailableForPlayback()) {
              onDataReadyAndPlay();
            }
          });
        }

        // Failsafe timer (1.5s): nudge play if element is still paused with readyState >= 1
        nudgeTimer = Timer(const Duration(milliseconds: 1500), () {
          if (!_isDisposed && isPaused() && !isEnded()) {
            _safePlay();
          }
        });
      }
      return true;
    } else {
      // For desktop browsers (Chrome/Firefox/Edge), wait for canplay / playing (max 8s) then play.
      final rs = _getReadyState();
      final dataReady = rs >= 2 || isDataAvailableForPlayback();
      final isStillSeeking = _isElementSeeking();
      if (!isStillSeeking && dataReady) {
        return true;
      }

      final readyCompleter = Completer<bool>();
      StreamSubscription? canPlaySub;
      StreamSubscription? playingSub;
      Timer? fallbackTimer;

      void resolveAndPlay(bool success) {
        if (!readyCompleter.isCompleted) {
          canPlaySub?.cancel();
          playingSub?.cancel();
          fallbackTimer?.cancel();
          readyCompleter.complete(success);
        }
      }

      // Listen on the Dart element when available, otherwise rely on the
      // existing JS hook (the poll in seekTo already registered these).
      if (_attachedElement != null) {
        canPlaySub = _attachedElement!.onCanPlay.listen((_) => resolveAndPlay(true));
        playingSub = _attachedElement!.onPlaying.listen((_) => resolveAndPlay(true));
      } else {
        // For JS-only elements, poll readyState every 50 ms.
        Timer.periodic(const Duration(milliseconds: 50), (t) {
          if (_isDisposed || readyCompleter.isCompleted) {
            t.cancel();
            return;
          }
          if (_getReadyState() >= 2 || isDataAvailableForPlayback()) {
            t.cancel();
            resolveAndPlay(true);
          }
        });
      }

      // 4 s safety net – verify readiness before triggering play.
      fallbackTimer = Timer(const Duration(seconds: 4), () {
        final ready = _getReadyState() >= 1 || isDataAvailableForPlayback();
        resolveAndPlay(ready);
      });

      final ready = await readyCompleter.future;

      if (!_isDisposed) {
        _safePlay();
        return true;
      }
      return ready;
    }
  }

  /// Calls play() on the underlying HTML5 element with a defensive try/catch
  /// so that a "play() interrupted" DOMException from rapid scrubbing is
  /// silently ignored rather than surfacing as an unhandled error.
  void _safePlay() {
    _userPaused = false;
    if (_attachedElement != null) {
      try {
        final dynamic res = _attachedElement!.play();
        if (res is Future) {
          res.catchError((e) {
            debugPrint('[WebMediaEventTracker] play() interrupted (ignored): $e');
          });
        }
        return;
      } catch (e) {
        debugPrint('[WebMediaEventTracker] play() synchronous error (ignored): $e');
      }
    }
    if (_attachedJsElement != null) {
      try {
        js.context.callMethod('eval', [
          '(function(v) { if (v && v.play) { var p = v.play(); if (p && p.catch) p.catch(function(e){ /* interrupted seek – ignored */ }); } })'
        ])?.apply([_attachedJsElement]);
      } catch (_) {}
    }
  }

  /// Retries play when a stall or decoder freeze is detected.
  ///
  /// Recovery must not mutate `currentTime`: changing position while a browser
  /// is buffering can cancel its active HTTP range request and makes playback
  /// appear to jump. A real failed request is surfaced through the media error
  /// path, which can refresh the signed URL once.
  void forceAggressiveRecovery() {
    if (_isSeekingInProgress || _isElementSeeking()) {
      return;
    }
    if (isSafariOrIos()) {
      resyncPlayback();
    } else {
      _safePlay();
    }
  }

  /// Safely resynchronizes playback without resetting the pipeline or aborting byte ranges.
  /// On iOS Safari / WebKit:
  /// - Calling pause() disrupts hardware decoding.
  /// - Calling video.play() on an already playing element is a no-op that does not unwedge
  ///   a desynchronized AVPlayer video decoder.
  /// - A non-destructive micro-adjustment (+0.001s) on currentTime forces WebKit's video
  ///   pipeline to refresh its presentation timestamp and decode the current frame without
  ///   dropping audio or restarting network sockets.
  void resyncPlayback({bool isFrameStall = false}) {
    if (_isSeekingInProgress || _isElementSeeking()) return;

    if (isSafariOrIos() && isFrameStall && !isPaused()) {
      try {
        final currentSec = _getCurrentTimeSec();
        if (currentSec.isFinite && currentSec >= 0) {
          _isInternalMicroSeek = true;
          _setCurrentTimeSec(currentSec + 0.001);
          Timer(const Duration(milliseconds: 200), () {
            _isInternalMicroSeek = false;
          });
        }
      } catch (_) {
        _isInternalMicroSeek = false;
      }
    }

    _safePlay();
  }

  /// Recovers a stalled decoder by delegating to forceAggressiveRecovery.
  void recoverStalledDecoder() {
    forceAggressiveRecovery();
  }

  /// Resolves the ID of the currently attached element.
  String? _getAttachedElementId() {
    if (_attachedElement != null) {
      try {
        final id = _attachedElement!.id;
        if (id.isNotEmpty) return id;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic id = _attachedJsElement.id;
        if (id is String && id.isNotEmpty) return id;
      } catch (_) {}
    }
    return null;
  }

  /// Updates playerId once controller texture/player ID is initialized on Flutter Web.
  void updatePlayerId(int? id) {
    if (id != null && id >= 0) {
      if (id == playerId && (_attachedElement != null || _attachedJsElement != null)) {
        return; // Already attached to the correct player ID
      }
      final oldId = playerId;
      playerId = id;
      try {
        final diagKey = '__wca_video_diag_$id';
        js.context[diagKey] = () {
          return js.JsObject.jsify(getMediaDiagnostics());
        };
      } catch (_) {}

      final expectedId = 'videoElement-$id';
      final currentId = _getAttachedElementId();
      if (currentId != null && currentId != expectedId) {
        debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] Re-targeting tracker from $currentId to $expectedId (oldPlayerId=$oldId, newPlayerId=$id)');
        _cleanupAttachment();
        _findAndAttachVideoElement();
      } else if (_attachedElement == null && _attachedJsElement == null) {
        _findAndAttachVideoElement();
      }
    }
  }

  /// Exposes the current readyState of the underlying HTML5 video element.
  int getReadyState() => _getReadyState();
  int get readyState => _getReadyState();

  /// Synchronous fallback for legacy seek calls
  bool seekToMilliseconds(double targetMs) {
    seekTo(targetMs);
    return true;
  }

  bool isEnded() {
    if (_attachedElement != null) {
      try {
        return _attachedElement!.ended;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic e = _attachedJsElement.ended;
        if (e is bool) return e;
      } catch (_) {}
    }
    return false;
  }

  /// Attempts to invoke native iOS WebKit fullscreen on the attached video element.
  /// This invokes `webkitEnterFullscreen()` which activates the native AVPlayer fullscreen
  /// presentation on iPhone Safari and iOS devices.
  bool enterWebkitFullscreen() {
    if (!kIsWeb) return false;
    try {
      dynamic el = _attachedElement ?? _attachedJsElement;
      el ??= _locateActiveVideo();
      if (el != null) {
        if (el.webkitEnterFullscreen != null) {
          el.webkitEnterFullscreen();
          return true;
        } else if (el.webkitEnterFullScreen != null) {
          el.webkitEnterFullScreen();
          return true;
        }
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] enterWebkitFullscreen error: $e');
    }
    return false;
  }

  /// Attempts to exit native iOS WebKit fullscreen on the attached video element.
  bool exitWebkitFullscreen() {
    if (!kIsWeb) return false;
    try {
      dynamic el = _attachedElement ?? _attachedJsElement;
      el ??= _locateActiveVideo();
      if (el != null) {
        if (el.webkitExitFullscreen != null) {
          el.webkitExitFullscreen();
          return true;
        } else if (el.webkitExitFullScreen != null) {
          el.webkitExitFullScreen();
          return true;
        }
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] exitWebkitFullscreen error: $e');
    }
    return false;
  }

  /// Checks if webkit fullscreen is supported on the active video element.
  bool supportsWebkitFullscreen() {
    if (!kIsWeb) return false;
    try {
      final dynamic el = _attachedElement ?? _attachedJsElement;
      if (el != null) {
        return el.webkitEnterFullscreen != null || el.webkitEnterFullScreen != null;
      }
    } catch (_) {}
    return isSafariOrIos();
  }

  bool isPaused() {
    if (_attachedElement != null) {
      try {
        return _attachedElement!.paused;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        final dynamic p = _attachedJsElement.paused;
        if (p is bool) return p;
      } catch (_) {}
    }
    return true;
  }

  void play() {
    _userPaused = false;
    if (_attachedElement != null) {
      try {
        final dynamic res = _attachedElement!.play();
        if (res is Future) {
          res.catchError((_) {});
        }
        return;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        js.context.callMethod('eval', [
          '(function(v) { if (v && v.play) { var p = v.play(); if (p && p.catch) p.catch(function(){}); } })'
        ])?.apply([_attachedJsElement]);
      } catch (_) {}
    }
  }

  void pause() {
    _userPaused = true;
    if (_attachedElement != null) {
      try {
        _attachedElement!.pause();
        return;
      } catch (_) {}
    }
    if (_attachedJsElement != null) {
      try {
        js.context.callMethod('eval', [
          '(function(v) { if (v && v.pause) v.pause(); })'
        ])?.apply([_attachedJsElement]);
      } catch (_) {}
    }
  }

  /// Returns full media state diagnostics of the active video element for browser verification.
  Map<String, dynamic> getMediaDiagnostics() {
    final curTime = _getCurrentTimeSec();
    final dur = _getDurationSec();
    final readyState = _getReadyState();
    final networkState = _getNetworkState();
    final isConn = _isElementConnected();

    bool isPaused = true;
    bool isEnded = false;
    int videoWidth = 0;
    int videoHeight = 0;
    String? errDesc;
    List<List<double>> bufferedRanges = [];
    List<List<double>> seekableRanges = [];

    try {
      dynamic el = _attachedElement ?? _attachedJsElement;
      if (el != null) {
        if (el.paused is bool) isPaused = el.paused as bool;
        if (el.ended is bool) isEnded = el.ended as bool;
        if (el.videoWidth is num) videoWidth = (el.videoWidth as num).toInt();
        if (el.videoHeight is num) videoHeight = (el.videoHeight as num).toInt();

        final dynamic buf = el.buffered;
        if (buf != null && buf.length != null) {
          final int count = buf.length as int;
          for (int i = 0; i < count; i++) {
            bufferedRanges.add([
              (buf.start(i) as num).toDouble(),
              (buf.end(i) as num).toDouble(),
            ]);
          }
        }

        final dynamic seek = el.seekable;
        if (seek != null && seek.length != null) {
          final int count = seek.length as int;
          for (int i = 0; i < count; i++) {
            seekableRanges.add([
              (seek.start(i) as num).toDouble(),
              (seek.end(i) as num).toDouble(),
            ]);
          }
        }

        final dynamic err = el.error;
        if (err != null) {
          errDesc = 'code ${err.code}: ${err.message ?? ""}';
        }
      }
    } catch (_) {}

    return {
      'playerId': playerId,
      'currentTime': curTime,
      'duration': dur.isInfinite ? 'Infinity' : (dur.isNaN ? 'NaN' : dur),
      'paused': isPaused,
      'ended': isEnded,
      'readyState': readyState,
      'networkState': networkState,
      'buffered': bufferedRanges,
      'seekable': seekableRanges,
      'videoWidth': videoWidth,
      'videoHeight': videoHeight,
      'error': errDesc,
      'isConnected': isConn,
      'attached': _attachedElement != null || _attachedJsElement != null,
      'isDataAvailableForPlayback': isDataAvailableForPlayback(),
      'forwardBufferSec': getForwardBufferSec(),
      'stallRecoveryAttempts': _stallRecoveryAttempts,
      'isSeekingInProgress': _isSeekingInProgress,
      'frozenTickCount': _frozenTickCount,
      'decoderRecoveryAttempts': _decoderRecoveryAttempts,
      'frameStallRecoveryAttempts': _frameStallRecoveryAttempts,
    };
  }

  void _cleanupAttachment() {
    final String elId = _getAttachedElementId() ?? 'unknown';
    debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] Detaching from element $elId');
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();

    if (_jsCallbackKey != null) {
      try {
        js.context.deleteProperty(_jsCallbackKey!);
      } catch (_) {}
      _jsCallbackKey = null;
    }
    _listenersAttached = false;

    // Release video element resources and hardware decoder slots in WebKit/Safari
    // ONLY when the tracker/session is truly disposed.
    // If not disposed (e.g. re-targeting to a new ID or reconnecting), do NOT mutate
    // the DOM element's src or invoke load(), which aborts active HTTP 206 byte-ranges.
    if (_isDisposed) {
      if (_attachedElement != null) {
        try {
          _attachedElement!.setAttribute('data-wca-disposed', 'true');
          _attachedElement!.pause();
          _attachedElement!.removeAttribute('src');
          _attachedElement!.load();
          try { _attachedElement!.remove(); } catch (_) {}
        } catch (_) {}
      }
      if (_attachedJsElement != null) {
        try {
          js.context.callMethod('eval', [
            '''(function(v) {
              if (!v) return;
              try { v.setAttribute('data-wca-disposed', 'true'); } catch(e) {}
              try { v.__wca_disposed = true; } catch(e) {}
              try { v.pause(); } catch(e) {}
              try { v.removeAttribute('src'); } catch(e) {}
              try { v.load(); } catch(e) {}
              try { if (v.remove) v.remove(); else if (v.parentNode) v.parentNode.removeChild(v); } catch(e) {}
            })'''
          ])?.apply([_attachedJsElement]);
        } catch (_) {}
      }
    }

    _attachedElement = null;
    _attachedJsElement = null;
    _attachmentCompleter = null;
  }

  void dispose() {
    debugPrint('[WebMediaEventTracker][${sessionId ?? "default"}] Disposing tracker for player $playerId');
    _isDisposed = true;
    _activeSeekGeneration++;
    _activeSeekCleanup?.call();
    _activeSeekCleanup = null;
    if (_pendingSeekCompleter != null && !_pendingSeekCompleter!.isCompleted) {
      _pendingSeekCompleter!.complete(false);
      _pendingSeekCompleter = null;
    }
    _searchTimer?.cancel();
    _pollTimer?.cancel();
    _decoderWatchdogTimer?.cancel();
    _decoderRecoveryAttempts = 0;
    _lastSeekCompletionTime = null;
    _bufferingAutoClearTimer?.cancel();
    _safariDebouncedBufferingTimer?.cancel();

    if (_jsCallbackKey != null) {
      try {
        js.context.deleteProperty(_jsCallbackKey!);
      } catch (_) {}
    }
    try {
      final diagKey = '__wca_video_diag_${playerId ?? 0}';
      js.context.deleteProperty(diagKey);
    } catch (_) {}

    _cleanupAttachment();
  }
}
