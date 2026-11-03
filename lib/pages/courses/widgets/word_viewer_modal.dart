import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:universal_html/html.dart' as html;
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/document_type_helper.dart';
import '../../../models/docx_document_model.dart';
import '../../../services/docx_parser_service.dart';
import '../../../services/media_access_service.dart';
import '../../../services/s3_document_fetcher.dart';
import 'pdf_viewer_modal.dart';

/// In-app Microsoft Word (.docx and .doc) preview viewer dialog.
///
/// Provides a professional protected document viewer matching the design, layout,
/// colors, toolbar controls, and copy restrictions of the existing PDF Preview.
///
/// Features include:
/// - Dark slate container and toolbar (#0F172A / #1E293B / #334155)
/// - Document icon and original filename display
/// - Page navigation with Previous/Next buttons, active page, and total page count
/// - Zoom controls: Zoom In, Zoom Out, Zoom Percentage, and Fit Width
/// - Paper-sheet card rendering with shadow and spacing on dark #0B1120 canvas
/// - Strict frontend copy restrictions: SelectionContainer.disabled, non-selectable text,
///   keyboard shortcut interception (Ctrl/Cmd + C, X, A, P, S), right-click and drag blocking
/// - Removal of all Download buttons per view-only security policy
class WordViewerModal extends StatefulWidget {
  final String fileUrl;
  final String title;
  final String? s3Key;
  final String? storageProvider;
  final String? courseId;
  final Future<String> Function()? urlResolver;
  final Future<String> Function()? refreshUrl;
  final Uint8List? initialBytes;

  const WordViewerModal({
    super.key,
    required this.fileUrl,
    required this.title,
    this.s3Key,
    this.storageProvider,
    this.courseId,
    this.urlResolver,
    this.refreshUrl,
    this.initialBytes,
  });

  /// Convenience helper to display the Word viewer in a dialog.
  static Future<void> show(
    BuildContext context, {
    required String fileUrl,
    required String title,
    String? s3Key,
    String? storageProvider,
    String? courseId,
    Future<String> Function()? urlResolver,
    Future<String> Function()? refreshUrl,
    Uint8List? initialBytes,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => WordViewerModal(
        fileUrl: fileUrl,
        title: title,
        s3Key: s3Key,
        storageProvider: storageProvider,
        courseId: courseId,
        urlResolver: urlResolver,
        refreshUrl: refreshUrl,
        initialBytes: initialBytes,
      ),
    );
  }

  @override
  State<WordViewerModal> createState() => _WordViewerModalState();
}

class _WordViewerModalState extends State<WordViewerModal> {
  bool _isLoading = true;
  String? _errorMessage;
  bool _isLegacyDoc = false;
  DocxDocument? _parsedDoc;
  double _zoomScale = 1.0;
  bool _isFullScreen = false;
  late String _currentUrl;
  bool _hasRefreshed = false;

  // Page navigation state
  int _currentPage = 1;
  int _totalPages = 1;
  List<List<DocxBlock>> _pages = [];
  final List<GlobalKey> _pageKeys = [];
  late final ScrollController _scrollController;
  bool _isProgrammaticScroll = false;

  // Single-close guard to prevent duplicate pops
  bool _isClosing = false;

  // Rate-limiting for copy restriction toast notifications
  DateTime? _lastCopyToastTime;

  // Subscriptions for web event interception
  StreamSubscription<html.Event>? _fullscreenSubscription;
  StreamSubscription<html.MouseEvent>? _contextMenuSubscription;
  StreamSubscription<html.Event>? _copySubscription;
  StreamSubscription<html.Event>? _cutSubscription;
  StreamSubscription<html.Event>? _selectStartSubscription;
  StreamSubscription<html.Event>? _dragStartSubscription;
  StreamSubscription<html.KeyboardEvent>? _keyDownSubscription;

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

