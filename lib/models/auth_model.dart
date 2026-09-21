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
  final String? courseId;
  final String? courseRef;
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
    this.courseId,
    this.courseRef,
    this.enrolledCourse,
    this.subscriptions = const [],
  });

  bool get isAdmin =>
      role.toLowerCase() == 'admin' || role.toLowerCase() == 'superadmin';
  bool get isStudent => role.toLowerCase() == 'student';
  bool get checkIsApproved {
    final status = accountStatus.toLowerCase().trim();
    return isApproved || status == 'approved' || status == 'active' || isAdmin;
  }

  bool get isPending =>
      !checkIsApproved &&
      (accountStatus.toLowerCase().trim() == 'pending' ||
          accountStatus.trim().isEmpty);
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

  /// Single source of truth for the student's registered course ID
  String? get registeredCourseId {
    final ref = courseRef?.trim();
    if (ref != null && ref.isNotEmpty) return ref.toLowerCase();
    final id = courseId?.trim();
    if (id != null && id.isNotEmpty) return id.toLowerCase();
    final c = course?.trim();
    if (c != null && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(c)) {
      return c.toLowerCase();
    }
    for (final sub in subscriptions) {
      if (sub is String) {
        final s = sub.trim();
        if (s.isNotEmpty) return s.toLowerCase();
      } else if (sub is Map) {
        final subId = (sub['courseId'] ?? sub['course_id'] ?? sub['course'] ?? sub['_id'] ?? sub['id'])?.toString().trim();
        if (subId != null && subId.isNotEmpty) return subId.toLowerCase();
      }
    }
    return null;
  }

  /// Single source of truth for the student's registered course Name
  String? get registeredCourseName {
    final name = course ?? enrolledCourse;
    return name?.trim().isNotEmpty == true ? name!.trim() : null;
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> targetJson = json;
    if (json['student'] is Map<String, dynamic>) {
      targetJson = Map<String, dynamic>.from(json['student']);
    } else if (json['user'] is Map<String, dynamic>) {
      targetJson = Map<String, dynamic>.from(json['user']);
    } else if (json['profile'] is Map<String, dynamic>) {
      targetJson = Map<String, dynamic>.from(json['profile']);
    } else if (json['studentProfile'] is Map<String, dynamic>) {
      targetJson = Map<String, dynamic>.from(json['studentProfile']);
    }

    if (targetJson['data'] is Map<String, dynamic>) {
      final dataMap = Map<String, dynamic>.from(targetJson['data']);
      if (dataMap['student'] is Map<String, dynamic>) {
        targetJson = Map<String, dynamic>.from(dataMap['student']);
      } else if (dataMap['user'] is Map<String, dynamic>) {
        targetJson = Map<String, dynamic>.from(dataMap['user']);
      } else if (dataMap['profile'] is Map<String, dynamic>) {
        targetJson = Map<String, dynamic>.from(dataMap['profile']);
      } else if (dataMap['studentProfile'] is Map<String, dynamic>) {
        targetJson = Map<String, dynamic>.from(dataMap['studentProfile']);
      } else {
        targetJson = dataMap;
      }
    }

    String? extractId(dynamic val) {
      if (val == null) return null;
      if (val is Map) {
        final id = val['_id'] ?? val['id'] ?? val['courseId'] ?? val['course_id'];
        if (id != null && id.toString().trim().isNotEmpty) {
          return id.toString().trim();
        }
      } else if (val is String && val.trim().isNotEmpty) {
        return val.trim();
      }
      return null;
    }

    String? extractName(dynamic val) {
      if (val == null) return null;
      if (val is Map) {
        final name = val['title'] ?? val['name'] ?? val['courseTitle'] ?? val['courseName'];
        if (name != null && name.toString().trim().isNotEmpty) {
          return name.toString().trim();
        }
      } else if (val is String && val.trim().isNotEmpty) {
        if (!RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(val.trim())) {
          return val.trim();
        }
      }
      return null;
    }

    final dynamic courseField = targetJson['course'];
    final dynamic courseIdFromCourseField = courseField is Map
        ? extractId(courseField)
        : (courseField is String && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(courseField.trim())
            ? courseField.trim()
            : null);

    final dynamic rawCourseRef = targetJson['courseRef'] ?? targetJson['course_ref'];
    final dynamic nestedCourseRef = extractId(rawCourseRef);

    final dynamic rawCourseId = extractId(targetJson['registeredCourseId']) ??
        extractId(targetJson['registered_course_id']) ??
        extractId(targetJson['registeredCourse']) ??
        extractId(targetJson['registered_course']) ??
        extractId(targetJson['courseId']) ??
        extractId(targetJson['course_id']) ??
        extractId(targetJson['enrolledCourseId']) ??
        extractId(targetJson['enrolled_course_id']) ??
        extractId(targetJson['packageId']) ??
        courseIdFromCourseField ??
        nestedCourseRef;

    final String statusStr = (targetJson['accountStatus'] ??
            targetJson['status'] ??
            targetJson['approvalStatus'] ??
            '')
        .toString()
        .toLowerCase()
        .trim();
    final String roleStr =
        (targetJson['role'] ?? 'student').toString().toLowerCase().trim();
    final bool isAdminUser = roleStr == 'admin' || roleStr == 'superadmin';
    final bool parsedApproved = targetJson['isApproved'] == true ||
        targetJson['approved'] == true ||
        statusStr == 'approved' ||
        statusStr == 'active' ||
        isAdminUser;
    final String parsedStatus = statusStr.isNotEmpty
        ? statusStr
        : (parsedApproved ? 'approved' : 'pending');

    final String? parsedCourseName = extractName(targetJson['course']) ??
        extractName(targetJson['enrolledCourse']) ??
        extractName(targetJson['registeredCourse']) ??
        extractName(targetJson['courseName']) ??
        extractName(targetJson['preferredCourse']) ??
        extractName(targetJson['purchasedCourse']) ??
        extractName(targetJson['package']);

    return UserModel(
      id: (targetJson['id'] ?? targetJson['_id'] ?? '').toString(),
      name: (targetJson['name'] ?? targetJson['username'] ?? targetJson['displayName'] ?? '')
          .toString(),
      email: (targetJson['email'] ?? '').toString(),
      role: roleStr,
      isApproved: parsedApproved,
      accountStatus: parsedStatus,
      phone: (targetJson['phone'] ?? targetJson['contactNumber'])?.toString(),
      contactNumber: (targetJson['contactNumber'] ?? targetJson['phone'])?.toString(),
      qualification: targetJson['qualification']?.toString(),
      dateOfBirth: (targetJson['dateOfBirth'] ?? targetJson['dob'])?.toString(),
      course: parsedCourseName,
      courseId: rawCourseId?.toString(),
      courseRef: nestedCourseRef?.toString(),
      enrolledCourse: (targetJson['enrolledCourse'] ??
              targetJson['course'] ??
              targetJson['preferredCourse'] ??
              targetJson['purchasedCourse'] ??
              targetJson['package'])
          ?.toString(),
      subscriptions: _extractSubscriptionsList(targetJson),
    );
  }

  static List<dynamic> _extractSubscriptionsList(Map<String, dynamic> json) {
    for (final key in [
      'subscriptions',
      'enrolledCourses',
      'enrolledCoursesList',
      'purchasedCourses',
      'subscribedCourses',
      'courses',
      'myCourses',
      'my_courses',
      'packages',
      'purchasedPackages',
    ]) {
      final val = json[key];
      if (val is List && val.isNotEmpty) {
        return List<dynamic>.from(val);
      }
    }
    for (final key in [
      'subscription',
      'package',
      'plan',
      'purchasedPackage',
      'activeSubscription'
    ]) {
      final val = json[key];
      if (val != null) {
        return [val];
      }
    }
    return const [];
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
      if (courseId != null) 'courseId': courseId,
      if (courseRef != null) 'courseRef': courseRef,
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
