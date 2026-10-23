import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/core/utils/network_diagnostics.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/provider/faculty_provider.dart';
import 'package:student_frontend/provider/pricing_provider.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/course_service.dart';

class MockAuthService extends Fake implements AuthService {
  UserModel? mockUser;
  Object? errorToThrow;
  int fetchCallCount = 0;
  Completer<UserModel?>? hangCompleter;

  @override
  Future<UserModel?> fetchUserProfile() async {
    fetchCallCount++;
    if (hangCompleter != null) {
      return await hangCompleter!.future;
    }
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return mockUser;
  }

  @override
  Future<UserModel?> getCurrentUser() async => mockUser;

  @override
  Future<bool> isLoggedIn() async => true;

  @override
  Future<void> logout([BuildContext? context, bool notifyServer = true]) async {}
}

class MockCourseService extends Fake implements CourseService {
  List<CourseModel> mockCourses = [];
  Object? errorToThrow;
  int fetchCallCount = 0;
  Completer<List<CourseModel>>? hangCompleter;

  @override
  Future<List<CourseModel>> getActiveCourses() async {
    fetchCallCount++;
    if (hangCompleter != null) {
      return await hangCompleter!.future;
    }
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return mockCourses;
  }
}

class MockFacultyProvider extends ChangeNotifier implements FacultyProvider {
  @override
  Future<void> fetchFaculties({bool forceRefresh = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockPricingProvider extends ChangeNotifier implements PricingProvider {
  @override
  Future<void> fetchPlans({bool forceRefresh = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testUser = const UserModel(
    id: 'student-123',
    name: 'Dr. Test Student',
    email: 'student@example.com',
    role: 'student',
    courseId: 'course-101',
    courseIds: ['course-101'],
  );

  final testCourse = CourseModel(
    id: 'course-101',
    canonicalCourseId: 'course-101',
    enrollmentId: 'enroll-101',
    title: 'Clinical Repertory Mastery',
    instructor: 'Dr. Expert',
    category: 'Homeopathy',
    price: 4999,
    discountPrice: 3999,
    duration: '20 hours',
    students: 15,
    rating: 4.8,
    status: 'Published',
    badge: 'BESTSELLER',
    description: 'Advanced clinical methodology',
    image: '',
    modules: [],
  );

  group('NetworkDiagnostics Unit Tests', () {
    test('1. Categorizes SessionExpiredException as sessionExpired', () {
      final categorized = NetworkDiagnostics.categorizeError(
        SessionExpiredException('Session token has expired'),
      );
      expect(categorized.category, NetworkErrorCategory.sessionExpired);
      expect(categorized.statusCode, 401);
      expect(categorized.userMessage, contains('session has expired'));
    });

    test('2. Categorizes TimeoutException and timeouts as timeout', () {
      final categorized = NetworkDiagnostics.categorizeError(
        TimeoutException('Receive timeout after 30000ms'),
      );
      expect(categorized.category, NetworkErrorCategory.timeout);
      expect(categorized.userMessage, contains('timed out'));
    });

    test('3. Categorizes SocketException as offlineOrNetworkError', () {
      final categorized = NetworkDiagnostics.categorizeError(
        const SocketException('Failed host lookup'),
      );
      expect(categorized.category, NetworkErrorCategory.offlineOrNetworkError);
      expect(categorized.userMessage, contains('check your internet connection'));
    });

    test('4. Categorizes HTTP 500+ as serverError', () {
      final categorized = NetworkDiagnostics.categorizeError(
        Exception('Internal Server Error 502'),
        statusCode: 502,
      );
      expect(categorized.category, NetworkErrorCategory.serverError);
      expect(categorized.statusCode, 502);
      expect(categorized.userMessage, contains('temporarily unavailable'));
    });

    test('5. Categorizes 403 as accessDenied', () {
      final categorized = NetworkDiagnostics.categorizeError(
        Exception('Forbidden'),
        statusCode: 403,
      );
      expect(categorized.category, NetworkErrorCategory.accessDenied);
      expect(categorized.statusCode, 403);
      expect(categorized.userMessage, contains('Access denied'));
    });

    test('6. Bounded retry backoff retries transient failures and succeeds', () async {
      int attempts = 0;
      final result = await NetworkDiagnostics.retryWithBackoff(
        () async {
          attempts++;
          if (attempts < 3) {
            throw const SocketException('Temporary network dropout');
          }
          return 'success';
        },
        maxRetries: 3,
        initialDelay: const Duration(milliseconds: 1),
      );
      expect(result, 'success');
      expect(attempts, 3);
    });

    test('7. Bounded retry backoff aborts immediately on non-transient auth error', () async {
      int attempts = 0;
      expect(
        () => NetworkDiagnostics.retryWithBackoff(
          () async {
            attempts++;
            throw SessionExpiredException('Token invalid');
          },
          maxRetries: 3,
          initialDelay: const Duration(milliseconds: 1),
        ),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(attempts, 1);
    });
  });

  group('CourseProvider Loading & Stale-While-Revalidate Tests', () {
    late MockAuthService mockAuth;
    late MockCourseService mockCourse;

    setUp(() {
      mockAuth = MockAuthService();
      mockCourse = MockCourseService();
    });

    test('8. Fast network and successful parallel load sets state cleanly', () async {
      mockAuth.mockUser = testUser;
      mockCourse.mockCourses = [testCourse];

      final provider = CourseProvider(
        authService: mockAuth,
        courseService: mockCourse,
        autoFetch: false,
      );

      await provider.fetchCourses(forceRefresh: true);

      expect(provider.isLoading, isFalse);
      expect(provider.isRefreshing, isFalse);
      expect(provider.hasUsableData, isTrue);
      expect(provider.currentUser?.name, 'Dr. Test Student');
      expect(provider.allCourses.length, 1);
      expect(provider.resolvedCourseId, 'course-101');
      expect(provider.errorMessage, isNull);
    });

    test('9. Prevents duplicate simultaneous profile requests', () async {
      final completerAuth = Completer<UserModel?>();
      final completerCourse = Completer<List<CourseModel>>();

      mockAuth.hangCompleter = completerAuth;
      mockCourse.hangCompleter = completerCourse;

      final provider = CourseProvider(
        authService: mockAuth,
        courseService: mockCourse,
        autoFetch: false,
      );

      // Start initial fetch
      final future1 = provider.fetchCourses(forceRefresh: true);
      await Future<void>.delayed(Duration.zero);

      expect(provider.isLoading, isTrue);
      expect(mockAuth.fetchCallCount, 1);
      expect(mockCourse.fetchCallCount, 1);

      // Trigger second fetch while first is in-flight
      final future2 = provider.fetchCourses();

      // Service calls remain 1 because duplicate in-flight call is ignored
      expect(mockAuth.fetchCallCount, 1);
      expect(mockCourse.fetchCallCount, 1);

      completerAuth.complete(testUser);
      completerCourse.complete([testCourse]);

      await future1;
      await future2;

      expect(provider.hasUsableData, isTrue);
    });

    test('10. Stale-while-revalidate: refresh failure preserves existing profile data', () async {
      mockAuth.mockUser = testUser;
      mockCourse.mockCourses = [testCourse];

      final provider = CourseProvider(
        authService: mockAuth,
        courseService: mockCourse,
        autoFetch: false,
      );

      // Successful first load
      await provider.fetchCourses(forceRefresh: true);
      expect(provider.hasUsableData, isTrue);
      expect(provider.currentUser?.id, 'student-123');

      // Subsequent refresh fails with network error
      mockAuth.errorToThrow = const SocketException('Network disconnected');
      await provider.fetchCourses(forceRefresh: true);

      // Cached profile and courses are NOT wiped out
      expect(provider.hasUsableData, isTrue);
      expect(provider.currentUser?.id, 'student-123');
      expect(provider.allCourses.length, 1);
      expect(provider.errorMessage, isNull); // Main fatal error remains null
      expect(provider.refreshErrorMessage, contains('check your internet connection'));
      expect(provider.lastErrorCategory, NetworkErrorCategory.offlineOrNetworkError);
    });

    test('11. Session expiration on refresh or initial load flags session expired', () async {
      mockAuth.errorToThrow = SessionExpiredException('JWT token expired');

      final provider = CourseProvider(
        authService: mockAuth,
        courseService: mockCourse,
        autoFetch: false,
      );

      await provider.fetchCourses(forceRefresh: true);

      expect(provider.isSessionExpired, isTrue);
      expect(provider.lastErrorCategory, NetworkErrorCategory.sessionExpired);
      expect(provider.errorMessage, contains('session has expired'));
    });

    test('12. clearSession clears all in-memory data immediately upon logout', () async {
      mockAuth.mockUser = testUser;
      mockCourse.mockCourses = [testCourse];

      final provider = CourseProvider(
        authService: mockAuth,
        courseService: mockCourse,
        autoFetch: false,
      );

      await provider.fetchCourses(forceRefresh: true);
      expect(provider.hasUsableData, isTrue);

      provider.clearSession();

      expect(provider.currentUser, isNull);
      expect(provider.allCourses, isEmpty);
      expect(provider.resolvedCourseId, isNull);
      expect(provider.hasUsableData, isFalse);
    });
  });

  group('StudentDashboardScreen Widget Tests', () {
    late MockAuthService mockAuth;
    late MockCourseService mockCourse;
    late MockFacultyProvider facultyProvider;
    late MockPricingProvider pricingProvider;

    setUp(() {
      mockAuth = MockAuthService();
      mockCourse = MockCourseService();
      facultyProvider = MockFacultyProvider();
      pricingProvider = MockPricingProvider();
    });

    Widget createTestApp(CourseProvider cp) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<CourseProvider>.value(value: cp),
          ChangeNotifierProvider<FacultyProvider>.value(value: facultyProvider),
          ChangeNotifierProvider<PricingProvider>.value(value: pricingProvider),
        ],
        child: const MaterialApp(
          home: StudentDashboardScreen(),
        ),
      );
    }

    testWidgets('13. Renders skeleton placeholder while initially loading without cached data',
        (tester) async {
      final completerAuth = Completer<UserModel?>();
      final completerCourse = Completer<List<CourseModel>>();

      mockAuth.hangCompleter = completerAuth;
      mockCourse.hangCompleter = completerCourse;

      final cp = CourseProvider(
        authService: mockAuth,
        courseService: mockCourse,
        autoFetch: false,
      );

      // Start fetching but don't finish
      cp.fetchCourses();

      await tester.pumpWidget(createTestApp(cp));
      await tester.pump();

      expect(cp.isLoading, isTrue);
      expect(cp.hasUsableData, isFalse);

      // Skeleton layout elements are present
      expect(find.byType(SingleChildScrollView), findsOneWidget);

      // Cleanly complete hanging futures
      completerAuth.complete(testUser);
      completerCourse.complete([testCourse]);
    });
  });
}
