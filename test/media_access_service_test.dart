import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/media_access_service.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'test-jwt';
}

class _CourseAuthService extends _FakeAuthService {
  @override
  Future<UserModel?> getCurrentUser() async => const UserModel(
        id: 'student-1',
        name: 'Student',
        email: 'student@example.test',
        role: 'student',
        courseId: '6abe7e5be80fc5c83f81749b',
      );
}

void main() {
  const videoKey =
      'videos/1790869459766-e523705a-Recording-2026-08-20-135459.mp4';
  const signedUrl =
      'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/$videoKey'
      '?X-Amz-Signature=test-signature&X-Amz-Expires=900';

  test('requests an uncached signed URL for an S3 key', () async {
    late http.Request receivedRequest;
    final service = MediaAccessService(
      authService: _FakeAuthService(),
      client: MockClient((request) async {
        receivedRequest = request;
        return http.Response(
          '{"success":true,"url":"$signedUrl"}',
          200,
        );
      }),
    );

    final result = await service.resolveVideoUrl(
      videoKey,
      storageProvider: 's3',
    );

    expect(result, signedUrl);
    expect(receivedRequest.url.path, endsWith('/s3-upload/media/access-url'));
    expect(receivedRequest.url.queryParameters['s3Key'], videoKey);
    expect(receivedRequest.headers['Authorization'], 'Bearer test-jwt');
  });

  test('refreshes URLs supplied as raw private S3 URLs', () async {
    var requestCount = 0;
    final service = MediaAccessService(
      authService: _FakeAuthService(),
      client: MockClient((request) async {
        requestCount++;
        expect(request.url.queryParameters['s3Key'], videoKey);
        return http.Response(
          '{"success":true,"url":"$signedUrl"}',
          200,
        );
      }),
    );

    final rawUrl =
        'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/$videoKey';
    expect(await service.resolveVideoUrl(rawUrl), signedUrl);
    expect(requestCount, 1);
  });

  test('leaves Cloudinary and legacy backend URLs unchanged', () async {
    final service = MediaAccessService(
      client: MockClient((_) async => throw StateError('Unexpected request')),
    );

    expect(
      await service.resolveVideoUrl('https://res.cloudinary.com/demo/video.mp4'),
      'https://res.cloudinary.com/demo/video.mp4',
    );
    expect(
      await service.resolveVideoUrl(
        'https://homeopathybackend-1.onrender.com/uploads/video.mp4',
      ),
      'https://homeopathybackend-1.onrender.com/uploads/video.mp4',
    );
  });

  test('does not fall back to a raw S3 URL when signing fails', () async {
    final service = MediaAccessService(
      authService: _FakeAuthService(),
      client: MockClient((_) async => http.Response('forbidden', 403)),
    );

    await expectLater(
      service.resolveVideoUrl(videoKey, storageProvider: 's3'),
      throwsA(isA<Exception>()),
    );
  });

  test('forceRefresh bypasses active signed URL check and cache to request fresh signed URL', () async {
    const expiredOrStaleSignedUrl =
        'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/$videoKey'
        '?X-Amz-Signature=old-sig&X-Amz-Expires=86400&X-Amz-Date=20261020T100000Z';
    const freshSignedUrl =
        'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/$videoKey'
        '?X-Amz-Signature=fresh-sig&X-Amz-Expires=900';

    var backendRequestCount = 0;
    final service = MediaAccessService(
      authService: _FakeAuthService(),
      client: MockClient((request) async {
        backendRequestCount++;
        expect(request.url.queryParameters['s3Key'], videoKey);
        return http.Response(
          '{"success":true,"url":"$freshSignedUrl"}',
          200,
        );
      }),
    );

    // With forceRefresh: true, it must not return the old URL even if query string says X-Amz-Expires=86400
    final result = await service.resolveMediaUrl(
      expiredOrStaleSignedUrl,
      forceRefresh: true,
    );

    expect(result, freshSignedUrl);
    expect(backendRequestCount, 1);
  });

  test('parses backend modules, lessons, and key-only video/PDF items', () async {
    const mongoCourseId = '6abe7e5be80fc5c83f81749b';
    final service = CourseService(
      authService: _CourseAuthService(),
      client: MockClient((request) async {
        expect(
          request.url.path,
          endsWith('/api/student/courses/$mongoCourseId/learn'),
        );
        return http.Response(
          '{"success":true,"data":{"course":{"_id":"$mongoCourseId","courseId":"CRS-000040","courseTitle":"Course","modules":[{"_id":"module-1","moduleName":"Module 1","lessons":[{"_id":"lesson-1","lessonTitle":"Lesson 1","videoParts":[{"storageProvider":"s3","s3Key":"videos/lesson.mp4","resourceType":"video","title":"lesson.mp4"}],"pdfNotes":[{"storageProvider":"s3","s3Key":"pdfs/notes.pdf","resourceType":"pdf","contentType":"application/pdf","title":"notes.pdf"}]}]}]},"progress":{}}}',
          200,
        );
      }),
    );

    final course = await service.getCourseById(mongoCourseId);

    expect(course, isNotNull);
    expect(course!.id, mongoCourseId);
    expect(course.moduleCount, 1);
    final modules = course.modules;
    expect(modules, hasLength(1));
    final lessons = modules.single['lessons'] as List;
    expect(lessons, hasLength(1));
    final lesson = lessons.single as Map;
    final videos = lesson['videoParts'] as List;
    final pdfs = lesson['pdfNotes'] as List;
    expect(videos, hasLength(1));
    expect((videos.single as Map)['s3Key'], 'videos/lesson.mp4');
    expect((videos.single as Map)['storageProvider'], 's3');
    expect(pdfs, hasLength(1));
    expect((pdfs.single as Map)['s3Key'], 'pdfs/notes.pdf');
    expect((pdfs.single as Map)['storageProvider'], 's3');
  });

  group('CloudFront Signed URL and Host Compatibility', () {
    test('extracts expiration from CloudFront canned policy signed URL', () {
      final nowEpoch = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
      final cfUrl =
          'https://media.whitecoat.academy/videos/test-video.mp4?Expires=$nowEpoch&Signature=fake-sig&Key-Pair-Id=KFAKE1234';

      final expiration = MediaAccessService.getSignedUrlExpiration(cfUrl);
      expect(expiration, isNotNull);
      expect(expiration!.millisecondsSinceEpoch ~/ 1000, nowEpoch);
      expect(MediaAccessService.isSignedUrlActive(cfUrl), isTrue);
    });

    test('extracts expiration from CloudFront custom policy signed URL', () {
      final nowEpoch = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 7200;
      final policyJson =
          '{"Statement":[{"Resource":"https://media.whitecoat.academy/*","Condition":{"DateLessThan":{"AWS:EpochTime":$nowEpoch}}}]}';
      final base64Policy = base64Url.encode(utf8.encode(policyJson));
      final cfUrl =
          'https://media.whitecoat.academy/videos/custom-policy.mp4?Policy=$base64Policy&Signature=fake-sig&Key-Pair-Id=KFAKE1234';

      final expiration = MediaAccessService.getSignedUrlExpiration(cfUrl);
      expect(expiration, isNotNull);
      expect(expiration!.millisecondsSinceEpoch ~/ 1000, nowEpoch);
      expect(MediaAccessService.isSignedUrlActive(cfUrl), isTrue);
    });

    test('detects expired CloudFront signed URL', () {
      final pastEpoch = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) - 300;
      final cfUrl =
          'https://d111111abcdef8.cloudfront.net/videos/old-video.mp4?Expires=$pastEpoch&Signature=fake-sig&Key-Pair-Id=KFAKE1234';

      final expiration = MediaAccessService.getSignedUrlExpiration(cfUrl);
      expect(expiration, isNotNull);
      expect(MediaAccessService.isSignedUrlActive(cfUrl), isFalse);
    });

    test('resolves S3 key from media.whitecoat.academy and cloudfront.net CDN URLs', () async {
      var backendCallCount = 0;
      const expectedKey = 'videos/recorded-lecture-2026.mp4';
      const freshSignedUrl =
          'https://media.whitecoat.academy/$expectedKey?Expires=1893456000&Signature=fresh-sig&Key-Pair-Id=KFAKE1234';

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          backendCallCount++;
          expect(request.url.queryParameters['s3Key'], expectedKey);
          return http.Response(
            '{"success":true,"url":"$freshSignedUrl"}',
            200,
          );
        }),
      );

      // Raw CloudFront custom domain URL (unsigned or needing refresh)
      const rawCfCustomUrl = 'https://media.whitecoat.academy/videos/recorded-lecture-2026.mp4';
      final res1 = await service.resolveVideoUrl(rawCfCustomUrl, forceRefresh: true);
      expect(res1, freshSignedUrl);

      // Raw cloudfront.net distribution URL
      const rawCfDistUrl = 'https://d5b4d735925be.cloudfront.net/videos/recorded-lecture-2026.mp4';
      final res2 = await service.resolveVideoUrl(rawCfDistUrl, forceRefresh: true);
      expect(res2, freshSignedUrl);

      expect(backendCallCount, 2);
    });

    test('retains active CloudFront signed URL directly without backend roundtrip', () async {
      final nowEpoch = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 1800;
      final activeCfUrl =
          'https://media.whitecoat.academy/videos/active.mp4?Expires=$nowEpoch&Signature=active-sig&Key-Pair-Id=KFAKE1234';

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((_) async => throw StateError('Backend must not be called')),
      );

      final result = await service.resolveVideoUrl(activeCfUrl);
      expect(result, activeCfUrl);
    });

    test('routes signed S3 video URL through backend resolver to convert to CloudFront/HLS', () async {
      final now = DateTime.now().toUtc();
      final dateStr = '${now.year.toString().padLeft(4, '0')}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}T'
          '${now.hour.toString().padLeft(2, '0')}'
          '${now.minute.toString().padLeft(2, '0')}'
          '${now.second.toString().padLeft(2, '0')}Z';

      // Presigned direct S3 MP4 URL with valid SigV4 signature
      final activeS3Mp4 =
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/videos/lecture-1.mp4'
          '?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20261110%2Fus-east-1%2Fs3%2Faws4_request'
          '&X-Amz-Date=$dateStr&X-Amz-Expires=3600&X-Amz-Signature=dummy-signature';

      expect(MediaAccessService.isSignedUrlActive(activeS3Mp4), isTrue);

      const hlsCloudFrontUrl =
          'https://media.whitecoat.academy/hls/lecture-1/master.m3u8?Expires=1893456000&Signature=cf-sig&Key-Pair-Id=KCF123';

      var backendCalled = false;
      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          backendCalled = true;
          expect(request.url.queryParameters['s3Key'], 'videos/lecture-1.mp4');
          return http.Response(
            '{"success":true,"url":"$hlsCloudFrontUrl"}',
            200,
          );
        }),
      );

      final resolved = await service.resolveVideoUrl(activeS3Mp4);
      expect(backendCalled, isTrue);
      expect(resolved, hlsCloudFrontUrl);
    });
  });
}
