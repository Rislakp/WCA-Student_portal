import 'package:flutter/material.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/core/utils/network_diagnostics.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';
import '../models/course_model.dart';
import '../../../services/course_service.dart';

class CourseProvider extends ChangeNotifier {
  final CourseService _courseService;
  final AuthService _authService;

  List<CourseModel> _allCourses = [];
  bool _isLoading = true;
  bool _isRefreshing = false;
  String? _errorMessage;
  String? _refreshErrorMessage;
  NetworkErrorCategory? _lastErrorCategory;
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

  // ── Multi-course: selected course tracking ───────────────────────────────
  /// The course ID the student is currently viewing (may differ from primary).
  String? _selectedCourseId;

  /// All CourseModel objects the student is enrolled in (multi-course support).
  List<CourseModel> _enrolledCourseObjects = [];
  // ────────────────────────────────────────────────────────────────────────

  CourseProvider({
    CourseService? courseService,
    AuthService? authService,
    bool autoFetch = true,
  })  : _courseService = courseService ?? CourseService(),
        _authService = authService ?? AuthService() {
    CustomAppBar.authNotifier.addListener(_handleAuthChanged);
    if (autoFetch) {
      fetchCourses();
    }
  }

  @visibleForTesting
  Future<void> initializeFromCache() async {
    try {
      final cachedUser = await _authService.getCurrentUser();
      if (cachedUser != null && _currentUser == null) {
        _currentUser = cachedUser;
        final allEnrolledIds = cachedUser.enrolledCourseIds;
        _resolvedCourseId = allEnrolledIds.isNotEmpty
            ? allEnrolledIds.first
            : cachedUser.registeredCourseId;
        _syncUserEnrollments();
        notifyListeners();
      }
    } catch (_) {}
  }

  void _handleAuthChanged() {
    Future<void>.microtask(() async {
      try {
        final loggedIn = await _authService.isLoggedIn();
        if (!loggedIn) {
          if (isSessionExpired && !hasUsableData) return;
          clearSession();
          return;
        }
      } catch (_) {}
      await fetchCourses(forceRefresh: true);
    });
  }

  /// Drops the in-memory course context immediately when the student logs out.
  /// The next authenticated refresh must rebuild it from that student's profile.
  void clearSession() {
    _allCourses = [];
    _currentUser = null;
    _registeredCourse = null;
    _resolvedCourseId = null;
    _selectedCourseId = null;
    _enrolledCourseObjects = [];
    _courseContextInitialized = false;
    _enrolledCourseIds.clear();
    _enrolledTitles.clear();
    _errorMessage = null;
    _refreshErrorMessage = null;
    _lastErrorCategory = null;
    _isLoading = false;
    _isRefreshing = false;
    notifyListeners();
  }

  void clearCourseContext() => clearSession();

  @override
  void dispose() {
    CustomAppBar.authNotifier.removeListener(_handleAuthChanged);
    super.dispose();
  }

  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  String? get errorMessage => _errorMessage;
  String? get refreshErrorMessage => _refreshErrorMessage;
  NetworkErrorCategory? get lastErrorCategory => _lastErrorCategory;
  bool get hasUsableData => _currentUser != null || _allCourses.isNotEmpty;
  bool get isSessionExpired =>
      _lastErrorCategory == NetworkErrorCategory.sessionExpired;
  String get searchQuery => _searchQuery;
  String get selectedCategory => _selectedCategory;
  UserModel? get currentUser => _currentUser;
  CourseModel? get registeredCourse => _registeredCourse;
  String? get resolvedCourseId => _resolvedCourseId;
  bool get isCourseContextInitialized => _courseContextInitialized;
  int get totalCoursesCount => _allCourses.length;
  List<CourseModel> get allCourses => _allCourses;

  // ── Multi-course getters ─────────────────────────────────────────────────
  /// The course ID currently selected for viewing. Defaults to primary course.
  String? get selectedCourseId => _selectedCourseId ?? _resolvedCourseId;

  /// The CourseModel currently selected for viewing.
  CourseModel? get selectedCourse {
    final id = selectedCourseId;
    if (id == null) return _registeredCourse;
    try {
      return _enrolledCourseObjects.firstWhere(
        (c) =>
            c.canonicalCourseId.toLowerCase() == id.toLowerCase() ||
            c.id.toLowerCase() == id.toLowerCase(),
        orElse: () => _enrolledCourseObjects.first,
      );
    } catch (_) {
      return _registeredCourse;
    }
  }

  /// All CourseModel objects the student is enrolled in.
  List<CourseModel> get enrolledCourseObjects => _enrolledCourseObjects;

