import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:universal_html/html.dart' as html;
import 'package:student_frontend/core/theme/app_colors.dart';
import 'pdf_view_factory_stub.dart'
    if (dart.library.html) 'pdf_view_factory_web.dart';

/// In-app PDF and attachment viewer that renders documents inside a Flutter [Dialog]
/// using an HTML `<iframe>` with strict frontend copy, drag, and context-menu protections.
///
/// Only document viewing, scrolling, zoom, fullscreen, and closing are kept.
class PdfViewerModal extends StatefulWidget {
  final String pdfUrl;
  final String title;

  const PdfViewerModal({
    super.key,
    required this.pdfUrl,
    required this.title,
  });

  /// Convenience helper - shows the modal as a full-screen-ish Dialog.
  static Future<void> show(
    BuildContext context, {
    required String pdfUrl,
    required String title,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      routeSettings: const RouteSettings(name: '/pdf-viewer-modal'),
      builder: (_) => PdfViewerModal(pdfUrl: pdfUrl, title: title),
    );
  }

  @override
  State<PdfViewerModal> createState() => _PdfViewerModalState();
}

class _PdfViewerModalState extends State<PdfViewerModal>
    with WidgetsBindingObserver {
  late String _viewerUrl;
  late String _iframeId;
  bool _useGoogleDocs = false;
  bool _frameRegistered = false;
  bool _isFullScreen = false;
  bool _isViewerReady = false;
  String? _viewerError;
  Timer? _loadTimeoutTimer;
  StreamSubscription<html.Event>? _fullscreenSubscription;
  StreamSubscription<html.MessageEvent>? _messageSubscription;
  StreamSubscription<html.PopStateEvent>? _popStateSubscription;
  DateTime? _lastCopyToastTime;

  // Single-close guard & Web history management
  bool _isClosing = false;
  bool _modalHistoryPushed = false;
  bool _ignoringNextBrowserPop = false;

  void _pushModalHistory() {
    if (!kIsWeb) return;
    try {
      if (!_modalHistoryPushed) {
        html.window.history.pushState({'wca_pdf_modal': true}, '', null);
        _modalHistoryPushed = true;
      }
    } catch (_) {}
  }

  void _revertModalHistory() {
    if (!kIsWeb) return;
    try {
      final state = html.window.history.state;
      if (state is Map && state['wca_pdf_modal'] == true) {
        _ignoringNextBrowserPop = true;
        html.window.history.back();
      }
    } catch (_) {}
  }

  void _closeModal({required bool fromBrowserBack, required String source}) {
    if (_isClosing || !mounted) return;
    _isClosing = true;

    // Verify that the route on top is indeed this modal dialog before popping!
    final route = ModalRoute.of(context);
    if (route != null && route.isCurrent) {
      Navigator.of(context).pop();
    }

    // If closed via UI (close button, barrier, or Android back) and not by browser Back,
    // revert the temporary browser history entry so no phantom entry remains.
    if (kIsWeb && !fromBrowserBack && _modalHistoryPushed) {
      _modalHistoryPushed = false;
      _revertModalHistory();
    }
  }

  @override
  Future<bool> didPopRoute() async {
    // If a history cleanup is underway (from history.back()), absorb the pop event!
    if (_ignoringNextBrowserPop) {
      _ignoringNextBrowserPop = false;
      return true;
    }

    // If modal is still open, close it and absorb the pop so CourseDetailScreen is NOT popped!
    if (!_isClosing && mounted) {
      _closeModal(fromBrowserBack: false, source: 'didPopRoute');
      return true;
    }

    return false;
  }

  void _setupWebListeners() {
    if (!kIsWeb) return;

    _pushModalHistory();

    _popStateSubscription?.cancel();
    _popStateSubscription = html.window.onPopState.listen((event) {
      if (!mounted) return;
      if (_ignoringNextBrowserPop) {
        _ignoringNextBrowserPop = false;
        return;
      }
      if (_isClosing) return;

      // The browser Back button was pressed, which popped our synthetic history entry.
      _modalHistoryPushed = false;
      _closeModal(fromBrowserBack: true, source: 'window_onPopState');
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
        final data = event.data;
        if (data is Map) {
          final type = data['type'];
          if (type == 'WCA_CLOSE_MODAL') {
            _closeModal(fromBrowserBack: true, source: 'iframe_message');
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
          } else if (type == 'WCA_VIEWER_ERROR') {
            _loadTimeoutTimer?.cancel();
            final errorMsg =
                data['error']?.toString() ?? 'Failed to load document.';
            setState(() {
              _viewerError = errorMsg;
            });
            debugPrint(
                '[PdfViewerModal] Protected viewer error: $errorMsg for ${_sanitizeUrlForLog(widget.pdfUrl)}');
          }
        }
      } catch (_) {}
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _registerCurrentViewer();
    _setupWebListeners();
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

    if (_useGoogleDocs) {
      final encoded = Uri.encodeComponent(widget.pdfUrl);
      _viewerUrl = 'https://docs.google.com/viewer?url=$encoded&embedded=true';
    } else {
      final raw = widget.pdfUrl;
      _viewerUrl = raw.contains('#') ? raw : '$raw#toolbar=0&navpanes=0&view=FitH';
    }

    _iframeId =
        'pdf-viewer-${widget.pdfUrl.hashCode}-${_useGoogleDocs ? "gdocs" : "direct"}-${DateTime.now().microsecondsSinceEpoch}';

    registerPdfIframe(
      iframeId: _iframeId,
      viewerUrl: _viewerUrl,
      isGoogleDocs: _useGoogleDocs,
    );
    _frameRegistered = true;

    if (kIsWeb) {
      _loadTimeoutTimer = Timer(const Duration(seconds: 15), () {
        if (!mounted || _isViewerReady) return;
        setState(() {
          _viewerError =
              'The document took too long to load. You can retry or switch to the Alternate Viewer.';
        });
        debugPrint(
            '[PdfViewerModal] Document load timed out for: ${_sanitizeUrlForLog(widget.pdfUrl)}');
      });
    }
  }

  void _toggleViewerMode() {
    setState(() {
      _useGoogleDocs = !_useGoogleDocs;
      _registerCurrentViewer();
    });
  }

  void _retryLoading() {
    setState(() {
      _registerCurrentViewer();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadTimeoutTimer?.cancel();
    _fullscreenSubscription?.cancel();
    _messageSubscription?.cancel();
    _popStateSubscription?.cancel();

    // Safety cleanup in case dismissed via external barrier tap
    if (kIsWeb && _modalHistoryPushed && !_ignoringNextBrowserPop) {
      _modalHistoryPushed = false;
      _revertModalHistory();
    }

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
    final isMobile = screenSize.width < 768;
    final dialogWidth = _isFullScreen
        ? screenSize.width
        : (isMobile
            ? (screenSize.width - 24).clamp(280.0, 960.0)
            : screenSize.width.clamp(320.0, 960.0));
    final dialogHeight = _isFullScreen
        ? screenSize.height
        : (isMobile
            ? (screenSize.height - 32).clamp(400.0, 840.0)
            : screenSize.height.clamp(480.0, 780.0));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _closeModal(fromBrowserBack: false, source: 'pop_scope');
      },
      child: Dialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_isFullScreen ? 0 : 16),
        ),
        clipBehavior: Clip.antiAlias,
        insetPadding: _isFullScreen
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(
                horizontal: isMobile ? 12 : 16,
                vertical: isMobile ? 16 : 24,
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
                            _useGoogleDocs ? Icons.speed_rounded : Icons.menu_book_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                          tooltip: _useGoogleDocs
                              ? 'Switch to Fast Direct Viewer'
                              : 'Switch to Alternate Viewer',
                          onPressed: _toggleViewerMode,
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
                          onPressed: () => _closeModal(fromBrowserBack: false, source: 'close_button'),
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
                                        _useGoogleDocs
                                            ? 'Loading document via Google Docs Viewer...'
                                            : 'Loading protected document...',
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
                                // Overlay to block and hide the Google Docs Viewer popout button (Google Docs mode only)
                                if (_useGoogleDocs)
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    width: 56,
                                    height: 48,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {},
                                      child: Container(
                                        color: const Color(0xFF323639),
                                      ),
                                    ),
                                  ),
                                // Error state overlay with clear message and Retry/Switch options
                                if (_viewerError != null)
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
                                                  OutlinedButton.icon(
                                                    icon: Icon(
                                                      _useGoogleDocs
                                                          ? Icons
                                                              .picture_as_pdf_rounded
                                                          : Icons
                                                              .speed_rounded,
                                                      size: 18,
                                                    ),
                                                    label: Text(_useGoogleDocs
                                                        ? 'Try Direct Viewer'
                                                        : 'Try Alternate Viewer'),
                                                    style:
                                                        OutlinedButton.styleFrom(
                                                      foregroundColor:
                                                          Colors.white,
                                                      side: const BorderSide(
                                                          color:
                                                              Color(0xFF475569)),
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
                                                    onPressed: _toggleViewerMode,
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
                          : const SizedBox.shrink(),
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
