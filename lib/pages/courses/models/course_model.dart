import 'package:flutter/foundation.dart';
import '../../../../utils/document_viewer_utils.dart';

class CourseModel {
  final String id;
  final String enrollmentId;

  /// Stable backend course code used for enrollment and student-course APIs.
  /// `id` remains the Mongo document ID for endpoints that require it.
  final String canonicalCourseId;
  final String title;
  final String instructor;
  final String category;
  final double price;
  final double discountPrice;
  final String duration;
  final int students;
  final double rating;
  final String status; // 'Published', 'Draft', 'Archived'
  final String badge; // 'BESTSELLER', 'NEW', 'TRENDING'
  final String description;
  final String image;
  final String? _courseBanner;
  final List<Map<String, dynamic>> modules;
  final int? totalModules;
  final bool isEnrolledFromApi;
  final double? totalDurationMinutes;
  final int completedItems;
  final int totalItems;
  final double progressPercentage;
  final String progressStatus;
  final String publicationStatus;

  int get moduleCount =>
      (modules.isNotEmpty ? modules.length : null) ?? totalModules ?? 0;
  int get totalModulesCount => moduleCount;

  String? get bannerUrl => courseBanner;
  String? get thumbnail => courseBanner;

  String? get courseBanner {
    final raw = _courseBanner?.trim().isNotEmpty == true
        ? _courseBanner
        : (image.contains('.') || image.contains('/') ? image : null);
    final b = raw?.trim();
    if (b == null || b.isEmpty) return null;
    if (!b.contains('.') && !b.contains('/')) return null;
    if (b.startsWith('http://') ||
        b.startsWith('https://') ||
        b.startsWith('data:') ||
        b.startsWith('blob:')) {
      return b;
    }
    return DocumentViewerUtils.resolveUrl(b);
  }

  String get courseId => canonicalCourseId.isNotEmpty ? canonicalCourseId : id;
  String get faculty => instructor;
  bool get isFree => price <= 0;
  bool get isPublished {
    final pub = publicationStatus.trim().toLowerCase();
    if (pub.isNotEmpty) {
      return pub == 'published' || pub == 'active';
    }
    final s = status.trim().toLowerCase();
    return s == 'published' || s == 'active';
  }

  bool get isCompleted {
    final s = (progressStatus.isNotEmpty ? progressStatus : status).trim().toLowerCase();
    return s == 'completed' ||
        (totalItems > 0 && completedItems >= totalItems) ||
        progressPercentage >= 100.0;
  }

  bool get isInProgress {
    if (isCompleted) return false;
    final s = (progressStatus.isNotEmpty ? progressStatus : status).trim().toLowerCase();
    return s == 'in progress' ||
        completedItems > 0 ||
        progressPercentage > 0.0;
  }

  bool get isNotStarted => !isCompleted && !isInProgress;

