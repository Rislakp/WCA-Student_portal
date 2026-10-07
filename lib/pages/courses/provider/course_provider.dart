import 'package:flutter/material.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';
import '../models/course_model.dart';
import '../../../services/course_service.dart';

class CourseProvider extends ChangeNotifier {
  final CourseService _courseService = CourseService();
  final AuthService _authService = AuthService();

  List<CourseModel> _allCourses = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = "";
  String _selectedCategory = "All Categories";

  UserModel? _currentUser;
  CourseModel? _registeredCourse;
  String? _resolvedCourseId;
  bool _courseContextInitialized = false;
  bool _isFetching = false;
  bool _refreshRequested = false;
  final Set<String> _enrolledCourseIds = {};
  final Set<String> _enrolledTitles = {};

  CourseProvider() {
    CustomAppBar.authNotifier.addListener(_handleAuthChanged);
    fetchCourses();
  }

  void _handleAuthChanged() {
    fetchCourses(forceRefresh: true);
  }

  /// Drops the in-memory course context immediately when the student logs out.
  /// The next authenticated refresh must rebuild it from that student's profile.
  void clearSession() {
    _allCourses = [];
    _currentUser = null;
    _registeredCourse = null;
    _resolvedCourseId = null;
    _courseContextInitialized = false;
    _enrolledCourseIds.clear();
    _enrolledTitles.clear();
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    CustomAppBar.authNotifier.removeListener(_handleAuthChanged);
    super.dispose();
  }

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  String get selectedCategory => _selectedCategory;
  UserModel? get currentUser => _currentUser;
  CourseModel? get registeredCourse => _registeredCourse;
  String? get resolvedCourseId => _resolvedCourseId;
  bool get isCourseContextInitialized => _courseContextInitialized;
  int get totalCoursesCount => _allCourses.length;
  List<CourseModel> get allCourses => _allCourses;

  int get enrolledCoursesCount {
    return _allCourses.where((c) => isEnrolled(c)).length;
  }

  int get publishedCoursesCount {
    return _allCourses.where((c) => c.isPublished).length;
  }

  List<String> get availableCategories {
    final Set<String> categories = {'All Categories'};
    for (final c in _allCourses) {
      if (c.category.trim().isNotEmpty) {
        categories.add(c.category.trim());
      }
    }
    return categories.toList();
  }

  void setSearchQuery(String query) {
    _searchQuery = query.trim();
    notifyListeners();
  }

  void setSelectedCategory(String category) {
    _selectedCategory = category.trim();
    notifyListeners();
  }

  void resetFilters() {
    _searchQuery = "";
    _selectedCategory = "All Categories";
    notifyListeners();
  }

