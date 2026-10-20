import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:universal_html/html.dart' as html;

/// Browser-safe metadata fallback resolver for uploaded video URLs.
/// Reads video duration via HTTP Range requests (EBML parsing for WebM and header parsing)
/// without downloading the entire video file into memory, with HTML5 VideoElement probe fallback.
class VideoMetadataResolver {
  VideoMetadataResolver._();
  static final VideoMetadataResolver instance = VideoMetadataResolver._();

  final Map<String, double> _durationCache = {};
  final Set<String> _pendingUrls = {};

  /// Synchronously returns cached duration in seconds if previously resolved, otherwise null.
  double? getCachedDuration(String url) {
    final clean = url.trim();
    if (clean.isEmpty) return null;
    return _durationCache[clean];
  }

  /// Manually seed or update the duration cache (e.g., from player events or tests).
  void cacheDuration(String url, double seconds) {
    final clean = url.trim();
    if (clean.isNotEmpty && seconds > 0 && !seconds.isNaN && !seconds.isInfinite) {
      _durationCache[clean] = seconds;
    }
  }

  /// Clears the duration cache.
  void clearCache() {
    _durationCache.clear();
    _pendingUrls.clear();
  }

  /// Asynchronously resolves duration in seconds from a video URL.
  /// First attempts fast HTTP Range request EBML parsing (reading the Info header and final cluster),
  /// falling back to the browser HTML5 VideoElement probe on web platforms.
  Future<double?> resolveDuration(String url) async {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return null;

    if (_durationCache.containsKey(cleanUrl)) {
      return _durationCache[cleanUrl];
    }

    if (_pendingUrls.contains(cleanUrl)) {
      return null;
    }

    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      return null;
    }

    _pendingUrls.add(cleanUrl);

    // 1. Primary: Fast HTTP Range request EBML duration parser
    try {
      final rangeDur = await _resolveDurationViaRangeRequests(cleanUrl);
      if (rangeDur != null && rangeDur > 0) {
        cacheDuration(cleanUrl, rangeDur);
        _pendingUrls.remove(cleanUrl);
        return rangeDur;
      }
    } catch (e) {
      debugPrint('[VideoMetadataResolver] Range request EBML parser error: $e');
    }

    // 2. Secondary fallback: HTML5 VideoElement probe on browser platforms
    if (kIsWeb) {
      try {
        final probeDur = await _probeBrowserVideo(cleanUrl);
        if (probeDur != null && probeDur > 0) {
          cacheDuration(cleanUrl, probeDur);
          _pendingUrls.remove(cleanUrl);
          return probeDur;
        }
      } catch (_) {}
    }

    _pendingUrls.remove(cleanUrl);
    return null;
  }

  /// Fetches the WebM header (128 KB) and, if unindexed, the tail (1.5 MB) via HTTP Range requests.
  Future<double?> _resolveDurationViaRangeRequests(String url) async {
    final uri = Uri.parse(url);

    // 1. Fetch initial 128 KB
    http.Response? headRes;
    try {
      headRes = await http.get(
        uri,
        headers: {'Range': 'bytes=0-131071'},
      ).timeout(const Duration(seconds: 5));
    } catch (_) {}

    Uint8List? headBytes;
    if (headRes != null && (headRes.statusCode == 200 || headRes.statusCode == 206)) {
      headBytes = headRes.bodyBytes;
      // Check if duration is specified in Info header element
      final headerDur = EbmlDurationParser.parseHeaderInfoDuration(headBytes);
      if (headerDur != null && headerDur > 0) {
        return headerDur;
      }
    }

    // 2. Fetch tail chunk via RFC 7233 suffix range request: Range: bytes=-1572864 (last 1.5 MB)
    // Suffix range directly retrieves the end of the file without requiring Content-Range headers
    // which may be hidden by browser CORS policies on S3 presigned URLs.
    try {
      final tailRes = await http.get(
        uri,
        headers: {'Range': 'bytes=-1572864'},
      ).timeout(const Duration(seconds: 6));

      if (tailRes.statusCode == 200 || tailRes.statusCode == 206) {
        final tailDur = EbmlDurationParser.parseTailClusterDuration(
          headBytes ?? Uint8List(0),
          tailRes.bodyBytes,
        );
        if (tailDur != null && tailDur > 0) {
          return tailDur;
        }
      }
    } catch (_) {}

    return null;
  }

  /// Probes duration in browser using an isolated, invisible HTML5 VideoElement.
  Future<double?> _probeBrowserVideo(String url) async {
    if (!kIsWeb) return null;
    try {
      final completer = Completer<double?>();
      final video = html.VideoElement()
        ..preload = 'metadata'
        ..src = url
        ..muted = true;

      video.setAttribute('data-probe', 'true');
      video.style.position = 'fixed';
      video.style.left = '-9999px';
      video.style.top = '-9999px';
      video.style.width = '1px';
      video.style.height = '1px';
      video.style.opacity = '0.01';
      video.style.pointerEvents = 'none';

      try {
        html.document.body?.append(video);
      } catch (_) {}

      StreamSubscription? subMeta;
      StreamSubscription? subErr;
      StreamSubscription? subSeeked;
      Timer? timer;

      void cleanup() {
        timer?.cancel();
        subMeta?.cancel();
        subErr?.cancel();
        subSeeked?.cancel();
        try {
          video.remove();
          video.removeAttribute('src');
          video.load();
        } catch (_) {}
      }

      void checkDuration(html.VideoElement el) {
        try {
          final dur = el.duration.toDouble();
          if (dur.isFinite && !dur.isNaN && dur > 0) {
            if (!completer.isCompleted) completer.complete(dur);
            cleanup();
            return;
          }

          // Chrome WebM Infinity bug workaround: seek to very large time
          if (dur.isInfinite || dur.isNaN) {
            subSeeked ??= el.onSeeked.listen((_) {
              try {
                final realDur = el.duration.toDouble();
                if (realDur.isFinite && !realDur.isNaN && realDur > 0) {
                  if (!completer.isCompleted) completer.complete(realDur);
                  cleanup();
                  return;
                }
                final cur = el.currentTime.toDouble();
                if (cur.isFinite && !cur.isNaN && cur > 0 && cur < 1e9) {
                  if (!completer.isCompleted) completer.complete(cur);
                  cleanup();
                  return;
                }
              } catch (_) {}
            });

            try {
              el.currentTime = 1e9;
            } catch (_) {}
          }
        } catch (_) {
          if (!completer.isCompleted) completer.complete(null);
          cleanup();
        }
      }

      subMeta = video.onLoadedMetadata.listen((_) {
        checkDuration(video);
      });

      subErr = video.onError.listen((_) {
        if (!completer.isCompleted) completer.complete(null);
        cleanup();
      });

      timer = Timer(const Duration(seconds: 12), () {
        if (!completer.isCompleted) completer.complete(null);
        cleanup();
      });

      return await completer.future;
    } catch (_) {
      return null;
    }
  }
}

