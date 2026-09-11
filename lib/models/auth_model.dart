class UserModel {
  final String id;
  final String name;
  final String email;
  final String role; // 'student', 'admin', 'superadmin', etc.
  final bool isApproved;
  final String accountStatus; // 'pending', 'approved', 'rejected'
  final String? phone;
  final String? contactNumber;
  final String? qualification;
  final String? dateOfBirth;
  final String? course;
  final String? enrolledCourse;
  final List<dynamic> subscriptions;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.isApproved = false,
    this.accountStatus = 'pending',
    this.phone,
    this.contactNumber,
    this.qualification,
    this.dateOfBirth,
    this.course,
    this.enrolledCourse,
    this.subscriptions = const [],
  });

  bool get isAdmin => role.toLowerCase() == 'admin' || role.toLowerCase() == 'superadmin';
  bool get isStudent => role.toLowerCase() == 'student';
  bool get checkIsApproved {
    final status = accountStatus.toLowerCase().trim();
    return isApproved || status == 'approved' || status == 'active' || isAdmin;
  }
  bool get isPending => !checkIsApproved && (accountStatus.toLowerCase().trim() == 'pending' || accountStatus.trim().isEmpty);
  bool get isRejected => accountStatus.toLowerCase().trim() == 'rejected';

  /// Helper to derive student initials for the avatar badge (e.g. "Dr. Sarah" -> "DS", "Alex" -> "AL")
  String get initials {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return 'S';
    final parts = cleanName.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      final first = parts[0].isNotEmpty ? parts[0][0] : '';
      final second = parts[1].isNotEmpty ? parts[1][0] : '';
      return '$first$second'.toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return 'S';
  }

  /// Subtitle text to display below the student's name (e.g. Course or "Student")
  String get displaySubtitle {
    if (course != null && course!.trim().isNotEmpty) return course!.trim();
    if (enrolledCourse != null && enrolledCourse!.trim().isNotEmpty) {
      return enrolledCourse!.trim();
    }
    if (qualification != null && qualification!.trim().isNotEmpty) {
      return qualification!.trim();
    }
    if (role.trim().isNotEmpty) {
      final r = role.trim();
      return r[0].toUpperCase() + r.substring(1).toLowerCase();
    }
    return 'Student';
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final String statusStr = (json['accountStatus'] ?? json['status'] ?? json['approvalStatus'] ?? '').toString().toLowerCase().trim();
    final String roleStr = (json['role'] ?? 'student').toString().toLowerCase().trim();
    final bool isAdminUser = roleStr == 'admin' || roleStr == 'superadmin';
    final bool parsedApproved = json['isApproved'] == true ||
        json['approved'] == true ||
        statusStr == 'approved' ||
        statusStr == 'active' ||
        isAdminUser;
    final String parsedStatus = statusStr.isNotEmpty ? statusStr : (parsedApproved ? 'approved' : 'pending');

    return UserModel(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['name'] ?? json['username'] ?? json['displayName'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      role: roleStr,
      isApproved: parsedApproved,
      accountStatus: parsedStatus,
      phone: (json['phone'] ?? json['contactNumber'])?.toString(),
      contactNumber: (json['contactNumber'] ?? json['phone'])?.toString(),
      qualification: json['qualification']?.toString(),
      dateOfBirth: (json['dateOfBirth'] ?? json['dob'])?.toString(),
      course: (json['course'] ?? json['enrolledCourse'] ?? json['courseName'])?.toString(),
      enrolledCourse: (json['enrolledCourse'] ?? json['course'])?.toString(),
      subscriptions: json['subscriptions'] is List
          ? List<dynamic>.from(json['subscriptions'])
          : (json['enrolledCourses'] is List
              ? List<dynamic>.from(json['enrolledCourses'])
              : (json['enrolledCoursesList'] is List
                  ? List<dynamic>.from(json['enrolledCoursesList'])
                  : const [])),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'isApproved': isApproved,
      'accountStatus': accountStatus,
      if (phone != null) 'phone': phone,
      if (contactNumber != null) 'contactNumber': contactNumber,
      if (qualification != null) 'qualification': qualification,
      if (dateOfBirth != null) 'dateOfBirth': dateOfBirth,
      if (course != null) 'course': course,
      if (enrolledCourse != null) 'enrolledCourse': enrolledCourse,
      if (subscriptions.isNotEmpty) 'subscriptions': subscriptions,
    };
  }
}

class AuthResponse {
  final bool success;
  final String? token;
  final UserModel? user;
  final String? role;
  final String? message;

  const AuthResponse({
    required this.success,
    this.token,
    this.user,
    this.role,
    this.message,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final bool isSuccess = json['success'] == true ||
        json['status'] == true ||
        json['status'] == 'success' ||
        json['token'] != null ||
        json['data']?['token'] != null;

    final token = json['token'] ??
        json['data']?['token'] ??
        json['accessToken'] ??
        (isSuccess ? 'authenticated_session' : null);

    Map<String, dynamic>? userData;
    if (json['user'] is Map<String, dynamic>) {
      userData = json['user'];
    } else if (json['data'] is Map<String, dynamic> &&
        json['data']['user'] is Map<String, dynamic>) {
      userData = json['data']['user'];
    } else if (json['data'] is Map<String, dynamic>) {
      userData = json['data'];
    }

    final user = userData != null ? UserModel.fromJson(userData) : null;
    final role = (json['role'] ?? json['data']?['role'] ?? user?.role)
        ?.toString()
        .toLowerCase()
        .trim();
    final message = json['message'] ?? json['msg'] ?? json['error'];

    return AuthResponse(
      success: isSuccess,
      token: token?.toString(),
      user: user,
      role: role,
      message: message?.toString(),
    );
  }
}
