import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import '../../pages/courses/widgets/pdf_viewer_modal.dart';
import '../../services/media_access_service.dart';

/// Utility helper for cross-platform and web-compatible binary file downloading.
class FileDownloadHelper {
  /// Triggers a browser file download using universal_html blob anchoring.
  /// 
  /// Creates a blob object URL from the provided [bytes], attaches a hidden `<a>` anchor
  /// element with the `download` attribute set to [fileName], clicks it programmatically,
  /// and revokes the blob URL object afterwards.
  static void downloadBytes(
    List<int> bytes,
    String fileName, {
    String mimeType = 'application/pdf',
  }) {
    try {
      final blob = html.Blob([bytes], mimeType);
      final url = html.Url.createObjectUrlFromBlob(blob);
      final anchor = html.AnchorElement(href: url)
        ..setAttribute('download', fileName)
        ..style.display = 'none';

      html.document.body?.children.add(anchor);
      anchor.click();
      anchor.remove();
      html.Url.revokeObjectUrl(url);
      debugPrint('FileDownloadHelper: Triggered download for $fileName (${bytes.length} bytes)');
    } catch (e) {
      debugPrint('FileDownloadHelper error triggering download: $e');
      rethrow;
    }
  }

  /// Downloads a file directly from a raw or relative URL (resolving Cloudinary / backend URLs).
  static Future<void> downloadFromUrl(
    BuildContext context,
    String rawUrl, {
    String? fileName,
    String? s3Key,
    String? storageProvider,
    String? courseId,
  }) async {
    String resolvedUrl = '';
    try {
      resolvedUrl = await MediaAccessService().resolveMediaUrl(
        rawUrl,
        s3Key: s3Key,
        storageProvider: storageProvider,
        courseId: courseId,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to download: ${e.toString().replaceFirst("Exception: ", "")}'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    if (!context.mounted) return;
    if (resolvedUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to download: invalid or empty file URL'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final effectiveName = fileName ??
        (resolvedUrl.contains('/')
            ? resolvedUrl.split('/').last.split('?').first
            : 'document.pdf');

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Starting download for $effectiveName...'),
        duration: const Duration(seconds: 2),
      ),
    );

    if (kIsWeb) {
      try {
        final response = await http.get(Uri.parse(resolvedUrl));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          final isPdf = effectiveName.toLowerCase().endsWith('.pdf');
          downloadBytes(
            response.bodyBytes,
            effectiveName,
            mimeType: isPdf ? 'application/pdf' : 'application/octet-stream',
          );
          return;
        }
      } catch (e) {
        debugPrint('Direct byte download failed, falling back to anchor click: $e');
      }

      try {
        final anchor = html.AnchorElement(href: resolvedUrl)
          ..setAttribute('download', effectiveName)
          ..setAttribute('target', '_blank')
          ..style.display = 'none';
        html.document.body?.children.add(anchor);
        anchor.click();
        anchor.remove();
        return;
      } catch (e) {
        debugPrint('Anchor fallback failed: $e');
      }
    }

    // Native platform or ultimate fallback
    final uri = Uri.parse(resolvedUrl);
    try {
      await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open file: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  /// Opens a PDF document in an in-app viewer dialog so the student sees the
  /// PDF inside the Student Portal rather than in Chrome's native PDF tab
  /// (which would expose a browser-level Download button).
  ///
  /// The viewer uses [PdfViewerModal] which embeds the document via an iframe
  /// pointing at Google Docs Viewer (`embedded=true`). Page navigation, zoom,
  /// and scrolling all work normally. The Download toolbar action is not
  /// present in this embedded viewer.
  static Future<void> previewDocument(
    BuildContext context,
    String rawUrl, {
    String? title,
    String? s3Key,
    String? storageProvider,
    String? courseId,
    Future<String> Function()? refreshPdfUrl,
    int? initialPage,
  }) async {
    String resolvedUrl = '';
    if (MediaAccessService.isSignedUrlActive(rawUrl)) {
      resolvedUrl = rawUrl;
    } else {
      try {
        resolvedUrl = await MediaAccessService().resolveMediaUrl(
          rawUrl,
          s3Key: s3Key,
          storageProvider: storageProvider,
          courseId: courseId,
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to preview: ${e.toString().replaceFirst("Exception: ", "")}'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
    }
    if (!context.mounted) return;
    if (resolvedUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to preview: invalid or empty file URL'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final effectiveRefresher = refreshPdfUrl ??
        () => MediaAccessService().resolveMediaUrl(
              rawUrl,
              s3Key: s3Key,
              storageProvider: storageProvider,
              courseId: courseId,
              forceRefresh: true,
            );

    await PdfViewerModal.show(
      context,
      pdfUrl: resolvedUrl,
      title: title ?? 'Document',
      refreshPdfUrl: effectiveRefresher,
      initialPage: initialPage,
    );
  }
}
