import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/course_detail_screen.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/course_service.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<String?> getToken() async => 'test-jwt';

  @override
  Future<UserModel?> getCurrentUser() async => null;

  @override
  Future<UserModel?> fetchUserProfile() async => null;
}

class _MockCourseProvider extends CourseProvider {
  final List<CourseModel> _enrolledCourses;

  _MockCourseProvider(this._enrolledCourses);

  @override
  List<CourseModel> get enrolledCourseObjects => _enrolledCourses;

  @override
  bool isEnrolled(CourseModel course) => true;

  @override
  bool get isLoading => false;

  @override
  Future<void> fetchCourses({bool forceRefresh = false}) async {}
}

Widget buildTestWidget({
  required CourseModel course,
  CourseService? courseService,
}) {
  final mockClient = MockClient((request) async {
    return http.Response(jsonEncode({
      'success': true,
      'data': course.toJson(),
    }), 200);
  });
  final cs = courseService ??
      CourseService(
        client: mockClient,
        authService: _FakeAuthService(),
      );

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<CourseProvider>(
        create: (_) => _MockCourseProvider([course]),
      ),
      Provider<CourseService>.value(value: cs),
    ],
    child: MaterialApp(
      home: CourseDetailScreen(
        course: course,
        courseService: cs,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Video Parts Authoritative Collection & Deduplication Tests', () {
    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
    });
    testWidgets(
        '1. One MP4 video + equivalent top-level M4V rendition = exactly one displayed part',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // Simulates the exact payload from course CRS-000080 lesson "video":
      // videoParts has 1 MP4 part, while top-level videoUrl is the M4V rendition.
      final course = CourseModel.fromJson({
        'id': 'CRS-000080',
        'courseId': 'CRS-000080',
        'title': 'Test Course',
        'modules': [
          {
            'id': 'mod-1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': '6af408cca41ceba036d2dcf4',
                'id': '6af408cca41ceba036d2dcf4',
                'lessonTitle': 'video',
                'lessonType': 'Recorded Video',
                'durationOrPages': '45 mins',
                'videoUrl': 'https://media.whitecoat.academy/videos/1794377388545-PHARMACY-4_ios.m4v?token=m4v-signature',
                's3Key': 'videos/1794377388545-PHARMACY-4.mp4',
                'videoS3Key': 'videos/1794377388545-PHARMACY-4.mp4',
                'videoParts': [
                  {
                    '_id': '6af408cca41ceba036d2dcf5',
                    'title': '1792646336243-cd382b58-PHARMACY-4.mp4',
                    'url': 'https://media.whitecoat.academy/videos/1794377388545-PHARMACY-4.mp4?token=mp4-signature',
                    's3Key': 'videos/1794377388545-PHARMACY-4.mp4',
                    'storageProvider': 's3',
                    'm4vUrl': 'https://media.whitecoat.academy/videos/1794377388545-PHARMACY-4_ios.m4v?token=m4v-signature',
                    'm4vS3Key': 'videos/1794377388545-PHARMACY-4_ios.m4v',
                  }
                ],
                'pdfNotes': [],
                'assignments': [],
                'attachments': []
              }
            ]
          }
        ]
      });

      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      // Expand module accordion to reveal lessons
      final moduleFinder = find.text('Module 1');
      if (moduleFinder.evaluate().isNotEmpty) {
        await tester.tap(moduleFinder.first);
        await tester.pumpAndSettle();
      }

      // Check that the uploaded file title is rendered
      expect(find.text('1792646336243-cd382b58-PHARMACY-4.mp4'), findsOneWidget);

      // Verify that the duplicate "video (45 mins)" part is NOT displayed as a second part
      expect(find.text('PART 1'), findsNothing);
      expect(find.text('PART 2'), findsNothing);

      // Verify "RECORDED VIDEO PARTS" count header does not indicate 2 parts
      expect(find.textContaining('RECORDED VIDEO PARTS (2)'), findsNothing);

      // Verify that there is exactly one play icon in the lesson item
      final playIcons = find.byIcon(Icons.play_circle_fill_rounded);
      expect(playIcons, findsOneWidget);
    });

    testWidgets(
        '2. Two genuine videoParts = two displayed parts with PART 1 and PART 2 badges',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // Simulates a genuine multi-part lesson with 2 parts uploaded by Admin
      final course = CourseModel.fromJson({
        'id': 'CRS-MULTI-01',
        'courseId': 'CRS-MULTI-01',
        'title': 'Multi Part Course',
        'modules': [
          {
            'id': 'mod-multi',
            'title': 'Module Multi',
            'lessons': [
              {
                '_id': 'l-multi',
                'id': 'l-multi',
                'lessonTitle': 'Organon Multi Lecture',
                'lessonType': 'Recorded Video',
                'durationOrPages': '90 mins',
                'videoUrl': 'https://media.whitecoat.academy/videos/part1.mp4',
                'videoParts': [
                  {
                    '_id': 'vp-1',
                    'title': 'Aphorisms 1 to 20',
                    'url': 'https://media.whitecoat.academy/videos/part1.mp4',
                    's3Key': 'videos/part1.mp4',
                    'storageProvider': 's3',
                  },
                  {
                    '_id': 'vp-2',
                    'title': 'Aphorisms 21 to 40',
                    'url': 'https://media.whitecoat.academy/videos/part2.mp4',
                    's3Key': 'videos/part2.mp4',
                    'storageProvider': 's3',
                  }
                ],
                'pdfNotes': [],
                'attachments': []
              }
            ]
          }
        ]
      });

      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      final moduleFinder = find.text('Module Multi');
      if (moduleFinder.evaluate().isNotEmpty) {
        await tester.tap(moduleFinder.first);
        await tester.pumpAndSettle();
      }

      // Both genuine parts must be rendered
      expect(find.text('Aphorisms 1 to 20'), findsOneWidget);
      expect(find.text('Aphorisms 21 to 40'), findsOneWidget);

      // Multi-part badges must be visible
      expect(find.text('PART 1'), findsOneWidget);
      expect(find.text('PART 2'), findsOneWidget);

      // Exactly two play icons for the two genuine parts
      expect(find.byIcon(Icons.play_circle_fill_rounded), findsNWidgets(2));
    });

    testWidgets(
        '3. Empty videoParts + valid videoUrl = one fallback part',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // Simulates a legacy lesson created without an explicit videoParts array
      final course = CourseModel.fromJson({
        'id': 'CRS-LEGACY-01',
        'courseId': 'CRS-LEGACY-01',
        'title': 'Legacy Course',
        'modules': [
          {
            'id': 'mod-legacy',
            'title': 'Module Legacy',
            'lessons': [
              {
                '_id': 'l-legacy',
                'id': 'l-legacy',
                'lessonTitle': 'Legacy Video Lecture',
                'lessonType': 'Recorded Video',
                'durationOrPages': '30 mins',
                'videoUrl': 'https://media.whitecoat.academy/videos/legacy_lecture.mp4',
                's3Key': 'videos/legacy_lecture.mp4',
                'videoParts': [],
                'pdfNotes': [],
                'attachments': []
              }
            ]
          }
        ]
      });

      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      final moduleFinder = find.text('Module Legacy');
      if (moduleFinder.evaluate().isNotEmpty) {
        await tester.tap(moduleFinder.first);
        await tester.pumpAndSettle();
      }

      // Exactly one video part is synthesized from the legacy videoUrl
      expect(find.text('Legacy Video Lecture'), findsWidgets);
      expect(find.byIcon(Icons.play_circle_fill_rounded), findsOneWidget);

      // No multi-part badges since it's a single video
      expect(find.text('PART 1'), findsNothing);
      expect(find.text('PART 2'), findsNothing);
    });

    testWidgets(
        '4. Existing playback functionality remains unaffected (tapping video tile functions correctly)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final course = CourseModel.fromJson({
        'id': 'CRS-PLAY-01',
        'courseId': 'CRS-PLAY-01',
        'title': 'Playback Test Course',
        'modules': [
          {
            'id': 'mod-play',
            'title': 'Module Play',
            'lessons': [
              {
                '_id': 'l-play',
                'id': 'l-play',
                'lessonTitle': 'Playback Lecture',
                'lessonType': 'Recorded Video',
                'durationOrPages': '50 mins',
                'videoParts': [
                  {
                    '_id': 'vp-play-1',
                    'title': 'Playback Part 1.mp4',
                    'url': 'https://media.whitecoat.academy/videos/playback.mp4',
                    's3Key': 'videos/playback.mp4',
                    'storageProvider': 's3',
                  }
                ],
                'pdfNotes': [],
                'attachments': []
              }
            ]
          }
        ]
      });

      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      final moduleFinder = find.text('Module Play');
      if (moduleFinder.evaluate().isNotEmpty) {
        await tester.tap(moduleFinder.first);
        await tester.pumpAndSettle();
      }

      // Locate the play action tile
      final playTileFinder = find.text('Playback Part 1.mp4');
      expect(playTileFinder, findsOneWidget);

      // Tap the video tile — verify that it handles user interaction without throwing
      await tester.tap(playTileFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
    });
  });
}
