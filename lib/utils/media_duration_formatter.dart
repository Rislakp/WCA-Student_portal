import 'dart:math' as math;

/// Utility for safely validating and formatting media playback durations and positions.
///
/// Guaranteed to never output negative values, `-59:-0.0`, `NaN`, `Infinity`, or malformed strings.
class MediaDurationFormatter {
  static const String defaultPlaceholder = '--:--';

  /// Returns true if [seconds] is a finite, positive number.
  static bool isValidSeconds(num? seconds) {
    if (seconds == null) return false;
    if (seconds.isNaN || !seconds.isFinite) return false;
    return seconds > 0;
  }

  /// Returns true if [duration] represents a positive, finite duration.
  static bool isValidDuration(Duration? duration) {
    if (duration == null) return false;
    if (duration.inMilliseconds <= 0) return false;
    return true;
  }

  /// Converts a [num] of seconds into a [Duration], returning `null` if invalid, non-finite, or <= 0.
  static Duration? secondsToDuration(num? seconds) {
    if (!isValidSeconds(seconds)) return null;
    try {
      final ms = (seconds! * 1000).round();
      if (ms <= 0) return null;
      return Duration(milliseconds: ms);
    } catch (_) {
      return null;
    }
  }

  /// Parses a duration from dynamic input (num seconds, Duration, or string).
  ///
  /// Supports:
  /// - `Duration`: returns as-is if valid
  /// - `num` (seconds): e.g. `120` or `120.5`
  /// - `"hh:mm:ss"`: e.g. `"01:48:19"` -> Duration(hours: 1, minutes: 48, seconds: 19)
  /// - `"mm:ss"`: e.g. `"12:45"` -> Duration(minutes: 12, seconds: 45)
  /// - `"45 mins"`, `"45 min"`, `"45m"`, `"1 hr 30 min"`
  /// - numeric strings: e.g. `"3600"` -> Duration(seconds: 3600)
  /// Returns `null` if invalid, non-finite, negative, or unparseable.
  static Duration? parseDuration(dynamic raw) {
    if (raw == null) return null;
    if (raw is Duration) return isValidDuration(raw) ? raw : null;
    if (raw is num) return secondsToDuration(raw);

    final str = raw.toString().trim();
    if (str.isEmpty ||
        str == defaultPlaceholder ||
        str.toLowerCase() == 'n/a' ||
        str == '0') {
      return null;
    }

    // Try parsing pure numeric string (e.g. "3600" or "125.5")
    final numVal = num.tryParse(str);
    if (numVal != null) {
      return secondsToDuration(numVal);
    }

    // Try parsing colon-separated timestamps: "01:48:19" or "12:45"
    if (str.contains(':')) {
      final parts = str.split(':').map((p) => int.tryParse(p.trim())).toList();
      if (!parts.any((p) => p == null || p < 0)) {
        if (parts.length == 2) {
          final sec = parts[0]! * 60 + parts[1]!;
          return sec > 0 ? Duration(seconds: sec) : null;
        } else if (parts.length == 3) {
          final sec = parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
          return sec > 0 ? Duration(seconds: sec) : null;
        }
      }
    }

    // Try parsing text strings like "45 mins", "1 hr 30 min", "2 hours"
    final lower = str.toLowerCase();
    final hourMatch = RegExp(r'(\d+)\s*(?:hour|hr|h)s?').firstMatch(lower);
    final minMatch =
        RegExp(r'(\d+)\s*(?:minute|min|m)(?:ute)?s?').firstMatch(lower);
    final secMatch = RegExp(r'(\d+)\s*(?:second|sec|s)s?').firstMatch(lower);

    if (hourMatch != null || minMatch != null || secMatch != null) {
      int totalSec = 0;
      if (hourMatch != null) totalSec += int.parse(hourMatch.group(1)!) * 3600;
      if (minMatch != null) totalSec += int.parse(minMatch.group(1)!) * 60;
      if (secMatch != null) totalSec += int.parse(secMatch.group(1)!);
      return totalSec > 0 ? Duration(seconds: totalSec) : null;
    }

    return null;
  }

  /// Formats total media duration as `mm:ss` or `hh:mm:ss`.
  ///
  /// Returns [placeholder] (default `'--:--'`) if duration is null, zero, negative, NaN, or infinite.
  static String formatDuration(
    Duration? duration, {
    String placeholder = defaultPlaceholder,
  }) {
    if (!isValidDuration(duration)) return placeholder;
    return _formatPositiveMilliseconds(duration!.inMilliseconds);
  }

  /// Formats current playback position as `mm:ss` or `hh:mm:ss`.
  ///
  /// Safe against negative or invalid positions: clamps negative to `'00:00'`.
  /// If [totalDuration] is provided and has hours, [position] will also format with hours for visual alignment.
  static String formatPosition(
    Duration? position, {
    Duration? totalDuration,
  }) {
    if (position == null || position.inMilliseconds <= 0) {
      final totalHasHours =
          totalDuration != null && totalDuration.inHours > 0;
      return totalHasHours ? '00:00:00' : '00:00';
    }

    final posMs = position.inMilliseconds;
    final totalHasHours =
        totalDuration != null && totalDuration.inHours > 0;
    return _formatPositiveMilliseconds(posMs, forceHours: totalHasHours);
  }

  /// Formats raw numeric seconds (e.g. from HTML video.duration or API response).
  static String formatSeconds(
    num? seconds, {
    String placeholder = defaultPlaceholder,
  }) {
    if (!isValidSeconds(seconds)) return placeholder;
    final totalSec = seconds!.floor();
    return _formatSecondsInternal(totalSec);
  }

  /// Formats a timestamp display pair such as `"00:15 / 02:30"` or `"00:00 / --:--"`.
  static String formatTimestampPair({
    required Duration? position,
    required Duration? duration,
    String placeholder = defaultPlaceholder,
  }) {
    final posStr = formatPosition(position, totalDuration: duration);
    final durStr = formatDuration(duration, placeholder: placeholder);
    return '$posStr / $durStr';
  }

  static String _formatPositiveMilliseconds(
    int millis, {
    bool forceHours = false,
  }) {
    final safeMs = math.max(0, millis);
    final totalSec = safeMs ~/ 1000;
    return _formatSecondsInternal(totalSec, forceHours: forceHours);
  }

  static String _formatSecondsInternal(
    int totalSec, {
    bool forceHours = false,
  }) {
    final safeTotal = math.max(0, totalSec);
    final hours = safeTotal ~/ 3600;
    final mins = (safeTotal % 3600) ~/ 60;
    final secs = safeTotal % 60;

    final minsStr = mins.toString().padLeft(2, '0');
    final secsStr = secs.toString().padLeft(2, '0');

    if (hours > 0 || forceHours) {
      final hoursStr = hours.toString().padLeft(2, '0');
      return '$hoursStr:$minsStr:$secsStr';
    }
    return '$minsStr:$secsStr';
  }
}
