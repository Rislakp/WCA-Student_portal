import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/utils/video_request_logger.dart';

/// Browser-safe metadata fallback resolver for uploaded video URLs.
/// Reads video duration via fast, bounded HTTP Range requests (EBML parsing for WebM)
/// without downloading the entire video file into memory or spawning competing video decoders.
class VideoMetadataResolver {
  VideoMetadataResolver._();
  static final VideoMetadataResolver instance = VideoMetadataResolver._();

  final Map<String, double> _durationCache = {};
  final Map<String, Future<double?>> _inFlightRequests = {};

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

  /// Clears the duration cache and any in-flight requests.
  void clearCache() {
    _durationCache.clear();
    _inFlightRequests.clear();
  }

  /// Asynchronously resolves duration in seconds from a video URL.
  /// Uses non-blocking, bounded HTTP Range requests that read only the initial 128 KB
  /// (and at most 512 KB for the tail cluster), deduplicating concurrent calls.
  Future<double?> resolveDuration(String url) async {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return null;

    if (_durationCache.containsKey(cleanUrl)) {
      return _durationCache[cleanUrl];
    }

    if (_inFlightRequests.containsKey(cleanUrl)) {
      return await _inFlightRequests[cleanUrl];
    }

    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      return null;
    }

    // Fast-path guard: EBML parsing is exclusively for Matroska / WebM containers (.webm, .mkv).
    // MP4, MOV, M4V, M3U8, etc. store duration natively in the moov atom / playlist manifests,
    // which the browser <video> element decodes natively; probing EBML on MP4 causes 640 KB
    // of wasteful HTTP range requests that compete with and delay initial video playback.
    final uri = Uri.tryParse(cleanUrl);
    final path = uri?.path.toLowerCase() ?? '';
    final isExplicitlyNonWebm = (path.endsWith('.mp4') ||
            path.endsWith('.mov') ||
            path.endsWith('.m4v') ||
            path.endsWith('.m3u8') ||
            path.endsWith('.ts')) &&
        !path.contains('.webm');
    if (isExplicitlyNonWebm) {
      return null;
    }

    final future = _resolveDurationInternal(cleanUrl);
    _inFlightRequests[cleanUrl] = future;
    try {
      final dur = await future;
      if (dur != null && dur > 0) {
        cacheDuration(cleanUrl, dur);
      }
      return dur;
    } finally {
      _inFlightRequests.remove(cleanUrl);
    }
  }

  Future<double?> _resolveDurationInternal(String url) async {
    try {
      final rangeDur = await _resolveDurationViaRangeRequests(url);
      if (rangeDur != null && rangeDur > 0) {
        return rangeDur;
      }
    } catch (e) {
      debugPrint('[VideoMetadataResolver] Range request EBML parser error: $e');
    }
    return null;
  }

  /// Fetches at most [maxBytes] from [uri] using an HTTP Range header.
  /// Even if the server returns 200 OK (ignoring Range), reading stops immediately
  /// once [maxBytes] have been received, closing the stream to avoid downloading full files.
  Future<Uint8List?> _fetchBoundedChunk(
    Uri uri, {
    required String rangeHeader,
    required int maxBytes,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final client = http.Client();
    final fetchStart = DateTime.now();
    int? statusCode;
    VideoRequestLogger.recordRequestStart(
      url: uri.toString(),
      initiator: 'metadata_probe',
      rangeHeader: rangeHeader,
    );
    try {
      final request = http.Request('GET', uri);
      request.headers['Range'] = rangeHeader;
      request.headers['Accept'] = 'video/webm,video/*,*/*';

      final response = await client.send(request).timeout(timeout);
      statusCode = response.statusCode;
      if (response.statusCode != 200 && response.statusCode != 206) {
        return null;
      }
      // If a suffix range was requested (bytes=-524288), server must return 206 Partial Content.
      // If server returned 200 OK, it ignored the suffix range and sent the head of the file.
      if (rangeHeader.startsWith('bytes=-') && response.statusCode != 206) {
        return null;
      }

      final List<int> collected = [];
      await for (final chunk in response.stream.timeout(timeout)) {
        final remaining = maxBytes - collected.length;
        if (chunk.length <= remaining) {
          collected.addAll(chunk);
        } else {
          collected.addAll(chunk.sublist(0, remaining));
          break;
        }
        if (collected.length >= maxBytes) {
          break;
        }
      }

      return Uint8List.fromList(collected);
    } catch (_) {
      return null;
    } finally {
      client.close();
      VideoRequestLogger.recordRequestEnd(
        url: uri.toString(),
        initiator: 'metadata_probe',
        startTime: fetchStart,
        statusCode: statusCode,
      );
    }
  }

  /// Fetches the WebM header (128 KB) and, if unindexed, the tail (512 KB) via bounded HTTP Range requests.
  Future<double?> _resolveDurationViaRangeRequests(String url) async {
    final uri = Uri.parse(url);

    // 1. Fetch initial 128 KB (bounded to at most 131,072 bytes)
    final headBytes = await _fetchBoundedChunk(
      uri,
      rangeHeader: 'bytes=0-131071',
      maxBytes: 131072,
      timeout: const Duration(seconds: 4),
    );

    if (headBytes != null && headBytes.isNotEmpty) {
      // Check if duration is specified in Info header element
      final headerDur = EbmlDurationParser.parseHeaderInfoDuration(headBytes);
      if (headerDur != null && headerDur > 0) {
        return headerDur;
      }
    }

    // 2. Fetch tail chunk (at most 512 KB) via RFC 7233 suffix range request: Range: bytes=-524288
    final tailBytes = await _fetchBoundedChunk(
      uri,
      rangeHeader: 'bytes=-524288',
      maxBytes: 524288,
      timeout: const Duration(seconds: 4),
    );

    if (tailBytes != null && tailBytes.isNotEmpty) {
      final tailDur = EbmlDurationParser.parseTailClusterDuration(
        headBytes ?? Uint8List(0),
        tailBytes,
      );
      if (tailDur != null && tailDur > 0) {
        return tailDur;
      }
    }

    return null;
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
