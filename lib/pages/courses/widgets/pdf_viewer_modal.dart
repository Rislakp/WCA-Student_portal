// ignore_for_file: undefined_prefixed_name, avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:universal_html/html.dart' as html;
import 'package:url_launcher/url_launcher.dart';
import 'package:student_frontend/core/theme/app_colors.dart';

/// In-app PDF viewer that renders a PDF document inside a Flutter [Dialog]
/// using an HTML `<iframe>` pointed at the Google Docs Viewer embed endpoint.
///
/// This approach avoids opening the S3 URL directly in a new browser tab
/// (which would trigger Chrome's native PDF viewer with its Download toolbar).
///
/// Google Docs Viewer (`https://docs.google.com/viewer?url=...&embedded=true`)
/// renders the PDF in an iframe without exposing a browser-level download button.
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
  late final String _viewerUrl;
  late final String _iframeId;
  bool _frameRegistered = false;

  @override
  void initState() {
    super.initState();

    // Build the Google Docs Viewer embed URL so the PDF renders inside the
    // iframe without Chrome's native PDF viewer toolbar.
    final encoded = Uri.encodeComponent(widget.pdfUrl);
    _viewerUrl =
        'https://docs.google.com/viewer?url=$encoded&embedded=true';

    // Unique identifier for the HtmlElementView factory so multiple modals
    // opened in the same session each get their own iframe.
    _iframeId =
        'pdf-viewer-${widget.pdfUrl.hashCode}-${DateTime.now().microsecondsSinceEpoch}';

    // Register the iframe factory once per unique ID.
    ui_web.platformViewRegistry.registerViewFactory(
      _iframeId,
      (int viewId) {
        final iframe = html.IFrameElement()
          ..src = _viewerUrl
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..setAttribute('allowfullscreen', 'true');
        return iframe;
      },
    );
    _frameRegistered = true;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 780),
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
                  // Open-in-new-tab (no download button intentionally)
                  IconButton(
                    icon: const Icon(Icons.open_in_new_rounded,
                        color: Colors.white70, size: 20),
                    tooltip: 'Open in Browser',
                    onPressed: () {
                      if (widget.pdfUrl.isNotEmpty) {
                        launchUrl(
                          Uri.parse(widget.pdfUrl),
                          mode: LaunchMode.externalApplication,
                          webOnlyWindowName: '_blank',
                        );
                      }
                    },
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
                          // Google Docs Viewer fetches and renders the PDF.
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
                                  'Loading document...',
                                  style: GoogleFonts.inter(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // The iframe sits on top and covers the shimmer.
                          HtmlElementView(viewType: _iframeId),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
