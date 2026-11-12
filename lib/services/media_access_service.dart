import 'dart:convert';
import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/authenticated_http_client.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'package:student_frontend/utils/video_request_logger.dart';

class _CachedMediaUrl {
  final String url;
  final DateTime expiresAt;
  _CachedMediaUrl(this.url, this.expiresAt);
}

class MediaAccessService {
  MediaAccessService({http.Client? client, AuthService? authService, bool? enableCache})
      : _client = client ?? AuthenticatedHttpClient.instance,
        _authService = authService ?? AuthService(),
        _isMockClient = (client != null) && (enableCache != true);

  final http.Client _client;
  final AuthService _authService;
  final bool _isMockClient;

  static final Map<String, _CachedMediaUrl> _cache = {};
  static final Map<String, Future<String>> _inFlightRequests = {};
  static final Map<String, Future<bool>> _inFlightCookieRefreshes = {};

  static void clearCache() {
    _cache.clear();
    _inFlightRequests.clear();
    _inFlightCookieRefreshes.clear();
  }

  /// Refreshes CloudFront signed cookies for the specified [videoId] or [s3Key].
  /// Returns true if the server returned HTTP 200 with success: true and fresh cookies were attached.
  Future<bool> refreshHlsCookies({
    required String videoId,
    String? s3Key,
    String? courseId,
  }) async {
    final cleanVideoId = videoId.trim();
    if (cleanVideoId.isEmpty) return false;

    final inFlight = _inFlightCookieRefreshes[cleanVideoId];
    if (inFlight != null) {
      return inFlight;
    }

    final future = _executeRefreshHlsCookies(
      videoId: cleanVideoId,
      s3Key: s3Key,
      courseId: courseId,
    );
    _inFlightCookieRefreshes[cleanVideoId] = future;
    try {
      return await future;
    } finally {
      _inFlightCookieRefreshes.remove(cleanVideoId);
    }
  }

