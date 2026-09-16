import '../core/constants/api_constants.dart';

class DocumentViewerUtils {
  /// Converts a media path or relative upload path into an absolute HTTPS cloud URL.
  ///
  /// Handles:
  ///  - Accidental markdown link syntax `[text](url)` -> inner URL is extracted.
  ///  - Cloudinary URLs embedded in `/uploads/...` paths -> extracted and sanitized.
  ///  - Protocol-relative URLs (`//res.cloudinary.com/...`) -> upgraded to `https://...`.
  ///  - Insecure HTTP URLs (`http://...`) -> upgraded to `https://...` to prevent mixed-content blocks.
  ///  - Cloudinary URLs without scheme (`res.cloudinary.com/...`) -> prepended with `https://`.
  ///  - Already-absolute URLs (http/https/blob/data) -> validated and returned.
  ///  - Relative `/uploads/...` paths -> resolved against the absolute backend origin.
  static String resolveUrl(String path) {
    String p = path.trim();
    if (p.isEmpty) return '';

    // 1. Strip accidental markdown link wrapper: [label](url) -> url
    final mdMatch = RegExp(r'^\[.*?\]\((.+?)\)$').firstMatch(p);
    if (mdMatch != null) {
      p = mdMatch.group(1)!.trim();
    }

    // 2. Extract embedded Cloudinary URL if accidentally prepended with /uploads/ or similar
    if (p.contains('cloudinary.com')) {
      final cloudMatch = RegExp(r'(https?:\/\/[^\s\)]*cloudinary\.com[^\s\)]*)').firstMatch(p);
      if (cloudMatch != null) {
        p = cloudMatch.group(1)!;
      } else if (p.contains('res.cloudinary.com')) {
        final idx = p.indexOf('res.cloudinary.com');
        p = 'https://${p.substring(idx)}';
      }
    }

    // 3. Protocol-relative URLs: //res.cloudinary.com/... -> https://res.cloudinary.com/...
    if (p.startsWith('//')) {
      p = 'https:$p';
    }

    // 4. Force secure HTTPS for all cloud assets and HTTP URLs to prevent browser mixed-content blocks
    if (p.startsWith('http://')) {
      p = 'https://${p.substring('http://'.length)}';
    }

    // 5. If already an absolute URL (https, data, blob), return validated
    if (p.startsWith('https://') || p.startsWith('data:') || p.startsWith('blob:')) {
      return p;
    }

    // 6. Resolve relative paths against backend origin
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

  /// Validates whether the given URL is an absolute HTTPS cloud URL.
  static bool isAbsoluteCloudUrl(String url) {
    final resolved = resolveUrl(url);
    return resolved.startsWith('https://');
  }

  /// Checks whether the resolved URL is hosted on Cloudinary.
  static bool isCloudinaryUrl(String url) {
    final resolved = resolveUrl(url);
    return resolved.contains('cloudinary.com');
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
