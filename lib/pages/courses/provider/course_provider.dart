import 'package:flutter/material.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_service.dart';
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
  final Set<String> _enrolledCourseIds = {};
  final Set<String> _enrolledTitles = {};

  CourseProvider() {
    fetchCourses();
  }

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  String get selectedCategory => _selectedCategory;
  UserModel? get currentUser => _currentUser;
  int get totalCoursesCount => _allCourses.length;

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
  Future<void> fetchCourses() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // 1. Fetch authenticated user profile & enrollments
      try {
        _currentUser = await _authService.fetchUserProfile();
        _currentUser ??= await _authService.getCurrentUser();
        _syncUserEnrollments();
      } catch (e) {
        debugPrint('CourseProvider: Could not fetch student profile: $e');
      }

      // 2. Fetch courses list
      _allCourses = await _courseService.getActiveCourses();
    } catch (error) {
      _errorMessage = error.toString().replaceFirst('Exception: ', '');
      _allCourses = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _syncUserEnrollments() {
    if (_currentUser == null) return;

    final user = _currentUser!;
    if (user.course != null && user.course!.trim().isNotEmpty) {
      final c = user.course!.trim().toLowerCase();
      _enrolledTitles.add(c);
      _enrolledCourseIds.add(user.course!.trim());
    }

    if (user.enrolledCourse != null && user.enrolledCourse!.trim().isNotEmpty) {
      final ec = user.enrolledCourse!.trim().toLowerCase();
      _enrolledTitles.add(ec);
      _enrolledCourseIds.add(user.enrolledCourse!.trim());
    }

    for (final sub in user.subscriptions) {
      if (sub is String && sub.trim().isNotEmpty) {
        _enrolledCourseIds.add(sub.trim());
      } else if (sub is Map) {
        final subCourseId = (sub['courseId'] ??
                sub['course'] ??
                sub['id'] ??
                sub['_id'] ??
                sub['subscriptionId'])
            ?.toString()
            .trim();
        if (subCourseId != null && subCourseId.isNotEmpty) {
          _enrolledCourseIds.add(subCourseId);
        }
        final subCourseTitle = (sub['title'] ??
                sub['courseTitle'] ??
                sub['name'] ??
                sub['planName'])
            ?.toString()
            .trim()
            .toLowerCase();
        if (subCourseTitle != null && subCourseTitle.isNotEmpty) {
          _enrolledTitles.add(subCourseTitle);
        }
      }
    }
  }

  /// Checks whether the logged-in student is enrolled in the given course.
  bool isEnrolled(CourseModel course) {
    // 1. Explicit in-memory / session enrollment
    final cleanId = course.id.trim();
    final cleanTitle = course.title.trim().toLowerCase();

    if (_enrolledCourseIds.contains(cleanId)) return true;
    if (_enrolledTitles.contains(cleanTitle)) return true;

    // 2. Evaluation against authenticated student user object
    if (_currentUser != null) {
      final student = _currentUser!;

      // Check student subscriptions array
      for (final sub in student.subscriptions) {
        if (sub is String) {
          final s = sub.trim();
          if (s == cleanId || s.toLowerCase() == cleanTitle) return true;
        } else if (sub is Map) {
          final subCourseId = (sub['courseId'] ??
                  sub['course'] ??
                  sub['id'] ??
                  sub['_id'] ??
                  sub['subscriptionId'])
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
                  sub['planName'])
              ?.toString()
              .trim()
              .toLowerCase();
          if (subTitle != null &&
              subTitle.isNotEmpty &&
              (subTitle == cleanTitle || cleanTitle.contains(subTitle))) {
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
              cleanTitle.contains(sCourse))) {
        return true;
      }

      if (sEnrolled.isNotEmpty &&
          (sEnrolled == cleanTitle ||
              sEnrolled == cleanId.toLowerCase() ||
              cleanTitle.contains(sEnrolled))) {
        return true;
      }

      // If student has an active full-access subscription or active trial
      final status = student.accountStatus.toLowerCase().trim();
      final isAccountActive =
          student.checkIsApproved || status == 'active' || status == 'approved';

      // If user holds a valid active membership
      if (isAccountActive &&
          student.role == 'student' &&
          (student.course?.isNotEmpty == true ||
              student.enrolledCourse?.isNotEmpty == true)) {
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
      if (_selectedCategory != "All Categories" &&
          _selectedCategory != "All") {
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