  /// Fetches the course catalog and synchronizes the student's profile & subscriptions.
  Future<void> fetchCourses({bool forceRefresh = false}) async {
    if (_isFetching) {
      _refreshRequested = _refreshRequested || forceRefresh;
      return;
    }

    _isFetching = true;
    _isLoading = true;
    _errorMessage = null;
    // Keep only an in-memory context from this same authenticated student as
    // the documented secondary source. Persistent storage is never used as
    // the final authority for course access.
    final String? existingStudentId = _currentUser?.id.trim();
    final String? existingCourseId = _resolvedCourseId;
    final CourseModel? existingCourse = _registeredCourse;
    _allCourses = [];
    _currentUser = null;
    _registeredCourse = null;
    _resolvedCourseId = null;
    _courseContextInitialized = false;
    _enrolledCourseIds.clear();
    _enrolledTitles.clear();
    // Removed synchronous notifyListeners() to prevent "setState() or markNeedsBuild() called during build" errors
    // when Provider is initialized on the first frame.

    try {
      // 1. The fresh authenticated profile is authoritative for courseId.
      debugPrint('[COURSE PROVIDER] Fetching authenticated student profile...');
      try {
        _currentUser = await _authService.fetchUserProfile();
      } catch (profileError, profileStack) {
        debugPrint('[COURSE PROVIDER ERROR] Profile fetch exception: $profileError');
        debugPrint('Stack: $profileStack');
        final errStr = profileError.toString().toLowerCase();
        if (errStr.contains('timeout')) {
          throw Exception('Connection timed out while loading your profile. Please check your network and try again.');
        } else if (errStr.contains('socket') || errStr.contains('network') || errStr.contains('clientexception')) {
          throw Exception('Network connection error. Please check your internet connection.');
        } else if (errStr.contains('expired') || errStr.contains('401') || errStr.contains('unauthorized')) {
          throw Exception('Your session has expired. Please log in again.');
        } else if (profileError is FormatException || errStr.contains('formatexception') || errStr.contains('parse')) {
          throw Exception('Profile data parsing error. Please try reloading or contact support.');
        } else {
          throw Exception(profileError.toString().replaceFirst('Exception: ', '').replaceFirst('FormatException: ', ''));
        }
      }

      debugPrint('[COURSE PROVIDER] Current user after profile fetch: ${_currentUser?.name} (ID: ${_currentUser?.id})');
      if (_currentUser == null) {
        final hasSession = await _authService.isLoggedIn();
        if (hasSession) {
          throw Exception('Unable to load your student profile. Please try again.');
        }
        return;
      }

      _resolvedCourseId = _currentUser!.registeredCourseId;
      if ((_resolvedCourseId == null || _resolvedCourseId!.isEmpty) &&
          existingStudentId != null &&
          existingStudentId.isNotEmpty &&
          existingStudentId == _currentUser!.id.trim() &&
          existingCourseId != null &&
          existingCourseId.isNotEmpty &&
          existingCourse != null) {
        _resolvedCourseId = existingCourseId;
        _registeredCourse = existingCourse;
        debugPrint('[COURSE CONTEXT] Using existing authenticated course context.');
      }
      debugPrint('[COURSE PROVIDER] Resolved courseId: ${_resolvedCourseId ?? "(missing)"}');

      if (_resolvedCourseId == null || _resolvedCourseId!.isEmpty) {
        throw Exception(
            'Your registered course information is missing. Please contact the administrator.');
      }
      _syncUserEnrollments();

      // 2. The API is already scoped to the authenticated student. Resolve its
      // result against the profile Mongo/ObjectId before exposing it to the UI.
      // The authenticated endpoint is scoped to this student. Keep all assigned
      // courses instead of filtering by the legacy primary course value.
      final courses = await _courseService.getActiveCourses();
      _allCourses = courses;
      _registeredCourse = courses.isEmpty
          ? null
          : courses.firstWhere(
              (course) => _courseMatchesEnrollment(course, _resolvedCourseId),
              orElse: () => courses.first,
            );
      _courseContextInitialized = _registeredCourse != null;
      debugPrint('[COURSE PROVIDER] Course context initialized: $_courseContextInitialized');
      if (_registeredCourse != null) {
        debugPrint('[COURSE PROVIDER] Resolved course: ${_registeredCourse!.title} (${_registeredCourse!.id})');
      }
      _errorMessage = null;
    } catch (error, stack) {
      final errorMsg = 'CourseProvider.fetchCourses error: $error';
      debugPrint(errorMsg);
      debugPrint('Stack: $stack');
      final errStr = error.toString().toLowerCase();
      if (errStr.contains('403') || errStr.contains('access denied')) {
        _errorMessage = 'Access denied while loading your course.';
      } else if (errStr.contains('401') || errStr.contains('session expired') || errStr.contains('unauthorized')) {
        _errorMessage = 'Session expired. Please log in again.';
      } else if (errStr.contains('500') || errStr.contains('unable to load course')) {
        _errorMessage = 'Unable to load course. Please try again.';
      } else if (errStr.contains('network') || errStr.contains('socket') || errStr.contains('clientexception') || errStr.contains('timeout')) {
        _errorMessage = 'Network connection error.';
      } else {
        _errorMessage = error.toString().replaceFirst('Exception: ', '').replaceFirst('FormatException: ', '');
      }
      _allCourses = [];
    } finally {
      _isFetching = false;
      _isLoading = false;
      notifyListeners();
      if (_refreshRequested) {
        _refreshRequested = false;
        Future<void>.microtask(() => fetchCourses(forceRefresh: true));
      }
    }
  }

