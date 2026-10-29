/// API Endpoint Constants for Homeopathy Application
class ApiConstants {
  /// The production endpoint must be the default for every packaged build.
  ///
  /// A local server can only be selected deliberately with
  /// `--dart-define=USE_LOCAL_API=true`; it can never be selected by a
  /// missing/invalid API URL on a physical device.
  static const bool isLocalDev =
      bool.fromEnvironment('USE_LOCAL_API', defaultValue: false);

  static const String localBaseUrl = 'http://localhost:5000/api';
  static const String prodBaseUrl =
      'https://api.whitecoat.academy/api';

  /// Optional HTTPS override for staging builds. Invalid values safely fall
  /// back to production instead of producing a relative/localhost URL.
  static const String _configuredBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: prodBaseUrl);

  static String get baseUrl {
    if (isLocalDev) return localBaseUrl;

    final Uri? configured = Uri.tryParse(_configuredBaseUrl);
    if (configured != null &&
        configured.scheme == 'https' &&
        configured.host.isNotEmpty) {
      return _configuredBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    }
    return prodBaseUrl;
  }

  /// Auth Endpoints
  static String get login => '$baseUrl/auth/login';
  static String get studentLogin => '$baseUrl/auth/student/login';
  static String get adminLogin => '$baseUrl/auth/admin/login';
  static String get register => '$baseUrl/auth/register';
  static String get me => '$baseUrl/auth/me';
  static String get refresh => '$baseUrl/auth/refresh';
  static String get logout => '$baseUrl/auth/logout';
  static String get forgotPassword => '$baseUrl/auth/forgot-password';
  static String get verifyResetOtp => '$baseUrl/auth/verify-otp';
  static String get resetPassword => '$baseUrl/auth/reset-password';
  static String get updatePassword => '$baseUrl/auth/update-password';

  /// Admin User Role Management Endpoint
  static String userRoleUpdate(String userId) =>
      '$baseUrl/v1/admin/users/$userId/role';

  /// Feature Endpoints
  static String get courses => '$baseUrl/courses';
  static String courseById(String id) => '$baseUrl/courses/$id';
  static String get extractMcqs => '$baseUrl/exams/extract-mcqs';
  static String get grandMock => '$baseUrl/exams/grand-mock';
  static String get testQuestions => '$baseUrl/test-questions';
  static String get studentResults => '$baseUrl/student/results';
  static String studentResultsByTestType(String testType) =>
      '$baseUrl/student/results?testType=${Uri.encodeComponent(testType)}';
  static String get studentExams => '$baseUrl/student/exams';
  static String studentExamEligibility(String examId) =>
      '$studentExams/$examId/eligibility';
  static String get unaniStudentExams => '$baseUrl/unani-exams/student';
  static String get studentCourses => '$baseUrl/student/courses';
  static String studentCourseLearn(String courseId) =>
      '$studentCourses/$courseId/learn';
  static String courseLearn(String courseId) => '$courses/$courseId/learn';
  static String directCourseLearn(String courseId) =>
      '${baseUrl.replaceAll('/api', '')}/courses/$courseId/learn';
  static String studentCourseProgress(String courseId) =>
      '$studentCourses/$courseId/progress';
  static String courseProgress(String courseId) =>
      '$courses/$courseId/progress';
  static String studentPatchLessonProgress(
          String courseId, String moduleId, String lessonId) =>
      '$studentCourses/$courseId/modules/$moduleId/lessons/$lessonId/progress';
  static String patchLessonProgress(
          String courseId, String moduleId, String lessonId) =>
      '$courses/$courseId/modules/$moduleId/lessons/$lessonId/progress';
  static String studentPatchItemProgress(
          String courseId, String moduleId, String lessonId, String itemId) =>
      '$studentCourses/$courseId/modules/$moduleId/lessons/$lessonId/items/$itemId/progress';
  static String patchItemProgress(
          String courseId, String moduleId, String lessonId, String itemId) =>
      '$courses/$courseId/modules/$moduleId/lessons/$lessonId/items/$itemId/progress';
  static String studentCourseStudyTime(String courseId) =>
      '$studentCourses/$courseId/study-time';
  static String courseStudyTime(String courseId) =>
      '$courses/$courseId/study-time';
  static String get recordings => '$baseUrl/recordings';
  static String get liveRecords => '$baseUrl/live-records';
    static String get mediaAccessUrl => '$baseUrl/s3-upload/media/access-url';
  static String studentAnswerKeyDownload(String examId, [String? resultId]) {
    if (resultId != null && resultId.trim().isNotEmpty) {
      return '$studentExams/$examId/results/${resultId.trim()}/answer-key/download';
    }
    return '$studentExams/$examId/answer-key/download';
  }

  static String studentResultAnswerKeyDownload(String examId, String resultId) =>
      '$studentExams/$examId/results/$resultId/answer-key/download';

  static String studentAnswerKey(String examId, [String? resultId]) {
    if (resultId != null && resultId.trim().isNotEmpty) {
      return '$studentExams/$examId/results/${resultId.trim()}/answer-key';
    }
    return '$studentExams/$examId/answer-key';
  }

  static String studentResultAnswerKey(String examId, String resultId) =>
      '$studentExams/$examId/results/$resultId/answer-key';

  /// Dedicated Unani Exam endpoints
  static String unaniExamResults(String examId) =>
      '$baseUrl/unani-exams/$examId/results';
  static String unaniExamResultById(String examId, String resultId) =>
      '$baseUrl/unani-exams/$examId/results/$resultId';
  static String unaniExamStudentResult(String examId) =>
      '$baseUrl/unani-exams/student/$examId/result';
  static String unaniExamAnswerKey(String examId, [String? resultId]) {
    if (resultId != null && resultId.trim().isNotEmpty) {
      return '$baseUrl/unani-exams/student/$examId/results/${resultId.trim()}/answer-key';
    }
    return '$baseUrl/unani-exams/student/$examId/answer-key';
  }
  static String unaniExamAnswerKeyDownload(String examId, [String? resultId]) {
    if (resultId != null && resultId.trim().isNotEmpty) {
      return '$baseUrl/unani-exams/student/$examId/results/${resultId.trim()}/answer-key/download';
    }
    return '$baseUrl/unani-exams/student/$examId/answer-key/download';
  }



  /// Student Endpoints
  static String get adminStudents => '$baseUrl/v1/admin/students';
  static String get students => '$baseUrl/v1/students';
  static String studentById(String id) => '$baseUrl/v1/students/$id';
  static String get studentFaculty => '$baseUrl/student/faculty';
  static String studentFacultyById(String id) => '$studentFaculty/$id';

  /// Subscription Endpoints
  static String get subscriptionPlans => '$baseUrl/v1/subscriptions/plans';
  static String get selectSubscription => '$baseUrl/v1/subscriptions/select';
}
