import 'package:flutter/foundation.dart';
import 'package:universal_html/html.dart' as html;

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
}
