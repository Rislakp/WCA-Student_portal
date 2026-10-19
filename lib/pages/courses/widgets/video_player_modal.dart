import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/foundation.dart';
import 'package:universal_html/html.dart' as html;
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';

class VideoPlayerModal extends StatefulWidget {
  final String videoUrl;
  final String title;
  final Future<String> Function()? refreshVideoUrl;
  final void Function(double progressSeconds, double durationSeconds)? onProgress;

  const VideoPlayerModal({
    super.key,
    required this.videoUrl,
    required this.title,
    this.refreshVideoUrl,
    this.onProgress,
  });

  static Future<void> show(
    BuildContext context, {
    required String videoUrl,
    required String title,
    Future<String> Function()? refreshVideoUrl,
    void Function(double progressSeconds, double durationSeconds)? onProgress,
  }) {
    final resolved = DocumentViewerUtils.resolveUrl(videoUrl);
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => VideoPlayerModal(
        videoUrl: resolved,
        title: title,
        refreshVideoUrl: refreshVideoUrl,
        onProgress: onProgress,
      ),
    );
  }

  @override
  State<VideoPlayerModal> createState() => _VideoPlayerModalState();
}

class _VideoPlayerModalState extends State<VideoPlayerModal> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  String _errorMessage = '';
  bool _showControls = true;
  bool _isRetrying = false;
  bool _didRetryRuntimeError = false;
  bool _isFullScreen = false;
  StreamSubscription<html.Event>? _fullscreenSubscription;

  // Preserved playback position & concurrency tracking
  Duration? _savedPlaybackPosition;
  bool _isTogglingPlayPause = false;
  bool _isScrubbing = false;
  bool _downloadRestrictionsApplied = false;
  DateTime? _lastProgressSent;

  @override
  void initState() {
    super.initState();
    _initPlayer();
    if (kIsWeb) {
      _fullscreenSubscription = html.document.onFullscreenChange.listen((_) {
        if (!mounted) return;
        final isBrowserFullscreen = html.document.fullscreenElement != null;
        if (_isFullScreen != isBrowserFullscreen) {
          setState(() {
            _isFullScreen = isBrowserFullscreen;
          });
        }
      });
    }
  }

  Future<void> _initPlayer({bool refresh = false}) async {
    try {
      if (refresh) {
        _controller?.removeListener(_playerListener);
        await _controller?.dispose();
        _controller = null;
        _downloadRestrictionsApplied = false;
      }
      final resolved = refresh && widget.refreshVideoUrl != null
          ? await widget.refreshVideoUrl!()
          : DocumentViewerUtils.resolveUrl(widget.videoUrl);
      if (resolved.isEmpty) {
        throw Exception('Video link is missing or empty.');
      }
      if (!resolved.startsWith('https://') && !resolved.startsWith('http://')) {
        throw Exception('Invalid media URL: Expected an absolute cloud URL (https://...).');
      }

      final uri = Uri.parse(resolved);
      _controller = VideoPlayerController.networkUrl(uri);
      await _controller!.initialize();
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _isRetrying = false;
          _hasError = false;
          _errorMessage = '';
        });

        // If resuming after a token/signed URL refresh, seek to saved position
        if (_savedPlaybackPosition != null && _savedPlaybackPosition! > Duration.zero) {
          await _controller!.seekTo(_savedPlaybackPosition!);
        }

        await _controller!.play();
        _controller!.addListener(_playerListener);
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
      await _controller?.dispose();
      _controller = null;
      if (!refresh && widget.refreshVideoUrl != null && mounted) {
        setState(() {
          _isRetrying = true;
          _isInitialized = false;
        });
        await _initPlayer(refresh: true);
        return;
      }
      if (mounted) {
        setState(() {
          _hasError = true;
          _isRetrying = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '').trim();
        });
      }
    }
  }

  void _playerListener() {
    if (!mounted || _controller == null) return;
    final controller = _controller!;

    if (controller.value.hasError && !_hasError) {
      if (widget.refreshVideoUrl != null && !_didRetryRuntimeError) {
        _didRetryRuntimeError = true;
        setState(() {
          _isRetrying = true;
        });
        _initPlayer(refresh: true);
        return;
      }
      setState(() {
        _hasError = true;
        _errorMessage = controller.value.errorDescription ??
            'Video access expired or the stream is unavailable.';
      });
      return;
    }

    final pos = controller.value.position;
    final dur = controller.value.duration;

    // Preserve playback position:
    // 1. While playing and position > 0, continually keep _savedPlaybackPosition fresh.
    // 2. While paused, if user is scrubbing or pos > 0, update _savedPlaybackPosition.
    // 3. If paused and pos dropped to Duration.zero without user scrubbing, do NOT overwrite _savedPlaybackPosition.
    if (controller.value.isPlaying) {
      if (pos > Duration.zero) {
        _savedPlaybackPosition = pos;
      }
    } else {
      if (_isScrubbing) {
        _savedPlaybackPosition = pos;
      } else if (pos > Duration.zero) {
        _savedPlaybackPosition = pos;
      }
    }

    setState(() {});

    final effectivePos = _savedPlaybackPosition ?? pos;
    final posSec = effectivePos.inSeconds.toDouble();
    final durSec = dur.inSeconds.toDouble();
    final now = DateTime.now();
    final bool is90Percent = durSec > 0 && (posSec / durSec) >= 0.9;
    if (_lastProgressSent == null ||
        now.difference(_lastProgressSent!).inSeconds >= 3 ||
        is90Percent) {
      _lastProgressSent = now;
      widget.onProgress?.call(posSec, durSec);
    }
  }

  Future<void> _pauseVideo() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    // Store and preserve current playback position before pausing
    final currentPos = controller.value.position;
    if (currentPos > Duration.zero) {
      _savedPlaybackPosition = currentPos;
    }

    await controller.pause();

    // Verify after pause completes
    if (controller.value.position > Duration.zero) {
      _savedPlaybackPosition = controller.value.position;
    }

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _resumeVideo({bool isReplay = false}) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final duration = controller.value.duration;
    final isEnded = duration > Duration.zero &&
        controller.value.position >= duration;

    // Intentional replay or video reached end
    if (isReplay || isEnded) {
      _savedPlaybackPosition = Duration.zero;
      await controller.seekTo(Duration.zero);
      await controller.play();
      if (mounted) setState(() {});
      return;
    }

    // Determine target resume position:
    // Always prioritize the saved playback position if available
    final Duration targetPos = (_savedPlaybackPosition != null && _savedPlaybackPosition! > Duration.zero)
        ? _savedPlaybackPosition!
        : controller.value.position;

    // Explicitly restore/seek to the paused position before playing to guarantee
    // the media engine resumes from the exact preserved position
    if (targetPos > Duration.zero) {
      await controller.seekTo(targetPos);
    }

    await controller.play();

    // Guard against web browser media engine resetting currentTime to 0 upon play()
    if (kIsWeb && targetPos > Duration.zero && controller.value.position == Duration.zero) {
      await controller.seekTo(targetPos);
    }

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _togglePlayPause() async {
    if (_isTogglingPlayPause) return;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    _isTogglingPlayPause = true;
    try {
      final isEnded = controller.value.duration > Duration.zero &&
          controller.value.position >= controller.value.duration;
      if (isEnded) {
        await _resumeVideo(isReplay: true);
      } else if (controller.value.isPlaying) {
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

  Future<void> _seekTo(Duration target) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    _savedPlaybackPosition = target;
    await controller.seekTo(target);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _fullscreenSubscription?.cancel();
    if (kIsWeb && _isFullScreen) {
      try {
        if (html.document.fullscreenElement != null) {
          html.document.exitFullscreen();
        }
      } catch (_) {}
    }
    final pos = (_savedPlaybackPosition != null && _savedPlaybackPosition! > Duration.zero)
        ? _savedPlaybackPosition!.inSeconds.toDouble()
        : (_controller?.value.position.inSeconds.toDouble() ?? 0.0);
    final dur = _controller?.value.duration.inSeconds.toDouble() ?? 0.0;
    if (dur > 0) {
      widget.onProgress?.call(pos, dur);
    }
    _controller?.removeListener(_playerListener);
    _controller?.dispose();
    super.dispose();
  }

  void _toggleFullScreen() {
    setState(() {
      _isFullScreen = !_isFullScreen;
    });
    try {
      if (kIsWeb) {
        if (_isFullScreen) {
          if (html.document.fullscreenElement == null) {
            html.document.documentElement?.requestFullscreen();
          }
        } else {
          if (html.document.fullscreenElement != null) {
            html.document.exitFullscreen();
          }
        }
      }
    } catch (_) {}
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  void _applyNoDownloadRestrictions() {
    if (!kIsWeb || _downloadRestrictionsApplied) return;
    try {
      final videoElements = html.document.getElementsByTagName('video');
      if (videoElements.isNotEmpty) {
        for (final node in videoElements) {
          if (node is html.Element) {
            node.setAttribute('controlsList', 'nodownload');
            node.setAttribute('disablePictureInPicture', 'true');
            if (node.getAttribute('data-context-blocked') != 'true') {
              node.setAttribute('data-context-blocked', 'true');
              node.onContextMenu.listen((e) => e.preventDefault());
            }
          }
        }
        _downloadRestrictionsApplied = true;
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_isFullScreen ? 0 : 16),
      ),
      clipBehavior: Clip.antiAlias,
      insetPadding: _isFullScreen
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.space ||
                event.logicalKey == LogicalKeyboardKey.keyK) {
              _togglePlayPause();
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
              final dur = _controller?.value.duration ?? Duration.zero;
              final current = _savedPlaybackPosition ?? _controller?.value.position ?? Duration.zero;
              final newPos = current + const Duration(seconds: 10);
              _seekTo(newPos > dur ? dur : newPos);
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
              final current = _savedPlaybackPosition ?? _controller?.value.position ?? Duration.zero;
              final newPos = current - const Duration(seconds: 10);
              _seekTo(newPos < Duration.zero ? Duration.zero : newPos);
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
              : const BoxConstraints(maxWidth: 880, maxHeight: 620),
          child: SizedBox(
            width: _isFullScreen ? MediaQuery.of(context).size.width : null,
            height: _isFullScreen ? MediaQuery.of(context).size.height : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: const BoxDecoration(
                    color: Color(0xFF1E293B),
                    border: Border(bottom: BorderSide(color: Color(0xFF334155))),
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
                      IconButton(
                        icon: Icon(
                          _isFullScreen
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                          color: Colors.white70,
                          size: 22,
                        ),
                        tooltip:
                            _isFullScreen ? 'Exit Full Screen' : 'Full Screen',
                        onPressed: _toggleFullScreen,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white70, size: 22),
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),

                // Video Player Body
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

                // Controls Bar (if initialized)
                if (_isInitialized && _controller != null) _buildControlsBar(),
              ],
            ),
          ),
        ),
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
                    _didRetryRuntimeError = false;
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

  Widget _buildVideoSurface() {
    final controller = _controller!;
    final isPlaying = controller.value.isPlaying;
    final isEnded = controller.value.duration > Duration.zero &&
        controller.value.position >= controller.value.duration;

    return MouseRegion(
      onEnter: (_) {
        setState(() => _showControls = true);
      },
      onExit: (_) => setState(() => _showControls = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _togglePlayPause,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AspectRatio(
              aspectRatio: controller.value.aspectRatio > 0
                  ? controller.value.aspectRatio
                  : 16 / 9,
              child: VideoPlayer(controller),
            ),
            // Play/Pause central indicator on pause, end, or hover
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: !isPlaying || _showControls || isEnded ? 1.0 : 0.0,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isEnded
                      ? Icons.replay_rounded
                      : (isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlsBar() {
    final controller = _controller!;
    final position = controller.value.position;
    final duration = controller.value.duration;
    final isPlaying = controller.value.isPlaying;
    final isEnded = duration > Duration.zero && position >= duration;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(top: BorderSide(color: Color(0xFF334155))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Slider / Progress bar wrapped with Listener to detect user scrubbing
          Listener(
            onPointerDown: (_) => _isScrubbing = true,
            onPointerUp: (_) => _isScrubbing = false,
            onPointerCancel: (_) => _isScrubbing = false,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: AppColors.primary,
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white12,
                ),
                padding: const EdgeInsets.symmetric(vertical: 6),
              ),
            ),
          ),
          const SizedBox(height: 4),
          // Actions Row
          Row(
            children: [
              IconButton(
                icon: Icon(
                  isEnded
                      ? Icons.replay_rounded
                      : (isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  color: Colors.white,
                  size: 24,
                ),
                tooltip: isEnded ? 'Replay' : (isPlaying ? 'Pause' : 'Play'),
                onPressed: _togglePlayPause,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
              const SizedBox(width: 8),
              Text(
                '${_formatDuration(position)} / ${_formatDuration(duration)}',
                style: GoogleFonts.inter(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              // Speed Control
              PopupMenuButton<double>(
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
                      child: Text('${speed}x', style: GoogleFonts.inter(fontSize: 12)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    '${controller.value.playbackSpeed}x',
                    style: GoogleFonts.inter(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              IconButton(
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
              ),
              const SizedBox(width: 8),
              IconButton(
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
              ),
            ],
          ),
        ],
      ),
    );
  }
}
