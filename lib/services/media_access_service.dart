import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';

class MediaAccessService {
  MediaAccessService({http.Client? client, AuthService? authService})
      : _client = client ?? http.Client(),
        _authService = authService ?? AuthService();

  final http.Client _client;
  final AuthService _authService;

  /// Resolves private S3 media through the backend; other supported media stays
  /// on its existing direct URL path.
  Future<String> resolveVideoUrl(
    String mediaReference, {
    String? storageProvider,
    String? s3Key,
    String? courseId,
  }) => resolveMediaUrl(
        mediaReference,
        storageProvider: storageProvider,
        s3Key: s3Key,
        courseId: courseId,
      );

  Future<String> resolveMediaUrl(
    String mediaReference, {
    String? storageProvider,
    String? s3Key,
    String? courseId,
  }) async {
    final reference = mediaReference.trim();
    final key = _resolveS3Key(
      reference,
      storageProvider: storageProvider,
      s3Key: s3Key,
    );
    if (key == null) {
      final cleanRef = reference.split('?').first.toLowerCase();
      final isVideoFile = cleanRef.endsWith('.mp4') ||
          cleanRef.endsWith('.webm') ||
          cleanRef.endsWith('.mov') ||
          cleanRef.endsWith('.m4v') ||
          cleanRef.endsWith('.m3u8') ||
          cleanRef.endsWith('.ts');
      final isCloudinary = reference.contains('cloudinary.com');
      if (!isVideoFile && !isCloudinary && reference.contains('/uploads/')) {
        final token = await _authService.getToken();
        final queryParams = <String, String>{
          's3Key': reference,
          if (courseId != null && courseId.trim().isNotEmpty)
            'courseId': courseId.trim(),
        };
        final response = await _client.get(
          Uri.parse(ApiConstants.mediaAccessUrl)
              .replace(queryParameters: queryParams),
          headers: {
            if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
        );
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic> &&
              decoded['success'] == true &&
              decoded['url'] != null) {
            final resolvedUrl = decoded['url'].toString().trim();
            if (!resolvedUrl.contains('/uploads/')) {
              return resolvedUrl;
            }
          }
        } else if (response.statusCode == 403) {
          throw Exception('You do not have access to this course media.');
        }
        throw Exception('This legacy document is no longer available on the server.');
      }
      return DocumentViewerUtils.resolveUrl(reference);
    }

    final token = await _authService.getToken();
    final queryParams = <String, String>{
      's3Key': key,
      if (courseId != null && courseId.trim().isNotEmpty)
        'courseId': courseId.trim(),
    };
    final response = await _client.get(
      Uri.parse(ApiConstants.mediaAccessUrl)
          .replace(queryParameters: queryParams),
      headers: {
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
    );
    if (response.statusCode != 200) {
      switch (response.statusCode) {
        case 401:
          throw Exception('Your session expired. Please log in again.');
        case 403:
          throw Exception('You do not have access to this course media.');
        case 404:
          throw Exception('This media is not attached to an available course.');
        default:
          throw Exception('Media access request failed (${response.statusCode}).');
      }
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['success'] != true) {
      throw Exception('The server could not authorize this media.');
    }
    final signedUrl = (decoded['url'] ?? '').toString().trim();
    final signedUri = Uri.tryParse(signedUrl);
    final query = signedUri?.queryParameters ?? const <String, String>{};
    if (signedUri == null ||
        signedUri.scheme != 'https' ||
        !_isS3Host(signedUri.host) ||
        !query.containsKey('X-Amz-Signature') ||
        !query.containsKey('X-Amz-Expires')) {
      throw Exception('The server returned an invalid signed media URL.');
    }
    return signedUrl;
  }

  static const _s3MediaPrefixes = <String>[
    'videos/',
    'images/',
    'pdfs/',
    'documents/',
    'attachments/',
    'live_records/',
    'reviews/',
    'unani_ranks/',
    'grand_mock_questions/',
  ];

  static bool _isS3Host(String host) {
    final lower = host.toLowerCase();
    return lower.endsWith('.amazonaws.com') &&
        (lower.contains('.s3.') || lower.startsWith('s3.') || lower.contains('s3-'));
  }

  static bool _looksLikeS3Key(String value) {
    final clean = _cleanKey(value);
    return _s3MediaPrefixes.any(clean.startsWith) &&
        !clean.contains('..') &&
        !clean.contains('//') &&
        !clean.contains('\\') &&
        !RegExp(r'[\r\n]').hasMatch(clean);
  }

  static String? _resolveS3Key(
    String reference, {
    String? storageProvider,
    String? s3Key,
  }) {
    final explicitKey = s3Key?.trim();
    final provider = storageProvider?.trim().toLowerCase();
    if (explicitKey != null && explicitKey.isNotEmpty) {
      return _cleanKey(explicitKey);
    }

    final trimmedRef = reference.trim();
    if (trimmedRef.isEmpty) return null;

    final uri = Uri.tryParse(trimmedRef);
    final isS3Uri = uri?.scheme == 's3';
    final isS3Host = uri != null && _isS3Host(uri.host);
    if (isS3Uri || isS3Host) {
      final segments = uri!.pathSegments;
      final prefixIndex = segments.indexWhere(
        (segment) => _s3MediaPrefixes.any(
          (prefix) => prefix.startsWith('$segment/'),
        ),
      );
      if (prefixIndex >= 0 && prefixIndex < segments.length) {
        return _cleanKey(segments.skip(prefixIndex).join('/'));
      }
      return _cleanKey(
        Uri.decodeComponent(uri.path.replaceFirst(RegExp(r'^/'), '')),
      );
    }

    if (_looksLikeS3Key(trimmedRef)) {
      return _cleanKey(trimmedRef);
    }

    if (provider == 's3' && trimmedRef.isNotEmpty) {
      return _cleanKey(trimmedRef);
    }
    return null;
  }

  static String _cleanKey(String key) => key.replaceFirst(RegExp(r'^/+'), '');
}
