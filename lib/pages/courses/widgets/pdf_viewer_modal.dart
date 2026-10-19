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
      builder: (_) => PdfViewerModal(pdfUrl: pdfUrl, title: title),
    );
  }

  @override
  State<PdfViewerModal> createState() => _PdfViewerModalState();
}

class _PdfViewerModalState extends State<PdfViewerModal> {
  late String _viewerUrl;
  late String _iframeId;
  bool _useGoogleDocs = false;
  bool _frameRegistered = false;
  bool _isFullScreen = false;
  StreamSubscription<html.Event>? _fullscreenSubscription;
  StreamSubscription<html.MouseEvent>? _contextMenuSubscription;
  StreamSubscription<html.KeyboardEvent>? _keyDownSubscription;
  StreamSubscription<html.Event>? _copySubscription;
  StreamSubscription<html.Event>? _cutSubscription;
  StreamSubscription<html.Event>? _dragStartSubscription;
  StreamSubscription<html.Event>? _selectionChangeSubscription;
  DateTime? _lastCopyToastTime;

  @override
  void initState() {
    super.initState();
    _registerCurrentViewer();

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

      _initWebCopyRestrictions();
    }
  }

  void _initWebCopyRestrictions() {
    // 1. Block right-click / context-menu inside the active viewer modal
    _contextMenuSubscription = html.document.onContextMenu.listen((e) {
      if (_isTargetEditable(e.target)) return;
      e.preventDefault();
      e.stopPropagation();
    });

    // 2. Intercept Ctrl+C / Cmd+C, Ctrl+A / Cmd+A, Ctrl+P, Ctrl+S
    _keyDownSubscription = html.window.onKeyDown.listen((e) {
      if (_isTargetEditable(e.target)) return;
      final isCtrlOrCmd = e.ctrlKey || e.metaKey;
      if (isCtrlOrCmd) {
        final key = e.key?.toLowerCase();
        final code = e.keyCode;
        // Ctrl+C / Cmd+C (Copy)
        if (key == 'c' || code == 67) {
          e.preventDefault();
          e.stopPropagation();
          _showCopyRestrictedToast();
        }
        // Ctrl+A / Cmd+A (Select All)
        else if (key == 'a' || code == 65) {
          e.preventDefault();
          e.stopPropagation();
        }
        // Ctrl+P / Cmd+P (Print)
        else if (key == 'p' || code == 80) {
          e.preventDefault();
          e.stopPropagation();
        }
        // Ctrl+S / Cmd+S (Save)
        else if (key == 's' || code == 83) {
          e.preventDefault();
          e.stopPropagation();
        }
      }
    });

    // 3. Intercept clipboard copy and cut events while viewer is mounted
    _copySubscription = html.document.onCopy.listen((e) {
      if (_isTargetEditable(e.target)) return;
      e.preventDefault();
      e.stopPropagation();
      try {
        (e as dynamic).clipboardData?.setData('text/plain', '');
      } catch (_) {}
      _showCopyRestrictedToast();
    });

    _cutSubscription = html.document.onCut.listen((e) {
      if (_isTargetEditable(e.target)) return;
      e.preventDefault();
      e.stopPropagation();
      try {
        (e as dynamic).clipboardData?.setData('text/plain', '');
      } catch (_) {}
    });

    // 4. Block unintended dragging from viewer content
    _dragStartSubscription = html.document.onDragStart.listen((e) {
      if (_isTargetEditable(e.target)) return;
      e.preventDefault();
      e.stopPropagation();
    });

    // 5. Clear unintended text selections created by mouse dragging
    _selectionChangeSubscription =
        html.EventStreamProvider<html.Event>('selectionchange')
            .forTarget(html.document)
            .listen((_) {
      try {
        final sel = html.window.getSelection();
        if (sel != null && (sel.toString().isNotEmpty)) {
          final active = html.document.activeElement;
          if (active is! html.InputElement && active is! html.TextAreaElement) {
            sel.removeAllRanges();
          }
        }
      } catch (_) {}
    });
  }

  bool _isTargetEditable(html.EventTarget? target) {
    if (target == null) return false;
    if (target is html.InputElement || target is html.TextAreaElement) {
      return true;
    }
    if (target is html.Element) {
      if (target.isContentEditable == true) return true;
      final tagName = target.tagName.toUpperCase();
      if (tagName == 'INPUT' || tagName == 'TEXTAREA') return true;
      if (target.closest('input, textarea, [contenteditable="true"]') != null) {
        return true;
      }
    }
    return false;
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
  }

  void _toggleViewerMode() {
    setState(() {
      _useGoogleDocs = !_useGoogleDocs;
      _registerCurrentViewer();
    });
  }

  @override
  void dispose() {
    _contextMenuSubscription?.cancel();
    _keyDownSubscription?.cancel();
    _copySubscription?.cancel();
    _cutSubscription?.cancel();
    _dragStartSubscription?.cancel();
    _selectionChangeSubscription?.cancel();
    _fullscreenSubscription?.cancel();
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
    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_isFullScreen ? 0 : 16),
      ),
      clipBehavior: Clip.antiAlias,
      insetPadding: _isFullScreen
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SelectionContainer.disabled(
        child: Focus(
          autofocus: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) {
              final isCtrlOrCmd = HardwareKeyboard.instance.isControlPressed ||
                  HardwareKeyboard.instance.isMetaPressed;
              if (isCtrlOrCmd) {
                if (event.logicalKey == LogicalKeyboardKey.keyC ||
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
          child: ConstrainedBox(
            constraints: _isFullScreen
                ? const BoxConstraints(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                  )
                : const BoxConstraints(maxWidth: 960, maxHeight: 780),
            child: SizedBox(
              width: _isFullScreen ? MediaQuery.of(context).size.width : null,
              height: _isFullScreen ? MediaQuery.of(context).size.height : null,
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
                          onPressed: () => Navigator.pop(context),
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
                                            : 'Loading document directly from S3...',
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
