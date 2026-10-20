import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:universal_html/html.dart' as html;
import 'package:universal_html/js.dart' as js;
import 'package:student_frontend/services/video_metadata_resolver.dart';

/// Callback signatures for WebMediaEventTracker
typedef OnDurationDiscovered = void Function(Duration duration);
typedef OnPositionUpdate = void Function(Duration position);
typedef OnSeekStateChanged = void Function(bool isSeeking);
typedef OnPlayStateChanged = void Function(bool isPlaying);
typedef OnMediaError = void Function(String errorMessage);
typedef OnCanPlay = void Function();
typedef OnBufferingChanged = void Function(bool isBuffering);
typedef OnEnded = void Function();

/// Connects directly to the underlying browser HTML5 VideoElement for
/// reliable metadata discovery, seeking, and media lifecycle events on Web.
class WebMediaEventTracker {
  final String videoUrl;
  final int? playerId;
  final OnDurationDiscovered? onDurationDiscovered;
  final OnPositionUpdate? onPositionUpdate;
  final OnSeekStateChanged? onSeekStateChanged;
  final OnPlayStateChanged? onPlayStateChanged;
  final OnCanPlay? onCanPlay;
  final OnMediaError? onMediaError;
  final OnBufferingChanged? onBufferingChanged;
  final OnEnded? onEnded;

  html.VideoElement? _attachedElement;
  dynamic _attachedJsElement;
  final List<StreamSubscription> _subscriptions = [];
  final List<void Function()> _jsCleanups = [];
  Timer? _searchTimer;
  Timer? _pollTimer;
  bool _isDisposed = false;
  Duration? _knownDuration;
  bool _isResolvingInfinity = false;

  WebMediaEventTracker({
    required this.videoUrl,
    this.playerId,
    this.onDurationDiscovered,
    this.onPositionUpdate,
    this.onSeekStateChanged,
    this.onPlayStateChanged,
    this.onCanPlay,
    this.onMediaError,
    this.onBufferingChanged,
    this.onEnded,
  });

  /// Starts listening to DOM video element events on Flutter Web.
  void initialize() {
    if (!kIsWeb) return;
    final cachedSec = VideoMetadataResolver.instance.getCachedDuration(videoUrl);
    if (cachedSec != null && cachedSec > 0) {
      final d = Duration(milliseconds: (cachedSec * 1000).round());
      _knownDuration = d;
      onDurationDiscovered?.call(d);
    }
    _findAndAttachVideoElement();
  }

