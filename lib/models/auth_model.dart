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
  final String? collegeName;
  final String? dateOfBirth;
  final String? course;
  final String? courseId;
  final String? courseRef;
  final List<String> courseIds;
  final String? enrolledCourse;
  final List<dynamic> subscriptions;
  final List<String> registeredCourseIds;
  final String? preferredCourse;
  final String? program;
  final String? stream;
  final bool isUnani;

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
    this.collegeName,
    this.dateOfBirth,
    this.course,
    this.courseId,
    this.courseRef,
    this.courseIds = const [],
    this.enrolledCourse,
    this.subscriptions = const [],
    this.registeredCourseIds = const [],
    this.preferredCourse,
    this.program,
    this.stream,
    this.isUnani = false,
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

  /// All enrolled course IDs (canonical). Uses multi-course fields first,
  /// then falls back to legacy single-course fields for backward compatibility.
  List<String> get enrolledCourseIds {
    if (courseIds.isNotEmpty) return courseIds;
    if (registeredCourseIds.isNotEmpty) return registeredCourseIds;
    final legacy = <String>[];
    final id = courseId?.trim();
    if (id != null && id.isNotEmpty) legacy.add(id.toLowerCase());
    final ref = courseRef?.trim();
    if (ref != null && ref.isNotEmpty && !legacy.contains(ref.toLowerCase())) {
      legacy.add(ref.toLowerCase());
    }
    return legacy;
  }

  /// Whether the student is enrolled in more than one course.
  bool get hasMultipleCourses => enrolledCourseIds.length > 1;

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

  /// Single source of truth for the student's primary registered course ID
  String? get registeredCourseId {
    if (enrolledCourseIds.isNotEmpty) return enrolledCourseIds.first;
    final id = courseId?.trim();
    if (id?.isNotEmpty == true) return id!.toLowerCase();

    // Some profile responses expose the same database reference as courseRef.
    // It is only a fallback: courseId is the identifier used by the student
    // course endpoints and must not be replaced by a business course code.
    final ref = courseRef?.trim();
    if (ref?.isNotEmpty == true) return ref!.toLowerCase();

    if (courseIds.isNotEmpty && courseIds.first.trim().isNotEmpty) {
      return courseIds.first.trim().toLowerCase();
    }

    final c = course?.trim();
    if (c?.isNotEmpty == true) return c!.toLowerCase();

    final ec = enrolledCourse?.trim();
    if (ec?.isNotEmpty == true) return ec!.toLowerCase();

    return null;
  }

  /// Single source of truth for the student's registered course Name
  String? get registeredCourseName {
    final name = course ?? enrolledCourse;
    return name?.trim().isNotEmpty == true ? name!.trim() : null;
  }

  /// Helper to determine if the student belongs to the separate Unani section
  bool get isUnaniStudent {
    if (isAdmin) return false;
    if (isUnani) return true;

    bool hasUnaniToken(String? value) {
      if (value == null) return false;
      final lower = value.toLowerCase().trim();
      return lower.contains('unani');
    }

    bool isUnaniIdentifier(String? value) {
      if (value == null) return false;
      final lower = value.toLowerCase().trim();
      return lower.contains('unani') || lower == 'crs-000056';
    }

    if (hasUnaniToken(registeredCourseName) ||
        hasUnaniToken(course) ||
        hasUnaniToken(enrolledCourse) ||
        hasUnaniToken(preferredCourse) ||
        hasUnaniToken(program) ||
        hasUnaniToken(stream)) {
      return true;
    }

    if (isUnaniIdentifier(registeredCourseId) ||
        isUnaniIdentifier(courseId) ||
        isUnaniIdentifier(courseRef)) {
      return true;
    }

    for (final sub in subscriptions) {
      if (isUnaniIdentifier(sub?.toString())) return true;
    }
    for (final id in enrolledCourseIds) {
      if (isUnaniIdentifier(id)) return true;
    }
    for (final id in registeredCourseIds) {
      if (isUnaniIdentifier(id)) return true;
    }

    return false;
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> targetJson;
    if (json['user'] is Map) {
      targetJson = Map<String, dynamic>.from(json['user'] as Map);
    } else if (json['data'] is Map && (json['data'] as Map)['user'] is Map) {
      targetJson =
          Map<String, dynamic>.from((json['data'] as Map)['user'] as Map);
    } else if (json['data'] is Map &&
        (json['data'] as Map)['student'] is Map) {
      targetJson =
          Map<String, dynamic>.from((json['data'] as Map)['student'] as Map);
    } else if (json['data'] is Map &&
        (json['data'] as Map)['profile'] is Map) {
      targetJson =
          Map<String, dynamic>.from((json['data'] as Map)['profile'] as Map);
    } else if (json['data'] is Map) {
      targetJson = Map<String, dynamic>.from(json['data'] as Map);
    } else if (json['student'] is Map) {
      targetJson = Map<String, dynamic>.from(json['student'] as Map);
    } else if (json['profile'] is Map) {
      targetJson = Map<String, dynamic>.from(json['profile'] as Map);
    } else {
      targetJson = Map<String, dynamic>.from(json);
    }

    String? extractName(dynamic val) {
      if (val == null) return null;
      if (val is String && val.trim().isNotEmpty) return val.trim();
      if (val is Map) {
        final title = val['courseTitle'] ??
            val['title'] ??
            val['name'] ??
            val['courseName'];
        if (title != null && title.toString().trim().isNotEmpty) {
          return title.toString().trim();
        }
      }
      return null;
    }

    final dynamic courseValue = targetJson['course'];
    final Map? nestedCourse = courseValue is Map ? courseValue : null;
    final dynamic rawCourseRef = targetJson['courseRef'] ?? targetJson['course_ref'];
    final dynamic nestedCourseRef = rawCourseRef is Map
        ? (rawCourseRef['_id'] ?? rawCourseRef['id'])
        : rawCourseRef;

    // Check if courseValue is an ObjectId string (e.g. 24 hex characters)
    final bool isCourseValueObjectId = courseValue is String &&
        RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(courseValue.trim());

    // Priority 1: courseId / course_id
    // Priority 2: courseRef / course_ref
    // Priority 3: nested course._id / id / courseId
    // Priority 4: enrolledCourseId / packageId / unnested Mongo ObjectId course field
    final dynamic rawCourseId = targetJson['courseId'] ??
        targetJson['course_id'] ??
        targetJson['courseRef'] ??
        targetJson['course_ref'] ??
        nestedCourse?['_id'] ??
        nestedCourse?['id'] ??
        nestedCourse?['courseId'] ??
        targetJson['enrolledCourseId'] ??
        targetJson['packageId'] ??
        (isCourseValueObjectId ? courseValue : null) ??
        nestedCourseRef;

    final dynamic nestedCourseId = rawCourseId is Map
        ? (rawCourseId['_id'] ?? rawCourseId['id'] ?? rawCourseId['courseId'])
        : rawCourseId;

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

    List<String> parseCourseIdList(dynamic raw) {
      if (raw is List) {
        return raw.map((e) => e?.toString().trim() ?? '').where((s) => s.isNotEmpty).toList();
      }
      return const [];
    }

    final rawCourseIds = parseCourseIdList(targetJson['courseIds']) +
        parseCourseIdList(targetJson['course_ids']);
    final rawRegisteredCourseIds = parseCourseIdList(targetJson['registeredCourseIds']) +
        parseCourseIdList(targetJson['registered_course_ids']);

    final seenIds = <String>{};
    final uniqueCourseIds = rawCourseIds.where((id) => seenIds.add(id)).toList();
    final seenRegIds = <String>{};
    final uniqueRegisteredCourseIds = rawRegisteredCourseIds.where((id) => seenRegIds.add(id)).toList();

    return UserModel(
      id: (targetJson['id'] ?? targetJson['_id'] ?? targetJson['studentId'] ?? '').toString(),
      name: (targetJson['name'] ?? targetJson['username'] ?? targetJson['displayName'] ?? '')
          .toString(),
      email: (targetJson['email'] ?? '').toString(),
      role: roleStr,
      isApproved: parsedApproved,
      accountStatus: parsedStatus,
      phone: (targetJson['phone'] ?? targetJson['contactNumber'])?.toString(),
      contactNumber: (targetJson['contactNumber'] ?? targetJson['phone'])?.toString(),
      qualification: targetJson['qualification']?.toString(),
      collegeName: (targetJson['collegeName'] ?? targetJson['college_name'] ?? targetJson['college'])?.toString(),
      dateOfBirth: (targetJson['dateOfBirth'] ?? targetJson['dob'])?.toString(),
      course: parsedCourseName,
      courseId: nestedCourseId?.toString(),
      courseRef: nestedCourseRef?.toString(),
      enrolledCourse: parsedCourseName ??
          (targetJson['enrolledCourse'] ??
                  (courseValue is! Map ? courseValue : null) ??
                  targetJson['preferredCourse'] ??
                  targetJson['purchasedCourse'] ??
                  targetJson['package'])
              ?.toString(),
      subscriptions: _extractSubscriptionsList(targetJson),
      courseIds: uniqueCourseIds,
      registeredCourseIds: uniqueRegisteredCourseIds,
      preferredCourse: (targetJson['preferredCourse'] ?? targetJson['preferred_course'])?.toString(),
      program: (targetJson['program'] ?? targetJson['department'] ?? targetJson['category'])?.toString(),
      stream: (targetJson['stream'] ?? targetJson['courseType'])?.toString(),
      isUnani: targetJson['isUnani'] == true ||
          targetJson['is_unani'] == true ||
          targetJson['isUnaniStudent'] == true,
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
      if (collegeName != null) 'collegeName': collegeName,
      if (collegeName != null) 'college_name': collegeName,
      if (dateOfBirth != null) 'dateOfBirth': dateOfBirth,
      if (course != null) 'course': course,
      if (courseId != null) 'courseId': courseId,
      if (courseRef != null) 'courseRef': courseRef,
      if (enrolledCourse != null) 'enrolledCourse': enrolledCourse,
      if (subscriptions.isNotEmpty) 'subscriptions': subscriptions,
      if (courseIds.isNotEmpty) 'courseIds': courseIds,
      if (registeredCourseIds.isNotEmpty) 'registeredCourseIds': registeredCourseIds,
      if (preferredCourse != null) 'preferredCourse': preferredCourse,
      if (program != null) 'program': program,
      if (stream != null) 'stream': stream,
      if (isUnani) 'isUnani': true,
    };
  }
}

