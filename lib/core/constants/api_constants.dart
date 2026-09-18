/// API Endpoint Constants for Homeopathy Application
class ApiConstants {
  /// Toggle between Local Development server and Production server.
  /// Set [isLocalDev] to `false` for Production (https://api.whitecoat.academy/api)
  /// or `true` for local development (http://localhost:5000/api).
  static bool isLocalDev = false;

  static const String localBaseUrl = 'http://localhost:5000/api';
  static const String prodBaseUrl = 'https://homeopathybackend-1.onrender.com/api';

  /// Returns the active base URL depending on [isLocalDev].
  static String get baseUrl => isLocalDev ? localBaseUrl : prodBaseUrl;

  /// Auth Endpoints
  static String get login => '$baseUrl/auth/login';
  static String get studentLogin => '$baseUrl/auth/student/login';
  static String get adminLogin => '$baseUrl/auth/admin/login';
  static String get register => '$baseUrl/auth/register';
  static String get me => '$baseUrl/auth/me';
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
  static String get studentCourses => '$baseUrl/student/courses';
  static String studentCourseLearn(String courseId) =>
      '$studentCourses/$courseId/learn';
  static String courseLearn(String courseId) =>
      '$courses/$courseId/learn';
  static String directCourseLearn(String courseId) =>
      '${baseUrl.replaceAll('/api', '')}/courses/$courseId/learn';
  static String studentCourseProgress(String courseId) =>
      '$studentCourses/$courseId/progress';
  static String courseProgress(String courseId) =>
      '$courses/$courseId/progress';
  static String studentPatchLessonProgress(String courseId, String moduleId, String lessonId) =>
      '$studentCourses/$courseId/modules/$moduleId/lessons/$lessonId/progress';
  static String patchLessonProgress(String courseId, String moduleId, String lessonId) =>
      '$courses/$courseId/modules/$moduleId/lessons/$lessonId/progress';
  static String get recordings => '$baseUrl/recordings';
  static String get liveRecords => '$baseUrl/live-records';
  static String studentAnswerKeyDownload(String examId) =>
      '$studentExams/$examId/answer-key/download';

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
