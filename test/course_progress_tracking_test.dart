import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/pages/courses/course_detail_screen.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/models/course_progress_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/pages/courses/widgets/video_player_modal.dart';
import 'package:student_frontend/services/course_service.dart';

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

class _TestCourseService extends CourseService {
  Map<String, dynamic>? progressData;
  final CourseModel detailedCourse;
  bool updateLessonProgressCalled = false;
  bool updateContentItemProgressCalled = false;
  bool? lastVideoWatched;

  _TestCourseService({
    required this.progressData,
    required this.detailedCourse,
  });

  @override
  Future<CourseModel?> getCourseById(String courseId, {bool forceRefresh = false}) async {
    return detailedCourse;
  }

  @override
  Future<Map<String, dynamic>?> getCourseProgress(String courseId) async {
    return progressData;
  }

  @override
  Future<bool> updateLessonProgress({
    required String courseId,
    required String moduleId,
    required String lessonId,
    double? videoProgress,
    double? videoDuration,
    bool? videoWatched,
    bool? pdfDownloaded,
  }) async {
    updateLessonProgressCalled = true;
    lastVideoWatched = videoWatched;
    return true;
  }

  @override
  Future<Map<String, dynamic>?> updateContentItemProgress({
    required String courseId,
    required String moduleId,
    required String lessonId,
    required String itemId,
    required String itemType,
    required bool completed,
    double? durationSeconds,
  }) async {
    updateContentItemProgressCalled = true;
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>?> recordStudyTime({
    required String courseId,
    required double durationSeconds,
    String? moduleId,
    String? lessonId,
    String? itemId,
    String? itemType,
  }) async {
    return {'success': true};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final courseData = {
    'id': 'c-6-lessons',
    'courseId': 'c-6-lessons',
    'title': 'Comprehensive Homeopathy',
    'instructor': 'Dr. Kent',
    'price': 0,
    'students': 10,
    'modules': [
      {
        'id': 'mod-1',
        'title': 'Module 1',
        'lessons': [
          {'id': 'l1', 'title': 'Lesson 1', 'videoUrl': 'https://example.com/v1.mp4'},
          {'id': 'l2', 'title': 'Lesson 2', 'videoUrl': 'https://example.com/v2.mp4'},
          {'id': 'l3', 'title': 'Lesson 3', 'videoUrl': 'https://example.com/v3.mp4'},
          {'id': 'l4', 'title': 'Lesson 4', 'videoUrl': 'https://example.com/v4.mp4'},
          {'id': 'l5', 'title': 'Lesson 5', 'videoUrl': 'https://example.com/v5.mp4'},
          {'id': 'l6', 'title': 'Lesson 6', 'videoUrl': 'https://example.com/v6.mp4'},
        ],
      }
    ],
  };

  Map<String, dynamic> createInitialProgress() => {
        'totalItems': 6,
        'completedItems': 5,
        'completedItemIds': ['l1', 'l2', 'l3', 'l4', 'l5'],
        'progressPercentage': 83.33,
        'progress': 0.8333,
        'status': 'In Progress',
        'lessons': [
          {'lessonId': 'l1', 'videoWatched': true, 'status': 'completed'},
          {'lessonId': 'l2', 'videoWatched': true, 'status': 'completed'},
          {'lessonId': 'l3', 'videoWatched': true, 'status': 'completed'},
          {'lessonId': 'l4', 'videoWatched': true, 'status': 'completed'},
          {'lessonId': 'l5', 'videoWatched': true, 'status': 'completed'},
          {'lessonId': 'l6', 'videoWatched': false, 'status': 'not started'},
        ],
      };

  group('Course Progress Tracking Regression & Fix Verification Tests', () {
    testWidgets('1. Verification: 5/6 to 6/6 completion transition updates correctly',
        (tester) async {
      final course = CourseModel.fromJson(courseData);
      final service = _TestCourseService(
        progressData: createInitialProgress(),
        detailedCourse: course,
      );

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<CourseProvider>.value(
            value: _MockCourseProvider([course]),
            child: CourseDetailScreen(
              course: course,
              courseService: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify initial 5/6 state
      expect(find.text('5 / 6'), findsOneWidget);
      expect(find.text('83% Done'), findsOneWidget);
      expect(find.text('In Progress'), findsOneWidget);

      // Scroll play button of Lesson 6 into view
      final playButtons = find.byType(ElevatedButton);
      expect(playButtons, findsWidgets);

      await tester.ensureVisible(playButtons.last);
      await tester.pumpAndSettle();
      await tester.tap(playButtons.last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final modalFinder = find.byType(VideoPlayerModal);
      expect(modalFinder, findsOneWidget);

      final modal = tester.widget<VideoPlayerModal>(modalFinder);
      expect(modal.onProgress, isNotNull);

      // Simulate completing lesson 6 (95% watched >= 90%)
      modal.onProgress!(95.0, 100.0);
      await tester.pump();

      // Dismiss video modal
      Navigator.of(tester.element(modalFinder)).pop();
      await tester.pumpAndSettle();

      // Verify progress updated to 6 / 6, 100% Done, and Status: Completed
      expect(find.text('6 / 6'), findsOneWidget);
      expect(find.text('100% Done'), findsOneWidget);
      expect(find.text('Completed'), findsWidgets);
      expect(find.text('5 / 6'), findsNothing);
      expect(find.text('83% Done'), findsNothing);
    });

    testWidgets(
        '2. Verification: Reopening/replaying already completed video does not increase progress or revert it',
        (tester) async {
      final course = CourseModel.fromJson(courseData);
      final service = _TestCourseService(
        progressData: createInitialProgress(),
        detailedCourse: course,
      );

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<CourseProvider>.value(
            value: _MockCourseProvider([course]),
            child: CourseDetailScreen(
              course: course,
              courseService: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify initial 5/6 state
      expect(find.text('5 / 6'), findsOneWidget);

      // Tap play button of Lesson 1 (which was already completed in initial progress)
      final playButtons = find.byType(ElevatedButton);
      await tester.ensureVisible(playButtons.first);
      await tester.pumpAndSettle();
      await tester.tap(playButtons.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final modalFinder = find.byType(VideoPlayerModal);
      expect(modalFinder, findsOneWidget);

      final modal = tester.widget<VideoPlayerModal>(modalFinder);

      // Replay only 15% (less than 90%) of already-completed video
      modal.onProgress!(15.0, 100.0);
      await tester.pump();

      // Dismiss video modal
      Navigator.of(tester.element(modalFinder)).pop();
      await tester.pumpAndSettle();

      // It must NOT have un-completed lesson 1
      expect(service.lastVideoWatched, isNot(false));
      expect(find.text('5 / 6'), findsOneWidget);
      expect(find.text('4 / 6'), findsNothing);

      // Reopen and watch to 100% again
      await tester.ensureVisible(playButtons.first);
      await tester.pumpAndSettle();
      await tester.tap(playButtons.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final modalFinder2 = find.byType(VideoPlayerModal);
      final modal2 = tester.widget<VideoPlayerModal>(modalFinder2);
      modal2.onProgress!(100.0, 100.0);
      await tester.pump();
      Navigator.of(tester.element(modalFinder2)).pop();
      await tester.pumpAndSettle();

      // Numerator must NOT increment past 5 (it was already completed)
      expect(find.text('5 / 6'), findsOneWidget);
      expect(find.text('6 / 6'), findsNothing);
    });

    testWidgets(
        '3. Verification: Incomplete content remains incomplete (<90% playback)',
        (tester) async {
      final course = CourseModel.fromJson(courseData);
      final service = _TestCourseService(
        progressData: createInitialProgress(),
        detailedCourse: course,
      );

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<CourseProvider>.value(
            value: _MockCourseProvider([course]),
            child: CourseDetailScreen(
              course: course,
              courseService: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('5 / 6'), findsOneWidget);
      expect(find.text('83% Done'), findsOneWidget);

      // Open Lesson 6 (incomplete)
      final playButtons = find.byType(ElevatedButton);
      await tester.ensureVisible(playButtons.last);
      await tester.pumpAndSettle();
      await tester.tap(playButtons.last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final modalFinder = find.byType(VideoPlayerModal);
      final modal = tester.widget<VideoPlayerModal>(modalFinder);

      // Watch only 40% (less than 90% required)
      modal.onProgress!(40.0, 100.0);
      await tester.pump();

      Navigator.of(tester.element(modalFinder)).pop();
      await tester.pumpAndSettle();

      // Remains incomplete (5 / 6, 83% Done, In Progress)
      expect(find.text('5 / 6'), findsOneWidget);
      expect(find.text('83% Done'), findsOneWidget);
      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('6 / 6'), findsNothing);
    });

    testWidgets(
        '4. Verification: Progress persists on refresh & handles both item and lesson schemas',
        (tester) async {
      // Test CourseProgressModel parsing with lesson schema fallback
      final lessonSchemaJson = {
        'totalLessons': 6,
        'completedLessons': 6,
        'completedLessonIds': ['l1', 'l2', 'l3', 'l4', 'l5', 'l6'],
        'status': 'Completed',
      };
      final progressModel = CourseProgressModel.fromJson(lessonSchemaJson);
      expect(progressModel.totalItems, 6);
      expect(progressModel.completedItems, 6);
      expect(progressModel.completedItemIds, ['l1', 'l2', 'l3', 'l4', 'l5', 'l6']);
      expect(progressModel.progressPercentage, 100.0);
      expect(progressModel.status, 'Completed');

      // Test UI rendering when API returns full 6/6
      final course = CourseModel.fromJson(courseData);
      final service = _TestCourseService(
        progressData: {
          'totalItems': 6,
          'completedItems': 6,
          'completedItemIds': ['l1', 'l2', 'l3', 'l4', 'l5', 'l6'],
          'progressPercentage': 100.0,
          'progress': 1.0,
          'status': 'Completed',
        },
        detailedCourse: course,
      );

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<CourseProvider>.value(
            value: _MockCourseProvider([course]),
            child: CourseDetailScreen(
              course: course,
              courseService: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('6 / 6'), findsOneWidget);
      expect(find.text('100% Done'), findsOneWidget);
      expect(find.text('Completed'), findsWidgets);
    });
  });
}
