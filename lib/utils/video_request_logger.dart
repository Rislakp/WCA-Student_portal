import 'package:flutter/foundation.dart';

/// Centralized request logger and concurrency monitor for video HTTP requests.
/// Logs URL identity (without exposing sensitive AWS S3 SigV4 query parameters),
/// Range headers, start and completion timestamps, durations, and initiators.
/// Tracks active in-flight requests to distinguish legitimate sequential requests
/// from unnecessary concurrent duplicate requests.
class VideoRequestLogger {
  static final Map<String, int> _activeRequestsByUrl = {};

  /// Strips query parameters from URLs (e.g. AWS S3 SigV4 credentials, tokens)
  /// to safely log URL identity without leaking signed secrets.
  static String sanitizeUrl(String url) {
    final clean = url.trim();
    if (clean.isEmpty) return 'empty_url';
    final qIdx = clean.indexOf('?');
    return qIdx >= 0 ? clean.substring(0, qIdx) : clean;
  }

  /// Logs a video HTTP request lifecycle event with clean URL identity, Range header,
  /// timing, and initiator.
  static void logRequest({
    required String url,
    required String initiator,
    String? rangeHeader,
    DateTime? startTime,
    DateTime? completionTime,
    int? statusCode,
    String? details,
  }) {
    final clean = sanitizeUrl(url);
    final start = startTime ?? DateTime.now();
    final elapsedMs = completionTime?.difference(start).inMilliseconds;
    final rangeStr = rangeHeader != null ? ' | Range: $rangeHeader' : '';
    final statusStr = statusCode != null ? ' | Status: $statusCode' : '';
    final elapsedStr = elapsedMs != null ? ' | Duration: ${elapsedMs}ms' : '';
    final detailsStr = details != null ? ' | $details' : '';

    debugPrint(
      '[VideoHttpLog] URL: $clean | Initiator: $initiator$rangeStr'
      ' | Start: ${start.toIso8601String()}'
      '${completionTime != null ? ' | Completed: ${completionTime.toIso8601String()}' : ''}'
      '$elapsedStr$statusStr$detailsStr',
    );
  }

  /// Marks the initiation of an HTTP request for a video URL.
  /// Distinguishes legitimate sequential requests from concurrent duplicate requests.
  static void recordRequestStart({
    required String url,
    required String initiator,
    String? rangeHeader,
  }) {
    final clean = sanitizeUrl(url);
    final activeCount = (_activeRequestsByUrl[clean] ?? 0) + 1;
    _activeRequestsByUrl[clean] = activeCount;

    final rangeStr = rangeHeader != null ? ' | Range: $rangeHeader' : '';
    if (activeCount > 1) {
      debugPrint(
        '[VideoHttpLog][CONCURRENT_DUPLICATE_WARNING] $clean has $activeCount simultaneous requests active! (initiator: $initiator$rangeStr)',
      );
    } else {
      debugPrint(
        '[VideoHttpLog] Sequential Range request initiated for $clean (initiator: $initiator$rangeStr)',
      );
    }
  }

  /// Marks the completion or cancellation of an HTTP request for a video URL.
  static void recordRequestEnd({
    required String url,
    required String initiator,
    DateTime? startTime,
    int? statusCode,
    String? details,
  }) {
    final clean = sanitizeUrl(url);
    final current = _activeRequestsByUrl[clean] ?? 0;
    if (current <= 1) {
      _activeRequestsByUrl.remove(clean);
    } else {
      _activeRequestsByUrl[clean] = current - 1;
    }

    logRequest(
      url: clean,
      initiator: initiator,
      startTime: startTime,
      completionTime: DateTime.now(),
      statusCode: statusCode,
      details: details,
    );
  }

  /// Returns the number of currently active in-flight requests for a given URL identity.
  static int getActiveRequestCount(String url) {
    final clean = sanitizeUrl(url);
    return _activeRequestsByUrl[clean] ?? 0;
  }

  /// Clears in-flight tracking state (useful for tests).
  static void reset() {
    _activeRequestsByUrl.clear();
  }
}