  Future<bool> _executeRefreshHlsCookies({
    required String videoId,
    String? s3Key,
    String? courseId,
  }) async {
    try {
      final token = await _authService.getToken();
      final body = <String, dynamic>{
        'videoId': videoId,
        if (s3Key != null && s3Key.trim().isNotEmpty) 's3Key': s3Key.trim(),
        if (courseId != null && courseId.trim().isNotEmpty) 'courseId': courseId.trim(),
      };
      final response = await _client.post(
        Uri.parse(ApiConstants.mediaRefreshCookies),
        headers: {
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['success'] == true) {
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Invalidates cached media access URL for a specific video/document reference
  /// so that subsequent playback sessions request a fresh signed URL from the server.
  static void clearCacheForMedia(
    String mediaReference, {
    String? storageProvider,
    String? s3Key,
    String? courseId,
  }) {
    final key = _resolveS3Key(
      mediaReference,
      storageProvider: storageProvider,
      s3Key: s3Key,
    );
    if (key != null) {
      final cacheKey = '${key.toLowerCase()}::${(courseId ?? '').trim().toLowerCase()}';
      _cache.remove(cacheKey);
      _inFlightRequests.remove(cacheKey);
    }
    final refKey = '${mediaReference.trim().toLowerCase()}::${(courseId ?? '').trim().toLowerCase()}';
    _cache.remove(refKey);
    _inFlightRequests.remove(refKey);
  }

  /// Extracts the expiration DateTime for a signed S3 SigV4 URL or CloudFront Signed URL,
  /// or null if unparseable / unsigned.
  static DateTime? getSignedUrlExpiration(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    if (!_isKnownMediaHost(uri.host)) {
      return null;
    }
    final q = uri.queryParameters;

    // 1. CloudFront Canned Policy Signed URL (Key-Pair-Id, Signature, and Expires)
    if (q.containsKey('Key-Pair-Id') && q.containsKey('Signature') && q.containsKey('Expires')) {
      final expSecStr = q['Expires'];
      if (expSecStr != null) {
        final expSec = int.tryParse(expSecStr);
        if (expSec != null) {
          return DateTime.fromMillisecondsSinceEpoch(expSec * 1000, isUtc: true);
        }
      }
    }

    // 2. CloudFront Custom Policy Signed URL (Key-Pair-Id, Signature, and Policy)
    if (q.containsKey('Key-Pair-Id') && q.containsKey('Signature') && q.containsKey('Policy')) {
      final policyRaw = q['Policy'];
      if (policyRaw != null) {
        final policyExp = _extractCloudFrontPolicyExpiration(policyRaw);
        if (policyExp != null) {
          return policyExp;
        }
      }
    }

    // 3. AWS S3 SigV4 Signed URL (X-Amz-Signature, X-Amz-Expires, and X-Amz-Date)
    if (q.containsKey('X-Amz-Signature') && q.containsKey('X-Amz-Expires')) {
      final dateStr = q['X-Amz-Date'];
      final expiresSecStr = q['X-Amz-Expires'];
      if (dateStr != null && expiresSecStr != null) {
        final expiresSec = int.tryParse(expiresSecStr);
        if (expiresSec != null) {
          try {
            if (dateStr.length >= 15) {
              final year = int.parse(dateStr.substring(0, 4));
              final month = int.parse(dateStr.substring(4, 6));
              final day = int.parse(dateStr.substring(6, 8));
              final hour = int.parse(dateStr.substring(9, 11));
              final minute = int.parse(dateStr.substring(11, 13));
              final second = int.parse(dateStr.substring(13, 15));
              final signedAt = DateTime.utc(year, month, day, hour, minute, second);
              return signedAt.add(Duration(seconds: expiresSec));
            }
          } catch (_) {
            return null;
          }
        }
      }
    }

    return null;
  }

  /// Parses the EpochTime from a CloudFront base64 / base64url-encoded JSON policy.
  static DateTime? _extractCloudFrontPolicyExpiration(String policyParam) {
    try {
      var normalized = policyParam.replaceAll('-', '+').replaceAll('_', '/');
      while (normalized.length % 4 != 0) {
        normalized += '=';
      }
      final decodedJson = utf8.decode(base64Decode(normalized));
      final dynamic parsed = jsonDecode(decodedJson);
      if (parsed is Map<String, dynamic>) {
        final statement = parsed['Statement'];
        if (statement is List && statement.isNotEmpty) {
          final first = statement.first;
          if (first is Map<String, dynamic>) {
            final condition = first['Condition'];
            if (condition is Map<String, dynamic>) {
              final dateLessThan = condition['DateLessThan'];
              if (dateLessThan is Map<String, dynamic>) {
                final epoch = dateLessThan['AWS:EpochTime'];
                if (epoch is num) {
                  return DateTime.fromMillisecondsSinceEpoch(
                    (epoch * 1000).toInt(),
                    isUtc: true,
                  );
                }
              }
            }
          }
        }
      }
    } catch (_) {
      // Fall through to regex extraction if JSON structure varies
      try {
        final match = RegExp(r'"AWS:EpochTime"\s*:\s*(\d+)').firstMatch(
          utf8.decode(base64Decode(policyParam.replaceAll('-', '+').replaceAll('_', '/'))),
        );
        if (match != null) {
          final epochSec = int.tryParse(match.group(1)!);
          if (epochSec != null) {
            return DateTime.fromMillisecondsSinceEpoch(epochSec * 1000, isUtc: true);
          }
        }
      } catch (_) {}
    }
    return null;
  }

  /// Checks if a given media URL is already signed with active (unexpired) credentials
  /// (supports both AWS S3 SigV4 and AWS CloudFront signed URLs).
  static bool isSignedUrlActive(String url, {Duration buffer = const Duration(minutes: 2)}) {
    final expiration = getSignedUrlExpiration(url);
    if (expiration == null) return false;
    final expiresAt = expiration.subtract(buffer);
    return DateTime.now().toUtc().isBefore(expiresAt);
  }

  static bool _isVideoExtension(String pathOrUrl) {
    final clean = pathOrUrl.split('?').first.trim().toLowerCase();
    return clean.endsWith('.mp4') ||
        clean.endsWith('.m4v') ||
        clean.endsWith('.webm') ||
        clean.endsWith('.mov') ||
        clean.endsWith('.m3u8') ||
        clean.endsWith('.ts');
  }

  /// Resolves private S3 media through the backend; other supported media stays
  /// on its existing direct URL path.
  Future<String> resolveVideoUrl(
    String mediaReference, {
    String? storageProvider,
    String? s3Key,
    String? courseId,
    bool forceRefresh = false,
  }) => resolveMediaUrl(
        mediaReference,
        storageProvider: storageProvider,
        s3Key: s3Key,
        courseId: courseId,
        forceRefresh: forceRefresh,
      );

  Future<String> resolveMediaUrl(
    String mediaReference, {
    String? storageProvider,
    String? s3Key,
    String? courseId,
    bool forceRefresh = false,
  }) async {
    final reference = mediaReference.trim();
    final cleanRef = reference.split('?').first.toLowerCase();
    final bool isDirectM3u8 = cleanRef.endsWith('.m3u8');
    final bool hasExplicitS3Key = s3Key != null && s3Key.trim().isNotEmpty;

    // Check if the reference points to a direct S3 host or S3 video
    final uri = Uri.tryParse(reference);
    final bool isDirectS3Host = uri != null && _isS3Host(uri.host);
    final bool isCdnHost = uri != null && _isCloudFrontHost(uri.host);
    final bool isVideoMedia = _isVideoExtension(cleanRef) ||
        (hasExplicitS3Key && _isVideoExtension(s3Key)) ||
        (cleanRef.contains('/videos/') || cleanRef.contains('/hls/') || cleanRef.contains('/live_records/'));

    // Critical: Direct S3 video URLs (even if presigned with active SigV4 parameters) must NOT
    // short-circuit, because direct S3 playback fails on Safari and bypasses CloudFront HLS resolution.
    // However, if the reference is already an active CloudFront/CDN URL (or active HLS m3u8) or a non-video asset (PDF),
    // we can safely reuse the active signed URL without an unnecessary backend roundtrip.
    final bool isDirectS3Video = isDirectS3Host && isVideoMedia;

    // 1. If not force-refreshing, and:
    //    - reference is already an active signed URL
    //    - AND NOT a direct S3 video URL that needs HLS/CloudFront conversion
    //    - AND either it is an active HLS playlist, already on CDN, or not requesting an explicit S3 key
    if (!forceRefresh &&
        !isDirectS3Video &&
        isSignedUrlActive(reference) &&
        (isDirectM3u8 || isCdnHost || !hasExplicitS3Key && !isVideoMedia)) {
      VideoRequestLogger.logRequest(
        url: reference,
        initiator: 'signed_url_active_direct',
        details: 'reused_active_source',
      );
      return reference;
    }

    final key = _resolveS3Key(
      reference,
      storageProvider: storageProvider,
      s3Key: s3Key,
    );

    // 2. If reference is NOT an S3 asset (e.g. Cloudinary, external CDN) but already active, return it immediately
    if (key == null && !forceRefresh && isSignedUrlActive(reference)) {
      VideoRequestLogger.logRequest(
        url: reference,
        initiator: 'signed_url_active_direct',
        details: 'reused_active_source',
      );
      return reference;
    }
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

    final cacheKey = '${key.toLowerCase()}::${(courseId ?? '').trim().toLowerCase()}';
    if (!_isMockClient && !forceRefresh) {
      final cached = _cache[cacheKey];
      if (cached != null) {
        if (DateTime.now().isBefore(cached.expiresAt)) {
          VideoRequestLogger.logRequest(
            url: cached.url,
            initiator: 'signed_url_cache_hit',
            details: 'reused_active_source',
          );
          return cached.url;
        } else {
          _cache.remove(cacheKey);
        }
      }
      final inFlight = _inFlightRequests[cacheKey];
      if (inFlight != null) {
        return inFlight;
      }
    } else if (forceRefresh) {
      _cache.remove(cacheKey);
      _inFlightRequests.remove(cacheKey);
    }

    final fetchStart = DateTime.now();
    VideoRequestLogger.recordRequestStart(
      url: key,
      initiator: 'signed_url_fetch',
    );

    final future = _fetchAndCacheSignedUrl(
      key: key,
      courseId: courseId,
      cacheKey: cacheKey,
    );

    if (!_isMockClient) {
      _inFlightRequests[cacheKey] = future;
    }

    try {
      final resolved = await future;
      VideoRequestLogger.recordRequestEnd(
        url: resolved,
        initiator: 'signed_url_fetch',
        startTime: fetchStart,
        details: 'fresh_signed_url_retrieved',
      );
      return resolved;
    } catch (err) {
      if (isSignedUrlActive(reference)) {
        final bool isVideoMedia = _isVideoExtension(reference) ||
            (reference.contains('/videos/') || reference.contains('/hls/') || reference.contains('/live_records/'));
        final safeRef = isVideoMedia ? mapToCloudFront(reference) : reference;
        debugPrint('[MediaAccessService] Backend media access fetch error ($err), safely falling back to active media reference: $safeRef');
        return safeRef;
      }
      rethrow;
    } finally {
      if (!_isMockClient) {
        _inFlightRequests.remove(cacheKey);
      }
    }
  }

  Future<String> _fetchAndCacheSignedUrl({
    required String key,
    required String? courseId,
    required String cacheKey,
  }) async {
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
    final rawSignedUrl = (decoded['url'] ?? '').toString().trim();
    final parsedUri = Uri.tryParse(rawSignedUrl);
    final bool isVideoMedia = _isVideoExtension(key) ||
        (key.contains('/videos/') || key.contains('/hls/') || key.contains('/live_records/')) ||
        (decoded['playbackType'] ?? '').toString().toLowerCase() == 'hls';
    final String signedUrl = (parsedUri != null && _isS3Host(parsedUri.host) && isVideoMedia)
        ? mapToCloudFront(rawSignedUrl)
        : rawSignedUrl;
    final playbackType = (decoded['playbackType'] ?? '').toString().toLowerCase();
    if (playbackType == 'hls' || signedUrl.toLowerCase().contains('.m3u8')) {
      debugPrint('[MediaAccessService] HLS adaptive bitrate stream selected: $signedUrl');
    }
    final signedUri = Uri.tryParse(signedUrl);
    if (signedUri == null ||
        (signedUri.scheme != 'https' && signedUri.scheme != 'http') ||
        signedUri.host.isEmpty) {
      throw Exception('The server returned an invalid signed media URL.');
    }
    // Cache verified signed URL safely bounded by its real SigV4 expiration
    if (!_isMockClient) {
      final realExpiration = getSignedUrlExpiration(signedUrl);
      DateTime cacheExpiry = DateTime.now().add(const Duration(minutes: 10));
      if (realExpiration != null) {
        final safeS3Expiry = realExpiration.subtract(const Duration(minutes: 2)).toLocal();
        if (safeS3Expiry.isAfter(DateTime.now()) && safeS3Expiry.isBefore(cacheExpiry)) {
          cacheExpiry = safeS3Expiry;
        }
      }
      _cache[cacheKey] = _CachedMediaUrl(
        signedUrl,
        cacheExpiry,
      );
    }
    return signedUrl;
  }

  static String get cloudFrontBaseUrl => ApiConstants.mediaBaseUrl;

  /// Maps an S3 key or direct S3 URL to CloudFront (`https://media.whitecoat.academy/<key>`).
  /// Preserves existing CloudFront URLs and non-S3 URLs (e.g. Cloudinary).
  /// Guards against double prefixing.
  static String mapToCloudFront(String urlOrKey) {
    final trimmed = urlOrKey.trim();
    if (trimmed.isEmpty) return '';

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) {
      if (_isCloudFrontHost(uri.host)) {
        return trimmed;
      }
      if (trimmed.contains('cloudinary.com')) {
        return trimmed;
      }
    }

    final key = _resolveS3Key(trimmed);
    if (key != null && key.isNotEmpty) {
      final cleanKey = key
          .replaceFirst(RegExp(r'^https?://[^/]+/', caseSensitive: false), '')
          .replaceFirst(RegExp(r'^media\.whitecoat\.academy/', caseSensitive: false), '')
          .replaceFirst(RegExp(r'^/+'), '');
      return '$cloudFrontBaseUrl/$cleanKey';
    }

    return trimmed;
  }

  static const _s3MediaPrefixes = <String>[
    'hls/',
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

  static bool _isCloudFrontHost(String host) {
    final lower = host.toLowerCase();
    return lower == 'media.whitecoat.academy' ||
        lower.endsWith('.media.whitecoat.academy') ||
        lower == 'cloudfront.net' ||
        lower.endsWith('.cloudfront.net');
  }

  static bool _isKnownMediaHost(String host) {
    return _isS3Host(host) || _isCloudFrontHost(host);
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
    if (uri != null) {
      final segments = uri.pathSegments;
      final prefixIndex = segments.indexWhere(
        (segment) => _s3MediaPrefixes.any(
          (prefix) => prefix.startsWith('$segment/'),
        ),
      );
      if (prefixIndex >= 0 && prefixIndex < segments.length) {
        return _cleanKey(segments.skip(prefixIndex).join('/'));
      }
      final isS3Uri = uri.scheme == 's3';
      final isKnownHost = _isKnownMediaHost(uri.host);
      if (isS3Uri || isKnownHost) {
        return _cleanKey(
          Uri.decodeComponent(uri.path.replaceFirst(RegExp(r'^/'), '')),
        );
      }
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
