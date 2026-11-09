import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/http_client_factory.dart'
    if (dart.library.html) 'package:student_frontend/services/http_client_factory_web.dart';

/// An HTTP client wrapper implementing automatic JWT token injection, HTTP 401 detection,
/// thread-safe single-flight access token refresh with token rotation, and single-attempt retry.
class AuthenticatedHttpClient extends http.BaseClient {
  AuthenticatedHttpClient({
    http.Client? innerClient,
    AuthService? authService,
  })  : _inner = innerClient ?? createPlatformHttpClient(),
        _authService = authService ?? AuthService() {
    if (innerClient != null) {
      configurePlatformClientWithCredentials(innerClient);
    }
  }

  final http.Client _inner;
  final AuthService _authService;

  static const String retryHeader = 'x-auth-retried';

  /// Shared global instance utilized by student portal services.
  static AuthenticatedHttpClient instance = AuthenticatedHttpClient();

  /// Resets the singleton instance back to default. Useful in automated tests.
  static void resetInstance() {
    instance = AuthenticatedHttpClient();
  }

  /// Determines if a request target is a public auth endpoint that should bypass refresh & retry.
  bool _isAuthEndpoint(Uri url) {
    final path = url.path.toLowerCase();
    return path.contains('/auth/login') ||
        path.contains('/auth/student/login') ||
        path.contains('/auth/admin/login') ||
        path.contains('/auth/refresh') ||
        path.contains('/auth/register') ||
        path.contains('/auth/forgot-password') ||
        path.contains('/auth/verify-otp') ||
        path.contains('/auth/reset-password');
  }

  /// Determines if a request target is our backend API vs an external service (e.g. AWS S3 SigV4 pre-signed URL).
  bool _isBackendApi(Uri url) {
    final backendUri = Uri.tryParse(ApiConstants.baseUrl);
    if (backendUri != null && backendUri.host.isNotEmpty) {
      if (url.host.toLowerCase() == backendUri.host.toLowerCase()) return true;
    }
    final host = url.host.toLowerCase();
    if (host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2') {
      return true;
    }
    final path = url.path.toLowerCase();
    if (path.startsWith('/api/') || path == '/api') return true;
    return false;
  }

  /// Extracts the bearer token value from the Authorization header.
  String? _extractBearerToken(String? authHeader) {
    if (authHeader == null) return null;
    final trimmed = authHeader.trim();
    if (trimmed.toLowerCase().startsWith('bearer ')) {
      return trimmed.substring(7).trim();
    }
    return trimmed;
  }

  /// Clones a BaseRequest before sending so it can be retried if a 401 response is received.
  http.BaseRequest? _copyRequest(http.BaseRequest request) {
    if (request is http.Request) {
      final copy = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..bodyBytes = request.bodyBytes
        ..encoding = request.encoding
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..persistentConnection = request.persistentConnection;
      return copy;
    } else if (request is http.MultipartRequest) {
      final copy = http.MultipartRequest(request.method, request.url)
        ..headers.addAll(request.headers)
        ..fields.addAll(request.fields)
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..persistentConnection = request.persistentConnection;
      copy.files.addAll(request.files);
      return copy;
    }
    return null;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // 1. Bypass interceptor for public auth endpoints or external media storage
    if (_isAuthEndpoint(request.url) || !_isBackendApi(request.url)) {
      return _inner.send(request);
    }

    // 2. Attach Authorization header if missing and a token exists in storage
    if (!request.headers.containsKey('Authorization') &&
        !request.headers.containsKey('authorization')) {
      final token = await _authService.getToken();
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
    }

    // 3. Make a clone of the request before sending so we can retry on 401
    final requestCopy = _copyRequest(request);

    // 4. Send request through the inner client
    final streamedResponse = await _inner.send(request);

    // 5. If not 401 Unauthorized, return response immediately (Requirement 7: Do not refresh on 403)
    if (streamedResponse.statusCode != 401) {
      return streamedResponse;
    }

    // 6. Check if this request was already retried
    final bool alreadyRetried = request.headers.containsKey(retryHeader);
    if (alreadyRetried || requestCopy == null) {
      debugPrint('[AUTH CLIENT] Request to ${request.url} failed with 401 after retry or cannot be retried.');
      return streamedResponse;
    }

    // 7. Drain the 401 response stream to prevent connection leaks
    try {
      await streamedResponse.stream.drain();
    } catch (_) {}

    // 8. Refresh access token using shared in-flight refresh operation
    debugPrint('[AUTH CLIENT] 401 received for ${request.url}. Initiating token refresh...');
    final staleToken = _extractBearerToken(
      request.headers['Authorization'] ?? request.headers['authorization'],
    );

    String? newToken;
    try {
      newToken = await _authService.refreshAccessToken(
        client: _inner,
        staleToken: staleToken,
      );
    } catch (e) {
      debugPrint('[AUTH CLIENT] Refresh token failed: $e');
      if (e is SessionExpiredException) rethrow;
      throw SessionExpiredException(e.toString());
    }

    if (newToken == null || newToken.isEmpty) {
      debugPrint('[AUTH CLIENT] New access token was null/empty after refresh.');
      await _authService.logout(null, false);
      throw const SessionExpiredException('Session expired. Please log in again.');
    }

    // 9. Update Authorization header with the new access token
    requestCopy.headers.remove('authorization');
    requestCopy.headers['Authorization'] = 'Bearer $newToken';
    requestCopy.headers[retryHeader] = 'true';

    // 10. Retry the original request exactly once
    debugPrint('[AUTH CLIENT] Retrying request to ${request.url} with rotated access token...');
    return _inner.send(requestCopy);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}