  /// Parses duration input from backend (numeric minutes, string formats like '10 mins',
  /// '1.5 hrs', 'HH:MM:SS', etc.) into total minutes.
  static double parseDurationToMinutes(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) {
      final d = val.toDouble();
      return (d.isNaN || d.isInfinite || d < 0) ? 0.0 : d;
    }
    if (val is String) {
      final s = val.trim();
      if (s.isEmpty) return 0.0;

      // Handle HH:MM:SS or MM:SS (e.g. 01:30:00 or 15:30)
      final colonParts = s.split(':');
      if (colonParts.length == 3) {
        final h = double.tryParse(colonParts[0].trim()) ?? 0.0;
        final m = double.tryParse(colonParts[1].trim()) ?? 0.0;
        final sec = double.tryParse(colonParts[2].trim()) ?? 0.0;
        final total = (h * 60.0) + m + (sec / 60.0);
        return total >= 0 ? total : 0.0;
      } else if (colonParts.length == 2 &&
          !s.contains(' ') &&
          double.tryParse(colonParts[0].trim()) != null &&
          double.tryParse(colonParts[1].trim()) != null) {
        final m = double.tryParse(colonParts[0].trim()) ?? 0.0;
        final sec = double.tryParse(colonParts[1].trim()) ?? 0.0;
        final total = m + (sec / 60.0);
        return total >= 0 ? total : 0.0;
      }

      // Check for combined/units e.g. "1 hr 30 mins", "2 hours", "10 mins", "1.5 hrs"
      final hrMatch = RegExp(
        r'(\d+(?:\.\d+)?)\s*(?:hours?|hrs?|h)\b',
        caseSensitive: false,
      ).firstMatch(s);
      final minMatch = RegExp(
        r'(\d+(?:\.\d+)?)\s*(?:minutes?|mins?|m)\b',
        caseSensitive: false,
      ).firstMatch(s);

      if (hrMatch != null || minMatch != null) {
        double mins = 0.0;
        if (hrMatch != null) {
          mins += (double.tryParse(hrMatch.group(1)!) ?? 0.0) * 60.0;
        }
        if (minMatch != null) {
          mins += double.tryParse(minMatch.group(1)!) ?? 0.0;
        }
        return mins >= 0 ? mins : 0.0;
      }

      // Check for plain numeric string e.g. "60", "15.5"
      final numMatch = RegExp(r'^\s*(\d+(?:\.\d+)?)\s*$').firstMatch(s);
      if (numMatch != null) {
        final parsed = double.tryParse(numMatch.group(1)!) ?? 0.0;
        return parsed >= 0 ? parsed : 0.0;
      }
    }
    return 0.0;
  }

  /// Formats a duration in minutes into a human-readable string:
  /// - Under 60 minutes: '0 mins', '1 min', '30 mins', '45 mins'
  /// - 60 minutes and above: '1 hr', '1 hr 30 mins', '2 hrs', '2 hrs 30 mins', '3 hrs 50 mins'
  /// Uses singular 'hr' / 'min' for 1 and plural 'hrs' / 'mins' for other values.
  static String formatDurationMinutes(dynamic val) {
    if (val == null) return '0 mins';
    final double mins = val is num
        ? val.toDouble()
        : (val is String ? parseDurationToMinutes(val) : 0.0);
    if (mins.isNaN || mins.isInfinite || mins <= 0) {
      return '0 mins';
    }

    final int totalMinutes = mins.round();
    if (totalMinutes <= 0) return '0 mins';

    if (totalMinutes < 60) {
      return totalMinutes == 1 ? '1 min' : '$totalMinutes mins';
    }

    final int hours = totalMinutes ~/ 60;
    final int remainingMins = totalMinutes % 60;

    final String hoursStr = hours == 1 ? '1 hr' : '$hours hrs';
    if (remainingMins == 0) {
      return hoursStr;
    }

    final String minsStr = remainingMins == 1 ? '1 min' : '$remainingMins mins';
    return '$hoursStr $minsStr';
  }

  /// Human-readable configured course duration based on `effectiveDurationMinutes`.
  String get formattedDuration =>
      formatDurationMinutes(effectiveDurationMinutes);

  /// Calculates total configured duration in minutes, either from `totalDurationMinutes`
  /// or summed across all lessons/modules in the course curriculum.
  double get effectiveDurationMinutes {
    if (totalDurationMinutes != null && totalDurationMinutes! > 0) {
      return totalDurationMinutes!;
    }
    double total = 0.0;
    for (final module in modules) {
      final rawLessons = module['lessons'] ?? module['courseLessons'];
      if (rawLessons is List && rawLessons.isNotEmpty) {
        for (final lesson in rawLessons) {
          if (lesson is Map) {
            final rawDur = lesson['durationMinutes'] ??
                lesson['duration_minutes'] ??
                lesson['totalDurationMinutes'] ??
                lesson['total_duration_minutes'] ??
                lesson['duration'] ??
                lesson['durationOrPages'] ??
                lesson['approximateDuration'] ??
                lesson['videoDuration'];
            final parsed = parseDurationToMinutes(rawDur);
            if (parsed > 0) {
              total += parsed;
            }
          }
        }
      } else {
        final rawModDur = module['durationMinutes'] ??
            module['duration_minutes'] ??
            module['totalDurationMinutes'] ??
            module['total_duration_minutes'] ??
            module['duration'];
        final parsed = parseDurationToMinutes(rawModDur);
        if (parsed > 0) {
          total += parsed;
        }
      }
    }
    if (total > 0) {
      return total;
    }
    if (duration.isNotEmpty) {
      final parsed = parseDurationToMinutes(duration);
      if (parsed > 0) return parsed;
    }
    return 0.0;
  }

  const CourseModel({
    required this.id,
    this.enrollmentId = '',
    this.canonicalCourseId = '',
    required this.title,
    required this.instructor,
    this.category = '',
    required this.price,
    this.discountPrice = 0.0,
    this.duration = '',
    required this.students,
    this.rating = 4.8,
    this.status = 'Published',
    this.badge = '',
    this.description = '',
    this.image = '',
    String? courseBanner,
    this.modules = const [],
    this.totalModules,
    this.isEnrolledFromApi = false,
    this.totalDurationMinutes,
    this.completedItems = 0,
    this.totalItems = 0,
    this.progressPercentage = 0.0,
    this.progressStatus = '',
    this.publicationStatus = '',
  }) : _courseBanner = courseBanner;

  CourseModel copyWith({
    String? id,
    String? enrollmentId,
    String? canonicalCourseId,
    String? title,
    String? instructor,
    String? category,
    double? price,
    double? discountPrice,
    String? duration,
    int? students,
    double? rating,
    String? status,
    String? badge,
    String? description,
    String? image,
    String? courseBanner,
    List<Map<String, dynamic>>? modules,
    int? totalModules,
    bool? isEnrolledFromApi,
    double? totalDurationMinutes,
    int? completedItems,
    int? totalItems,
    double? progressPercentage,
    String? progressStatus,
    String? publicationStatus,
  }) {
    return CourseModel(
      id: id ?? this.id,
      enrollmentId: enrollmentId ?? this.enrollmentId,
      canonicalCourseId: canonicalCourseId ?? this.canonicalCourseId,
      title: title ?? this.title,
      instructor: instructor ?? this.instructor,
      category: category ?? this.category,
      price: price ?? this.price,
      discountPrice: discountPrice ?? this.discountPrice,
      duration: duration ?? this.duration,
      students: students ?? this.students,
      rating: rating ?? this.rating,
      status: status ?? this.status,
      badge: badge ?? this.badge,
      description: description ?? this.description,
      image: image ?? this.image,
      courseBanner: courseBanner ?? _courseBanner,
      modules: modules ?? this.modules,
      totalModules: totalModules ?? this.totalModules,
      isEnrolledFromApi: isEnrolledFromApi ?? this.isEnrolledFromApi,
      totalDurationMinutes: totalDurationMinutes ?? this.totalDurationMinutes,
      completedItems: completedItems ?? this.completedItems,
      totalItems: totalItems ?? this.totalItems,
      progressPercentage: progressPercentage ?? this.progressPercentage,
      progressStatus: progressStatus ?? this.progressStatus,
      publicationStatus: publicationStatus ?? this.publicationStatus,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'courseId': courseId,
      'canonicalCourseId': canonicalCourseId,
      'id': id,
      'courseTitle': title,
      'title': title,
      'instructor': instructor,
      'faculty': instructor,
      'category': category,
      'price': price,
      'discountPrice': discountPrice,
      'duration': duration,
      'students': students,
      'rating': rating,
      'status': status,
      'badge': badge,
      'description': description,
      'image': image,
      'courseBanner': courseBanner,
      'banner': courseBanner,
      'modules': modules,
      'totalModules': moduleCount,
      'totalDurationMinutes': totalDurationMinutes ?? effectiveDurationMinutes,
      'completedItems': completedItems,
      'totalItems': totalItems,
      'progressPercentage': progressPercentage,
      'progressStatus': progressStatus,
      'publicationStatus': publicationStatus,
    };
  }

  factory CourseModel.fromJson(Map<String, dynamic> json) {
    String? rawBanner;
    for (final key in const [
      'courseBanner',
      'banner',
      'bannerUrl',
      'course_banner',
      'thumbnail',
      'thumbnailUrl',
      'imageUrl',
      'image_url',
      'courseImage',
      'course_image',
      'coverImage',
      'cover_image',
      'image',
    ]) {
      final v = json[key];
      if (v is String && v.trim().isNotEmpty) {
        rawBanner = v.trim();
        break;
      } else if (v is Map) {
        final nestedUrl = v['url'] ?? v['secure_url'] ?? v['path'] ?? v['link'];
        if (nestedUrl is String && nestedUrl.trim().isNotEmpty) {
          rawBanner = nestedUrl.trim();
          break;
        }
      }
    }

    debugPrint(
      '[DASHBOARD COURSE] course ID = ${json['_id'] ?? json['id'] ?? json['courseId']}, '
      'course title = ${json['courseTitle'] ?? json['title'] ?? json['name']}, '
      'banner field = $rawBanner',
    );

    double parseDouble(dynamic val, [double defaultVal = 0.0]) {
      if (val is num) return val.toDouble();
      if (val is String) return double.tryParse(val.trim()) ?? defaultVal;
      return defaultVal;
    }

    int parseInt(dynamic val, [int defaultVal = 0]) {
      if (val is num) return val.toInt();
      if (val is String) return int.tryParse(val.trim()) ?? defaultVal;
      return defaultVal;
    }

    String parseString(dynamic val, [String defaultVal = '']) {
      return val?.toString().trim() ?? defaultVal;
    }

    String parseInstructor(Map<String, dynamic> course) {
      for (final key in const [
        'instructor',
        'instructorName',
        'faculty',
        'facultyName',
        'teacher',
        'teacherName',
      ]) {
        if (!course.containsKey(key)) continue;
        final raw = course[key];
        if (raw == null) return '';
        String name = '';
        if (raw is Map) {
          final instructor = Map<String, dynamic>.from(raw);
          name = (instructor['name'] ??
                  instructor['fullName'] ??
                  instructor['displayName'] ??
                  instructor['instructorName'] ??
                  instructor['facultyName'] ??
                  [instructor['firstName'], instructor['lastName']]
                      .whereType<String>()
                      .where((part) => part.trim().isNotEmpty)
                      .join(' '))
              .toString()
              .trim();
        } else if (raw is String) {
          name = raw.trim();
        }
        final normalized = name.toLowerCase();
        if (name.isNotEmpty &&
            !const {
              'null',
              'unknown',
              'instructor unknown',
              'faculty member',
              'unassigned',
              'not assigned',
              'n/a',
            }.contains(normalized)) {
          return name;
        }
        // An explicitly present but empty/unassigned primary field wins over
        // legacy aliases that may still contain a removed instructor's name.
        return '';
      }
      return '';
    }

    List<Map<String, dynamic>> parsedModules = [];
    if (json['modules'] is List) {
      for (final m in json['modules']) {
        if (m is Map<String, dynamic>) {
          parsedModules.add(m);
        } else if (m is Map) {
          parsedModules.add(Map<String, dynamic>.from(m));
        }
      }
    }

    int? rawTotalModules;
    if (json['totalModules'] != null ||
        json['total_modules'] != null ||
        json['modulesCount'] != null ||
        json['moduleCount'] != null) {
      rawTotalModules = parseInt(
        json['totalModules'] ??
            json['total_modules'] ??
            json['modulesCount'] ??
            json['moduleCount'],
      );
    }

    final double rawPrice = parseDouble(json['price'] ?? json['amount']);
    final double rawDiscount = parseDouble(
      json['discountPrice'] ?? json['salePrice'] ?? json['originalPrice'],
      rawPrice,
    );

    bool parseBool(dynamic val) {
      if (val is bool) return val;
      if (val is num) return val == 1;
      if (val is String) {
        final s = val.toLowerCase().trim();
        if (s == 'true' || s == 'yes' || s == '1') return true;
      }
      return false;
    }

    final bool apiEnrolled = parseBool(
      json['isEnrolled'] ??
          json['enrolled'] ??
          json['isPurchased'] ??
          json['purchased'] ??
          json['isSubscribed'] ??
          json['subscribed'] ??
          json['hasAccess'] ??
          json['access'] ??
          json['userEnrolled'] ??
          json['is_enrolled'] ??
          json['is_purchased'] ??
          json['is_subscribed'],
    );

    final rawTotalDuration = json['totalDurationMinutes'] ??
        json['total_duration_minutes'] ??
        json['durationMinutes'] ??
        json['duration_minutes'] ??
        (json['totalDuration'] is num ? json['totalDuration'] : null);
    final double? parsedTotalDurationMinutes = rawTotalDuration != null
        ? parseDurationToMinutes(rawTotalDuration)
        : null;

    final int rawCompletedItems = parseInt(
      json['completedItems'] ??
          json['completedLessons'] ??
          json['summary']?['completedItems'] ??
          json['progressSummary']?['completedItems'],
      0,
    );

    final int rawTotalItems = parseInt(
      json['totalItems'] ??
          json['totalLessons'] ??
          json['summary']?['totalItems'] ??
          json['progressSummary']?['totalItems'],
      0,
    );

    final double rawProgressPercentage = parseDouble(
      json['progressPercentage'] ??
          json['completionPercentage'] ??
          json['percentage'] ??
          json['summary']?['progressPercentage'] ??
          json['summary']?['completionPercentage'] ??
          json['progressSummary']?['progressPercentage'],
      0.0,
    );

    final String rawProgressStatus = parseString(
      json['progressStatus'] ??
          json['progress_status'] ??
          json['summary']?['status'] ??
          json['progressSummary']?['status'],
      '',
    );

    final String rawPublicationStatus = parseString(
      json['publicationStatus'] ??
          json['publication_status'] ??
          json['courseStatus'],
      '',
    );

    return CourseModel(
      // Student profiles use the Mongo/ObjectId reference. Keep the course
      // document identifier here as well; `courseId` can be a business code.
      id: parseString(json['_id'] ?? json['id'] ?? json['courseId']),
      enrollmentId: parseString(json['courseId'] ?? json['course_id']),
      canonicalCourseId: parseString(json['courseId'] ??
          json['course_id'] ??
          json['code'] ??
          json['_id'] ??
          json['id']),
      title: parseString(json['courseTitle'] ?? json['title'] ?? json['name']),
      instructor: parseInstructor(json),
      category: parseString(
        json['category'] ?? json['courseType'] ?? json['subject'],
        'Homeopathy',
      ),
      price: rawPrice,
      discountPrice: rawDiscount,
      duration: parseString(json['duration'], 'Self-paced'),
      students: parseInt(
        json['students'] ?? json['studentsCount'] ?? json['enrolledStudents'],
        0,
      ),
      rating: parseDouble(json['rating'], 4.8),
      status: parseString(json['status'], 'Published'),
      badge: parseString(json['badge'] ?? json['tag']),
      description: parseString(json['description']),
      image: parseString(json['image']),
      courseBanner: rawBanner,
      modules: parsedModules,
      totalModules: rawTotalModules,
      isEnrolledFromApi: apiEnrolled,
      totalDurationMinutes: parsedTotalDurationMinutes,
      completedItems: rawCompletedItems,
      totalItems: rawTotalItems,
      progressPercentage: rawProgressPercentage,
      progressStatus: rawProgressStatus,
      publicationStatus: rawPublicationStatus,
    );
  }
}

/// Convenience helper to format course duration minutes following project conventions.
String formatCourseDuration(dynamic val) =>
    CourseModel.formatDurationMinutes(val);