  void _syncUserEnrollments() {
    if (_currentUser == null) return;

    final user = _currentUser!;

    void addIdentifier(dynamic val) {
      if (val == null) return;
      if (val is String) {
        final s = val.trim();
        if (s.isNotEmpty) {
          _enrolledCourseIds.add(s);
          _enrolledTitles.add(s.toLowerCase());
        }
      } else if (val is Map) {
        for (final idKey in [
          'courseId',
          'course_id',
          'course',
          'id',
          '_id',
          'subscriptionId',
          'planId',
          'packageId'
        ]) {
          final idVal = val[idKey]?.toString().trim();
          if (idVal != null && idVal.isNotEmpty && idVal != '[object Object]') {
            _enrolledCourseIds.add(idVal);
          }
        }
        for (final titleKey in [
          'title',
          'courseTitle',
          'course_title',
          'name',
          'courseName',
          'course_name',
          'planName',
          'packageName'
        ]) {
          final titleVal = val[titleKey]?.toString().trim().toLowerCase();
          if (titleVal != null && titleVal.isNotEmpty) {
            _enrolledTitles.add(titleVal);
          }
        }
      }
    }

    addIdentifier(user.course);
    addIdentifier(user.courseId);
    addIdentifier(user.courseRef);
    addIdentifier(user.registeredCourseId);
    for (final courseId in user.courseIds) {
      addIdentifier(courseId);
    }
    addIdentifier(user.enrolledCourse);
    addIdentifier(user.registeredCourseId);

    for (final sub in user.subscriptions) {
      addIdentifier(sub);
    }
  }

  bool _courseMatchesEnrollment(CourseModel course, String? identifier) {
    final normalizedIdentifier = identifier?.trim().toLowerCase() ?? '';
    return normalizedIdentifier.isNotEmpty &&
        (course.id.trim().toLowerCase() == normalizedIdentifier ||
            course.enrollmentId.trim().toLowerCase() == normalizedIdentifier ||
            course.title.trim().toLowerCase() == normalizedIdentifier);
  }

