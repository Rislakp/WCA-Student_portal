import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/errors/session_expired_exception.dart';

/// Error categories that clearly distinguish failure modes.
enum NetworkErrorCategory {
  timeout,
  offlineOrNetworkError,
  sessionExpired,
  accessDenied,
  serverError,
  clientError,
  parseError,
  unknown,
}

/// Structured result describing an error with a category and human-readable message.
class CategorizedNetworkError {
  final NetworkErrorCategory category;
  final String userMessage;
  final int? statusCode;
  final Object originalError;

  const CategorizedNetworkError({
    required this.category,
    required this.userMessage,
    this.statusCode,
    required this.originalError,
  });

  bool get isTransient =>
      category == NetworkErrorCategory.timeout ||
      category == NetworkErrorCategory.offlineOrNetworkError ||
      category == NetworkErrorCategory.serverError;

  @override
  String toString() =>
      'CategorizedNetworkError(category: $category, statusCode: $statusCode, message: $userMessage)';
}

/// Centralized network diagnostics, error categorizer, and bounded retry utility.
class NetworkDiagnostics {
  NetworkDiagnostics._();

  /// Logs request start without logging any sensitive auth/payload tokens.
  static void logRequestStart({
    required String method,
    required Uri url,
  }) {
    debugPrint(
      '[API REQUEST] $method ${url.path} (host: ${url.host}) | start: ${DateTime.now().toIso8601String()}',
    );
  }

  /// Logs request success with duration and status code.
  static void logRequestSuccess({
    required String method,
    required Uri url,
    required int statusCode,
    required Duration duration,
  }) {
    debugPrint(
      '[API SUCCESS] $method ${url.path} | HTTP $statusCode | duration: ${duration.inMilliseconds}ms',
    );
  }

  /// Logs request failure with sanitized duration and error category.
  static void logRequestError({
    required String method,
    required Uri url,
    required Duration duration,
    required Object error,
    int? statusCode,
  }) {
    final categorized = categorizeError(error, statusCode: statusCode);
    debugPrint(
      '[API ERROR] $method ${url.path} | HTTP ${statusCode ?? "none"} | category: ${categorized.category.name} | duration: ${duration.inMilliseconds}ms | error: $error',
    );
  }

  /// Categorizes errors without collapsing everything into a generic network error.
  static CategorizedNetworkError categorizeError(
    Object error, {
    int? statusCode,
  }) {
    if (error is SessionExpiredException || statusCode == 401) {
      final isRemoved =
          error is SessionExpiredException && error.isAccountRemoved;
      return CategorizedNetworkError(
        category: NetworkErrorCategory.sessionExpired,
        statusCode: statusCode ?? 401,
        userMessage: isRemoved
            ? error.message
            : 'Your session has expired. Please log in again.',
        originalError: error,
      );
    }

    if (statusCode == 403) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.accessDenied,
        statusCode: 403,
        userMessage: 'Access denied. You do not have permission to access this resource.',
        originalError: error,
      );
    }

    if (statusCode != null && statusCode >= 500 && statusCode < 600) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.serverError,
        statusCode: statusCode,
        userMessage: 'The server is temporarily unavailable (HTTP $statusCode). Please try again in a moment.',
        originalError: error,
      );
    }

    if (statusCode != null && statusCode >= 400 && statusCode < 500) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.clientError,
        statusCode: statusCode,
        userMessage: 'Unable to process your request (HTTP $statusCode). Please try again.',
        originalError: error,
      );
    }

    if (error is TimeoutException) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.timeout,
        statusCode: statusCode,
        userMessage: 'Connection timed out while loading your profile. Please check your network and try again.',
        originalError: error,
      );
    }

    if (error is SocketException) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.offlineOrNetworkError,
        statusCode: statusCode,
        userMessage: 'Unable to connect to the server. Please check your internet connection.',
        originalError: error,
      );
    }

    if (error is http.ClientException) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.offlineOrNetworkError,
        statusCode: statusCode,
        userMessage: 'Network connection error. Please verify your internet connection and try again.',
        originalError: error,
      );
    }

    if (error is FormatException) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.parseError,
        statusCode: statusCode,
        userMessage: 'Unable to parse server response. Please try reloading.',
        originalError: error,
      );
    }

    final errStr = error.toString().toLowerCase();
    if (errStr.contains('timeout')) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.timeout,
        statusCode: statusCode,
        userMessage: 'Connection timed out while loading your profile. Please check your network and try again.',
        originalError: error,
      );
    }

    if (errStr.contains('socket') ||
        errStr.contains('failed host lookup') ||
        errStr.contains('network is unreachable') ||
        errStr.contains('connection refused') ||
        errStr.contains('clientexception')) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.offlineOrNetworkError,
        statusCode: statusCode,
        userMessage: 'Network connection error. Please check your internet connection.',
        originalError: error,
      );
    }

    if (errStr.contains('expired') ||
        errStr.contains('session expired') ||
        errStr.contains('unauthorized') ||
        errStr.contains('401')) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.sessionExpired,
        statusCode: 401,
        userMessage: 'Your session has expired. Please log in again.',
        originalError: error,
      );
    }

    if (errStr.contains('forbidden') ||
        errStr.contains('access denied') ||
        errStr.contains('403')) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.accessDenied,
        statusCode: 403,
        userMessage: 'Access denied. You do not have permission to access this resource.',
        originalError: error,
      );
    }

    if (errStr.contains('500') ||
        errStr.contains('502') ||
        errStr.contains('503') ||
        errStr.contains('504') ||
        errStr.contains('server error')) {
      return CategorizedNetworkError(
        category: NetworkErrorCategory.serverError,
        statusCode: statusCode ?? 500,
        userMessage: 'The server is temporarily unavailable. Please try again.',
        originalError: error,
      );
    }

    return CategorizedNetworkError(
      category: NetworkErrorCategory.unknown,
      statusCode: statusCode,
      userMessage: error
          .toString()
          .replaceFirst('Exception: ', '')
          .replaceFirst('FormatException: ', ''),
      originalError: error,
    );
  }

  /// Retries a network operation with bounded exponential backoff and jitter.
  /// Skips retry for non-transient errors (401, 403, 404, parse errors).
  static Future<T> retryWithBackoff<T>(
    Future<T> Function() operation, {
    int maxRetries = 1,
    Duration initialDelay = const Duration(milliseconds: 500),
    Duration maxDelay = const Duration(seconds: 2),
    String operationName = 'NetworkOperation',
  }) async {
    int attempt = 0;
    while (true) {
      try {
        return await operation();
      } catch (error) {
        attempt++;
        final categorized = categorizeError(error);
        if (attempt > maxRetries || !categorized.isTransient) {
          rethrow;
        }

        final backoffMs = min(
          initialDelay.inMilliseconds * pow(2, attempt - 1),
          maxDelay.inMilliseconds,
        ).toInt();
        final jitterMs = Random().nextInt(150);
        final delay = Duration(milliseconds: backoffMs + jitterMs);

        debugPrint(
          '[RETRY BACKOFF] $operationName attempt $attempt failed with ${categorized.category.name}. Retrying in ${delay.inMilliseconds}ms...',
        );
        await Future.delayed(delay);
      }
    }
  }
}
