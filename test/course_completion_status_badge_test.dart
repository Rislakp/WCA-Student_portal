import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/pages/courses/widgets/course_card.dart';

class _FakeCourseProvider extends CourseProvider {
  final Set<String> _enrolledIds;
  _FakeCourseProvider({
    List<CourseModel>? initialCourses,
    Set<String>? enrolledIds,
  })  : _enrolledIds = enrolledIds ?? {'course-101'},
        super(autoFetch: false) {
    if (initialCourses != null) {
      allCourses.addAll(initialCourses);
    }
  }

  @override
  bool isEnrolled(CourseModel course) {
    return _enrolledIds.contains(course.id) ||
        _enrolledIds.contains(course.canonicalCourseId) ||
        course.isEnrolledFromApi;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CourseModel Progress Parsing & Getters', () {
    test('Correctly parses progress fields from backend summary JSON', () {
      final json = {
        '_id': 'course-101',
        'courseId': 'course-101',
        'title': 'Organon of Medicine',
        'instructor': 'Dr. Hahnemann',
        'price': 1500,
        'status': 'In Progress',
        'progressStatus': 'In Progress',
        'publicationStatus': 'Published',
        'totalItems': 10,
        'completedItems': 4,
        'progressPercentage': 40.0,
      };

      final course = CourseModel.fromJson(json);

      expect(course.id, 'course-101');
      expect(course.totalItems, 10);
      expect(course.completedItems, 4);
      expect(course.progressPercentage, 40.0);
      expect(course.progressStatus, 'In Progress');
      expect(course.publicationStatus, 'Published');
      expect(course.isPublished, isTrue);
      expect(course.isInProgress, isTrue);
      expect(course.isCompleted, isFalse);
      expect(course.isNotStarted, isFalse);
    });

    test('Identifies Not Started state when 0 items completed and 0% progress', () {
      final json = {
        '_id': 'course-102',
        'courseId': 'course-102',
        'title': 'Materia Medica',
        'status': 'Not Started',
        'totalItems': 8,
        'completedItems': 0,
        'progressPercentage': 0.0,
      };

      final course = CourseModel.fromJson(json);

      expect(course.isNotStarted, isTrue);
      expect(course.isInProgress, isFalse);
      expect(course.isCompleted, isFalse);
    });

    test('Identifies Completed state when completedItems >= totalItems', () {
      final json = {
        '_id': 'course-103',
        'courseId': 'course-103',
        'title': 'Repertory Basics',
        'status': 'Completed',
        'totalItems': 5,
        'completedItems': 5,
        'progressPercentage': 100.0,
      };

      final course = CourseModel.fromJson(json);

      expect(course.isCompleted, isTrue);
      expect(course.isInProgress, isFalse);
      expect(course.isNotStarted, isFalse);
    });

    test('Identifies Completed state when progressPercentage is 100%', () {
      final json = {
        '_id': 'course-104',
        'courseId': 'course-104',
        'title': 'Pharmacy Clinicals',
        'status': 'Completed',
        'totalItems': 2,
        'completedItems': 2,
        'progressPercentage': 100.0,
      };

      final course = CourseModel.fromJson(json);

      expect(course.isCompleted, isTrue);
    });
  });

  group('CourseCard Status Badge Rendering', () {
    testWidgets('Renders "Not Started" badge with warning/amber style for enrolled course with 0 progress',
        (tester) async {
      final course = CourseModel.fromJson({
        '_id': 'course-101',
        'courseId': 'course-101',
        'title': 'Organon of Medicine',
        'status': 'Not Started',
        'totalItems': 10,
        'completedItems': 0,
        'progressPercentage': 0.0,
        'isEnrolled': true,
      });

      final fakeProvider = _FakeCourseProvider(initialCourses: [course]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<CourseProvider>.value(
              value: fakeProvider,
              child: CourseCard(course: course),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Not Started'), findsOneWidget);

      // Verify the badge text color is AppColors.warningText
      final textWidget = tester.widget<Text>(find.text('Not Started'));
      expect(textWidget.style?.color, AppColors.warningText);

      // Verify the badge container background color is AppColors.warningBg
      final badgeContainerFinder = find.ancestor(
        of: find.text('Not Started'),
        matching: find.byType(Container),
      ).first;
      final badgeBox = tester.widget<Container>(badgeContainerFinder);
      final decoration = badgeBox.decoration as BoxDecoration;
      expect(decoration.color, AppColors.warningBg);
    });

    testWidgets('Renders "In Progress" badge with blue active style when partially completed',
        (tester) async {
      final course = CourseModel.fromJson({
        '_id': 'course-101',
        'courseId': 'course-101',
        'title': 'Organon of Medicine',
        'status': 'In Progress',
        'totalItems': 4,
        'completedItems': 2,
        'progressPercentage': 50.0,
        'isEnrolled': true,
      });

      final fakeProvider = _FakeCourseProvider(initialCourses: [course]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<CourseProvider>.value(
              value: fakeProvider,
              child: CourseCard(course: course),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('In Progress'), findsOneWidget);

      // Verify text style color is active blue
      final textWidget = tester.widget<Text>(find.text('In Progress'));
      expect(textWidget.style?.color, const Color(0xFF1D4ED8));

      // Verify background color is light blue
      final badgeContainerFinder = find.ancestor(
        of: find.text('In Progress'),
        matching: find.byType(Container),
      ).first;
      final badgeBox = tester.widget<Container>(badgeContainerFinder);
      final decoration = badgeBox.decoration as BoxDecoration;
      expect(decoration.color, const Color(0xFFEFF6FF));
    });

    testWidgets('Renders "Completed" badge with success green style when 100% completed',
        (tester) async {
      final course = CourseModel.fromJson({
        '_id': 'course-101',
        'courseId': 'course-101',
        'title': 'Organon of Medicine',
        'status': 'Completed',
        'totalItems': 2,
        'completedItems': 2,
        'progressPercentage': 100.0,
        'isEnrolled': true,
      });

      final fakeProvider = _FakeCourseProvider(initialCourses: [course]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<CourseProvider>.value(
              value: fakeProvider,
              child: CourseCard(course: course),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Completed'), findsOneWidget);

      // Verify text style color is AppColors.successText
      final textWidget = tester.widget<Text>(find.text('Completed'));
      expect(textWidget.style?.color, AppColors.successText);

      // Verify background color is AppColors.successBg
      final badgeContainerFinder = find.ancestor(
        of: find.text('Completed'),
        matching: find.byType(Container),
      ).first;
      final badgeBox = tester.widget<Container>(badgeContainerFinder);
      final decoration = badgeBox.decoration as BoxDecoration;
      expect(decoration.color, AppColors.successBg);
    });

    testWidgets('Renders "Published" badge for un-enrolled course', (tester) async {
      final course = CourseModel.fromJson({
        '_id': 'course-999',
        'courseId': 'course-999',
        'title': 'Unenrolled Course',
        'status': 'Published',
        'publicationStatus': 'Published',
        'isEnrolled': false,
        'totalItems': 10,
        'completedItems': 0,
      });

      final fakeProvider = _FakeCourseProvider(
        initialCourses: [course],
        enrolledIds: {}, // Empty enrolled IDs
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<CourseProvider>.value(
              value: fakeProvider,
              child: CourseCard(course: course),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Published'), findsOneWidget);
      final textWidget = tester.widget<Text>(find.text('Published'));
      expect(textWidget.style?.color, AppColors.successText);
    });
  });

  group('Real-Time State Synchronization', () {
    testWidgets('updateCourseProgress dynamically updates CourseCard badge in real time',
        (tester) async {
      final initialCourse = CourseModel.fromJson({
        '_id': 'course-101',
        'courseId': 'course-101',
        'title': 'Organon of Medicine',
        'status': 'Not Started',
        'totalItems': 2,
        'completedItems': 0,
        'progressPercentage': 0.0,
        'isEnrolled': true,
      });

      final fakeProvider = _FakeCourseProvider(initialCourses: [initialCourse]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<CourseProvider>.value(
              value: fakeProvider,
              child: Consumer<CourseProvider>(
                builder: (context, provider, _) {
                  final currentCourse = provider.allCourses.firstWhere(
                    (c) => c.id == 'course-101',
                    orElse: () => initialCourse,
                  );
                  return CourseCard(course: currentCourse);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially shows Not Started
      expect(find.text('Not Started'), findsOneWidget);

      // Student finishes 1 item -> updates in-memory to In Progress
      fakeProvider.updateCourseProgress(
        courseId: 'course-101',
        completedItems: 1,
        totalItems: 2,
        progressPercentage: 50.0,
        status: 'In Progress',
      );
      await tester.pumpAndSettle();

      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Not Started'), findsNothing);

      // Student finishes all items -> updates in-memory to Completed
      fakeProvider.updateCourseProgress(
        courseId: 'course-101',
        completedItems: 2,
        totalItems: 2,
        progressPercentage: 100.0,
        status: 'Completed',
      );
      await tester.pumpAndSettle();

      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('In Progress'), findsNothing);
      expect(find.text('Not Started'), findsNothing);
    });
  });
}
