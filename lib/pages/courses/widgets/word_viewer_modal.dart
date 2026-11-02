import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:universal_html/html.dart' as html;
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/document_type_helper.dart';
import '../../../core/utils/download_helper.dart';
import '../../../models/docx_document_model.dart';
import '../../../services/docx_parser_service.dart';
import '../../../services/media_access_service.dart';
import '../../../services/s3_document_fetcher.dart';

/// In-app Microsoft Word (.docx and .doc) preview viewer dialog.
///
/// Renders structured Word documents inside the Student Portal with paragraphs,
/// headings, tables, formatted text, embedded images, zoom controls, and scrolling.
///
/// Keeps download as an independent action and never performs automatic browser
/// redirects or passes Word bytes to PDF viewers.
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
  Uint8List? _documentBytes;
  DocxDocument? _parsedDoc;
  double _zoomScale = 1.0;
  bool _isFullScreen = false;
  late String _currentUrl;
  bool _hasRefreshed = false;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.fileUrl;
    if (widget.initialBytes != null && widget.initialBytes!.isNotEmpty) {
      _loadFromBytes(widget.initialBytes!);
    } else {
      _loadDocument();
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

      // 2. Fetch document binary bytes directly without custom header injection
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

      _documentBytes = bytes;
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
    _documentBytes = bytes;

    // Detect format from magic bytes and metadata
    final format = DocumentTypeHelper.detectFormat(
      url: _currentUrl,
      s3Key: widget.s3Key,
      title: widget.title,
      headerBytes: bytes.take(16).toList(),
    );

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
      setState(() {
        _isLoading = false;
        _parsedDoc = doc;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to parse Word document content: $e';
      });
    }
  }

  /// Triggers an independent file download of the raw document bytes.
  void _handleDownload() {
    final fileName = DocumentTypeHelper.resolveFileName(
      url: _currentUrl,
      s3Key: widget.s3Key,
      title: widget.title,
      defaultName: _isLegacyDoc ? 'document.doc' : 'document.docx',
    );

    if (_documentBytes != null && _documentBytes!.isNotEmpty) {
      final mimeType = _isLegacyDoc
          ? 'application/msword'
          : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      FileDownloadHelper.downloadBytes(
        _documentBytes!,
        fileName,
        mimeType: mimeType,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Downloading $fileName...'),
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      FileDownloadHelper.downloadFromUrl(
        context,
        _currentUrl,
        fileName: fileName,
        s3Key: widget.s3Key,
        storageProvider: widget.storageProvider,
        courseId: widget.courseId,
      );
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

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final isMobile = screenSize.width <= 768;

    final dialogWidth = _isFullScreen ? screenSize.width : screenSize.width * 0.92;
    final dialogHeight = _isFullScreen ? screenSize.height : screenSize.height * 0.92;

    return Dialog(
      insetPadding: _isFullScreen
          ? EdgeInsets.zero
          : EdgeInsets.symmetric(
              horizontal: isMobile ? 8 : 24,
              vertical: isMobile ? 12 : 24,
            ),
      backgroundColor: Colors.transparent,
      child: Container(
        width: dialogWidth,
        height: dialogHeight,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9), // Slate 100 backdrop
          borderRadius: _isFullScreen ? BorderRadius.zero : BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header Toolbar
            _buildHeader(context, isMobile),

            // Content Area
            Expanded(
              child: _buildBody(context, isMobile),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the top header toolbar with document metadata, zoom, and action buttons.
  Widget _buildHeader(BuildContext context, bool isMobile) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 18,
        vertical: 10,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B), // Dark Slate
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(12),
        ),
      ),
      child: Row(
        children: [
          // Word document icon
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF2B579A), // Word Blue
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(
              Icons.description_rounded,
              color: Colors.white,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),

          // Title & Format Badge
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    widget.title.isNotEmpty ? widget.title : 'Word Document',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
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

          // Zoom Controls (if not legacy and has parsed doc)
          if (!_isLegacyDoc && _parsedDoc != null && !isMobile) ...[
            IconButton(
              icon: const Icon(Icons.remove_rounded, color: Colors.white70, size: 18),
              tooltip: 'Zoom Out',
              onPressed: _zoomScale > 0.6
                  ? () => setState(() => _zoomScale = (_zoomScale - 0.1).clamp(0.5, 2.0))
                  : null,
            ),
            InkWell(
              onTap: () => setState(() => _zoomScale = 1.0),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  '${(_zoomScale * 100).round()}%',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add_rounded, color: Colors.white70, size: 18),
              tooltip: 'Zoom In',
              onPressed: _zoomScale < 1.9
                  ? () => setState(() => _zoomScale = (_zoomScale + 0.1).clamp(0.5, 2.0))
                  : null,
            ),
            IconButton(
              icon: const Icon(Icons.fit_screen_rounded, color: Colors.white70, size: 18),
              tooltip: 'Fit Width',
              onPressed: () => setState(() => _zoomScale = 1.0),
            ),
            const SizedBox(width: 8),
            Container(width: 1, height: 20, color: Colors.white24),
            const SizedBox(width: 8),
          ],

          // Independent Download Button
          IconButton(
            icon: const Icon(Icons.download_rounded, color: Colors.white, size: 19),
            tooltip: 'Download File',
            onPressed: _handleDownload,
          ),

          // Fullscreen Toggle
          if (!isMobile)
            IconButton(
              icon: Icon(
                _isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                color: Colors.white70,
                size: 20,
              ),
              tooltip: _isFullScreen ? 'Exit Fullscreen' : 'Fullscreen',
              onPressed: _toggleFullScreen,
            ),

          // Close Button
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  /// Builds the main document container.
  Widget _buildBody(BuildContext context, bool isMobile) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2B579A)),
            ),
            const SizedBox(height: 16),
            Text(
              'Loading Word document...',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 480),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.redAccent,
                size: 40,
              ),
              const SizedBox(height: 12),
              Text(
                'Unable to display Word document',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _loadDocument,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Retry'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _handleDownload,
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: const Text('Download File'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2B579A),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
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
            color: AppColors.textMuted,
          ),
        ),
      );
    }

    // Scrollable Word Page View
    return Scrollbar(
      thumbVisibility: true,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 8 : 24,
          vertical: 20,
        ),
        child: Center(
          child: Container(
            constraints: BoxConstraints(
              maxWidth: 820 * _zoomScale,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: EdgeInsets.all(isMobile ? 20 : 48 * _zoomScale),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _parsedDoc!.blocks.map((block) {
                return _renderBlock(block);
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds a limitation notice for legacy Word 97-2003 (.doc) binary files.
  Widget _buildLegacyDocView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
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
                  color: const Color(0xFFEFF6FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.article_outlined,
                  color: Color(0xFF2B579A),
                  size: 40,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Legacy Word Document (.doc)',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'This document is stored in the legacy Microsoft Word 97-2003 binary format (.doc).\n\n'
                'In-app interactive document preview is supported for modern Word (.docx) files and PDF notes. '
                'You can download this file to view it directly in Microsoft Word or compatible software.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _handleDownload,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Download .doc Document'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2B579A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Renders a single [DocxBlock] (paragraph, table, or page break).
  Widget _renderBlock(DocxBlock block) {
    if (block is DocxParagraph) {
      return _renderParagraph(block);
    } else if (block is DocxTable) {
      return _renderTable(block);
    } else if (block is DocxPageBreak) {
      return _renderPageBreak(block);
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

    // If it's a list item, add bullet/number prefix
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

  /// Builds a [RichText] widget from a list of runs and heading level.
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

    return SelectableText.rich(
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
          color: const Color(0xFF1E3A8A), // Navy Heading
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

  /// Renders a visible page break indicator.
  Widget _renderPageBreak(DocxPageBreak pageBreak) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 20 * _zoomScale),
      child: Row(
        children: [
          const Expanded(child: Divider(color: Color(0xFFCBD5E1), thickness: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Text(
                pageBreak.pageIndex != null
                    ? 'Page Break • Page ${pageBreak.pageIndex}'
                    : 'Page Break',
                style: GoogleFonts.inter(
                  fontSize: 11 * _zoomScale,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          const Expanded(child: Divider(color: Color(0xFFCBD5E1), thickness: 1)),
        ],
      ),
    );
  }
}

