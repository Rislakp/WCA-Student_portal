
typedef FacultyModel = Faculty;

class Faculty {
  final String id;
  final String name;
  final String qualification;
  final String? designation;
  final String? department;
  final List<String> subjects;
  final List<String> courses;
  final List<String> certifications;
  final String? ugCollege;
  final String? pgCollege;
  final String? additionalCertifications;
  final double rating;
  final int experienceYears;
  final int studentsCount;
  final List<String> tags;
  final String? avatarUrl;

  /// Backwards-compatible getter for code expecting `imageUrl`
  String? get imageUrl => avatarUrl;

  const Faculty({
    required this.id,
    required this.name,
    required this.qualification,
    this.designation,
    this.department,
    this.subjects = const [],
    this.courses = const [],
    this.certifications = const [],
    this.ugCollege,
    this.pgCollege,
    this.additionalCertifications,
    this.rating = 4.9,
    this.experienceYears = 8,
    this.studentsCount = 3500,
    this.tags = const [],
    String? avatarUrl,
    String? imageUrl,
  }) : avatarUrl = (avatarUrl != null && avatarUrl != '') ? avatarUrl : imageUrl;

  factory Faculty.fromJson(Map<String, dynamic> json) {
    // Extract subjects / department fallback
    List<String> parsedSubjects = [];
    if (json['subjects'] is List) {
      parsedSubjects = List<String>.from(json['subjects'].map((e) => e.toString()));
    } else if (json['departments'] is List) {
      parsedSubjects = List<String>.from(json['departments'].map((e) => e.toString()));
    } else if (json['department'] != null && json['department'].toString().isNotEmpty) {
      parsedSubjects = [json['department'].toString()];
    }

    // Resolve profile avatar URL checking all backend fallback keys in order
    final dynamic rawAvatarValue = json['avatarUrl'] ??
        json['profileImage'] ??
        json['avatar'] ??
        json['image'] ??
        json['imageUrl'] ??
        json['photo'] ??
        '';

    String resolvedAvatar = '';
    if (rawAvatarValue is String) {
      resolvedAvatar = rawAvatarValue.trim();
    } else if (rawAvatarValue is Map) {
      final nestedUrl = rawAvatarValue['url'] ??
          rawAvatarValue['secure_url'] ??
          rawAvatarValue['path'] ??
          rawAvatarValue['src'];
      if (nestedUrl != null) {
        resolvedAvatar = nestedUrl.toString().trim();
      }
    } else if (rawAvatarValue != null) {
      resolvedAvatar = rawAvatarValue.toString().trim();
    }

    return Faculty(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['fullName'] ?? json['name'] ?? json['username'] ?? 'Faculty Member').toString(),
      qualification: (json['qualification'] ?? json['degree'] ?? '').toString(),
      designation: json['designation']?.toString() ?? json['department']?.toString(),
      department: json['department']?.toString(),
      subjects: parsedSubjects,
      courses: json['courses'] is List
          ? List<String>.from(json['courses'].map((e) => e.toString()))
          : const [],
      certifications: json['certifications'] is List
          ? List<String>.from(json['certifications'].map((e) => e.toString()))
          : const [],
      ugCollege: json['ugCollege']?.toString(),
      pgCollege: json['pgCollege']?.toString(),
      additionalCertifications: json['additionalCertifications']?.toString(),
      rating: (json['rating'] as num?)?.toDouble() ?? 4.9,
      experienceYears: (json['experienceYears'] as num?)?.toInt() ?? 8,
      studentsCount: (json['studentsCount'] as num?)?.toInt() ?? 3500,
      tags: json['tags'] is List
          ? List<String>.from(json['tags'].map((e) => e.toString()))
          : const [],
      avatarUrl: resolvedAvatar.isNotEmpty ? resolvedAvatar : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fullName': name,
      'qualification': qualification,
      'designation': designation,
      'department': department,
      'subjects': subjects,
      'courses': courses,
      'certifications': certifications,
      'ugCollege': ugCollege,
      'pgCollege': pgCollege,
      'additionalCertifications': additionalCertifications,
      'rating': rating,
      'experienceYears': experienceYears,
      'studentsCount': studentsCount,
      'tags': tags,
      'avatarUrl': avatarUrl,
      'profileImage': avatarUrl,
    };
  }
}