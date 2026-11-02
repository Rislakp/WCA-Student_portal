import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:universal_html/html.dart' as html;

/// Detailed outcome of an S3 document binary fetch operation.
class S3DocumentFetchResult {
  final Uint8List? bytes;
  final int statusCode;
  final bool isSuccess;
  final bool isExpired;
  final bool isNotFound;
  final bool isAccessDenied;
  final bool isCorsOrNetworkError;
  final bool isValidZipOrDocx;
  final bool isLegacyDoc;
  final String? errorMessage;

  const S3DocumentFetchResult({
    this.bytes,
    required this.statusCode,
    required this.isSuccess,
    this.isExpired = false,
    this.isNotFound = false,
    this.isAccessDenied = false,
    this.isCorsOrNetworkError = false,
    this.isValidZipOrDocx = false,
    this.isLegacyDoc = false,
    this.errorMessage,
  });

  @override
  String toString() =>
      'S3DocumentFetchResult(status: $statusCode, success: $isSuccess, isExpired: $isExpired, isCors: $isCorsOrNetworkError, isDocx: $isValidZipOrDocx, error: $errorMessage)';
}

/// Browser-safe and cross-platform S3 binary document retrieval service for the Student Portal.
///
/// Complies with AWS S3 SigV4 presigned URL rules:
/// 1. Preserves the exact URL string without re-encoding query parameters.
/// 2. Omits Authorization Bearer and custom headers to avoid triggering CORS preflight OPTIONS.
/// 3. Inspects response bytes for ZIP (`PK\x03\x04`) vs S3 XML error responses (`<Error>`).
/// 4. Categorizes CORS, 403 (expired/denied), 404, and invalid document payloads.
class S3DocumentFetcher {
  /// Checks whether a URL points to Amazon Web Services S3.
  static bool isS3Url(String url) {
    final lower = url.trim().toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return false;
    }
    return lower.contains('.amazonaws.com') ||
        lower.contains('s3.amazonaws.com') ||
        lower.contains('.s3.') ||
        lower.contains('x-amz-signature=') ||
        lower.contains('x-amz-algorithm=');
  }

  /// Fetches binary bytes from an S3 presigned URL or public storage URL.
  static Future<S3DocumentFetchResult> fetch(
    String rawUrl, {
    Map<String, String>? customHeaders,
  }) async {
    final cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) {
      return const S3DocumentFetchResult(
        statusCode: 400,
        isSuccess: false,
        errorMessage: 'Document URL is empty or unavailable.',
      );
    }

    final isS3 = isS3Url(cleanUrl);

    if (kIsWeb) {
      final completer = Completer<S3DocumentFetchResult>();
      final request = html.HttpRequest();

      // Open GET request using the exact untouched URL string
      request.open('GET', cleanUrl, async: true);
      request.responseType = 'arraybuffer';

      // Attach headers ONLY if not S3 (S3 presigned URLs reject unknown headers with CORS/Signature errors)
      if (!isS3 && customHeaders != null) {
        customHeaders.forEach((k, v) => request.setRequestHeader(k, v));
      }

      request.onLoad.listen((_) {
        final status = request.status ?? 0;
        final responseObj = request.response;
        Uint8List? responseBytes;
        if (responseObj != null) {
          try {
            responseBytes = Uint8List.view(responseObj as dynamic);
          } catch (_) {}
        }

        if (status == 200 || status == 0) {
          if (responseBytes == null || responseBytes.isEmpty) {
            completer.complete(const S3DocumentFetchResult(
              statusCode: 200,
              isSuccess: false,
              errorMessage: 'Empty response received from storage server.',
            ));
            return;
          }

          // 1. Verify ZIP/OpenXML magic bytes (PK\x03\x04 or PK\x05\x06)
          if (hasZipHeader(responseBytes)) {
            completer.complete(S3DocumentFetchResult(
              bytes: responseBytes,
              statusCode: 200,
              isSuccess: true,
              isValidZipOrDocx: true,
            ));
            return;
          }

          // 2. Verify legacy OLE2 DOC magic bytes (D0 CF 11 E0)
          if (hasLegacyDocHeader(responseBytes)) {
            completer.complete(S3DocumentFetchResult(
              bytes: responseBytes,
              statusCode: 200,
              isSuccess: true,
              isLegacyDoc: true,
            ));
            return;
          }

          // 3. Inspect if response is an S3 XML error body
          final xmlError = inspectXmlError(responseBytes);
          if (xmlError != null) {
            completer.complete(S3DocumentFetchResult(
              statusCode: xmlError.isExpired ? 403 : 400,
              isSuccess: false,
              isExpired: xmlError.isExpired,
              isAccessDenied: xmlError.isAccessDenied,
              errorMessage: xmlError.message,
            ));
            return;
          }

          // Not a recognized Word document format
          completer.complete(S3DocumentFetchResult(
            bytes: responseBytes,
            statusCode: 200,
            isSuccess: false,
            errorMessage: 'The fetched file is not a valid Microsoft Word (.docx or .doc) document.',
          ));
        } else {
          // Non-200 HTTP response
          final xmlError =
              responseBytes != null ? inspectXmlError(responseBytes) : null;
          final isExpired = status == 403 && (xmlError?.isExpired ?? false);
          final isNotFound = status == 404;
          final isAccessDenied = status == 403;

          String msg;
          if (isExpired) {
            msg = 'The document access link has expired.';
          } else if (isNotFound) {
            msg = 'The document was not found on the storage server (HTTP 404).';
          } else if (isAccessDenied) {
            msg = xmlError != null && xmlError.message.isNotEmpty
                ? 'Access denied by storage server: ${xmlError.message}'
                : 'Access denied to document (HTTP 403).';
          } else {
            msg = 'Storage server returned HTTP $status ${request.statusText ?? ""}.';
          }

          completer.complete(S3DocumentFetchResult(
            statusCode: status,
            isSuccess: false,
            isExpired: isExpired,
            isNotFound: isNotFound,
            isAccessDenied: isAccessDenied,
            errorMessage: msg.trim(),
          ));
        }
      });

      request.onError.listen((_) {
        completer.complete(const S3DocumentFetchResult(
          statusCode: 0,
          isSuccess: false,
          isCorsOrNetworkError: true,
          errorMessage:
              'Unable to fetch Word document. The request was blocked by the browser CORS policy or network restrictions.',
        ));
      });

      request.send();
      return completer.future;
    } else {
      // Native platforms: use standard http without custom headers for S3
      try {
        final client = http.Client();
        final uri = Uri.parse(cleanUrl);
        final response = await client.get(
          uri,
          headers: isS3 ? null : customHeaders,
        );

        final statusCode = response.statusCode;
        final responseBytes = Uint8List.fromList(response.bodyBytes);

        if (statusCode == 200 && responseBytes.isNotEmpty) {
          if (hasZipHeader(responseBytes)) {
            return S3DocumentFetchResult(
              bytes: responseBytes,
              statusCode: 200,
              isSuccess: true,
              isValidZipOrDocx: true,
            );
          }
          if (hasLegacyDocHeader(responseBytes)) {
            return S3DocumentFetchResult(
              bytes: responseBytes,
              statusCode: 200,
              isSuccess: true,
              isLegacyDoc: true,
            );
          }

          final xmlError = inspectXmlError(responseBytes);
          if (xmlError != null) {
            return S3DocumentFetchResult(
              statusCode: xmlError.isExpired ? 403 : 400,
              isSuccess: false,
              isExpired: xmlError.isExpired,
              isAccessDenied: xmlError.isAccessDenied,
              errorMessage: xmlError.message,
            );
          }

          return S3DocumentFetchResult(
            bytes: responseBytes,
            statusCode: 200,
            isSuccess: false,
            errorMessage: 'The fetched file is not a valid Microsoft Word document.',
          );
        }

        final xmlError = inspectXmlError(responseBytes);
        final isExpired = statusCode == 403 && (xmlError?.isExpired ?? false);

        return S3DocumentFetchResult(
          statusCode: statusCode,
          isSuccess: false,
          isExpired: isExpired,
          isNotFound: statusCode == 404,
          isAccessDenied: statusCode == 403,
          errorMessage: xmlError?.message ?? 'HTTP $statusCode: Failed to fetch document.',
        );
      } catch (e) {
        return S3DocumentFetchResult(
          statusCode: 0,
          isSuccess: false,
          isCorsOrNetworkError: true,
          errorMessage: 'Network error retrieving document: $e',
        );
      }
    }
  }

  /// Tests if bytes start with PK\x03\x04 (or valid ZIP header).
  static bool hasZipHeader(Uint8List bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
            (bytes[2] == 0x05 && bytes[3] == 0x06) ||
            (bytes[2] == 0x07 && bytes[3] == 0x08));
  }

  /// Tests if bytes start with OLE2 Compound Document header (D0 CF 11 E0).
  static bool hasLegacyDocHeader(Uint8List bytes) {
    if (bytes.length < 8) return false;
    return bytes[0] == 0xD0 &&
        bytes[1] == 0xCF &&
        bytes[2] == 0x11 &&
        bytes[3] == 0xE0 &&
        bytes[4] == 0xA1 &&
        bytes[5] == 0xB1 &&
        bytes[6] == 0x1A &&
        bytes[7] == 0xE1;
  }

  /// Checks if bytes start with XML and contain an S3 `<Error>` payload.
  static ({bool isExpired, bool isAccessDenied, String message})? inspectXmlError(
    Uint8List bytes,
  ) {
    if (bytes.isEmpty) return null;
    int firstCharIndex = 0;
    while (firstCharIndex < bytes.length &&
        (bytes[firstCharIndex] == 0x20 ||
            bytes[firstCharIndex] == 0x09 ||
            bytes[firstCharIndex] == 0x0A ||
            bytes[firstCharIndex] == 0x0D)) {
      firstCharIndex++;
    }
    if (firstCharIndex >= bytes.length || bytes[firstCharIndex] != 0x3C) {
      return null;
    }

    try {
      final text = utf8.decode(bytes.take(2048).toList(), allowMalformed: true);
      if (!text.contains('<Error') &&
          !text.contains('<code') &&
          !text.contains('<Code')) {
        return null;
      }

      final isExpired = text.contains('Request has expired') ||
          text.contains('ExpiredToken') ||
          text.contains('RequestTimeTooSkewed');
      final isAccessDenied = text.contains('AccessDenied');

      final msgMatch = RegExp(r'<Message>(.*?)</Message>', caseSensitive: false)
          .firstMatch(text);
      final codeMatch = RegExp(r'<Code>(.*?)</Code>', caseSensitive: false)
          .firstMatch(text);
      final message = msgMatch?.group(1) ?? codeMatch?.group(1) ?? 'Storage error';

      return (
        isExpired: isExpired,
        isAccessDenied: isAccessDenied,
        message: message,
      );
    } catch (_) {
      return null;
    }
  }
}