  void _closeModal() {
    if (_isClosing || !mounted) return;
    _isClosing = true;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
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
        content: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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

  void _setupWebListeners() {
    if (!kIsWeb) return;

    _fullscreenSubscription = html.document.onFullscreenChange.listen((_) {
      if (!mounted) return;
      final isBrowserFullscreen = html.document.fullscreenElement != null;
      if (_isFullScreen != isBrowserFullscreen) {
        setState(() {
          _isFullScreen = isBrowserFullscreen;
        });
      }
    });

    // Block browser context menu on protected document
    _contextMenuSubscription = html.document.onContextMenu.listen((e) {
      e.preventDefault();
      e.stopPropagation();
    });

    // Block clipboard copy
    _copySubscription = html.document.onCopy.listen((e) {
      e.preventDefault();
      e.stopPropagation();
      try {
        (e as dynamic).clipboardData?.setData('text/plain', '');
      } catch (_) {}
      _showCopyRestrictedToast();
    });

    // Block clipboard cut
    _cutSubscription = html.document.onCut.listen((e) {
      e.preventDefault();
      e.stopPropagation();
      try {
        (e as dynamic).clipboardData?.setData('text/plain', '');
      } catch (_) {}
      _showCopyRestrictedToast();
    });

    // Block text selection start
    _selectStartSubscription = html.document.onSelectStart.listen((e) {
      e.preventDefault();
      e.stopPropagation();
    });

    // Block drag selection
    _dragStartSubscription = html.document.onDragStart.listen((e) {
      e.preventDefault();
      e.stopPropagation();
    });

    // Block Ctrl+C, Ctrl+X, Ctrl+A, Ctrl+P, Ctrl+S on Web
    _keyDownSubscription = html.document.onKeyDown.listen((e) {
      final isCtrlOrCmd = e.ctrlKey || e.metaKey;
      if (isCtrlOrCmd) {
        final key = (e.key ?? '').toLowerCase();
        final code = e.keyCode;
        if (key == 'c' || code == 67 ||
            key == 'x' || code == 88 ||
            key == 'a' || code == 65 ||
            key == 'p' || code == 80 ||
            key == 's' || code == 83) {
          e.preventDefault();
          e.stopPropagation();
          _showCopyRestrictedToast();
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.fileUrl;
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    _setupWebListeners();

    if (widget.initialBytes != null && widget.initialBytes!.isNotEmpty) {
      _loadFromBytes(widget.initialBytes!);
    } else {
      _loadDocument();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _fullscreenSubscription?.cancel();
    _contextMenuSubscription?.cancel();
    _copySubscription?.cancel();
    _cutSubscription?.cancel();
    _selectStartSubscription?.cancel();
    _dragStartSubscription?.cancel();
    _keyDownSubscription?.cancel();

    if (kIsWeb && _isFullScreen) {
      try {
        if (html.document.fullscreenElement != null) {
          html.document.exitFullscreen();
        }
      } catch (_) {}
    }
    super.dispose();
  }

  void _onScroll() {
    if (_isProgrammaticScroll || _pageKeys.isEmpty || _totalPages <= 1) return;
    if (!_scrollController.hasClients) return;

    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 20) {
      if (_currentPage != _totalPages && mounted) {
        setState(() {
          _currentPage = _totalPages;
        });
      }
      return;
    }

    int visiblePage = 1;
    for (int i = 0; i < _pageKeys.length; i++) {
      final ctx = _pageKeys[i].currentContext;
      if (ctx != null) {
        final box = ctx.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final position = box.localToGlobal(Offset.zero);
          if (position.dy <= 350) {
            visiblePage = i + 1;
          }
        }
      }
    }
    if (_currentPage != visiblePage && mounted) {
      setState(() {
        _currentPage = visiblePage;
      });
    }
  }

  /// Downloads and parses the Word document using the reliable browser S3 fetcher.
  Future<void> _loadDocument() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isLegacyDoc = false;
    });

    try {
      // 1. Resolve media URL if needed
      String targetUrl = _currentUrl.trim();
      if (targetUrl.isEmpty || !MediaAccessService.isSignedUrlActive(targetUrl)) {
        if (widget.urlResolver != null) {
          targetUrl = await widget.urlResolver!();
        } else {
          targetUrl = await MediaAccessService().resolveMediaUrl(
            _currentUrl,
            s3Key: widget.s3Key,
            storageProvider: widget.storageProvider,
            courseId: widget.courseId,
          );
        }
      }

      if (targetUrl.trim().isEmpty) {
        throw Exception('Document link could not be authorized or resolved.');
      }
      _currentUrl = targetUrl.trim();

      // 2. Fetch document binary bytes directly
      S3DocumentFetchResult result = await S3DocumentFetcher.fetch(_currentUrl);

      // 3. If initial fetch failed due to expiration, 403, or CORS, attempt URL refresh once
      if (!result.isSuccess && !_hasRefreshed) {
        final shouldAttemptRefresh = result.isExpired ||
            result.isAccessDenied ||
            result.statusCode == 403 ||
            result.isCorsOrNetworkError;

        if (shouldAttemptRefresh &&
            (widget.refreshUrl != null || (widget.s3Key != null && widget.s3Key!.isNotEmpty))) {
          _hasRefreshed = true;
          try {
            final freshUrl = widget.refreshUrl != null
                ? await widget.refreshUrl!()
                : await MediaAccessService().resolveMediaUrl(
                    _currentUrl,
                    s3Key: widget.s3Key,
                    storageProvider: widget.storageProvider,
                    courseId: widget.courseId,
                    forceRefresh: true,
                  );

            if (freshUrl.trim().isNotEmpty && freshUrl.trim() != _currentUrl) {
              _currentUrl = freshUrl.trim();
              result = await S3DocumentFetcher.fetch(_currentUrl);
            }
          } catch (refreshError) {
            debugPrint('[WordViewer] Presigned URL refresh failed: $refreshError');
          }
        }
      }

      if (!result.isSuccess) {
        throw Exception(
          result.errorMessage ?? 'Failed to load document (HTTP ${result.statusCode})',
        );
      }

      final bytes = result.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Empty document received from server.');
      }

      await _loadFromBytes(bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadFromBytes(Uint8List bytes) async {
    // Detect format from magic bytes and metadata
    final format = DocumentTypeHelper.detectFormat(
      url: _currentUrl,
      s3Key: widget.s3Key,
      title: widget.title,
      headerBytes: bytes.take(16).toList(),
    );

    // If actual content is genuine PDF, redirect to PdfViewerModal
    if (format == DocumentFormat.pdf) {
      if (!mounted) return;
      _closeModal();
      PdfViewerModal.show(
        context,
        pdfUrl: _currentUrl,
        title: widget.title,
        s3Key: widget.s3Key,
        storageProvider: widget.storageProvider,
        courseId: widget.courseId,
        urlResolver: widget.urlResolver,
        refreshPdfUrl: widget.refreshUrl,
      );
      return;
    }

    // If it's legacy OLE2 DOC
    if (format == DocumentFormat.doc) {
      // Check if it's actually a renamed DOCX (starts with PK\x03\x04)
      if (bytes.length >= 4 &&
          bytes[0] == 0x50 &&
          bytes[1] == 0x4B &&
          bytes[2] == 0x03 &&
          bytes[3] == 0x04) {
        // Renamed DOCX -> proceed with parsing
      } else {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isLegacyDoc = true;
        });
        return;
      }
    }

    try {
      final doc = await DocxParserService.parseDocx(
        bytes,
        title: widget.title,
      );

      if (!mounted) return;
      final pages = _partitionBlocksIntoPages(doc.blocks);
      final totalPages = pages.isNotEmpty ? pages.length : 1;
      _pageKeys.clear();
      for (int i = 0; i < totalPages; i++) {
        _pageKeys.add(GlobalKey());
      }

      setState(() {
        _isLoading = false;
        _parsedDoc = doc;
        _pages = pages;
        _totalPages = totalPages;
        _currentPage = 1;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to parse Word document content: $e';
      });
    }
  }

  /// Partitions parsed document blocks by explicit or detected page breaks.
  List<List<DocxBlock>> _partitionBlocksIntoPages(List<DocxBlock> blocks) {
    final List<List<DocxBlock>> pages = [];
    List<DocxBlock> currentPage = [];

    for (final block in blocks) {
      if (block is DocxPageBreak) {
        pages.add(currentPage);
        currentPage = [];
      } else {
        currentPage.add(block);
      }
    }
    pages.add(currentPage);
    return pages.isEmpty ? [[]] : pages;
  }

  void _goToPage(int pageNumber) {
    if (pageNumber < 1 || pageNumber > _totalPages) return;
    _isProgrammaticScroll = true;
    setState(() {
      _currentPage = pageNumber;
    });

    if (pageNumber - 1 < _pageKeys.length) {
      final targetContext = _pageKeys[pageNumber - 1].currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: 0.0,
        ).then((_) {
          Future.delayed(const Duration(milliseconds: 150), () {
            if (mounted) {
              _isProgrammaticScroll = false;
            }
          });
        });
      } else {
        _isProgrammaticScroll = false;
      }
    } else {
      _isProgrammaticScroll = false;
    }
  }

  void _toggleFullScreen() {
    setState(() {
      _isFullScreen = !_isFullScreen;
    });
    if (kIsWeb) {
      try {
        if (_isFullScreen) {
          if (html.document.fullscreenElement == null) {
            html.document.documentElement?.requestFullscreen();
          }
        } else {
          if (html.document.fullscreenElement != null) {
            html.document.exitFullscreen();
          }
        }
      } catch (_) {}
    }
  }

  void _changeZoom(double delta) {
    setState(() {
      _zoomScale = (_zoomScale + delta).clamp(0.5, 2.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final isMobile = mediaQuery.size.shortestSide < 600 || screenSize.width < 600;
    final isTablet = !isMobile && mediaQuery.size.shortestSide < 1024;
    final isPhoneLandscape = isMobile && mediaQuery.orientation == Orientation.landscape;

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
                  // Top Dialog Header Bar
                  _buildHeader(context, isMobile, isPhoneLandscape),

                  // Controls Toolbar Bar (Page Navigation & Zoom Controls)
                  if (!_isLoading && _errorMessage == null && !_isLegacyDoc && _parsedDoc != null)
                    _buildControlsToolbar(context, isMobile),

                  // Content Body
                  Expanded(
                    child: _buildBody(context, isMobile),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds the top header bar matching the PDF viewer's styling and metadata layout.
  Widget _buildHeader(BuildContext context, bool isMobile, bool isPhoneLandscape) {
    final fileName = DocumentTypeHelper.resolveFileName(
      url: _currentUrl,
      s3Key: widget.s3Key,
      title: widget.title,
      defaultName: _isLegacyDoc ? 'document.doc' : 'document.docx',
    );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isPhoneLandscape ? 14 : 18,
        vertical: isPhoneLandscape ? 8 : 12,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(bottom: BorderSide(color: Color(0xFF334155))),
      ),
      child: Row(
        children: [
          // Word document icon container
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFF2B579A),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(
              Icons.description_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),

          // Title & Format Badge
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    fileName,
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2B579A).withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: const Color(0xFF60A5FA),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    _isLegacyDoc ? 'DOC' : 'DOCX',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF93C5FD),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Fullscreen Toggle
          IconButton(
            icon: Icon(
              _isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
              color: Colors.white70,
              size: 22,
            ),
            tooltip: _isFullScreen ? 'Exit Full Screen' : 'Full Screen',
            onPressed: _toggleFullScreen,
          ),

          // Close Button
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 22),
            tooltip: 'Close',
            onPressed: _closeModal,
          ),
        ],
      ),
    );
  }

  /// Builds the document controls toolbar matching the PDF viewer's toolbar (#toolbar).
  Widget _buildControlsToolbar(BuildContext context, bool isMobile) {
    return Container(
      height: 44,
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 12),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(bottom: BorderSide(color: Color(0xFF334155))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // --- Page Navigation Group ---
            _buildToolbarButton(
              icon: Icons.chevron_left_rounded,
              tooltip: 'Previous Page',
              onPressed: _currentPage > 1 ? () => _goToPage(_currentPage - 1) : null,
            ),
            const SizedBox(width: 6),

            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Page ',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFFCBD5E1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Container(
                  width: 38,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    border: Border.all(color: const Color(0xFF475569)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '$_currentPage',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: const Color(0xFFF8FAFC),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  ' of $_totalPages',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFFCBD5E1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),

            _buildToolbarButton(
              icon: Icons.chevron_right_rounded,
              tooltip: 'Next Page',
              onPressed: _currentPage < _totalPages ? () => _goToPage(_currentPage + 1) : null,
            ),

            const SizedBox(width: 14),
            Container(width: 1, height: 20, color: const Color(0xFF334155)),
            const SizedBox(width: 14),

            // --- Zoom Controls Group ---
            _buildToolbarButton(
              icon: Icons.remove_rounded,
              tooltip: 'Zoom Out',
              onPressed: _zoomScale > 0.5 ? () => _changeZoom(-0.1) : null,
            ),
            const SizedBox(width: 4),

            InkWell(
              onTap: () => setState(() => _zoomScale = 1.0),
              borderRadius: BorderRadius.circular(4),
              child: Container(
                constraints: const BoxConstraints(minWidth: 46),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                alignment: Alignment.center,
                child: Text(
                  '${(_zoomScale * 100).round()}%',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),

            _buildToolbarButton(
              icon: Icons.add_rounded,
              tooltip: 'Zoom In',
              onPressed: _zoomScale < 1.95 ? () => _changeZoom(0.1) : null,
            ),
            const SizedBox(width: 8),

            _buildTextToolbarButton(
              label: 'Fit Width',
              tooltip: 'Fit Width',
              onPressed: () => setState(() => _zoomScale = 1.0),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbarButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    final isEnabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 28,
          width: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF334155),
            border: Border.all(color: const Color(0xFF475569)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            icon,
            size: 16,
            color: isEnabled ? const Color(0xFFF8FAFC) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  Widget _buildTextToolbarButton({
    required String label,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF334155),
            border: Border.all(color: const Color(0xFF475569)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFFF8FAFC),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds the main document container with dark #0B1120 background and paper sheets.
  Widget _buildBody(BuildContext context, bool isMobile) {
    if (_isLoading) {
      return Center(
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
      );
    }

    if (_errorMessage != null) {
      return Center(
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
                _errorMessage!,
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
                onPressed: _loadDocument,
              ),
            ],
          ),
        ),
      );
    }

    if (_isLegacyDoc) {
      return _buildLegacyDocView();
    }

    if (_parsedDoc == null || _parsedDoc!.blocks.isEmpty) {
      return Center(
        child: Text(
          'Document is empty.',
          style: GoogleFonts.inter(
            fontSize: 14,
            color: Colors.white60,
          ),
        ),
      );
    }

    // Canvas Container (#0B1120) with Paper Sheets
    return Container(
      color: const Color(0xFF0B1120),
      child: Scrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 8 : 16,
            vertical: 16,
          ),
          child: Center(
            child: Column(
              children: List.generate(_pages.length, (pageIndex) {
                return _buildPageCard(pageIndex, isMobile);
              }),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds an individual paper-sheet card for a document page.
  Widget _buildPageCard(int pageIndex, bool isMobile) {
    final pageBlocks = _pages[pageIndex];

    return Container(
      key: _pageKeys[pageIndex],
      margin: EdgeInsets.only(
        bottom: pageIndex < _pages.length - 1 ? 16.0 : 0.0,
      ),
      constraints: BoxConstraints(
        maxWidth: 820 * _zoomScale,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: EdgeInsets.all(isMobile ? 20 * _zoomScale : 48 * _zoomScale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: pageBlocks.map((block) => _renderBlock(block)).toList(),
      ),
    );
  }

  /// Builds a limitation notice for legacy Word 97-2003 (.doc) binary files.
  Widget _buildLegacyDocView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF334155)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF2B579A).withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.article_outlined,
                  color: Color(0xFF60A5FA),
                  size: 40,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Legacy Word Document (.doc)',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'This document is stored in the legacy Microsoft Word 97-2003 binary format (.doc).\n\n'
                'In-app protected document preview is supported for modern Word (.docx) files and PDF notes. '
                'Please contact your instructor or administrator for an updated modern format (.docx).',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: Colors.white70,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Renders a single [DocxBlock] (paragraph or table).
  Widget _renderBlock(DocxBlock block) {
    if (block is DocxParagraph) {
      return _renderParagraph(block);
    } else if (block is DocxTable) {
      return _renderTable(block);
    }
    return const SizedBox.shrink();
  }

  /// Renders a paragraph with headings, lists, rich text runs, and embedded images.
  Widget _renderParagraph(DocxParagraph p) {
    // If the paragraph contains embedded images, render them
    final hasImages = p.runs.any((r) => r.hasImage);
    if (hasImages) {
      return Padding(
        padding: EdgeInsets.only(
          top: p.spaceBefore * _zoomScale,
          bottom: p.spaceAfter * _zoomScale,
        ),
        child: Column(
          crossAxisAlignment: _resolveCrossAlignment(p.alignment),
          children: [
            for (final run in p.runs)
              if (run.hasImage)
                _renderImageRun(run)
              else if (run.text.isNotEmpty)
                _buildRichText([run], p.alignment, p.headingLevel),
          ],
        ),
      );
    }

    // If it's a list item, add bullet prefix
    if (p.isListItem) {
      final indent = (p.listLevel * 18.0 + 8.0) * _zoomScale;
      return Padding(
        padding: EdgeInsets.only(
          left: indent,
          top: p.spaceBefore * _zoomScale,
          bottom: p.spaceAfter * _zoomScale,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(right: 8.0 * _zoomScale, top: 2.0 * _zoomScale),
              child: Text(
                '•',
                style: GoogleFonts.inter(
                  fontSize: 14 * _zoomScale,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF2B579A),
                ),
              ),
            ),
            Expanded(
              child: _buildRichText(p.runs, p.alignment, p.headingLevel),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        top: p.spaceBefore * _zoomScale,
        bottom: p.spaceAfter * _zoomScale,
      ),
      child: _buildRichText(p.runs, p.alignment, p.headingLevel),
    );
  }

  /// Builds non-selectable rich text from runs and heading level.
  Widget _buildRichText(
    List<DocxRun> runs,
    TextAlign alignment,
    DocxHeadingLevel headingLevel,
  ) {
    final defaultStyle = _getHeadingStyle(headingLevel);

    final textSpans = runs.map((run) {
      TextStyle runStyle = defaultStyle;

      if (run.fontSize != null) {
        runStyle = runStyle.copyWith(fontSize: run.fontSize! * _zoomScale);
      }
      if (run.bold) {
        runStyle = runStyle.copyWith(fontWeight: FontWeight.bold);
      }
      if (run.italic) {
        runStyle = runStyle.copyWith(fontStyle: FontStyle.italic);
      }
      if (run.underline || run.strike) {
        final decorations = <TextDecoration>[];
        if (run.underline) decorations.add(TextDecoration.underline);
        if (run.strike) decorations.add(TextDecoration.lineThrough);
        runStyle = runStyle.copyWith(
          decoration: TextDecoration.combine(decorations),
        );
      }
      if (run.color != null) {
        runStyle = runStyle.copyWith(color: run.color);
      }
      if (run.highlight != null) {
        runStyle = runStyle.copyWith(backgroundColor: run.highlight);
      }

      return TextSpan(
        text: run.text,
        style: runStyle,
      );
    }).toList();

    return Text.rich(
      TextSpan(children: textSpans),
      textAlign: alignment,
    );
  }

  /// Returns base typography corresponding to heading levels.
  TextStyle _getHeadingStyle(DocxHeadingLevel level) {
    switch (level) {
      case DocxHeadingLevel.title:
        return GoogleFonts.inter(
          fontSize: 24 * _zoomScale,
          fontWeight: FontWeight.w800,
          color: const Color(0xFF0F172A),
          height: 1.3,
        );
      case DocxHeadingLevel.subtitle:
        return GoogleFonts.inter(
          fontSize: 18 * _zoomScale,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF475569),
          height: 1.35,
        );
      case DocxHeadingLevel.h1:
        return GoogleFonts.inter(
          fontSize: 20 * _zoomScale,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF1E3A8A),
          height: 1.35,
        );
      case DocxHeadingLevel.h2:
        return GoogleFonts.inter(
          fontSize: 16 * _zoomScale,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF1E40AF),
          height: 1.4,
        );
      case DocxHeadingLevel.h3:
        return GoogleFonts.inter(
          fontSize: 14.5 * _zoomScale,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF1E293B),
          height: 1.45,
        );
      case DocxHeadingLevel.h4:
      case DocxHeadingLevel.h5:
      case DocxHeadingLevel.h6:
        return GoogleFonts.inter(
          fontSize: 13.5 * _zoomScale,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF334155),
          height: 1.45,
        );
      case DocxHeadingLevel.none:
        return GoogleFonts.inter(
          fontSize: 13 * _zoomScale,
          fontWeight: FontWeight.w400,
          color: const Color(0xFF1E293B),
          height: 1.55,
        );
    }
  }

  CrossAxisAlignment _resolveCrossAlignment(TextAlign align) {
    switch (align) {
      case TextAlign.center:
        return CrossAxisAlignment.center;
      case TextAlign.right:
        return CrossAxisAlignment.end;
      default:
        return CrossAxisAlignment.start;
    }
  }

  /// Renders an embedded image run.
  Widget _renderImageRun(DocxRun run) {
    if (_parsedDoc == null || run.imageId == null) {
      return const SizedBox.shrink();
    }
    final imageBytes = _parsedDoc!.images[run.imageId!];
    if (imageBytes == null || imageBytes.isEmpty) {
      return const SizedBox.shrink();
    }

    final double? w = run.imageWidth != null ? run.imageWidth! * _zoomScale : null;
    final double? h = run.imageHeight != null ? run.imageHeight! * _zoomScale : null;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8 * _zoomScale),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Image.memory(
          imageBytes,
          width: w,
          height: h,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_rounded, size: 16, color: Colors.grey),
                SizedBox(width: 6),
                Text('Image could not be rendered', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Renders a DOCX table with borders, padding, header styles, and cell backgrounds.
  Widget _renderTable(DocxTable table) {
    if (table.rows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 12 * _zoomScale),
      child: Table(
        border: table.hasBorders
            ? TableBorder.all(
                color: table.borderColor,
                width: 1.0,
              )
            : null,
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: table.rows.map((row) {
          return TableRow(
            decoration: BoxDecoration(
              color: row.isHeader
                  ? const Color(0xFFF1F5F9)
                  : null,
            ),
            children: row.cells.map((cell) {
              return Container(
                color: cell.backgroundColor,
                padding: EdgeInsets.all(8 * _zoomScale),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: cell.paragraphs.map((p) => _renderParagraph(p)).toList(),
                ),
              );
            }).toList(),
          );
        }).toList(),
      ),
    );
  }
}