/// Lightweight, standalone parser for Matroska / WebM EBML container metadata.
/// Extracts duration from either the Segment/Info header or the final cluster.
class EbmlDurationParser {
  /// Reads duration in seconds from the initial EBML Segment/Info element.
  static double? parseHeaderInfoDuration(Uint8List bytes) {
    if (bytes.length < 4) return null;

    // Check for EBML Header signature: 0x1A 0x45 0xDF 0xA3
    final ebmlIdx = _findSubsequence(bytes, const [0x1A, 0x45, 0xDF, 0xA3]);
    if (ebmlIdx == -1) return null;

    // Search for Info element ID: 0x15 0x49 0xA9 0x66
    final infoIdx = _findSubsequence(bytes, const [0x15, 0x49, 0xA9, 0x66], startIndex: ebmlIdx);
    if (infoIdx == -1) return null;

    int timecodeScale = 1000000; // default 1 ms = 1,000,000 ns
    double? durationVal;

    int pos = infoIdx + 4;
    final infoSize = _readVintSize(bytes, pos);
    if (infoSize != null) {
      pos += infoSize.vintLength;
      final infoEnd = (infoSize.value >= 0 && pos + infoSize.value <= bytes.length)
          ? pos + infoSize.value
          : bytes.length;

      while (pos < infoEnd - 2) {
        final elId = _readVintId(bytes, pos);
        if (elId == null) break;
        pos += elId.vintLength;

        final elSize = _readVintSize(bytes, pos);
        if (elSize == null || elSize.value < 0) break;
        pos += elSize.vintLength;

        if (elId.value == 0x2AD7B1) {
          // TimecodeScale
          timecodeScale = _readUint(bytes, pos, elSize.value) ?? 1000000;
        } else if (elId.value == 0x4489) {
          // Duration
          durationVal = _readFloat(bytes, pos, elSize.value);
        }
        pos += elSize.value;
      }
    }

    if (durationVal != null && durationVal > 0) {
      return (durationVal * timecodeScale) / 1000000000.0;
    }
    return null;
  }

