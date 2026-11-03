import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:universal_html/html.dart' as html;
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/core/utils/document_type_helper.dart';
import 'word_viewer_modal.dart';
import 'pdf_view_factory_stub.dart'
    if (dart.library.html) 'pdf_view_factory_web.dart';

/// In-app PDF and attachment viewer that renders documents inside a Flutter [Dialog]
/// using an HTML `<iframe>` with strict frontend copy, drag, and context-menu protections.
///
/// Only document viewing, scrolling, zoom, fullscreen, and closing are kept.
class PdfViewerModal extends StatefulWidget {
  final String pdfUrl;
  final String title;
  final String? s3Key;
  final String? storageProvider;
  final String? courseId;
  final Future<String> Function()? refreshPdfUrl;
  final Future<String> Function()? urlResolver;

  const PdfViewerModal({
    super.key,
    this.pdfUrl = '',
    required this.title,
    this.s3Key,
    this.storageProvider,
    this.courseId,
    this.refreshPdfUrl,
    this.urlResolver,
  });

  /// Convenience helper - shows the modal as a full-screen-ish Dialog.
  static Future<void> show(
    BuildContext context, {
    String pdfUrl = '',
    required String title,
    String? s3Key,
    String? storageProvider,
    String? courseId,
    Future<String> Function()? refreshPdfUrl,
    Future<String> Function()? urlResolver,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => PdfViewerModal(
        pdfUrl: pdfUrl,
        title: title,
        s3Key: s3Key,
        storageProvider: storageProvider,
        courseId: courseId,
        refreshPdfUrl: refreshPdfUrl,
        urlResolver: urlResolver,
      ),
    );
  }

  @override
  State<PdfViewerModal> createState() => _PdfViewerModalState();
}

class _PdfViewerModalState extends State<PdfViewerModal> {
  late String _currentPdfUrl;
  late String _viewerUrl;
  late String _iframeId;
  bool _isResolvingInitialUrl = false;
  bool _isRefreshingUrl = false;
  bool _frameRegistered = false;
  bool _isFullScreen = false;
  bool _isViewerReady = false;
  String? _viewerError;
  Timer? _loadTimeoutTimer;
  StreamSubscription<html.Event>? _fullscreenSubscription;
  StreamSubscription<html.MessageEvent>? _messageSubscription;
  StreamSubscription<html.Event>? _resizeSubscription;
  Orientation? _lastOrientation;
  DateTime? _lastCopyToastTime;

  double _viewportWidth(double fallback) {
    if (!kIsWeb) return fallback;
    try {
      final visualW = html.window.visualViewport?.width;
      if (visualW != null && visualW > 0) return visualW.toDouble();
      final innerW = html.window.innerWidth;
      if (innerW != null && innerW > 0) return innerW.toDouble();
    } catch (_) {}
    return fallback;
  }

  double _viewportHeight(double fallback) {
    if (!kIsWeb) return fallback;
    try {
      final visualH = html.window.visualViewport?.height;
      if (visualH != null && visualH > 0) return visualH.toDouble();
      final innerH = html.window.innerHeight;
      if (innerH != null && innerH > 0) return innerH.toDouble();
    } catch (_) {}
    return fallback;
  }

  void _notifyIframeResize() {
    if (!kIsWeb) return;
    try {
      final iframe = html.document.getElementById('protected-iframe-$_iframeId')
          as html.IFrameElement?;
      if (iframe?.contentWindow != null) {
        iframe!.contentWindow!.postMessage(
          jsonEncode({'type': 'WCA_VIEWPORT_RESIZE'}),
          '*',
        );
        iframe.contentWindow!.postMessage(
          {'type': 'WCA_VIEWPORT_RESIZE'},
          '*',
        );
      }
    } catch (_) {}
  }

  // Single-close guard to prevent duplicate pops
  bool _isClosing = false;