class AuthResponse {
  final bool success;
  final String? token;
  final String? accessToken;
  final String? refreshToken;
  final String? expiresIn;
  final UserModel? user;
  final String? role;
  final String? message;

  const AuthResponse({
    required this.success,
    this.token,
    this.accessToken,
    this.refreshToken,
    this.expiresIn,
    this.user,
    this.role,
    this.message,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final bool isSuccess = json['success'] == true ||
        json['status'] == true ||
        json['status'] == 'success' ||
        json['token'] != null ||
        json['accessToken'] != null ||
        json['data']?['token'] != null ||
        json['data']?['accessToken'] != null;

    final token = json['token'] ??
        json['data']?['token'] ??
        json['accessToken'] ??
        json['data']?['accessToken'] ??
        (isSuccess ? 'authenticated_session' : null);

    final accessToken = json['accessToken'] ??
        json['data']?['accessToken'] ??
        token;

    final refreshToken = json['refreshToken'] ??
        json['data']?['refreshToken'];

    final expiresIn = json['expiresIn'] ??
        json['data']?['expiresIn'];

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
      accessToken: accessToken?.toString(),
      refreshToken: refreshToken?.toString(),
      expiresIn: expiresIn?.toString(),
      user: user,
      role: role,
      message: message?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'success': success,
      if (token != null) 'token': token,
      if (accessToken != null) 'accessToken': accessToken,
      if (refreshToken != null) 'refreshToken': refreshToken,
      if (expiresIn != null) 'expiresIn': expiresIn,
      if (user != null) 'user': user!.toJson(),
      if (role != null) 'role': role,
      if (message != null) 'message': message,
    };
  }
}
