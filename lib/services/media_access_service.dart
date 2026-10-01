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
  }) => resolveMediaUrl(
        mediaReference,
        storageProvider: storageProvider,
        s3Key: s3Key,
      );

  Future<String> resolveMediaUrl(
    String mediaReference, {
    String? storageProvider,
    String? s3Key,
  }) async {
    final reference = mediaReference.trim();
    final key = _resolveS3Key(
      reference,
      storageProvider: storageProvider,
      s3Key: s3Key,
    );
    if (key == null) return DocumentViewerUtils.resolveUrl(reference);

    final token = await _authService.getToken();
    final response = await _client.get(
      Uri.parse(ApiConstants.mediaAccessUrl)
          .replace(queryParameters: {'s3Key': key}),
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
      throw Exception('The server could not authorize this video.');
    }
    final signedUrl = (decoded['url'] ?? '').toString().trim();
    final signedUri = Uri.tryParse(signedUrl);
    final query = signedUri?.queryParameters ?? const <String, String>{};
    if (signedUri == null ||
        signedUri.scheme != 'https' ||
        !signedUri.host.contains('.s3.') ||
        !signedUri.host.startsWith('whitecoat-media-prod.') ||
        !query.containsKey('X-Amz-Signature') ||
        !query.containsKey('X-Amz-Expires')) {
      throw Exception('The server returned an invalid signed video URL.');
    }
    return signedUrl;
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

    final uri = Uri.tryParse(reference);
    final isS3Uri = uri?.scheme == 's3';
    final isS3Host = uri != null &&
        uri.host.contains('.s3.') &&
        uri.host.startsWith('whitecoat-media-prod.');
    if (isS3Uri || isS3Host) {
      return _cleanKey(
        Uri.decodeComponent(uri!.path.replaceFirst(RegExp(r'^/'), '')),
      );
    }
    if (provider == 's3' && reference.isNotEmpty) {
      return _cleanKey(reference);
    }
    return null;
  }

  static String _cleanKey(String key) => key.replaceFirst(RegExp(r'^/+'), '');
}