import '../core/constants/api_constants.dart';

class DocumentViewerUtils {
  /// Converts a backend-relative media path into an absolute URL.
  ///
  /// Handles:
  ///  - Already-absolute URLs (http/https/blob/data) -> returned as-is.
  ///  - Accidental markdown link syntax `[text](url)` -> inner URL is extracted.
  ///  - Relative paths with or without a leading slash or `uploads/` prefix.
  static String resolveUrl(String path) {
    String p = path.trim();
    if (p.isEmpty) return '';

    // Strip accidental markdown link wrapper: [label](url) -> url
    final mdMatch = RegExp(r'^\[.*?\]\((.+?)\)$').firstMatch(p);
    if (mdMatch != null) {
      p = mdMatch.group(1)!.trim();
    }

    // Protocol-relative URLs: //res.cloudinary.com/... -> https://res.cloudinary.com/...
    if (p.startsWith('//')) {
      p = 'https:$p';
    }

    // Force secure HTTPS for Cloudinary assets to avoid browser mixed-content blocks
    if (p.startsWith('http://res.cloudinary.com/')) {
      p = 'https://${p.substring('http://'.length)}';
    }

    if (p.startsWith('http://') ||
        p.startsWith('https://') ||
        p.startsWith('data:') ||
        p.startsWith('blob:')) {
      return p;
    }

    String origin = 'https://homeopathybackend-1.onrender.com';
    try {
      final baseUri = Uri.parse(ApiConstants.baseUrl);
      if (baseUri.scheme.isNotEmpty && baseUri.authority.isNotEmpty) {
        origin = '${baseUri.scheme}://${baseUri.authority}';
      }
    } catch (_) {}

    final relativePath = p.startsWith('/')
        ? p
        : p.startsWith('uploads/')
            ? '/$p'
            : '/uploads/$p';
    return '$origin$relativePath';
  }

  /// Resolves a raw path to an absolute URL and percent-encodes safely.
  static String normalizeAndResolveUrl(String path) {
    final resolved = resolveUrl(path);
    if (resolved.isEmpty) return '';
    try {
      final uri = Uri.parse(resolved);
      return uri.toString();
    } catch (_) {
      return resolved;
    }
  }
}