  /// Scans tail bytes for the final Cluster element (0x1F43B675) to extract the final timestamp.
  static double? parseTailClusterDuration(Uint8List headerBytes, Uint8List tailBytes) {
    if (tailBytes.length < 8) return null;

    // Extract TimecodeScale from header if available
    int timecodeScale = 1000000;
    final infoIdx = _findSubsequence(headerBytes, const [0x15, 0x49, 0xA9, 0x66]);
    if (infoIdx != -1) {
      final tcIdx = _findSubsequence(headerBytes, const [0x2A, 0xD7, 0xB1], startIndex: infoIdx);
      if (tcIdx != -1) {
        final sizeInfo = _readVintSize(headerBytes, tcIdx + 3);
        if (sizeInfo != null) {
          final scale = _readUint(headerBytes, tcIdx + 3 + sizeInfo.vintLength, sizeInfo.value);
          if (scale != null && scale > 0) timecodeScale = scale;
        }
      }
    }

    // Scan backwards from end for Cluster ID: 0x1F 0x43 0xB6 0x75
    const clusterId = [0x1F, 0x43, 0xB6, 0x75];
    for (int i = tailBytes.length - 4; i >= 0; i--) {
      if (tailBytes[i] == clusterId[0] &&
          tailBytes[i + 1] == clusterId[1] &&
          tailBytes[i + 2] == clusterId[2] &&
          tailBytes[i + 3] == clusterId[3]) {
        int pos = i + 4;
        final clusterSize = _readVintSize(tailBytes, pos);
        if (clusterSize == null) continue;
        pos += clusterSize.vintLength;

        int? clusterTimecode;
        int maxBlockRelTime = 0;

        final clusterEnd = (clusterSize.value >= 0 && pos + clusterSize.value <= tailBytes.length)
            ? pos + clusterSize.value
            : tailBytes.length;

        final searchLimit = math.min(clusterEnd, pos + 65536);
        while (pos < searchLimit - 2) {
          final elId = _readVintId(tailBytes, pos);
          if (elId == null) break;
          pos += elId.vintLength;

          final elSize = _readVintSize(tailBytes, pos);
          if (elSize == null || elSize.value < 0) break;
          pos += elSize.vintLength;

          if (elId.value == 0xE7) {
            // Timecode
            clusterTimecode = _readUint(tailBytes, pos, elSize.value);
          } else if (elId.value == 0xA3 || elId.value == 0xA0) {
            // SimpleBlock or BlockGroup
            final trackVint = _readVintSize(tailBytes, pos);
            if (trackVint != null && pos + trackVint.vintLength + 2 <= tailBytes.length) {
              final relOffset = pos + trackVint.vintLength;
              final bd = ByteData.sublistView(tailBytes, relOffset, relOffset + 2);
              final relTime = bd.getInt16(0, Endian.big);
              if (relTime > maxBlockRelTime) {
                maxBlockRelTime = relTime;
              }
            }
          }
          pos += elSize.value;
        }

        if (clusterTimecode != null && clusterTimecode > 0) {
          final finalTimecode = clusterTimecode + maxBlockRelTime;
          final durSec = (finalTimecode * timecodeScale) / 1000000000.0;
          if (durSec > 0 && durSec.isFinite) {
            return durSec;
          }
        }
      }
    }
    return null;
  }

  static int _findSubsequence(Uint8List bytes, List<int> pattern, {int startIndex = 0}) {
    if (bytes.length < pattern.length) return -1;
    final limit = bytes.length - pattern.length;
    for (int i = startIndex; i <= limit; i++) {
      bool match = true;
      for (int j = 0; j < pattern.length; j++) {
        if (bytes[i + j] != pattern[j]) {
          match = false;
          break;
        }
      }
      if (match) return i;
    }
    return -1;
  }

  static ({int value, int vintLength})? _readVintId(Uint8List bytes, int offset) {
    if (offset >= bytes.length) return null;
    final first = bytes[offset];
    int mask = 0x80;
    int len = 1;
    while (len <= 4 && (first & mask) == 0) {
      mask >>= 1;
      len++;
    }
    if (len > 4 || offset + len > bytes.length) return null;
    int id = 0;
    for (int i = 0; i < len; i++) {
      id = (id << 8) | bytes[offset + i];
    }
    return (value: id, vintLength: len);
  }

  static ({int value, int vintLength})? _readVintSize(Uint8List bytes, int offset) {
    if (offset >= bytes.length) return null;
    final first = bytes[offset];
    int mask = 0x80;
    int len = 1;
    while (len <= 8 && (first & mask) == 0) {
      mask >>= 1;
      len++;
    }
    if (len > 8 || offset + len > bytes.length) return null;
    int size = (first & ~mask);
    for (int i = 1; i < len; i++) {
      size = (size << 8) | bytes[offset + i];
    }
    return (value: size, vintLength: len);
  }

  static double? _readFloat(Uint8List bytes, int offset, int size) {
    if (offset + size > bytes.length) return null;
    final bd = ByteData.sublistView(bytes, offset, offset + size);
    if (size == 4) return bd.getFloat32(0, Endian.big);
    if (size == 8) return bd.getFloat64(0, Endian.big);
    return null;
  }

  static int? _readUint(Uint8List bytes, int offset, int size) {
    if (offset + size > bytes.length) return null;
    int val = 0;
    for (int i = 0; i < size; i++) {
      val = (val << 8) | bytes[offset + i];
    }
    return val;
  }
}