  /// Whether the student has multiple enrolled courses.
  bool get hasMultipleCourses => _enrolledCourseObjects.length > 1;
  // ────────────────────────────────────────────────────────────────────────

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

    // Seed from cache if available on startup and not forcing a fresh reload
    if (!forceRefresh && _currentUser == null) {
      await initializeFromCache();
    }

    final bool isBackgroundRefresh = hasUsableData;
    if (isBackgroundRefresh) {
      _isRefreshing = true;
      _refreshErrorMessage = null;
    } else {
      _isLoading = true;
      _errorMessage = null;
      _refreshErrorMessage = null;
    }
    _lastErrorCategory = null;
    notifyListeners();

    try {
      debugPrint('[COURSE PROVIDER] Fetching profile and courses in parallel...');
      final results = await Future.wait([
        _authService.fetchUserProfile(),
        _courseService.getActiveCourses(),
      ]);

      final fetchedUser = results[0] as UserModel?;
      final fetchedCourses = results[1] as List<CourseModel>;

      debugPrint(
          '[COURSE PROVIDER] Fetched user: ${fetchedUser?.name} (ID: ${fetchedUser?.id}) and ${fetchedCourses.length} courses');

      if (fetchedUser == null) {
        final hasSession = await _authService.isLoggedIn();
        if (hasSession) {
          throw Exception(
              'Unable to load your student profile. Please try again.');
        }
        return;
      }

      _currentUser = fetchedUser;
      _allCourses = fetchedCourses;

      final allEnrolledIds = _currentUser!.enrolledCourseIds;
      _resolvedCourseId = allEnrolledIds.isNotEmpty
          ? allEnrolledIds.first
          : _currentUser!.registeredCourseId;

      if ((_resolvedCourseId == null || _resolvedCourseId!.isEmpty) &&
          fetchedCourses.isNotEmpty) {
        _resolvedCourseId = fetchedCourses.first.canonicalCourseId;
      }

      _syncUserEnrollments();

      _registeredCourse = fetchedCourses.isEmpty
          ? null
          : fetchedCourses.firstWhere(
              (course) => _courseMatchesEnrollment(course, _resolvedCourseId),
              orElse: () => fetchedCourses.first,
            );
      _courseContextInitialized = _registeredCourse != null;
      debugPrint(
          '[COURSE PROVIDER] Course context initialized: $_courseContextInitialized');
      if (_registeredCourse != null) {
        debugPrint(
            '[COURSE PROVIDER] Resolved course: ${_registeredCourse!.title} (${_registeredCourse!.id})');
      }

      // Multi-course: resolve enrolled CourseModel objects
      _enrolledCourseObjects = _resolveEnrolledCourses(fetchedCourses);
      debugPrint(
          '[COURSE PROVIDER] Enrolled course objects: ${_enrolledCourseObjects.map((c) => c.title).toList()}');

      // Preserve selectedCourseId only when it still belongs to this student
      if (_selectedCourseId != null) {
        final stillValid = _enrolledCourseObjects.any(
          (c) =>
              c.canonicalCourseId.toLowerCase() ==
              _selectedCourseId!.toLowerCase(),
        );
        if (!stillValid) _selectedCourseId = null;
      }

      _errorMessage = null;
      _refreshErrorMessage = null;
      _lastErrorCategory = null;
    } catch (error, stack) {
      final errorMsg = 'CourseProvider.fetchCourses error: $error';
      debugPrint(errorMsg);
      debugPrint('Stack: $stack');

      final categorized = NetworkDiagnostics.categorizeError(error);
      _lastErrorCategory = categorized.category;
      final displayError = categorized.userMessage;

      if (error is SessionExpiredException) {
        _allCourses = [];
        _enrolledCourseObjects = [];
        _currentUser = null;
        _registeredCourse = null;
        _resolvedCourseId = null;
        _selectedCourseId = null;
        _courseContextInitialized = false;
        _enrolledCourseIds.clear();
        _enrolledTitles.clear();
        _refreshErrorMessage = null;
        _errorMessage = displayError;
      } else if (isBackgroundRefresh) {
        _refreshErrorMessage = displayError;
      } else {
        _errorMessage = displayError;
        _allCourses = [];
      }
    } finally {
      _isFetching = false;
      _isLoading = false;
      _isRefreshing = false;
      notifyListeners();
      if (_refreshRequested) {
        _refreshRequested = false;
        Future<void>.microtask(() => fetchCourses(forceRefresh: true));
      }
    }
  }

  /// Updates the progress fields of a specific course in-memory for instant UI reactivity.
  void updateCourseProgress({
    required String courseId,
    required int completedItems,
    required int totalItems,
    required double progressPercentage,
    required String status,
  }) {
    final cleanId = courseId.trim().toLowerCase();
    if (cleanId.isEmpty) return;

    bool updated = false;
    _allCourses = _allCourses.map((c) {
      if (c.id.toLowerCase() == cleanId ||
          c.canonicalCourseId.toLowerCase() == cleanId ||
          c.enrollmentId.toLowerCase() == cleanId) {
        updated = true;
        return c.copyWith(
          completedItems: completedItems,
          totalItems: totalItems,
          progressPercentage: progressPercentage,
          progressStatus: status,
          status: status,
        );
      }
      return c;
    }).toList();

    if (updated) {
      _enrolledCourseObjects = _resolveEnrolledCourses(_allCourses);
      if (_registeredCourse != null &&
          (_registeredCourse!.id.toLowerCase() == cleanId ||
              _registeredCourse!.canonicalCourseId.toLowerCase() == cleanId ||
              _registeredCourse!.enrollmentId.toLowerCase() == cleanId)) {
        _registeredCourse = _registeredCourse!.copyWith(
          completedItems: completedItems,
          totalItems: totalItems,
          progressPercentage: progressPercentage,
          progressStatus: status,
          status: status,
        );
      }
      notifyListeners();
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

    // ── Multi-course: add all canonical enrolled course IDs ──────────────
    for (final id in user.enrolledCourseIds) {
      addIdentifier(id);
    }
    // ────────────────────────────────────────────────────────────────────

    for (final sub in user.subscriptions) {
      addIdentifier(sub);
    }
  }

  /// Resolves which CourseModel objects correspond to the student's enrolled
  /// course IDs. Uses canonical enrolledCourseIds[], falls back to matching
  /// course catalog via _enrolledCourseIds set.
  List<CourseModel> _resolveEnrolledCourses(List<CourseModel> catalog) {
    if (catalog.isEmpty) return [];

    final user = _currentUser;
    final canonicalIds = user?.enrolledCourseIds ?? [];

    // Fast path: if there's only one course in catalog, return it
    if (catalog.length == 1) return List<CourseModel>.from(catalog);

    // Match catalog entries against canonical enrolled IDs
    final matched = <CourseModel>[];
    for (final course in catalog) {
      final cId = course.canonicalCourseId.trim().toLowerCase();
      final mongoId = course.id.trim().toLowerCase();
      final cTitle = course.title.trim().toLowerCase();

      final matchesCanonical = canonicalIds
          .any((id) => id.toLowerCase() == cId || id.toLowerCase() == mongoId);
      final matchesEnrolledSet = _enrolledCourseIds.any(
        (id) =>
            id.toLowerCase() == cId ||
            id.toLowerCase() == mongoId ||
            id.toLowerCase() == cTitle,
      );

      if (matchesCanonical || matchesEnrolledSet || course.isEnrolledFromApi) {
        matched.add(course);
      }
    }

    // If no matches found, fall back to all catalog courses (single-course case)
    return matched.isEmpty ? List<CourseModel>.from(catalog) : matched;
  }

  // ── Multi-course: course switcher API ───────────────────────────────────

  /// Switches the active course to [courseId], if it's in enrolledCourseIds.
  /// Returns true on success, false if the switch was rejected (not enrolled).
  bool switchCourse(String courseId) {
    final normalized = courseId.trim().toLowerCase();
    if (normalized.isEmpty) return false;

    final isValid = _enrolledCourseObjects.any(
      (c) =>
          c.canonicalCourseId.toLowerCase() == normalized ||
          c.id.toLowerCase() == normalized,
    );
    if (!isValid) {
      debugPrint(
          '[COURSE SWITCHER] Rejected switch to $courseId — not in enrolled list.');
      return false;
    }

    if (_selectedCourseId?.toLowerCase() == normalized) return true; // no-op
    _selectedCourseId = courseId.trim();
    debugPrint('[COURSE SWITCHER] Switched to course: $courseId');
    notifyListeners();
    return true;
  }

  /// Resets the selected course back to the primary (first enrolled) course.
  void resetSelectedCourse() {
    _selectedCourseId = null;
    notifyListeners();
  }
  // ────────────────────────────────────────────────────────────────────────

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

    final cleanId = course.canonicalCourseId.trim();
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
    _enrolledCourseIds.add(course.canonicalCourseId.trim());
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
    final catalog = _currentUser == null ? _allCourses : _enrolledCourseObjects;
    return catalog.where((course) {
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