  /// Checks whether the logged-in student is enrolled/subscribed in the given course.
  bool isEnrolled(CourseModel course) {
    // 1. Direct enrollment status provided by API course object
    if (course.isEnrolledFromApi) return true;

    final cleanId = course.id.trim();
    final cleanTitle = course.title.trim().toLowerCase();

    // 2. Explicit in-memory / session enrollment matching
    if (cleanId.isNotEmpty) {
      for (final id in _enrolledCourseIds) {
        final normalizedId = id.toLowerCase();
        if (id.isNotEmpty &&
            (normalizedId == cleanId.toLowerCase() ||
                normalizedId == course.enrollmentId.trim().toLowerCase())) {
          return true;
        }
      }
    }

    if (cleanTitle.isNotEmpty) {
      for (final t in _enrolledTitles) {
        if (t.isNotEmpty &&
            (cleanTitle == t ||
                cleanTitle.contains(t) ||
                t.contains(cleanTitle))) {
          return true;
        }
      }
    }

    // 3. Evaluation against authenticated student user object
    if (_currentUser != null) {
      final student = _currentUser!;

      // Check student subscriptions array
      for (final sub in student.subscriptions) {
        if (sub is String) {
          final s = sub.trim().toLowerCase();
          if (s.isNotEmpty &&
              (s == cleanId.toLowerCase() ||
                  s == cleanTitle ||
                  cleanTitle.contains(s) ||
                  s.contains(cleanTitle))) {
            return true;
          }
        } else if (sub is Map) {
          final subCourseId = (sub['courseId'] ??
                  sub['course_id'] ??
                  sub['course'] ??
                  sub['id'] ??
                  sub['_id'] ??
                  sub['subscriptionId'] ??
                  sub['planId'])
              ?.toString()
              .trim();
          if (subCourseId != null &&
              subCourseId.isNotEmpty &&
              (subCourseId == cleanId ||
                  subCourseId.toLowerCase() == cleanId.toLowerCase())) {
            return true;
          }

          final subTitle = (sub['title'] ??
                  sub['courseTitle'] ??
                  sub['name'] ??
                  sub['courseName'] ??
                  sub['planName'] ??
                  sub['packageName'])
              ?.toString()
              .trim()
              .toLowerCase();
          if (subTitle != null &&
              subTitle.isNotEmpty &&
              (subTitle == cleanTitle ||
                  cleanTitle.contains(subTitle) ||
                  subTitle.contains(cleanTitle))) {
            return true;
          }
        }
      }

      // Direct match on student's assigned course ID or name
      final sCourse = (student.course ?? '').trim().toLowerCase();
      final sEnrolled = (student.enrolledCourse ?? '').trim().toLowerCase();

      if (sCourse.isNotEmpty &&
          (sCourse == cleanTitle ||
              sCourse == cleanId.toLowerCase() ||
              cleanTitle.contains(sCourse) ||
              sCourse.contains(cleanTitle))) {
        return true;
      }

      if (sEnrolled.isNotEmpty &&
          (sEnrolled == cleanTitle ||
              sEnrolled == cleanId.toLowerCase() ||
              cleanTitle.contains(sEnrolled) ||
              sEnrolled.contains(cleanTitle))) {
        return true;
      }

      // If student has an active full-access subscription or active membership
      final status = student.accountStatus.toLowerCase().trim();
      final isAccountActive =
          student.checkIsApproved || status == 'active' || status == 'approved';

      if (isAccountActive &&
          student.role == 'student' &&
          (student.course?.isNotEmpty == true ||
              student.enrolledCourse?.isNotEmpty == true ||
              student.subscriptions.isNotEmpty)) {
        if (cleanId == student.id) return true;
      }
    }

    return false;
  }

  /// Handles enrolling the student into a course.
  Future<bool> enrollInCourse(BuildContext context, CourseModel course) async {
    final isLoggedIn = await _authService.isLoggedIn();
    if (!isLoggedIn) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Please sign in to enroll in this course.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: const Color(0xFF711322),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'LOGIN',
              textColor: Colors.white,
              onPressed: () {
                Navigator.of(context).pushNamed('/login');
              },
            ),
          ),
        );
      }
      return false;
    }

    // Mark enrollment in session
    _enrolledCourseIds.add(course.id.trim());
    _enrolledTitles.add(course.title.trim().toLowerCase());
    notifyListeners();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully enrolled in "${course.title}"!',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    }

    return true;
  }

  /// Filtered course list according to selected category and search input.
  List<CourseModel> get courses {
    return _allCourses.where((course) {
      // Category filtering
      if (_selectedCategory != "All Categories" && _selectedCategory != "All") {
        if (course.category.toLowerCase().trim() !=
            _selectedCategory.toLowerCase().trim()) {
          return false;
        }
      }

      // Search query filtering
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchesTitle = course.title.toLowerCase().contains(query);
        final matchesInstructor =
            course.instructor.toLowerCase().contains(query);
        final matchesCategory = course.category.toLowerCase().contains(query);
        final matchesDesc = course.description.toLowerCase().contains(query);

        return matchesTitle ||
            matchesInstructor ||
            matchesCategory ||
            matchesDesc;
      }

      return true;
    }).toList();
  }
}
