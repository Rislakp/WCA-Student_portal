import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/course_service.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'student-jwt';

  @override
  Future<UserModel?> getCurrentUser() async => null;

  @override
  Future<UserModel?> fetchUserProfile() async => null;
}

void main() {
  test('does not fall back to stale faculty after instructor is unassigned', () {
    final removedInstructor = CourseModel.fromJson({
      'id': 'course-a',
      'title': 'Course A',
      'instructor': null,
      'faculty': 'Former Instructor',
    });
    final currentInstructor = CourseModel.fromJson({
      'id': 'course-b',
      'title': 'Course B',
      'faculty': {'name': 'Current Instructor'},
    });

    expect(removedInstructor.instructor, isEmpty);
    expect(currentInstructor.instructor, 'Current Instructor');
  });

  test('parses modules and content items beside nested course data', () async {
    final service = CourseService(
      authService: _FakeAuthService(),
      client: MockClient((request) async {
        expect(request.url.path, '/api/student/courses/course-db-id/learn');
        expect(request.headers['Authorization'], 'Bearer student-jwt');
        return http.Response(
          '{"success":true,"data":{"course":{"_id":"course-db-id",'
          '"title":"Materia Medica","modules":[]},"modules":[{"_id":"module-1",'
          '"title":"Foundations","lessons":[{"_id":"lesson-1",'
          '"title":"Introduction","contentItems":[{"_id":"video-1",'
          '"mediaType":"video/mp4","s3Key":"videos/intro.mp4",'
          '"storageProvider":"s3"},{"_id":"pdf-1",'
          '"mediaType":"application/pdf","s3Key":"notes/intro.pdf",'
          '"storageProvider":"s3"}]}]}]}}',
          200,
        );
      }),
    );

    final course = await service.getCourseById('course-db-id');
    expect(course, isNotNull);
    expect(course!.id, 'course-db-id');
    expect(course.modules, hasLength(1));
    final lesson = course.modules.single['lessons'].single;
    expect(lesson['videoParts'].single['s3Key'], 'videos/intro.mp4');
    expect(lesson['studyMaterials'].single['s3Key'], 'notes/intro.pdf');
  });

  test('preserves forbidden curriculum response instead of returning empty',
      () async {
    var requestCount = 0;
    final service = CourseService(
      authService: _FakeAuthService(),
      client: MockClient((_) async {
        requestCount++;
        return http.Response('{"message":"Course access denied"}', 403);
      }),
    );

    await expectLater(
      service.getCourseById('course-db-id'),
      throwsA(isA<Exception>().having(
        (error) => error.toString(),
        'message',
        contains('do not have access'),
      )),
    );
    expect(requestCount, 1);
  });

  test('curriculumRequestTimeout is bounded to allow for Render cold starts', () {
    expect(CourseService.curriculumRequestTimeout.inSeconds, greaterThanOrEqualTo(30));
    expect(CourseService.curriculumRequestTimeout.inSeconds, lessThanOrEqualTo(60));
  });

  test('getCourseById falls through to alternate candidate URL on 404', () async {
    final requestedPaths = <String>[];
    final service = CourseService(
      authService: _FakeAuthService(),
      client: MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path.contains('/student/courses/')) {
          return http.Response('{"message":"Not found"}', 404);
        }
        return http.Response(
          '{"success":true,"data":{"course":{"_id":"course-alt-id","title":"Fallback Course"},"modules":[]}}',
          200,
        );
      }),
    );

    final course = await service.getCourseById('course-alt-id');
    expect(course, isNotNull);
    expect(course!.title, 'Fallback Course');
    expect(requestedPaths.length, greaterThanOrEqualTo(2));
  });

  test('getCourseById deduplicates simultaneous in-flight requests', () async {
    CourseService.clearInFlightCourseById();
    var backendCalls = 0;
    final service = CourseService(
      authService: _FakeAuthService(),
      client: MockClient((request) async {
        backendCalls++;
        await Future.delayed(const Duration(milliseconds: 50));
        return http.Response(
          '{"success":true,"data":{"course":{"_id":"course-dedup-id","title":"Dedup Course"},"modules":[]}}',
          200,
        );
      }),
    );

    final results = await Future.wait([
      service.getCourseById('course-dedup-id'),
      service.getCourseById('course-dedup-id'),
      service.getCourseById('course-dedup-id'),
    ]);

    expect(backendCalls, 1);
    expect(results[0]?.title, 'Dedup Course');
    expect(results[1]?.title, 'Dedup Course');
    expect(results[2]?.title, 'Dedup Course');
  });

  test('getCourseById transforms TimeoutException to helpful message', () async {
    CourseService.clearInFlightCourseById();
    final service = CourseService(
      authService: _FakeAuthService(),
      client: MockClient((_) async {
        throw TimeoutException('Connection timed out');
      }),
    );

    await expectLater(
      service.getCourseById('slow-course-id'),
      throwsA(isA<Exception>().having(
        (e) => e.toString(),
        'message',
        contains('timed out. Please check your connection and tap Retry.'),
      )),
    );
  });
}

