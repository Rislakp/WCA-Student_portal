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
    return http.Response('{"success": true, "data": {}}', 200);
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

  group('Meeting-Link-Only Lesson vs PDF Display Tests', () {
    testWidgets(
        '1. Meeting link only -> show only the meeting link (no PDF, no attachments)',
        (tester) async {
      // Simulates the exact backend payload observed for lesson "test"
      final course = CourseModel.fromJson({
        'id': 'c-test-1',
        'courseId': 'c-test-1',
        'title': 'Demo Adding',
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': 'l-test',
                'id': 'l-test',
                'lessonTitle': 'test',
                'lessonType': 'Live Class',
                'meetingUrl': 'https://meet.google.com/yrg-pvxm-bnu',
                // Backend populated legacy/fallback fields with the meeting link:
                'videoUrl': 'https://meet.google.com/yrg-pvxm-bnu',
                'fileUrl': 'https://meet.google.com/yrg-pvxm-bnu',
                'documentUrl': 'https://meet.google.com/yrg-pvxm-bnu',
                'pdfUrl': 'https://meet.google.com/yrg-pvxm-bnu',
                'path': 'https://meet.google.com/yrg-pvxm-bnu',
                'url': 'https://meet.google.com/yrg-pvxm-bnu',
                'videoParts': [],
                'pdfNotes': [],
                'attachments': [
                  {
                    'title': 'test',
                    'url': 'https://meet.google.com/yrg-pvxm-bnu',
                    'secure_url': 'https://meet.google.com/yrg-pvxm-bnu',
                  }
                ],
              }
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      // Ensure module card is visible and open if collapsed
      if (find.text('test').evaluate().isEmpty) {
        await tester.tap(find.text('Module 1'));
        await tester.pumpAndSettle();
      }

      // 1. Live Interactive Class Link MUST be displayed
      expect(find.text('Live Interactive Class Link'), findsOneWidget);
      expect(find.text('Google Meet'), findsOneWidget);

      // 2. PDF sections and synthesized files MUST NOT be displayed
      expect(find.text('PDF NOTES & STUDY DOCUMENTS'), findsNothing);
      expect(find.text('test_Notes.pdf'), findsNothing);
      expect(find.text('ATTACHMENTS & TASK WORKSHEETS'), findsNothing);
      expect(find.text('RECORDED VIDEO PARTS'), findsNothing);
    });

    testWidgets(
        '2. Meeting link plus a genuine associated PDF -> show both meeting link and PDF',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-test-2',
        'courseId': 'c-test-2',
        'title': 'Live with Notes',
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': 'l-live-pdf',
                'id': 'l-live-pdf',
                'lessonTitle': 'PART 1',
                'lessonType': 'Live Class',
                'meetingUrl': 'https://meet.google.com/abc-defg-hij',
                'pdfNotes': [
                  {
                    'title': 'RESPIRATORY SYSTEM LESSON 1.pdf',
                    'storageProvider': 's3',
                    's3Key': 'pdfs/respiratory-1.pdf',
                    'url':
                        'https://whitecoat-media-prod.s3.amazonaws.com/pdfs/respiratory-1.pdf',
                  }
                ],
              }
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      if (find.text('PART 1').evaluate().isEmpty) {
        await tester.tap(find.text('Module 1'));
        await tester.pumpAndSettle();
      }

      // Both meeting link AND genuine PDF must be visible
      expect(find.text('Live Interactive Class Link'), findsOneWidget);
      expect(find.text('PDF NOTES & STUDY DOCUMENTS'), findsOneWidget);
      expect(find.text('RESPIRATORY SYSTEM LESSON 1.pdf'), findsOneWidget);
    });

    testWidgets('3. PDF-only lesson -> show the PDF without meeting link',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-test-3',
        'courseId': 'c-test-3',
        'title': 'PDF Study Course',
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': 'l-pdf-only',
                'id': 'l-pdf-only',
                'lessonTitle': 'Study Module Docs',
                'lessonType': 'Document',
                'meetingUrl': '',
                'pdfNotes': [
                  {
                    'title': 'Organon Philosophy.pdf',
                    'storageProvider': 's3',
                    's3Key': 'pdfs/organon.pdf',
                    'url': 'https://example.com/organon.pdf',
                  }
                ],
              }
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      if (find.text('Study Module Docs').evaluate().isEmpty) {
        await tester.tap(find.text('Module 1'));
        await tester.pumpAndSettle();
      }

      expect(find.text('Live Interactive Class Link'), findsNothing);
      expect(find.text('PDF NOTES & STUDY DOCUMENTS'), findsOneWidget);
      expect(find.text('Organon Philosophy.pdf'), findsOneWidget);
    });

    testWidgets(
        'document sections retain functional View buttons without Download controls',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-document-actions',
        'courseId': 'c-document-actions',
        'title': 'Document Actions',
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': 'l-documents',
                'id': 'l-documents',
                'lessonTitle': 'Study Materials',
                'lessonType': 'Document',
                'pdfNotes': [
                  {
                    'title': 'Study Notes.pdf',
                    'url': 'https://example.com/study-notes.pdf',
                  }
                ],
                'attachments': [
                  {
                    'title': 'Worksheet.pdf',
                    'url': 'https://example.com/worksheet.pdf',
                    'type': 'PDF',
                  }
                ],
              }
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      if (find.text('Study Materials').evaluate().isEmpty) {
        await tester.tap(find.text('Module 1'));
        await tester.pumpAndSettle();
      }

      expect(find.text('PDF NOTES & STUDY DOCUMENTS'), findsOneWidget);
      expect(find.text('ATTACHMENTS & TASK WORKSHEETS'), findsOneWidget);
      expect(find.text('Study Notes.pdf'), findsOneWidget);
      expect(find.text('Worksheet.pdf'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'View'), findsNWidgets(2));
      expect(find.byIcon(Icons.download_rounded), findsNothing);
      final viewButtons = tester
          .widgetList<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'View'),
          )
          .toList();
      expect(viewButtons.every((button) => button.onPressed != null), isTrue);
    });

    testWidgets(
        'document sections preserve Play button for video while omitting Download buttons',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-video-and-docs',
        'courseId': 'c-video-and-docs',
        'title': 'Video and Documents Course',
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': 'l-mixed',
                'id': 'l-mixed',
                'lessonTitle': 'Comprehensive Lecture',
                'lessonType': 'Video',
                'videoParts': [
                  {
                    'title': 'Lecture Video Part 1',
                    'url': 'https://example.com/video1.mp4',
                    'duration': '15:00',
                  }
                ],
                'pdfNotes': [
                  {
                    'title': 'Lecture Notes.pdf',
                    'url': 'https://example.com/notes.pdf',
                  }
                ],
                'attachments': [
                  {
                    'title': 'Practice Sheet.pdf',
                    'url': 'https://example.com/sheet.pdf',
                    'type': 'PDF',
                  }
                ],
              }
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      if (find.text('Comprehensive Lecture').evaluate().isEmpty) {
        await tester.tap(find.text('Module 1'));
        await tester.pumpAndSettle();
      }

      // Video play button must exist and be visible
      expect(find.text('RECORDED VIDEO PARTS'), findsOneWidget);
      expect(find.text('Lecture Video Part 1'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Play'), findsOneWidget);

      // Document view buttons must exist and be visible
      expect(find.text('PDF NOTES & STUDY DOCUMENTS'), findsOneWidget);
      expect(find.text('ATTACHMENTS & TASK WORKSHEETS'), findsOneWidget);
      expect(find.text('Lecture Notes.pdf'), findsOneWidget);
      expect(find.text('Practice Sheet.pdf'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'View'), findsNWidgets(2));

      // No download buttons should be rendered
      expect(find.byIcon(Icons.download_rounded), findsNothing);
      expect(find.byIcon(Icons.file_download), findsNothing);
      expect(find.byIcon(Icons.download), findsNothing);
      expect(find.byTooltip(RegExp('Download', caseSensitive: false)),
          findsNothing);
    });

    testWidgets(
        '4. A legacy or fallback field containing only a meeting URL -> do not render a PDF',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-test-4',
        'courseId': 'c-test-4',
        'title': 'Legacy Fallback Meeting Test',
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': 'l-legacy',
                'id': 'l-legacy',
                'lessonTitle': 'Zoom Lecture',
                'lessonType': 'Live Class',
                'mediaUrlOrPath': 'https://zoom.us/j/1234567890',
                'fileOrLink': 'https://zoom.us/j/1234567890',
                'documentUrl': 'https://zoom.us/j/1234567890',
                'pdfUrl': 'https://zoom.us/j/1234567890',
                'meetingUrl': 'https://zoom.us/j/1234567890',
              }
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      if (find.text('Zoom Lecture').evaluate().isEmpty) {
        await tester.tap(find.text('Module 1'));
        await tester.pumpAndSettle();
      }

      expect(find.text('Live Interactive Class Link'), findsOneWidget);
      expect(find.text('Zoom'), findsOneWidget);
      expect(find.text('PDF NOTES & STUDY DOCUMENTS'), findsNothing);
      expect(find.text('Zoom Lecture_Notes.pdf'), findsNothing);
    });

    testWidgets(
        '5. Separate lessons with different resources -> do not leak documents between lessons',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-test-5',
        'courseId': 'c-test-5',
        'title': 'Multi-Lesson Resource Isolation',
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {
                '_id': 'l-1',
                'id': 'l-1',
                'lessonTitle': 'Live Only Meeting',
                'lessonType': 'Live Class',
                'meetingUrl': 'https://meet.google.com/aaa-bbbb-ccc',
                'pdfUrl': 'https://meet.google.com/aaa-bbbb-ccc',
                'videoParts': [],
                'pdfNotes': [],
                'attachments': [],
              },
              {
                '_id': 'l-2',
                'id': 'l-2',
                'lessonTitle': 'PDF Only Notes',
                'lessonType': 'Document',
                'meetingUrl': '',
                'pdfNotes': [
                  {
                    'title': 'Lesson Two Material.pdf',
                    's3Key': 'pdfs/lesson-2.pdf',
                    'url': 'https://example.com/lesson-2.pdf',
                  }
                ],
              },
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      if (find.text('Live Only Meeting').evaluate().isEmpty) {
        await tester.tap(find.text('Module 1'));
        await tester.pumpAndSettle();
      }

      // Lesson 1 check: Only 1 meeting link tile in the entire screen
      expect(find.text('Live Interactive Class Link'), findsOneWidget);
      expect(find.text('Live Only Meeting_Notes.pdf'), findsNothing);

      // Lesson 2 check: Only 1 PDF notes tile
      expect(find.text('PDF NOTES & STUDY DOCUMENTS'), findsOneWidget);
      expect(find.text('Lesson Two Material.pdf'), findsOneWidget);
    });
  });
}
