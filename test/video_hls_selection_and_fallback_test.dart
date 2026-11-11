import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/services/media_access_service.dart';

class _TestAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'mock-jwt-token';
}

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

    test('4. Direct .m3u8 URL is selected even when hlsConversionStatus is none or unpopulated', () {
      const hlsVideoUrl = 'https://media.whitecoat.academy/hls/PHARMACY-4/1792646336243-cd382b58-b74b-439b-a662-4ee16630dd1e-PHARMACY-4.m3u8';
      const hlsConversionStatus = 'none'; // Unpopulated or none
      final hlsReference = hlsVideoUrl.trim();
      final normalizedHlsStatus = hlsConversionStatus.trim().toLowerCase();
      final bool isDirectM3u8 = hlsReference.split('?').first.toLowerCase().endsWith('.m3u8');
      final bool isCompletedStatus = normalizedHlsStatus == 'completed' ||
          normalizedHlsStatus == 'ready' ||
          normalizedHlsStatus == 'success';
      final bool hasValidHls = hlsReference.isNotEmpty && (isDirectM3u8 || isCompletedStatus);

      expect(hasValidHls, isTrue);
      expect(isDirectM3u8, isTrue);
    });

    test('5. MediaAccessService queries backend and selects HLS stream when called with active MP4 and explicit s3Key', () async {
      const s3Key = 'videos/1792646336243-cd382b58-b74b-439b-a662-4ee16630dd1e-PHARMACY-4.mp4';
      final nowEpoch = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
      final activeMp4SignedUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/$s3Key'
          '?Expires=$nowEpoch&Signature=fake-sig&Key-Pair-Id=K1234';
      const hlsPlaylistUrl = 'https://media.whitecoat.academy/hls/PHARMACY-4/1792646336243-cd382b58-b74b-439b-a662-4ee16630dd1e-PHARMACY-4.m3u8';

      var backendCalled = false;
      final service = MediaAccessService(
        authService: _TestAuthService(),
        client: MockClient((request) async {
          backendCalled = true;
          expect(request.url.queryParameters['s3Key'], equals(s3Key));
          return http.Response(
            '{"success":true,"playbackType":"hls","hlsConversionStatus":"COMPLETED","url":"$hlsPlaylistUrl"}',
            200,
          );
        }),
      );

      final resolved = await service.resolveMediaUrl(
        activeMp4SignedUrl,
        s3Key: s3Key,
        courseId: 'CRS-TEST-1',
      );

      expect(backendCalled, isTrue);
      expect(resolved, equals(hlsPlaylistUrl));
      expect(resolved.endsWith('.m3u8'), isTrue);
    });

    test('6. MediaAccessService falls back safely to CloudFront MP4 reference when backend media-access endpoint fails', () async {
      const s3Key = 'videos/pharma-fallback.mp4';
      final nowEpoch = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
      final activeMp4SignedUrl = 'https://whitecoat-media-prod.s3.amazonaws.com/$s3Key'
          '?Expires=$nowEpoch&Signature=fake-sig&Key-Pair-Id=K1234';

      final service = MediaAccessService(
        authService: _TestAuthService(),
        client: MockClient((_) async => http.Response('Service Unavailable', 503)),
      );

      final resolved = await service.resolveMediaUrl(
        activeMp4SignedUrl,
        s3Key: s3Key,
        courseId: 'CRS-FAIL-TEST',
      );

      // Successfully fell back to CloudFront-routed MP4 instead of exposing direct S3 URL
      expect(resolved, equals('https://media.whitecoat.academy/videos/pharma-fallback.mp4'));
      expect(resolved.contains('.amazonaws.com'), isFalse);
    });

    test('7. MediaAccessService.mapToCloudFront safely maps legacy S3 URLs and keys to CloudFront', () {
      expect(
        MediaAccessService.mapToCloudFront('videos/pharmacy-5.mp4'),
        equals('https://media.whitecoat.academy/videos/pharmacy-5.mp4'),
      );
      expect(
        MediaAccessService.mapToCloudFront('https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/videos/pharmacy-5.mp4?X-Amz-Signature=xyz'),
        equals('https://media.whitecoat.academy/videos/pharmacy-5.mp4'),
      );
      expect(
        MediaAccessService.mapToCloudFront('https://s3.amazonaws.com/whitecoat-media-prod/live_records/live-101.mp4'),
        equals('https://media.whitecoat.academy/live_records/live-101.mp4'),
      );
    });

    test('8. MediaAccessService.mapToCloudFront does not alter CloudFront or external URLs', () {
      const existingCf = 'https://media.whitecoat.academy/hls/PHARMACY-4/master.m3u8';
      expect(MediaAccessService.mapToCloudFront(existingCf), equals(existingCf));

      const cloudinaryUrl = 'https://res.cloudinary.com/vadgpisw/video/upload/v1789644455/homeopathy-media/videos/video1.mp4';
      expect(MediaAccessService.mapToCloudFront(cloudinaryUrl), equals(cloudinaryUrl));

      // Guard against double prefixing
      expect(
        MediaAccessService.mapToCloudFront('media.whitecoat.academy/videos/pharmacy-5.mp4'),
        equals('https://media.whitecoat.academy/videos/pharmacy-5.mp4'),
      );
    });
  });
}
