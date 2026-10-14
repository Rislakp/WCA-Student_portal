import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/course_detail_screen.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/models/course_progress_model.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final Map<String, CourseModel> testCoursesMap = {};

  group('Course Duration Parsing & Model Tests', () {
    test(
        'parseDurationToMinutes parses numbers and various string formats correctly',
        () {
      expect(CourseModel.parseDurationToMinutes(10), 10.0);
      expect(CourseModel.parseDurationToMinutes(15.5), 15.5);
      expect(CourseModel.parseDurationToMinutes('20'), 20.0);
      expect(CourseModel.parseDurationToMinutes('30 mins'), 30.0);
      expect(CourseModel.parseDurationToMinutes('45 minutes'), 45.0);
      expect(CourseModel.parseDurationToMinutes('1 hr'), 60.0);
      expect(CourseModel.parseDurationToMinutes('1.5 hrs'), 90.0);
      expect(CourseModel.parseDurationToMinutes('2 hours'), 120.0);
      expect(CourseModel.parseDurationToMinutes('1 hr 30 mins'), 90.0);
      expect(CourseModel.parseDurationToMinutes('01:30:00'), 90.0);
      expect(CourseModel.parseDurationToMinutes('10:30'), 10.5);
    });

    test(
        'parseDurationToMinutes safely handles null, empty, negative, or invalid formats',
        () {
      expect(CourseModel.parseDurationToMinutes(null), 0.0);
      expect(CourseModel.parseDurationToMinutes(''), 0.0);
      expect(CourseModel.parseDurationToMinutes(-10), 0.0);
      expect(CourseModel.parseDurationToMinutes('Self-paced'), 0.0);
      expect(CourseModel.parseDurationToMinutes('Unknown'), 0.0);
    });

    test(
        'effectiveDurationMinutes calculates sum of lessons (Prompt Example: 10 + 20 + 30 = 60m / 1.0 hrs)',
        () {
      final course = CourseModel.fromJson({
        'id': 'course-1',
        'title': 'Homeopathy Basics',
        'instructor': 'Dr. Smith',
        'price': 0,
        'students': 10,
        'modules': [
          {
            'id': 'mod-1',
            'title': 'Module 1',
            'lessons': [
              {'id': 'les-1', 'title': 'Lesson 1', 'durationMinutes': 10},
              {'id': 'les-2', 'title': 'Lesson 2', 'durationMinutes': 20},
              {'id': 'les-3', 'title': 'Lesson 3', 'durationMinutes': 30},
            ],
          }
        ],
      });

      expect(course.effectiveDurationMinutes, 60.0);
      expect(course.effectiveDurationMinutes / 60.0, 1.0);
    });

    test('direct totalDurationMinutes takes precedence when present', () {
      final course = CourseModel.fromJson({
        'id': 'course-2',
        'title': 'Advanced Repertory',
        'instructor': 'Dr. Hahnemann',
        'price': 0,
        'students': 50,
        'totalDurationMinutes': 90,
        'modules': [
          {
            'id': 'mod-1',
            'title': 'Module 1',
            'lessons': [
              {'id': 'les-1', 'title': 'Lesson 1', 'durationMinutes': 10},
            ],
          }
        ],
      });

      expect(course.totalDurationMinutes, 90.0);
      expect(course.effectiveDurationMinutes, 90.0);
      expect(course.effectiveDurationMinutes / 60.0, 1.5);
    });

    test('CourseProgressModel parses totalDurationMinutes correctly', () {
      final progress = CourseProgressModel.fromJson({
        'courseId': 'course-3',
        'totalDurationMinutes': 120,
        'totalItems': 10,
        'completedItems': 5,
      });

      expect(progress.totalDurationMinutes, 120.0);
    });

    test(
        'formatDurationMinutes formats 0, 1, 30, 45, 60, 90, 120, 150, 230 minutes correctly',
        () {
      // 0 minutes -> 0 mins
      expect(CourseModel.formatDurationMinutes(0), '0 mins');
      expect(CourseModel.formatDurationMinutes(0.0), '0 mins');
      expect(CourseModel.formatDurationMinutes(null), '0 mins');
      expect(CourseModel.formatDurationMinutes(-10), '0 mins');

      // 1 minute -> 1 min (singular)
      expect(CourseModel.formatDurationMinutes(1), '1 min');
      expect(CourseModel.formatDurationMinutes(1.0), '1 min');

      // 30 minutes -> 30 mins
      expect(CourseModel.formatDurationMinutes(30), '30 mins');
      expect(CourseModel.formatDurationMinutes(30.0), '30 mins');

      // 45 minutes -> 45 mins
      expect(CourseModel.formatDurationMinutes(45), '45 mins');

      // 60 minutes -> 1 hr (singular hr)
      expect(CourseModel.formatDurationMinutes(60), '1 hr');

      // 90 minutes -> 1 hr 30 mins (singular hr, plural mins)
      expect(CourseModel.formatDurationMinutes(90), '1 hr 30 mins');

      // 120 minutes -> 2 hrs (plural hrs)
      expect(CourseModel.formatDurationMinutes(120), '2 hrs');

      // 150 minutes -> 2 hrs 30 mins
      expect(CourseModel.formatDurationMinutes(150), '2 hrs 30 mins');

      // 230 minutes -> 3 hrs 50 mins
      expect(CourseModel.formatDurationMinutes(230), '3 hrs 50 mins');
    });

    test('formatDurationMinutes handles singular and plural labels accurately',
        () {
      // Singular hr and singular min
      expect(CourseModel.formatDurationMinutes(61), '1 hr 1 min');

      // Singular hr and plural mins
      expect(CourseModel.formatDurationMinutes(62), '1 hr 2 mins');

      // Plural hrs and singular min
      expect(CourseModel.formatDurationMinutes(121), '2 hrs 1 min');

      // Plural hrs and plural mins
      expect(CourseModel.formatDurationMinutes(122), '2 hrs 2 mins');

      // Top-level helper formatCourseDuration
      expect(formatCourseDuration(90), '1 hr 30 mins');
    });

    test('CourseModel.formattedDuration getter uses formatDurationMinutes', () {
      final course = CourseModel.fromJson({
        'id': 'c-getter',
        'title': 'Repertory',
        'instructor': 'Dr. Kent',
        'price': 0,
        'totalDurationMinutes': 150,
      });

      expect(course.formattedDuration, '2 hrs 30 mins');
    });
  });

  group('Course Detail Screen - Total Duration Display Widget Tests', () {
    Widget buildTestWidget({
      required CourseModel course,
      CourseService? courseService,
    }) {
      testCoursesMap[course.id] = course;
      testCoursesMap[course.courseId] = course;

      final fakeService = courseService ??
          CourseService(
            authService: _FakeAuthService(),
            client: MockClient((request) async {
              CourseModel targetCourse = course;
              for (final entry in testCoursesMap.entries) {
                if (request.url.path.contains(entry.key)) {
                  targetCourse = entry.value;
                  break;
                }
              }
              return http.Response(
                json.encode({
                  'success': true,
                  'data': {
                    'course': targetCourse.toJson(),
                    'modules': targetCourse.modules,
                  },
                }),
                200,
              );
            }),
          );

      return MaterialApp(
        home: ChangeNotifierProvider<CourseProvider>.value(
          value: _MockCourseProvider([course]),
          child: CourseDetailScreen(
            course: course,
            courseService: fakeService,
          ),
        ),
      );
    }

    testWidgets(
        'Requirement: Renders 30 mins for 30-minute course (not 0.5 hrs)',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-30min',
        'courseId': 'c-30min',
        'title': 'Case Taking Essentials',
        'instructor': 'Dr. Kent',
        'price': 0,
        'students': 20,
        'totalDurationMinutes': 30,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      // Check duration metric value displays as 30 mins
      expect(find.text('30 mins'), findsOneWidget);
      expect(find.text('0.5 hrs'), findsNothing);

      // Check that metric label exists (Course Duration and Study Time alias)
      expect(find.text('Course Duration'), findsOneWidget);
      expect(find.text('Study Time'), findsOneWidget);
    });

    testWidgets('Renders 45 mins for 45-minute course', (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-45min',
        'courseId': 'c-45min',
        'title': 'Miasms Overview',
        'instructor': 'Dr. Kent',
        'price': 0,
        'students': 10,
        'totalDurationMinutes': 45,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      expect(find.text('45 mins'), findsOneWidget);
    });

    testWidgets('Renders 30 mins when summed from lessons (10m + 20m = 30m)',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-sum-30min',
        'courseId': 'c-sum-30min',
        'title': 'Remedy Basics',
        'instructor': 'Dr. Kent',
        'price': 0,
        'students': 15,
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {'id': 'l1', 'title': 'Lesson 1', 'durationMinutes': 10},
              {'id': 'l2', 'title': 'Lesson 2', 'durationMinutes': 20},
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      expect(find.text('30 mins'), findsOneWidget);
      expect(find.text('0.5 hrs'), findsNothing);
    });

    testWidgets('Renders 1 hr for 60-minute course (10m + 20m + 30m lessons)',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-prompt-example',
        'courseId': 'c-prompt-example',
        'title': 'Clinical Homeopathy',
        'instructor': 'Dr. Kent',
        'price': 0,
        'students': 25,
        'modules': [
          {
            'id': 'm1',
            'title': 'Module 1',
            'lessons': [
              {'id': 'l1', 'title': 'Lesson 1', 'durationMinutes': 10},
              {'id': 'l2', 'title': 'Lesson 2', 'durationMinutes': 20},
              {'id': 'l3', 'title': 'Lesson 3', 'durationMinutes': 30},
            ],
          }
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      // 60 minutes displays as 1 hr
      expect(find.text('1 hr'), findsOneWidget);
      expect(find.text('60 mins'), findsNothing);
      expect(find.text('1.0 hrs'), findsNothing);

      // Check other Progress History elements are preserved
      expect(find.text('Progress History'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Recent Activity'), findsOneWidget);
    });

    testWidgets('Renders 1 hr 30 mins for totalDurationMinutes = 90',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-90min',
        'courseId': 'c-90min',
        'title': 'Organon of Medicine',
        'instructor': 'Dr. Boericke',
        'price': 0,
        'students': 15,
        'totalDurationMinutes': 90,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      expect(find.text('1 hr 30 mins'), findsOneWidget);
      expect(find.text('90 mins'), findsNothing);
      expect(find.text('1.5 hrs'), findsNothing);
    });

    testWidgets('Renders 2 hrs and 2 hrs 30 mins correctly for 120m and 150m',
        (tester) async {
      final course120 = CourseModel.fromJson({
        'id': 'c-120min',
        'courseId': 'c-120min',
        'title': 'Advanced Repertory',
        'instructor': 'Dr. Hahnemann',
        'price': 0,
        'students': 30,
        'totalDurationMinutes': 120,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course120));
      await tester.pumpAndSettle();

      expect(find.text('2 hrs'), findsOneWidget);
      expect(find.text('120 mins'), findsNothing);

      final course150 = CourseModel.fromJson({
        'id': 'c-150min',
        'courseId': 'c-150min',
        'title': 'Complete Materia Medica',
        'instructor': 'Dr. Hahnemann',
        'price': 0,
        'students': 40,
        'totalDurationMinutes': 150,
      });

      await tester.pumpWidget(buildTestWidget(course: course150));
      await tester.pumpAndSettle();

      expect(find.text('2 hrs 30 mins'), findsOneWidget);
    });

    testWidgets('Renders 3 hrs 50 mins for 230 minutes', (tester) async {
      final course230 = CourseModel.fromJson({
        'id': 'c-230min',
        'courseId': 'c-230min',
        'title': 'Chronic Diseases In-Depth',
        'instructor': 'Dr. Hahnemann',
        'price': 0,
        'students': 50,
        'totalDurationMinutes': 230,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course230));
      await tester.pumpAndSettle();

      expect(find.text('3 hrs 50 mins'), findsOneWidget);
    });

    testWidgets('Renders 1 min for 1-minute course', (tester) async {
      final course1 = CourseModel.fromJson({
        'id': 'c-1min',
        'courseId': 'c-1min',
        'title': 'Quick Intro',
        'instructor': 'Dr. Allen',
        'price': 0,
        'students': 2,
        'totalDurationMinutes': 1,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course1));
      await tester.pumpAndSettle();

      expect(find.text('1 min'), findsOneWidget);
    });

    testWidgets('Safely renders 0 mins when duration is missing or zero',
        (tester) async {
      final course = CourseModel.fromJson({
        'id': 'c-zero',
        'courseId': 'c-zero',
        'title': 'Intro Course',
        'instructor': 'Dr. Allen',
        'price': 0,
        'students': 5,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: course));
      await tester.pumpAndSettle();

      expect(find.text('0 mins'), findsOneWidget);
      expect(find.text('Course Duration'), findsOneWidget);
    });

    testWidgets('Updates duration when course widget updates', (tester) async {
      final courseA = CourseModel.fromJson({
        'id': 'c-update-1',
        'courseId': 'c-update-1',
        'title': 'Course A',
        'instructor': 'Instructor A',
        'price': 0,
        'students': 10,
        'totalDurationMinutes': 60,
      });

      final courseB = CourseModel.fromJson({
        'id': 'c-update-2',
        'courseId': 'c-update-2',
        'title': 'Course B',
        'instructor': 'Instructor B',
        'price': 0,
        'students': 10,
        'totalDurationMinutes': 120,
      });

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(buildTestWidget(course: courseA));
      await tester.pumpAndSettle();

      expect(find.text('1 hr'), findsOneWidget);

      // Update widget with courseB (120 minutes -> 2 hrs)
      await tester.pumpWidget(buildTestWidget(course: courseB));
      await tester.pumpAndSettle();

      expect(find.text('2 hrs'), findsOneWidget);
    });
  });
}
