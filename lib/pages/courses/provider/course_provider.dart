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

  static const String deletedCourseMessage =
      'This course is deleted, contact your instructor.';

  // ── Multi-course getters ─────────────────────────────────────────────────
  /// The course ID currently selected for viewing. Defaults to primary course.
  String? get selectedCourseId => _selectedCourseId ?? _resolvedCourseId;

  /// True when an authenticated student has explicit enrolled/assigned
  /// course metadata in their profile.
  bool get hasExplicitEnrollment {
    final user = _currentUser;
    if (user == null) return false;
    final role = user.role.trim().toLowerCase();
    if (role == 'admin' || role == 'superadmin') return false;
    return user.enrolledCourseIds.any(_isValidCourseIdentifier) ||
        _isValidCourseIdentifier(user.courseId) ||
        _isValidCourseIdentifier(user.courseRef) ||
        _isValidCourseIdentifier(user.course) ||
        _isValidCourseIdentifier(user.enrolledCourse) ||
        user.subscriptions.isNotEmpty ||
        _enrolledCourseIds.any(_isValidCourseIdentifier) ||
        _enrolledTitles.any(_isValidCourseIdentifier);
  }

  /// True when the student has an assigned/enrolled course in their profile,
  /// loading has finished without error, and none of the active courses match.
  bool get isEnrolledCourseDeleted {
    if (_isLoading || _errorMessage != null) return false;
    if (_currentUser == null || !hasExplicitEnrollment) return false;
    return _enrolledCourseObjects.isEmpty;
  }

  /// Human-friendly deleted course name when available (never a raw Mongo ObjectId).
  String? get deletedCourseName {
    final name = _currentUser?.registeredCourseName?.trim();
    if (name != null && _isValidCourseIdentifier(name)) return name;
    final id = _resolvedCourseId?.trim();
    if (id != null &&
        _isValidCourseIdentifier(id) &&
        !RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(id)) {
      return id;
    }
    return null;
  }

  /// The CourseModel currently selected for viewing.
  CourseModel? get selectedCourse {
    if (isEnrolledCourseDeleted) return null;
    final id = selectedCourseId;
    if (id == null) return _registeredCourse;
    if (_enrolledCourseObjects.isEmpty) return _registeredCourse;
    for (final c in _enrolledCourseObjects) {
      if (c.canonicalCourseId.toLowerCase() == id.toLowerCase() ||
          c.id.toLowerCase() == id.toLowerCase() ||
          c.enrollmentId.toLowerCase() == id.toLowerCase() ||
          c.title.toLowerCase() == id.toLowerCase()) {
        return c;
      }
    }
    return _registeredCourse ?? _enrolledCourseObjects.first;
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
    final source = _currentUser == null ? _allCourses : _enrolledCourseObjects;
    final Set<String> categories = {'All Categories'};
    for (final c in source) {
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
      _enrolledCourseIds.clear();
      _enrolledTitles.clear();
      _syncUserEnrollments();

      final allEnrolledIds = _currentUser!.enrolledCourseIds;
      _resolvedCourseId = allEnrolledIds.isNotEmpty
          ? allEnrolledIds.first
          : _currentUser!.registeredCourseId;

      final explicitEnrollment = hasExplicitEnrollment;
      if (!explicitEnrollment &&
          (_resolvedCourseId == null || _resolvedCourseId!.isEmpty) &&
          fetchedCourses.isNotEmpty) {
        _resolvedCourseId = fetchedCourses.first.canonicalCourseId;
      }

      // Multi-course: resolve enrolled CourseModel objects strictly when
      // the student has explicit enrollment metadata so deleted courses
      // never fall back to showing the entire catalog.
      _enrolledCourseObjects = _resolveEnrolledCourses(fetchedCourses);
      debugPrint(
          '[COURSE PROVIDER] Enrolled course objects: ${_enrolledCourseObjects.map((c) => c.title).toList()}');

      CourseModel? matchedRegistered;
      for (final course in fetchedCourses) {
        if (_courseMatchesEnrollment(course, _resolvedCourseId)) {
          matchedRegistered = course;
          break;
        }
      }
      if (matchedRegistered == null && _enrolledCourseObjects.isNotEmpty) {
        matchedRegistered = _enrolledCourseObjects.first;
      } else if (matchedRegistered == null &&
          !explicitEnrollment &&
          fetchedCourses.isNotEmpty) {
        matchedRegistered = fetchedCourses.first;
      }
      _registeredCourse = matchedRegistered;
      _courseContextInitialized = _registeredCourse != null;
      debugPrint(
          '[COURSE PROVIDER] Course context initialized: $_courseContextInitialized');
      if (_registeredCourse != null) {
        debugPrint(
            '[COURSE PROVIDER] Resolved course: ${_registeredCourse!.title} (${_registeredCourse!.id})');
      }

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

  static bool _isValidCourseIdentifier(String? value) {
    if (value == null) return false;
    final lower = value.trim().toLowerCase();
    return lower.isNotEmpty &&
        lower != 'null' &&
        lower != 'undefined' &&
        lower != 'none' &&
        lower != '[object object]';
  }

  bool _matchesExplicitCourseRecord(CourseModel course) {
    final canonicalIds = _currentUser?.enrolledCourseIds ?? const <String>[];
    final cId = course.canonicalCourseId.trim().toLowerCase();
    final mongoId = course.id.trim().toLowerCase();
    final enrollmentId = course.enrollmentId.trim().toLowerCase();
    final cTitle = course.title.trim().toLowerCase();

    final matchesCanonical = canonicalIds.any((id) {
      final norm = id.trim().toLowerCase();
      return _isValidCourseIdentifier(norm) &&
          (norm == cId || norm == mongoId || norm == enrollmentId);
    });
    if (matchesCanonical) return true;

    final matchesEnrolledSet = _enrolledCourseIds.any((id) {
      final norm = id.trim().toLowerCase();
      return _isValidCourseIdentifier(norm) &&
          (norm == cId ||
              norm == mongoId ||
              norm == enrollmentId ||
              norm == cTitle);
    });
    if (matchesEnrolledSet) return true;

    if (cTitle.isNotEmpty &&
        _enrolledTitles.any(
          (t) => _isValidCourseIdentifier(t) && t.trim().toLowerCase() == cTitle,
        )) {
      return true;
    }

    return false;
  }

  /// Resolves which CourseModel objects correspond to the student's enrolled
  /// course IDs. When the student profile specifies enrolled courses, never
  /// fall back to unrelated catalog courses if the enrolled course was deleted.
  List<CourseModel> _resolveEnrolledCourses(List<CourseModel> catalog) {
    if (catalog.isEmpty) return [];

    if (hasExplicitEnrollment) {
      return catalog.where(_matchesExplicitCourseRecord).toList();
    }

    // Legacy / staff path without explicit student course constraints
    if (catalog.length == 1) return List<CourseModel>.from(catalog);
    final matched = catalog
        .where(
          (course) => _matchesExplicitCourseRecord(course) || course.isEnrolledFromApi,
        )
        .toList();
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
            course.canonicalCourseId.trim().toLowerCase() ==
                normalizedIdentifier ||
            course.enrollmentId.trim().toLowerCase() == normalizedIdentifier ||
            course.title.trim().toLowerCase() == normalizedIdentifier);
  }

  /// Checks whether the logged-in student is enrolled/subscribed in the given course.
  bool isEnrolled(CourseModel course) {
    if (hasExplicitEnrollment) {
      return _matchesExplicitCourseRecord(course);
    }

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