  void _closeModal() {
    if (_isClosing || !mounted) return;
    _isClosing = true;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    }
  }

  void _setupWebListeners() {
    if (!kIsWeb) return;

    _resizeSubscription = html.window.onResize.listen((_) {
      if (!mounted) return;
      _notifyIframeResize();
    });

    _fullscreenSubscription = html.document.onFullscreenChange.listen((_) {
      if (!mounted) return;
      final isBrowserFullscreen = html.document.fullscreenElement != null;
      if (_isFullScreen != isBrowserFullscreen) {
        setState(() {
          _isFullScreen = isBrowserFullscreen;
        });
      }
    });

    _messageSubscription = html.window.onMessage.listen((event) {
      if (!mounted) return;
      try {
        final rawData = event.data;
        String? type;
        String? errorMsg;

        if (rawData is String) {
          try {
            final decoded = jsonDecode(rawData);
            if (decoded is Map) {
              type = decoded['type']?.toString();
              errorMsg = decoded['error']?.toString();
            }
          } catch (_) {}
        } else if (rawData is Map) {
          type = rawData['type']?.toString();
          errorMsg = rawData['error']?.toString();
        } else if (rawData != null) {
          try {
            type = (rawData as dynamic).type?.toString();
            errorMsg = (rawData as dynamic).error?.toString();
          } catch (_) {}
        }

        if (type == null) return;

        if (type == 'WCA_CLOSE_MODAL') {
          _closeModal();
        } else if (type == 'WCA_COPY_RESTRICTED') {
          _showCopyRestrictedToast();
        } else if (type == 'WCA_VIEWER_READY') {
          _loadTimeoutTimer?.cancel();
          if (!_isViewerReady) {
            setState(() {
              _isViewerReady = true;
              _viewerError = null;
            });
          }
        } else if (type == 'WCA_VIEWER_RETRY') {
          _retryLoading();
        } else if (type == 'WCA_VIEWER_ERROR') {
          _loadTimeoutTimer?.cancel();
          final effectiveError =
              errorMsg ?? 'Failed to load document.';
          setState(() {
            _viewerError = effectiveError;
          });
          debugPrint(
              '[PdfViewerModal] Protected viewer error: $effectiveError for ${_sanitizeUrlForLog(_currentPdfUrl)}');
        }
      } catch (_) {}
    });
  }

  @override
  void initState() {
    super.initState();
    _currentPdfUrl = widget.pdfUrl;
    _setupWebListeners();
    if (_currentPdfUrl.isNotEmpty) {
      _registerCurrentViewer();
    } else if (widget.urlResolver != null) {
      _resolveInitialUrl();
    }
  }

  Future<void> _resolveInitialUrl() async {
    setState(() {
      _isResolvingInitialUrl = true;
      _viewerError = null;
    });
    try {
      final resolved = await widget.urlResolver!();
      if (!mounted) return;
      if (resolved.isEmpty) {
        setState(() {
          _isResolvingInitialUrl = false;
          _viewerError = 'Document link is missing or empty.';
        });
        return;
      }
      _currentPdfUrl = resolved;
      _registerCurrentViewer();
      setState(() {
        _isResolvingInitialUrl = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isResolvingInitialUrl = false;
        _viewerError =
            'Unable to authorize document: ${e.toString().replaceFirst("Exception: ", "")}';
      });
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

  String _sanitizeUrlForLog(String url) {
    try {
      final uri = Uri.parse(url);
      return '${uri.scheme}://${uri.host}${uri.path}';
    } catch (_) {
      return url.split('?').first;
    }
  }

  void _showCopyRestrictedToast() {
    if (!mounted) return;
    final now = DateTime.now();
    if (_lastCopyToastTime != null &&
        now.difference(_lastCopyToastTime!).inSeconds < 2) {
      return;
    }
    _lastCopyToastTime = now;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.lock_outline_rounded, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Text('Copying text from this document is restricted.'),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  void _registerCurrentViewer() {
    _loadTimeoutTimer?.cancel();
    _isViewerReady = false;
    _viewerError = null;

    if (DocumentTypeHelper.isWordDocument(
      url: _currentPdfUrl,
      title: widget.title,
      s3Key: widget.s3Key,
    )) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pop();
        WordViewerModal.show(
          context,
          fileUrl: _currentPdfUrl,
          title: widget.title,
          s3Key: widget.s3Key,
          storageProvider: widget.storageProvider,
          courseId: widget.courseId,
          urlResolver: widget.urlResolver,
          refreshUrl: widget.refreshPdfUrl,
        );
      });
      return;
    }

    final raw = _currentPdfUrl;
    _viewerUrl = raw.contains('#') ? raw : '$raw#toolbar=0&navpanes=0&view=FitH';

    _iframeId =
        'pdf-viewer-${_currentPdfUrl.hashCode.abs()}-${DateTime.now().microsecondsSinceEpoch}';

    registerPdfIframe(
      iframeId: _iframeId,
      viewerUrl: _viewerUrl,
      isGoogleDocs: false,
    );
    _frameRegistered = true;

    if (kIsWeb) {
      final isMobile = _isMobileEnv();
      final timeoutDuration =
          isMobile ? const Duration(seconds: 45) : const Duration(seconds: 30);
      _loadTimeoutTimer = Timer(timeoutDuration, () {
        if (!mounted || _isViewerReady) return;
        setState(() {
          _viewerError =
              'The document took too long to load. You can retry loading the document.';
        });
        debugPrint(
            '[PdfViewerModal] Document load timed out for: ${_sanitizeUrlForLog(_currentPdfUrl)}');
      });
    }
  }

  Future<void> _retryLoading() async {
    if (_isRefreshingUrl || _isResolvingInitialUrl) return;
    if (_currentPdfUrl.isEmpty && widget.urlResolver != null) {
      await _resolveInitialUrl();
      return;
    }
    if (widget.refreshPdfUrl != null) {
      setState(() {
        _isRefreshingUrl = true;
        _viewerError = null;
      });
      try {
        final freshUrl = await widget.refreshPdfUrl!();
        if (freshUrl.isNotEmpty) {
          _currentPdfUrl = freshUrl;
        }
      } catch (e) {
        debugPrint('[PdfViewerModal] Error refreshing PDF URL on retry: $e');
      } finally {
        if (mounted) {
          setState(() {
            _isRefreshingUrl = false;
          });
        }
      }
    }
    if (mounted) {
      setState(() {
        _registerCurrentViewer();
      });
    }
  }

  @override
  void dispose() {
    _loadTimeoutTimer?.cancel();
    _fullscreenSubscription?.cancel();
    _messageSubscription?.cancel();
    _resizeSubscription?.cancel();

    if (kIsWeb && _isFullScreen) {
      try {
        if (html.document.fullscreenElement != null) {
          html.document.exitFullscreen();
        }
      } catch (_) {}
    }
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

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final isMobile = mediaQuery.size.shortestSide < 600 || screenSize.width < 600;
    final isTablet = !isMobile && mediaQuery.size.shortestSide < 1024;
    final isPhoneLandscape = isMobile && mediaQuery.orientation == Orientation.landscape;

    final currentOrientation = mediaQuery.orientation;
    if (_lastOrientation != null && _lastOrientation != currentOrientation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _notifyIframeResize();
      });
    }
    _lastOrientation = currentOrientation;

    final double horizPadding = (_isFullScreen || isPhoneLandscape)
        ? 0.0
        : (isMobile ? 12.0 : (isTablet ? 16.0 : 24.0));
    final double vertPadding = (_isFullScreen || isPhoneLandscape)
        ? 0.0
        : (isMobile ? 16.0 : (isTablet ? 20.0 : 24.0));

    final double rawAvailableWidth = screenSize.width - (horizPadding * 2);
    final double availableWidth = rawAvailableWidth > 0 ? rawAvailableWidth : screenSize.width;

    final double rawAvailableHeight = screenSize.height - (vertPadding * 2);
    final double availableHeight = rawAvailableHeight > 0 ? rawAvailableHeight : screenSize.height;

    final double dialogWidth = (_isFullScreen || isPhoneLandscape)
        ? _viewportWidth(screenSize.width)
        : availableWidth.clamp(280.0, 960.0);

    final double minDialogHeight = isPhoneLandscape ? 220.0 : 320.0;
    final double dialogHeight = (_isFullScreen || isPhoneLandscape)
        ? _viewportHeight(screenSize.height)
        : (availableHeight < minDialogHeight
            ? availableHeight
            : availableHeight.clamp(minDialogHeight, 840.0));

    return PopScope(
      canPop: !_isFullScreen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isFullScreen) {
          _toggleFullScreen();
        }
      },
      child: Dialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular((_isFullScreen || isPhoneLandscape) ? 0 : 16),
        ),
        clipBehavior: Clip.antiAlias,
        insetPadding: (_isFullScreen || isPhoneLandscape)
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(
                horizontal: horizPadding,
                vertical: vertPadding,
              ),
        child: SelectionContainer.disabled(
          child: Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent) {
                final isCtrlOrCmd = HardwareKeyboard.instance.isControlPressed ||
                    HardwareKeyboard.instance.isMetaPressed;
                if (isCtrlOrCmd) {
                  if (event.logicalKey == LogicalKeyboardKey.keyC ||
                      event.logicalKey == LogicalKeyboardKey.keyX ||
                      event.logicalKey == LogicalKeyboardKey.keyA ||
                      event.logicalKey == LogicalKeyboardKey.keyP ||
                      event.logicalKey == LogicalKeyboardKey.keyS) {
                    _showCopyRestrictedToast();
                    return KeyEventResult.handled;
                  }
                }
              }
              return KeyEventResult.ignored;
            },
            child: SizedBox(
              width: dialogWidth,
              height: dialogHeight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top bar
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isPhoneLandscape ? 14 : 18,
                      vertical: isPhoneLandscape ? 8 : 14,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFF1E293B),
                      border:
                          Border(bottom: BorderSide(color: Color(0xFF334155))),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.picture_as_pdf_rounded,
                          color: Color(0xFFDC2626),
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
                          onPressed: _closeModal,
                        ),
                      ],
                    ),
                  ),

                  // PDF iframe body
                  Expanded(
                    child: Container(
                      color: Colors.black,
                      child: _frameRegistered
                          ? Stack(
                              children: [
                                // Loading indicator shown behind the iframe while
                                // the browser or fallback viewer initializes.
                                Center(
                                  child: Column(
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
                                        'Loading protected document...',
                                        style: GoogleFonts.inter(
                                          color: Colors.white70,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // The iframe sits on top and renders the PDF on web.
                                if (kIsWeb)
                                  HtmlElementView(
                                    key: ValueKey(_iframeId),
                                    viewType: _iframeId,
                                  ),
                                // Refreshing signed URL overlay
                                if (_isRefreshingUrl)
                                  Positioned.fill(
                                    child: Container(
                                      color: const Color(0xFF0F172A),
                                      padding: const EdgeInsets.all(24),
                                      child: Center(
                                        child: Column(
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
                                              'Refreshing document access...',
                                              style: GoogleFonts.inter(
                                                color: Colors.white70,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                // Error state overlay with clear message and Retry/Switch options
                                if (!_isRefreshingUrl && _viewerError != null)
                                  Positioned.fill(
                                    child: Container(
                                      color: const Color(0xFF0F172A),
                                      padding: const EdgeInsets.all(24),
                                      child: Center(
                                        child: ConstrainedBox(
                                          constraints:
                                              const BoxConstraints(maxWidth: 480),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(16),
                                                decoration: BoxDecoration(
                                                  color: Colors.redAccent
                                                      .withValues(alpha: 0.12),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.error_outline_rounded,
                                                  color: Colors.redAccent,
                                                  size: 40,
                                                ),
                                              ),
                                              const SizedBox(height: 18),
                                              Text(
                                                'Unable to display document',
                                                style: GoogleFonts.inter(
                                                  color: Colors.white,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                                textAlign: TextAlign.center,
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                _viewerError!,
                                                style: GoogleFonts.inter(
                                                  color: Colors.white70,
                                                  fontSize: 13,
                                                  height: 1.4,
                                                ),
                                                textAlign: TextAlign.center,
                                              ),
                                              const SizedBox(height: 24),
                                              Wrap(
                                                spacing: 12,
                                                runSpacing: 10,
                                                alignment: WrapAlignment.center,
                                                children: [
                                                  ElevatedButton.icon(
                                                    icon: const Icon(
                                                        Icons.refresh_rounded,
                                                        size: 18),
                                                    label: const Text('Retry'),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor:
                                                          AppColors.primary,
                                                      foregroundColor:
                                                          Colors.white,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                        horizontal: 18,
                                                        vertical: 12,
                                                      ),
                                                      shape:
                                                          RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                                8),
                                                      ),
                                                    ),
                                                    onPressed: _retryLoading,
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          : (_viewerError != null
                              ? Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 480),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(16),
                                          decoration: BoxDecoration(
                                            color: Colors.redAccent.withValues(alpha: 0.12),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.error_outline_rounded,
                                            color: Colors.redAccent,
                                            size: 40,
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        Text(
                                          'Unable to display document',
                                          style: GoogleFonts.inter(
                                            color: Colors.white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          _viewerError!,
                                          style: GoogleFonts.inter(
                                            color: Colors.white70,
                                            fontSize: 13,
                                            height: 1.4,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 24),
                                        ElevatedButton.icon(
                                          icon: const Icon(Icons.refresh_rounded, size: 18),
                                          label: const Text('Retry'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.primary,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                          onPressed: _retryLoading,
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : Center(
                                  child: Column(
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
                                        'Loading protected document...',
                                        style: GoogleFonts.inter(
                                          color: Colors.white70,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
