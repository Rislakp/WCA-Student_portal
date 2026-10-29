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

  final testCourse = CourseModel.fromJson({
    'id': 'c-collapsed-test',
    'title': 'Homeopathy Foundations',
    'modules': [
      {
        '_id': 'mod-1',
        'title': 'Module 1: Basic Principles',
        'lessons': [
          {
            '_id': 'l-1',
            'lessonTitle': 'Lesson 1.1: Organon Overview',
            'duration': '30m',
          },
          {
            '_id': 'l-2',
            'lessonTitle': 'Lesson 1.2: Vital Force Concept',
            'duration': '45m',
          },
        ],
      },
      {
        '_id': 'mod-2',
        'title': 'Module 2: Case Taking',
        'lessons': [
          {
            '_id': 'l-3',
            'lessonTitle': 'Lesson 2.1: Patient Intake',
            'duration': '40m',
          },
        ],
      },
      {
        '_id': 'mod-3',
        'title': 'Module 3: Repertorization',
        'lessons': [
          {
            '_id': 'l-4',
            'lessonTitle': 'Lesson 3.1: Rubric Selection',
            'duration': '50m',
          },
        ],
      },
    ],
  });

  group('Curriculum Modules Collapsed by Default Tests', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
    });

    testWidgets('1. All modules start in a collapsed state on page load',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildTestWidget(course: testCourse));
      await tester.pumpAndSettle();

      // Module headers and titles are visible
      expect(find.text('Module 1: Basic Principles'), findsOneWidget);
      expect(find.text('Module 2: Case Taking'), findsOneWidget);
      expect(find.text('Module 3: Repertorization'), findsOneWidget);

      // Lesson details within modules are HIDDEN by default
      expect(find.text('Lesson 1.1: Organon Overview'), findsNothing);
      expect(find.text('Lesson 1.2: Vital Force Concept'), findsNothing);
      expect(find.text('Lesson 2.1: Patient Intake'), findsNothing);
      expect(find.text('Lesson 3.1: Rubric Selection'), findsNothing);

      // Global toggle control displays "Expand All"
      expect(find.text('Expand All'), findsOneWidget);

      // All chevrons show down arrow (collapsed)
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNWidgets(3));
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
    });

    testWidgets(
        '2. Clicking a module header or down arrow expands only that module',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildTestWidget(course: testCourse));
      await tester.pumpAndSettle();

      // Tap Module 1 header to expand it
      await tester.ensureVisible(find.text('Module 1: Basic Principles'));
      await tester.tap(find.text('Module 1: Basic Principles'));
      await tester.pumpAndSettle();

      // Module 1's lessons are now visible
      expect(find.text('Lesson 1.1: Organon Overview'), findsOneWidget);
      expect(find.text('Lesson 1.2: Vital Force Concept'), findsOneWidget);

      // Module 2 and 3 remain collapsed
      expect(find.text('Lesson 2.1: Patient Intake'), findsNothing);
      expect(find.text('Lesson 3.1: Rubric Selection'), findsNothing);

      // Module 1 chevron is now up arrow, while modules 2 and 3 remain down arrow
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNWidgets(2));
    });

    testWidgets('3. Clicking an expanded module collapses it back',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildTestWidget(course: testCourse));
      await tester.pumpAndSettle();

      // Expand Module 2
      await tester.ensureVisible(find.text('Module 2: Case Taking'));
      await tester.tap(find.text('Module 2: Case Taking'));
      await tester.pumpAndSettle();
      expect(find.text('Lesson 2.1: Patient Intake'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsOneWidget);

      // Tap Module 2 again to collapse it
      await tester.tap(find.text('Module 2: Case Taking'));
      await tester.pumpAndSettle();

      // Content should be hidden again
      expect(find.text('Lesson 2.1: Patient Intake'), findsNothing);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNWidgets(3));
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
    });

    testWidgets('4. Expand All and Collapse All control operates correctly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildTestWidget(course: testCourse));
      await tester.pumpAndSettle();

      // Click "Expand All"
      await tester.ensureVisible(find.text('Expand All'));
      await tester.tap(find.text('Expand All'));
      await tester.pumpAndSettle();

      // All module contents are now visible
      expect(find.text('Lesson 1.1: Organon Overview'), findsOneWidget);
      expect(find.text('Lesson 2.1: Patient Intake'), findsOneWidget);
      expect(find.text('Lesson 3.1: Rubric Selection'), findsOneWidget);

      // All chevrons are now up arrows
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNWidgets(3));
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);

      // Button text changed to "Collapse All"
      expect(find.text('Collapse All'), findsOneWidget);

      // Click "Collapse All"
      await tester.ensureVisible(find.text('Collapse All'));
      await tester.tap(find.text('Collapse All'));
      await tester.pumpAndSettle();

      // All lessons are hidden again
      expect(find.text('Lesson 1.1: Organon Overview'), findsNothing);
      expect(find.text('Lesson 2.1: Patient Intake'), findsNothing);
      expect(find.text('Lesson 3.1: Rubric Selection'), findsNothing);

      // Chevrons back to down arrow
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNWidgets(3));
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);

      // Button text back to "Expand All"
      expect(find.text('Expand All'), findsOneWidget);
    });

    testWidgets(
        '5. Asynchronous course detail fetch does NOT automatically re-expand modules',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final mockClient = MockClient((request) async {
        if (request.url.path.contains('/learn')) {
          return http.Response(
            '{"success":true,"data":{"course":{"_id":"c-async",'
            '"title":"Homeopathy Foundations Async",'
            '"modules":['
            '{"_id":"m-1","title":"Async Module 1","lessons":[{"_id":"l-1","lessonTitle":"Async Lesson 1.1"}]},'
            '{"_id":"m-2","title":"Async Module 2","lessons":[{"_id":"l-2","lessonTitle":"Async Lesson 2.1"}]}'
            ']}}}',
            200,
          );
        }
        return http.Response('{"success":true,"data":{}}', 200);
      });

      final cs = CourseService(
        client: mockClient,
        authService: _FakeAuthService(),
      );

      await tester.pumpWidget(buildTestWidget(
        course: testCourse,
        courseService: cs,
      ));
      // Settle all async API responses and setState rebuilds
      await tester.pumpAndSettle();

      // Module headers from API response are rendered
      expect(find.text('Async Module 1'), findsOneWidget);
      expect(find.text('Async Module 2'), findsOneWidget);

      // Lessons from API response MUST remain hidden by default
      expect(find.text('Async Lesson 1.1'), findsNothing);
      expect(find.text('Async Lesson 2.1'), findsNothing);

      // Both modules remain collapsed
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNWidgets(2));
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
      expect(find.text('Expand All'), findsOneWidget);
    });

    testWidgets(
        '6. Expand All is aligned to the far right side of the curriculum header',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1024));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildTestWidget(course: testCourse));
      await tester.pumpAndSettle();

      final titleFinder = find.text('Curriculum Modules & Materials');
      final buttonFinder = find.widgetWithText(TextButton, 'Expand All');

      expect(titleFinder, findsOneWidget);
      expect(buttonFinder, findsOneWidget);

      final titleTopRight = tester.getTopRight(titleFinder);
      final buttonTopLeft = tester.getTopLeft(buttonFinder);
      final buttonTopRight = tester.getTopRight(buttonFinder);

      // Expand All must be positioned horizontally to the right of the title
      expect(buttonTopLeft.dx, greaterThan(titleTopRight.dx));
      // Expand All must be pushed towards the right edge of the container
      expect(buttonTopRight.dx, greaterThan(600));
    });
  });
}
