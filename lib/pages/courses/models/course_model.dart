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
  bool get isPublished =>
      status.trim().toLowerCase() == 'published' ||
      status.trim().toLowerCase() == 'active' ||
      status.trim().isEmpty;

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
    );
  }
}