  void _findAndAttachVideoElement() {
    if (_isDisposed) return;

    final video = _locateMatchingVideo();
    if (video != null) {
      _attach(video);
      return;
    }

    int attempts = 0;
    _searchTimer?.cancel();
    _searchTimer = Timer.periodic(const Duration(milliseconds: 150), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      attempts++;
      final found = _locateMatchingVideo();
      if (found != null) {
        timer.cancel();
        _attach(found);
      } else if (attempts > 60) {
        timer.cancel();
      }
    });
  }

  bool _isProbeElement(dynamic el) {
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
        if (dyn.callMethod('getAttribute', ['data-probe']) == 'true') return true;
      }
    } catch (_) {}
    return false;
  }

  List<html.VideoElement> _collectAllVideoElements() {
    final List<html.VideoElement> result = [];
    final Set<dynamic> visited = {};

    void traverse(dynamic node) {
      if (node == null || visited.contains(node)) return;
      visited.add(node);

      if (node is html.VideoElement) {
        if (!_isProbeElement(node)) {
          result.add(node);
        }
      }

      try {
        if (node is html.Element && node.shadowRoot != null) {
          traverse(node.shadowRoot);
        }
      } catch (_) {}

      try {
        if (node is html.Node) {
          final children = node.childNodes;
          for (int i = 0; i < children.length; i++) {
            traverse(children[i]);
          }
        }
      } catch (_) {}
    }

    try {
      if (html.document.documentElement != null) {
        traverse(html.document.documentElement);
      } else if (html.document.body != null) {
        traverse(html.document.body);
      }
    } catch (_) {}

    try {
      final elements = html.document.getElementsByTagName('video');
      for (int i = 0; i < elements.length; i++) {
        final el = elements[i];
        if (el is html.VideoElement && !result.contains(el) && !_isProbeElement(el)) {
          result.add(el);
        }
      }
    } catch (_) {}

    return result;
  }

  bool _matchesUrl(String src, String target) {
    if (src.isEmpty || target.isEmpty) return false;
    final cleanSrc = src.trim();
    final cleanTarget = target.trim();
    if (cleanSrc == cleanTarget) return true;

    final srcPath = cleanSrc.split('?').first;
    final targetPath = cleanTarget.split('?').first;
    if (srcPath.isNotEmpty && targetPath.isNotEmpty) {
      if (srcPath.endsWith(targetPath) || targetPath.endsWith(srcPath)) return true;
      final srcFile = srcPath.split('/').last;
      final targetFile = targetPath.split('/').last;
      if (srcFile.isNotEmpty && srcFile == targetFile) return true;
    }
    return cleanSrc.contains(cleanTarget) || cleanTarget.contains(cleanSrc);
  }

  dynamic _locateMatchingVideo() {
    if (!kIsWeb) return null;

    try {
      final jsFinder = js.context.callMethod('eval', [
        '''
        (function(playerId, targetUrl) {
          var expectedId = (playerId !== null && playerId !== undefined && playerId >= 0)
            ? ('videoElement-' + playerId)
            : null;

          function isProbe(v) {
            if (!v) return true;
            try {
              if (v.getAttribute && v.getAttribute('data-probe') === 'true') return true;
              if (v.style) {
                if (v.style.display === 'none' || v.style.width === '0px' || v.style.left === '-9999px') return true;
              }
            } catch(e) {}
            return false;
          }

          function matchesUrl(src, target) {
            if (!src || !target) return false;
            var s = ('' + src).trim().split('?')[0];
            var t = ('' + target).trim().split('?')[0];
            if (s === t) return true;
            if (s.endsWith(t) || t.endsWith(s)) return true;
            var sf = s.split('/').pop();
            var tf = t.split('/').pop();
            if (sf && tf && sf === tf) return true;
            return false;
          }

          function search(root) {
            if (!root) return null;
            if (root.querySelector) {
              if (expectedId) {
                try {
                  var el = root.querySelector('#' + expectedId);
                  if (el && !isProbe(el)) return el;
                } catch(e) {}
              }
              try {
                var vids = root.querySelectorAll('video');
                for (var i = 0; i < vids.length; i++) {
                  var v = vids[i];
                  if (isProbe(v)) continue;
                  if (expectedId && (v.id === expectedId || (v.id && v.id.indexOf('-' + playerId) !== -1))) {
                    return v;
                  }
                  if (targetUrl && (matchesUrl(v.src, targetUrl) || matchesUrl(v.currentSrc, targetUrl))) {
                    return v;
                  }
                  if (!expectedId && !targetUrl) {
                    return v;
                  }
                }
              } catch(e) {}
            }

            var kids = root.children || root.childNodes || [];
            for (var j = 0; j < kids.length; j++) {
              var k = kids[j];
              if (k && k.shadowRoot) {
                var sf = search(k.shadowRoot);
                if (sf) return sf;
              }
              if (k && (k.children || k.childNodes)) {
                var df = search(k);
                if (df) return df;
              }
            }
            return null;
          }

          try {
            var flutterViews = document.querySelectorAll('flutter-view');
            for (var f = 0; f < flutterViews.length; f++) {
              var fv = flutterViews[f];
              if (fv && fv.shadowRoot) {
                var found = search(fv.shadowRoot);
                if (found) return found;
              }
            }
          } catch(e) {}

          return search(document.body || document.documentElement);
        })
        '''
      ]);

      if (jsFinder != null) {
        final found = jsFinder.apply([playerId, videoUrl]);
        if (found != null) {
          return found;
        }
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] JS locator error: $e');
    }

    try {
      final videos = _collectAllVideoElements();
      if (videos.isNotEmpty) {
        if (playerId != null) {
          final expectedId = 'videoElement-$playerId';
          for (final el in videos) {
            if (_isProbeElement(el)) continue;
            if (el.id == expectedId || el.id.contains('-$playerId')) {
              return el;
            }
          }
        }

        for (final el in videos) {
          if (_isProbeElement(el)) continue;
          final src = el.src.trim();
          final currentSrc = el.currentSrc.trim();
          if (_matchesUrl(src, videoUrl) || _matchesUrl(currentSrc, videoUrl)) {
            return el;
          }
        }

        for (final el in videos) {
          if (!_isProbeElement(el)) return el;
        }
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] Fallback locator error: $e');
    }

    return null;
  }

  void _attach(dynamic video) {
    if (_isDisposed || _attachedElement != null || _attachedJsElement != null) return;

    if (video is html.VideoElement) {
      _attachedElement = video;
    }
    _attachedJsElement = video;

    final callbackKey = '__wca_student_media_evt_${playerId ?? "default"}';
    try {
      js.context[callbackKey] = (dynamic evtName) {
        if (_isDisposed) return;
        final name = evtName?.toString() ?? '';
        switch (name) {
          case 'timeupdate':
            _emitPosition();
            break;
          case 'loadedmetadata':
            _handleMetadataLoaded();
            break;
          case 'durationchange':
            _handleDurationChanged();
            break;
          case 'canplay':
            onCanPlay?.call();
            break;
          case 'seeking':
            onSeekStateChanged?.call(true);
            break;
          case 'seeked':
            onSeekStateChanged?.call(false);
            _handleDurationChanged();
            break;
          case 'waiting':
            onBufferingChanged?.call(true);
            break;
          case 'playing':
            onBufferingChanged?.call(false);
            onPlayStateChanged?.call(true);
            break;
          case 'pause':
            onPlayStateChanged?.call(false);
            break;
          case 'ended':
            onEnded?.call();
            onPlayStateChanged?.call(false);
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
          var events = ['loadedmetadata', 'durationchange', 'timeupdate', 'canplay', 'seeking', 'seeked', 'waiting', 'playing', 'pause', 'ended', 'error'];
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
        jsHook.apply([_attachedJsElement, callbackKey]);
      }
    } catch (e) {
      debugPrint('[WebMediaEventTracker] Hook listeners error: $e');
    }

    if (_attachedElement != null) {
      _subscriptions.add(_attachedElement!.onLoadedMetadata.listen((_) => _handleMetadataLoaded()));
      _subscriptions.add(_attachedElement!.onDurationChange.listen((_) => _handleDurationChanged()));
      _subscriptions.add(_attachedElement!.onTimeUpdate.listen((_) {
        if (!_isDisposed) _emitPosition();
      }));
      _subscriptions.add(_attachedElement!.onCanPlay.listen((_) {
        if (!_isDisposed) onCanPlay?.call();
      }));
      _subscriptions.add(_attachedElement!.onSeeking.listen((_) {
        if (!_isDisposed) onSeekStateChanged?.call(true);
      }));
      _subscriptions.add(_attachedElement!.onSeeked.listen((_) {
        if (!_isDisposed) {
          onSeekStateChanged?.call(false);
          _handleDurationChanged();
        }
      }));
      _subscriptions.add(_attachedElement!.onError.listen((_) {
        if (!_isDisposed) {
          final err = _attachedElement!.error;
          final msg = err != null
              ? 'Media error code ${err.code}: ${err.message ?? "Playback failed"}'
              : 'Unknown media playback error';
          onMediaError?.call(msg);
        }
      }));
      _subscriptions.add(_attachedElement!.on['waiting'].listen((_) {
        if (!_isDisposed) onBufferingChanged?.call(true);
      }));
      _subscriptions.add(_attachedElement!.onPlaying.listen((_) {
        if (!_isDisposed) onBufferingChanged?.call(false);
      }));
      _subscriptions.add(_attachedElement!.onEnded.listen((_) {
        if (!_isDisposed) onEnded?.call();
      }));
    }

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (_isDisposed || (_attachedElement == null && _attachedJsElement == null)) {
        timer.cancel();
        return;
      }
      _emitPosition();
      _checkAndUpdateDuration();
      _checkPlayingState();
    });

    if (_getReadyState() >= 1) {
      _handleMetadataLoaded();
    }
  }

  dynamic _executeOnVideo(String action, [dynamic arg]) {
    if (!kIsWeb) return null;
    try {
      final dynamic jsRunner = js.context.callMethod('eval', [
        '''
        (function(playerId, targetUrl, action, value) {
          function isProbe(v) {
            if (!v) return true;
            try {
              if (v.getAttribute && v.getAttribute('data-probe') === 'true') return true;
              if (v.style) {
                if (v.style.display === 'none' || v.style.width === '0px' || v.style.left === '-9999px') return true;
              }
            } catch(e) {}
            return false;
          }

          function matchesUrl(src, target) {
            if (!src || !target) return false;
            var s = ('' + src).trim().split('?')[0];
            var t = ('' + target).trim().split('?')[0];
            if (s === t) return true;
            if (s.endsWith(t) || t.endsWith(s)) return true;
            var sf = s.split('/').pop();
            var tf = t.split('/').pop();
            if (sf && tf && sf === tf) return true;
            return false;
          }

          function search(root) {
            if (!root) return null;
            if (root.querySelector) {
              if (playerId !== null && playerId !== undefined && playerId >= 0) {
                try {
                  var el = root.querySelector('#videoElement-' + playerId);
                  if (el && !isProbe(el)) return el;
                } catch(e) {}
              }
              try {
                var vids = root.querySelectorAll('video');
                for (var i = 0; i < vids.length; i++) {
                  var v = vids[i];
                  if (isProbe(v)) continue;
                  if (playerId !== null && playerId !== undefined && playerId >= 0) {
                    if (v.id === ('videoElement-' + playerId) || (v.id && v.id.indexOf('-' + playerId) !== -1)) {
                      return v;
                    }
                  }
                  if (targetUrl && (matchesUrl(v.src, targetUrl) || matchesUrl(v.currentSrc, targetUrl))) {
                    return v;
                  }
                }
              } catch(e) {}
            }

            var kids = root.children || root.childNodes || [];
            for (var j = 0; j < kids.length; j++) {
              var k = kids[j];
              if (k && k.shadowRoot) {
                var sf = search(k.shadowRoot);
                if (sf) return sf;
              }
              if (k && (k.children || k.childNodes)) {
                var df = search(k);
                if (df) return df;
              }
            }
            return null;
          }

          var video = (function() {
            try {
              var fvs = document.querySelectorAll('flutter-view');
              for (var f = 0; f < fvs.length; f++) {
                if (fvs[f] && fvs[f].shadowRoot) {
                  var found = search(fvs[f].shadowRoot);
                  if (found) return found;
                }
              }
            } catch(e) {}
            return search(document.body || document.documentElement);
          })();

          if (!video) return null;

          if (action === 'seek') {
            video.currentTime = value;
            return true;
          } else if (action === 'play') {
            var prom = video.play();
            if (prom && prom.catch) prom.catch(function() {});
            return true;
          } else if (action === 'pause') {
            video.pause();
            return true;
          } else if (action === 'getCurrentTime') {
            return video.currentTime;
          } else if (action === 'getDuration') {
            return video.duration;
          } else if (action === 'getReadyState') {
            return video.readyState;
          } else if (action === 'isPaused') {
            return video.paused;
          } else if (action === 'isEnded') {
            return video.ended;
          } else if (action === 'getSeekable') {
            if (video.seekable && video.seekable.length > 0) {
              return [video.seekable.start(0), video.seekable.end(video.seekable.length - 1)];
            }
            return null;
          }
          return null;
        })
        '''
      ]);

      return jsRunner?.apply([playerId, videoUrl, action, arg]);
    } catch (e) {
      debugPrint('[WebMediaEventTracker] executeOnVideo($action) error: $e');
      return null;
    }
  }

  double _getCurrentTimeSec() {
    final res = _executeOnVideo('getCurrentTime');
    if (res is num && res.isFinite && !res.isNaN) return res.toDouble();
    if (_attachedElement != null) {
      try {
        return _attachedElement!.currentTime.toDouble();
      } catch (_) {}
    }
    return 0.0;
  }

  double _getDurationSec() {
    final res = _executeOnVideo('getDuration');
    if (res is num) return res.toDouble();
    if (_attachedElement != null) {
      try {
        return _attachedElement!.duration.toDouble();
      } catch (_) {}
    }
    return double.nan;
  }

  int _getReadyState() {
    final res = _executeOnVideo('getReadyState');
    if (res is num) return res.toInt();
    if (_attachedElement != null) {
      try {
        return _attachedElement!.readyState;
      } catch (_) {}
    }
    return 0;
  }

  void _checkPlayingState() {
    try {
      final isPaused = _executeOnVideo('isPaused');
      final isEnded = _executeOnVideo('isEnded');
      if (isPaused is bool && isEnded is bool) {
        if (!isPaused && !isEnded) {
          onBufferingChanged?.call(false);
          onPlayStateChanged?.call(true);
        } else if (isPaused) {
          onPlayStateChanged?.call(false);
        }
      } else if (_attachedElement != null) {
        final paused = _attachedElement!.paused;
        final ended = _attachedElement!.ended;
        if (!paused && !ended) {
          onBufferingChanged?.call(false);
          onPlayStateChanged?.call(true);
        } else if (paused) {
          onPlayStateChanged?.call(false);
        }
      }
    } catch (_) {}
  }

  void _emitPosition() {
    final curSec = _getCurrentTimeSec();
    if (curSec.isFinite && !curSec.isNaN && curSec >= 0) {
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
    }
  }

  void _handleMetadataLoaded() {
    if (_isDisposed) return;
    final durSec = _getDurationSec();

    if (durSec.isFinite && !durSec.isNaN && durSec > 0) {
      final d = Duration(milliseconds: (durSec * 1000).round());
      _knownDuration = d;
      onDurationDiscovered?.call(d);
      return;
    }

    if (durSec.isInfinite || durSec.isNaN) {
      _probeWebmDurationSeparately();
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

  void _probeWebmDurationSeparately() {
    if (_isResolvingInfinity || _knownDuration != null) return;
    _isResolvingInfinity = true;

    VideoMetadataResolver.instance.resolveDuration(videoUrl).then((sec) {
      if (!_isDisposed && sec != null && sec > 0) {
        final d = Duration(milliseconds: (sec * 1000).round());
        if (_knownDuration != d) {
          _knownDuration = d;
          onDurationDiscovered?.call(d);
        }
        _isResolvingInfinity = false;
      }
    });

    try {
      final probe = html.VideoElement()
        ..preload = 'auto'
        ..src = videoUrl;

      probe.setAttribute('data-probe', 'true');
      probe.style.position = 'fixed';
      probe.style.left = '-9999px';
      probe.style.top = '-9999px';
      probe.style.width = '1px';
      probe.style.height = '1px';
      probe.style.opacity = '0.01';
      probe.style.pointerEvents = 'none';
      probe.muted = true;
      try {
        html.document.body?.append(probe);
      } catch (_) {}

      StreamSubscription? subMeta;
      StreamSubscription? subCanPlay;
      StreamSubscription? subLoadedData;
      StreamSubscription? subTime;
      StreamSubscription? subSeeked;
      StreamSubscription? subDur;
      Timer? probeTimer;

      void cleanupProbe() {
        probeTimer?.cancel();
        subMeta?.cancel();
        subCanPlay?.cancel();
        subLoadedData?.cancel();
        subTime?.cancel();
        subSeeked?.cancel();
        subDur?.cancel();
        _isResolvingInfinity = false;
        try {
          probe.remove();
          probe.removeAttribute('src');
          probe.load();
        } catch (_) {}
      }

      void onFound(double seconds) {
        if (seconds.isFinite && !seconds.isNaN && seconds > 0) {
          final d = Duration(milliseconds: (seconds * 1000).round());
          cleanupProbe();
          if (_knownDuration != d) {
            _knownDuration = d;
            onDurationDiscovered?.call(d);
            VideoMetadataResolver.instance.cacheDuration(videoUrl, seconds);
          }
        }
      }

      void evaluateProbeState() {
        final dur = probe.duration.toDouble();
        if (dur.isFinite && !dur.isNaN && dur > 0) {
          onFound(dur);
          return;
        }
        final cur = probe.currentTime.toDouble();
        if (cur.isFinite && !cur.isNaN && cur > 0 && cur < 1e9) {
          onFound(cur);
          return;
        }
      }

      void checkProbe() {
        evaluateProbeState();
        final d = probe.duration.toDouble();
        if (d.isInfinite || d.isNaN) {
          subTime ??= probe.onTimeUpdate.listen((_) => evaluateProbeState());
          subSeeked ??= probe.onSeeked.listen((_) => evaluateProbeState());
          subDur ??= probe.onDurationChange.listen((_) => evaluateProbeState());
          try {
            if (probe.readyState >= 1) {
              probe.currentTime = 1e9;
            }
          } catch (_) {}
        }
      }

      subMeta = probe.onLoadedMetadata.listen((_) => checkProbe());
      subCanPlay = probe.onCanPlay.listen((_) => checkProbe());
      subLoadedData = probe.on['loadeddata'].listen((_) => checkProbe());

      if (probe.readyState >= 1) {
        checkProbe();
      }

      probeTimer = Timer(const Duration(seconds: 8), () {
        cleanupProbe();
      });
    } catch (_) {
      _isResolvingInfinity = false;
    }
  }

  /// Returns seekable range in milliseconds [startMs, endMs], or null if unavailable.
  List<double>? getSeekableRangeMs() {
    try {
      final res = _executeOnVideo('getSeekable');
      if (res is List && res.length >= 2) {
        final start = (res[0] as num).toDouble();
        final end = (res[1] as num).toDouble();
        if (start.isFinite && end.isFinite && end > start) {
          return [start * 1000.0, end * 1000.0];
        }
      }
      if (_attachedElement != null) {
        final dynamic seekable = _attachedElement?.seekable;
        if (seekable != null && seekable.length > 0) {
          final start = (seekable.start(0) as num).toDouble();
          final end = (seekable.end(seekable.length - 1) as num).toDouble();
          if (start.isFinite && end.isFinite && end > start) {
            return [start * 1000.0, end * 1000.0];
          }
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

  bool seekToMilliseconds(double targetMs) {
    try {
      double clamped = targetMs;
      if (_knownDuration != null) {
        clamped = clamped.clamp(0.0, _knownDuration!.inMilliseconds.toDouble());
      } else if (clamped < 0.0) {
        clamped = 0.0;
      }
      final targetSec = clamped / 1000.0;
      final res = _executeOnVideo('seek', targetSec);
      if (_attachedElement != null) {
        try {
          _attachedElement!.currentTime = targetSec;
        } catch (_) {}
      }
      return res == true;
    } catch (e) {
      debugPrint('[WebMediaEventTracker] seekToMilliseconds error: $e');
      return false;
    }
  }

  void play() {
    _executeOnVideo('play');
    if (_attachedElement != null) {
      try {
        _attachedElement!.play();
      } catch (_) {}
    }
  }

  void pause() {
    _executeOnVideo('pause');
    if (_attachedElement != null) {
      try {
        _attachedElement!.pause();
      } catch (_) {}
    }
  }

  void dispose() {
    _isDisposed = true;
    _searchTimer?.cancel();
    _pollTimer?.cancel();
    try {
      js.context.deleteProperty('__wca_student_media_evt_${playerId ?? "default"}');
    } catch (_) {}
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    for (final cb in _jsCleanups) {
      try {
        cb();
      } catch (_) {}
    }
    _jsCleanups.clear();
    _attachedElement = null;
    _attachedJsElement = null;
  }
}
