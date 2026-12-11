import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/pages/courses/widgets/course_grid.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/widgets/dashboard/categories/category_screen.dart';

class _FakeAuthService extends Fake implements AuthService {
  UserModel? user;

  @override
  Future<UserModel?> fetchUserProfile() async => user;

  @override
  Future<UserModel?> getCurrentUser() async => user;

  @override
  Future<bool> isLoggedIn() async => user != null;

  @override
  Future<void> logout([BuildContext? context, bool notifyServer = true]) async {}
}

class _FakeCourseService extends Fake implements CourseService {
  List<CourseModel> courses = const [];

  @override
  Future<List<CourseModel>> getActiveCourses() async => courses;
}

CourseModel _makeCourse({
  required String id,
  required String canonicalCourseId,
  required String title,
  bool isEnrolledFromApi = true,
}) {
  return CourseModel(
    id: id,
    canonicalCourseId: canonicalCourseId,
    enrollmentId: canonicalCourseId,
    title: title,
    instructor: 'Dr. Instructor',
    category: 'Homeopathy',
    price: 1000,
    discountPrice: 900,
    duration: '10 hours',
    students: 50,
    rating: 4.8,
    status: 'Published',
    badge: '',
    description: 'Description for $title',
    image: '',
    modules: const [],
    isEnrolledFromApi: isEnrolledFromApi,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Deleted Enrolled Course Handling', () {
    late _FakeAuthService fakeAuth;
    late _FakeCourseService fakeCourseService;

    setUp(() {
      fakeAuth = _FakeAuthService();
      fakeCourseService = _FakeCourseService();
    });

    test(
      'does not fall back to all catalog courses when enrolled course ("tech demo") is deleted',
      () async {
        fakeAuth.user = const UserModel(
          id: 'stu-deleted-1',
          name: 'Student Demo',
          email: 'demo@example.com',
          role: 'student',
          courseId: 'CRS-TECH-DEMO',
          courseIds: ['CRS-TECH-DEMO'],
          course: 'tech demo',
        );

        // Simulates backend fallback returning other published courses marked isEnrolled: true
        fakeCourseService.courses = [
          _makeCourse(
            id: 'mongo-1',
            canonicalCourseId: 'CRS-000101',
            title: 'AIAPGET Intensive',
            isEnrolledFromApi: true,
          ),
          _makeCourse(
            id: 'mongo-2',
            canonicalCourseId: 'CRS-000102',
            title: 'NTET Crash Batch',
            isEnrolledFromApi: true,
          ),
        ];

        final provider = CourseProvider(
          authService: fakeAuth,
          courseService: fakeCourseService,
          autoFetch: false,
        );

        await provider.fetchCourses(forceRefresh: true);

        expect(provider.hasExplicitEnrollment, isTrue);
        expect(provider.isEnrolledCourseDeleted, isTrue);
        expect(provider.enrolledCourseObjects, isEmpty);
        expect(provider.courses, isEmpty);
        expect(provider.registeredCourse, isNull);
        expect(provider.selectedCourse, isNull);
        expect(provider.deletedCourseName, 'tech demo');

        provider.dispose();
      },
    );

    test(
      'does not fall back to a single unrelated catalog course (catalog.length == 1)',
      () async {
        fakeAuth.user = const UserModel(
          id: 'stu-deleted-2',
          name: 'Student Demo',
          email: 'demo2@example.com',
          role: 'student',
          courseId: 'CRS-TECH-DEMO',
          courseIds: ['CRS-TECH-DEMO'],
          course: 'tech demo',
        );
        fakeCourseService.courses = [
          _makeCourse(
            id: 'mongo-99',
            canonicalCourseId: 'CRS-OTHER',
            title: 'Other Course',
            isEnrolledFromApi: true,
          ),
        ];

        final provider = CourseProvider(
          authService: fakeAuth,
          courseService: fakeCourseService,
          autoFetch: false,
        );

        await provider.fetchCourses(forceRefresh: true);

        expect(provider.isEnrolledCourseDeleted, isTrue);
        expect(provider.enrolledCourseObjects, isEmpty);
        expect(provider.courses, isEmpty);

        provider.dispose();
      },
    );

    test(
      'keeps normal active students with valid courses unaffected',
      () async {
        fakeAuth.user = const UserModel(
          id: 'stu-active-1',
          name: 'Active Student',
          email: 'active@example.com',
          role: 'student',
          courseId: 'CRS-000101',
          courseIds: ['CRS-000101'],
          course: 'AIAPGET Intensive',
        );
        fakeCourseService.courses = [
          _makeCourse(
            id: 'mongo-1',
            canonicalCourseId: 'CRS-000101',
            title: 'AIAPGET Intensive',
            isEnrolledFromApi: true,
          ),
          _makeCourse(
            id: 'mongo-2',
            canonicalCourseId: 'CRS-000102',
            title: 'NTET Crash Batch',
            isEnrolledFromApi: false,
          ),
        ];

        final provider = CourseProvider(
          authService: fakeAuth,
          courseService: fakeCourseService,
          autoFetch: false,
        );

        await provider.fetchCourses(forceRefresh: true);

        expect(provider.isEnrolledCourseDeleted, isFalse);
        expect(provider.enrolledCourseObjects, hasLength(1));
        expect(provider.enrolledCourseObjects.first.title, 'AIAPGET Intensive');
        expect(provider.courses, hasLength(1));
        expect(provider.selectedCourse?.title, 'AIAPGET Intensive');

        provider.dispose();
      },
    );

    testWidgets(
      'Dashboard CategoryScreen displays deleted course message instead of all courses',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        fakeAuth.user = const UserModel(
          id: 'stu-deleted-3',
          name: 'Student Demo',
          email: 'demo3@example.com',
          role: 'student',
          courseId: 'CRS-TECH-DEMO',
          courseIds: ['CRS-TECH-DEMO'],
          course: 'tech demo',
        );
        fakeCourseService.courses = [
          _makeCourse(
            id: 'mongo-1',
            canonicalCourseId: 'CRS-000101',
            title: 'AIAPGET Intensive',
            isEnrolledFromApi: true,
          ),
          _makeCourse(
            id: 'mongo-2',
            canonicalCourseId: 'CRS-000102',
            title: 'NTET Crash Batch',
            isEnrolledFromApi: true,
          ),
        ];

        final provider = CourseProvider(
          authService: fakeAuth,
          courseService: fakeCourseService,
          autoFetch: false,
        );
        await provider.fetchCourses(forceRefresh: true);

        await tester.pumpWidget(
          ChangeNotifierProvider<CourseProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: CategoryScreen()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(CourseProvider.deletedCourseMessage),
          findsOneWidget,
        );
        expect(find.text('AIAPGET Intensive'), findsNothing);
        expect(find.text('NTET Crash Batch'), findsNothing);

        provider.dispose();
      },
    );

    testWidgets(
      'CoursesScreen CourseGrid displays deleted course message instead of all courses',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        fakeAuth.user = const UserModel(
          id: 'stu-deleted-4',
          name: 'Student Demo',
          email: 'demo4@example.com',
          role: 'student',
          courseId: 'CRS-TECH-DEMO',
          courseIds: ['CRS-TECH-DEMO'],
          course: 'tech demo',
        );
        fakeCourseService.courses = [
          _makeCourse(
            id: 'mongo-1',
            canonicalCourseId: 'CRS-000101',
            title: 'AIAPGET Intensive',
            isEnrolledFromApi: true,
          ),
        ];

        final provider = CourseProvider(
          authService: fakeAuth,
          courseService: fakeCourseService,
          autoFetch: false,
        );
        await provider.fetchCourses(forceRefresh: true);

        await tester.pumpWidget(
          ChangeNotifierProvider<CourseProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: CourseGrid()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(CourseProvider.deletedCourseMessage),
          findsOneWidget,
        );
        expect(find.text('AIAPGET Intensive'), findsNothing);

        provider.dispose();
      },
    );
  });
}
