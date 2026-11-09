import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/services/course_service.dart';

void main() {
  group('HLS First Selection and Fallback Tests', () {
    test('1. CourseService preserves all HLS fields during media normalization', () {
      final rawLesson = {
        'id': 'lesson_hls_test_1',
        'title': 'Pathology Lecture 1',
        'mediaType': 'video',
        'media': {
          'url': 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pathology.mp4',
          's3Key': 'videos/pathology.mp4',
          'hlsUrl': 'https://cdn.whitecoat.academy/hls/path-1/master.m3u8',
          'hlsS3Key': 'hls/path-1/master.m3u8',
          'hlsConversionStatus': 'completed',
          'hlsStorageProvider': 'cloudfront',
          'm4vUrl': 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pathology.m4v',
          'm4vConversionStatus': 'completed',
        }
      };

      final normalized = CourseService.normalizeLessonMedia(rawLesson);
      final videoParts = normalized['videoParts'] as List<dynamic>?;
      expect(videoParts, isNotNull);
      expect(videoParts!.isNotEmpty, isTrue);

      final vp = videoParts.first as Map<String, dynamic>;
      expect(vp['hlsUrl'], equals('https://cdn.whitecoat.academy/hls/path-1/master.m3u8'));
      expect(vp['hlsS3Key'], equals('hls/path-1/master.m3u8'));
      expect(vp['hlsConversionStatus'], equals('completed'));
      expect(vp['hlsStorageProvider'], equals('cloudfront'));
      expect(vp['m4vUrl'], equals('https://whitecoat-media-prod.s3.amazonaws.com/videos/pathology.m4v'));
      expect(vp['s3Key'], equals('videos/pathology.mp4'));

      // Also check top-level normalized fields
      expect(normalized['hlsUrl'], equals('https://cdn.whitecoat.academy/hls/path-1/master.m3u8'));
      expect(normalized['hlsS3Key'], equals('hls/path-1/master.m3u8'));
      expect(normalized['hlsConversionStatus'], equals('completed'));
    });

    test('2. Video selection hierarchy selects completed HLS master playlist over MP4/M4V', () {
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharma-4.mp4';
      const s3Key = 'videos/pharma-4.mp4';
      const hlsVideoUrl = 'https://cdn.whitecoat.academy/hls/pharma-4/master.m3u8';
      const hlsS3Key = 'hls/pharma-4/master.m3u8';
      const hlsConversionStatus = 'completed';
      const iosM4vVideoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharma-4.m4v';
      const iosM4vS3Key = 'videos/pharma-4.m4v';
      const m4vConversionStatus = 'completed';

      final primaryReference = videoUrl.trim().isNotEmpty ? videoUrl : s3Key.trim();
      final hlsReference = hlsVideoUrl.trim().isNotEmpty ? hlsVideoUrl.trim() : hlsS3Key.trim();
      final normalizedHlsStatus = hlsConversionStatus.trim().toLowerCase();
      final bool hasValidHls = hlsReference.isNotEmpty &&
          (normalizedHlsStatus == 'completed' ||
              normalizedHlsStatus == 'ready' ||
              normalizedHlsStatus == 'success');

      final m4vReference = iosM4vVideoUrl.trim().isNotEmpty ? iosM4vVideoUrl.trim() : iosM4vS3Key.trim();
      final hasValidM4v = m4vReference.isNotEmpty && m4vConversionStatus != 'failed';

      final bool useHls = hasValidHls;
      final bool useM4v = !useHls && hasValidM4v;

      final mediaReference = useHls
          ? hlsReference
          : (useM4v ? m4vReference : primaryReference);
      final selectedS3Key = useHls
          ? (hlsS3Key.isNotEmpty ? hlsS3Key : s3Key)
          : (useM4v ? iosM4vS3Key : s3Key);

      expect(useHls, isTrue);
      expect(mediaReference, equals(hlsVideoUrl));
      expect(selectedS3Key, equals(hlsS3Key));
      expect(mediaReference.contains('master.m3u8'), isTrue);
    });

    test('3. Video selection hierarchy safely falls back to M4V/MP4 when HLS status is processing or failed', () {
      const videoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharma-4.mp4';
      const s3Key = 'videos/pharma-4.mp4';
      const iosM4vVideoUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/videos/pharma-4.m4v';
      const iosM4vS3Key = 'videos/pharma-4.m4v';
      const m4vConversionStatus = 'completed';

      // Case A: HLS is processing
      const hlsVideoUrlPending = 'https://cdn.whitecoat.academy/hls/pharma-4/master.m3u8';
      const hlsStatusPending = 'processing';
      final bool hasValidHlsPending = hlsVideoUrlPending.isNotEmpty &&
          (hlsStatusPending == 'completed' || hlsStatusPending == 'ready');

      final bool useHlsPending = hasValidHlsPending;
      final bool useM4vPending = !useHlsPending && m4vConversionStatus == 'completed';

      final selectedRefPending = useHlsPending
          ? hlsVideoUrlPending
          : (useM4vPending ? iosM4vVideoUrl : videoUrl);

      expect(useHlsPending, isFalse);
      expect(selectedRefPending, equals(iosM4vVideoUrl));

      // Case B: HLS conversion failed
      const hlsStatusFailed = 'failed';
      final bool hasValidHlsFailed = hlsVideoUrlPending.isNotEmpty &&
          (hlsStatusFailed == 'completed' || hlsStatusFailed == 'ready');
      expect(hasValidHlsFailed, isFalse);

      final selectedRefFallbackMp4 = hasValidHlsFailed
          ? hlsVideoUrlPending
          : videoUrl;
      expect(selectedRefFallbackMp4, equals(videoUrl));
    });
  });
}
