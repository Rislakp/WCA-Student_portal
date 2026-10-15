import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/services/media_access_service.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'test-jwt-token';
}

class _CourseAuthService extends _FakeAuthService {
  @override
  Future<UserModel?> getCurrentUser() async => const UserModel(
        id: 'student-test-id',
        name: 'Student Tester',
        email: 'tester@whitecoat.academy',
        role: 'student',
        courseId: '6aab7ed254d18fda4f673a08',
      );
}

void main() {
  group('MediaAccessService - PDF Resolution (New vs Old)', () {
    const freshSignedUrl =
        'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/pdfs/signed.pdf?X-Amz-Expires=900&X-Amz-Signature=test-signature';

    test('resolves newly uploaded S3 PDF with explicit s3Key and storageProvider', () async {
      const newPdfKey =
          'pdfs/1791954076419-f4d08597-aff7-4a8d-853d-dc12fdf4b591-RESPIRATORY-SYSTEM-LESSON-1.pdf';
      late http.Request sentRequest;

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            '{"success":true,"url":"$freshSignedUrl"}',
            200,
          );
        }),
      );

      final result = await service.resolveMediaUrl(
        '',
        s3Key: newPdfKey,
        storageProvider: 's3',
      );

      expect(result, freshSignedUrl);
      expect(sentRequest.url.queryParameters['s3Key'], newPdfKey);
    });

    test('resolves old legacy PDF with omitted storageProvider when key is in url', () async {
      const oldPdfKey = 'pdfs/pharmacy note pt 1.docx (1).pdf';
      late http.Request sentRequest;

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            '{"success":true,"url":"$freshSignedUrl"}',
            200,
          );
        }),
      );

      final result = await service.resolveMediaUrl(
        oldPdfKey,
        s3Key: null,
        storageProvider: null,
      );

      expect(result, freshSignedUrl);
      expect(sentRequest.url.queryParameters['s3Key'], oldPdfKey);
    });

    test('resolves old PDF that stored an expired full AWS S3 presigned URL', () async {
      const expiredUrl =
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/pdfs/1791352311838-89793132-84da-4458-ba6b-640167c6ebc8-MM-exam-1.pdf?X-Amz-Date=20261007T055518Z&X-Amz-Expires=900&X-Amz-Signature=old-sig';
      const expectedKey =
          'pdfs/1791352311838-89793132-84da-4458-ba6b-640167c6ebc8-MM-exam-1.pdf';
      late http.Request sentRequest;

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            '{"success":true,"url":"$freshSignedUrl"}',
            200,
          );
        }),
      );

      final result = await service.resolveMediaUrl(
        expiredUrl,
        s3Key: null,
        storageProvider: null,
      );

      expect(result, freshSignedUrl);
      expect(sentRequest.url.queryParameters['s3Key'], expectedKey);
    });

    test('resolves legacy /uploads/ URL through backend when verified S3 object is returned', () async {
      const legacyUrl = 'https://homeopathybackend-1.onrender.com/uploads/Pharmacy OCT 6.pdf';
      late http.Request sentRequest;

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            '{"success":true,"url":"$freshSignedUrl","s3Key":"pdfs/verified-pharmacy.pdf"}',
            200,
          );
        }),
      );

      final result = await service.resolveMediaUrl(legacyUrl);
      expect(result, freshSignedUrl);
      expect(sentRequest.url.queryParameters['s3Key'], legacyUrl);
    });

    test('throws clear exception for unverified legacy /uploads/ URL when backend returns 404', () async {
      const unverifiedUrl = 'https://homeopathybackend-1.onrender.com/uploads/unverified.pdf';

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          return http.Response(
            '{"success":false,"message":"This legacy document is no longer available on the server and has no verified S3 backup."}',
            404,
          );
        }),
      );

      expect(
        () => service.resolveMediaUrl(unverifiedUrl),
        throwsA(
          predicate(
            (e) => e.toString().contains('no longer available on the server'),
          ),
        ),
      );
    });

    test('throws clear exception for unauthorized student attempting to access media', () async {
      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          return http.Response(
            '{"success":false,"message":"You do not have access to this course."}',
            403,
          );
        }),
      );

      expect(
        () => service.resolveMediaUrl(
          '',
          s3Key: 'pdfs/private.pdf',
          storageProvider: 's3',
        ),
        throwsA(
          predicate(
            (e) => e.toString().contains('You do not have access to this course media'),
          ),
        ),
      );
    });

    test('falls back safely for non-S3 external URLs without breaking', () async {
      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((_) async => throw StateError('Should not be called')),
      );

      const externalUrl = 'https://example.com/some-doc.pdf';
      final result = await service.resolveMediaUrl(externalUrl);
      expect(result, externalUrl);
    });

    test('resolves course attachment with explicit courseId query parameter', () async {
      const attKey = 'pdfs/1791375394654-55f4eb12-7b22-4f11-b31a-b7e8f63c2f98-Pharmacy-OCT-6.pdf';
      const courseId = 'CRS-000070';
      late http.Request sentRequest;

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            '{"success":true,"url":"$freshSignedUrl"}',
            200,
          );
        }),
      );

      final result = await service.resolveMediaUrl(
        '',
        s3Key: attKey,
        storageProvider: 's3',
        courseId: courseId,
      );

      expect(result, freshSignedUrl);
      expect(sentRequest.url.queryParameters['s3Key'], attKey);
      expect(sentRequest.url.queryParameters['courseId'], courseId);
    });

    test('resolves legacy course attachment /uploads/ with courseId query parameter', () async {
      const legacyAttUrl = 'https://api.whitecoat.academy/uploads/Pharmacy OCT 6.docx.pdf';
      const courseId = 'CRS-000070';
      late http.Request sentRequest;

      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            '{"success":true,"url":"$freshSignedUrl","s3Key":"pdfs/1791375394654-55f4eb12-7b22-4f11-b31a-b7e8f63c2f98-Pharmacy-OCT-6.pdf"}',
            200,
          );
        }),
      );

      final result = await service.resolveMediaUrl(
        legacyAttUrl,
        courseId: courseId,
      );

      expect(result, freshSignedUrl);
      expect(sentRequest.url.queryParameters['s3Key'], legacyAttUrl);
      expect(sentRequest.url.queryParameters['courseId'], courseId);
    });
  });

  group('CourseService - Media Normalization for Legacy Data', () {
    test('normalizes legacy PDF without storageProvider into S3 item', () async {
      const courseId = '6aab7ed254d18fda4f673a08';
      final service = CourseService(
        authService: _CourseAuthService(),
        client: MockClient((request) async {
          return http.Response(
            '{"success":true,"data":{"course":{"_id":"$courseId","courseId":"CRS-001","courseTitle":"AIAPGET","modules":[{"_id":"m1","moduleName":"Mod 1","lessons":[{"_id":"l1","lessonTitle":"Lesson 1","pdfNotes":[{"url":"pdfs/legacy-note.pdf","title":"Legacy Note"}]}]}]},"progress":{}}}',
            200,
          );
        }),
      );

      final course = await service.getCourseById(courseId);
      expect(course, isNotNull);
      final modules = course!.modules;
      final lesson = (modules.first['lessons'] as List).first as Map;
      final pdfs = lesson['pdfNotes'] as List;
      final pdfItem = pdfs.first as Map;

      expect(pdfItem['s3Key'], 'pdfs/legacy-note.pdf');
      expect(pdfItem['storageProvider'], 's3');
    });

    test('normalizes legacy PDF with expired S3 URL into clean S3 key', () async {
      const courseId = '6aab7ed254d18fda4f673a08';
      const expiredUrl =
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/pdfs/expired-lesson.pdf?X-Amz-Signature=abc';
      final service = CourseService(
        authService: _CourseAuthService(),
        client: MockClient((request) async {
          return http.Response(
            '{"success":true,"data":{"course":{"_id":"$courseId","courseId":"CRS-001","courseTitle":"AIAPGET","modules":[{"_id":"m1","moduleName":"Mod 1","lessons":[{"_id":"l1","lessonTitle":"Lesson 1","attachments":[{"url":"$expiredUrl","title":"Expired Attachment"}]}]}]},"progress":{}}}',
            200,
          );
        }),
      );

      final course = await service.getCourseById(courseId);
      expect(course, isNotNull);
      final modules = course!.modules;
      final lesson = (modules.first['lessons'] as List).first as Map;
      final attachments = lesson['attachments'] as List;
      final item = attachments.first as Map;

      expect(item['s3Key'], 'pdfs/expired-lesson.pdf');
      expect(item['storageProvider'], 's3');
    });
  });

  group('MediaAccessService - Performance & De-duplication Tests', () {
    test('isSignedUrlActive returns true for freshly generated S3 signed URL with future expiry', () {
      final now = DateTime.now().toUtc();
      final year = now.year.toString().padLeft(4, '0');
      final month = now.month.toString().padLeft(2, '0');
      final day = now.day.toString().padLeft(2, '0');
      final hour = now.hour.toString().padLeft(2, '0');
      final minute = now.minute.toString().padLeft(2, '0');
      final second = now.second.toString().padLeft(2, '0');
      final amzDate = '${year}${month}${day}T${hour}${minute}${second}Z';

      final activeUrl =
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/pdfs/sample.pdf?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIA/20261015/us-east-1/s3/aws4_request&X-Amz-Date=$amzDate&X-Amz-Expires=3600&X-Amz-Signature=123456';

      expect(MediaAccessService.isSignedUrlActive(activeUrl), isTrue);
    });

    test('isSignedUrlActive returns false for expired S3 signed URL', () {
      const expiredUrl =
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/pdfs/sample.pdf?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIA/20261015/us-east-1/s3/aws4_request&X-Amz-Date=20200101T000000Z&X-Amz-Expires=900&X-Amz-Signature=123456';

      expect(MediaAccessService.isSignedUrlActive(expiredUrl), isFalse);
    });

    test('resolveMediaUrl skips backend API call when URL is already an active signed S3 URL', () async {
      final now = DateTime.now().toUtc();
      final amzDate =
          '${now.year.toString().padLeft(4, '0')}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}T${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}Z';
      final activeSignedUrl =
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/pdfs/fast.pdf?X-Amz-Date=$amzDate&X-Amz-Expires=3600&X-Amz-Signature=fresh';

      var networkCallMade = false;
      final service = MediaAccessService(
        authService: _FakeAuthService(),
        client: MockClient((_) async {
          networkCallMade = true;
          return http.Response('{"success":true,"url":"unused"}', 200);
        }),
      );

      final result = await service.resolveMediaUrl(activeSignedUrl);

      expect(result, activeSignedUrl);
      expect(networkCallMade, isFalse, reason: 'Must not call API if URL is already actively signed');
    });
  });
}
