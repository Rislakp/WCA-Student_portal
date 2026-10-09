class Course {
  final String? id;
  final String title;
  final String instructor;
  final String? category;
  final double price;
  final double? originalPrice;
  final int? discountPercent;
  final String? duration;
  final String? studentsCount;
  final double? rating;
  final int? ratingCount;
  final String? tag;
  final bool hasVideoPreview;
  final String? description;
  final String? image;
  final List<Map<String, dynamic>> modules;
  final int? totalModules;

  int get moduleCount =>
      (modules.isNotEmpty ? modules.length : null) ?? totalModules ?? 0;
  int get totalModulesCount => moduleCount;

  const Course({
    this.id,
    required this.title,
    required this.instructor,
    this.category,
    required this.price,
    this.originalPrice,
    this.discountPercent,
    this.duration,
    this.studentsCount,
    this.rating,
    this.ratingCount,
    this.tag,
    this.hasVideoPreview = false,
    this.description,
    this.image,
    this.modules = const [],
    this.totalModules,
  });

  factory Course.fromJson(Map<String, dynamic> json) {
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
      final val = json['totalModules'] ??
          json['total_modules'] ??
          json['modulesCount'] ??
          json['moduleCount'];
      if (val is num) rawTotalModules = val.toInt();
      if (val is String) rawTotalModules = int.tryParse(val.trim());
    }

    return Course(
      id: (json['courseId'] ?? json['id'] ?? '')?.toString() ?? '',
      title: (json['courseTitle'] ?? json['title'] ?? '')?.toString() ?? '',
      instructor: (json['instructor'] ?? '')?.toString() ?? '',
      category: json['category']?.toString(),
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      originalPrice: (json['originalPrice'] as num?)?.toDouble(),
      discountPercent: (json['discountPercent'] as num?)?.toInt(),
      duration: json['duration']?.toString(),
      studentsCount: json['studentsCount']?.toString() ?? json['students']?.toString(),
      rating: (json['rating'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt(),
      tag: json['tag']?.toString(),
      hasVideoPreview: json['hasVideoPreview'] == true,
      description: json['description']?.toString(),
      image: json['image']?.toString(),
      modules: parsedModules,
      totalModules: rawTotalModules,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'courseId': id,
      'courseTitle': title,
      'instructor': instructor,
      'category': category,
      'price': price,
      'originalPrice': originalPrice,
      'discountPercent': discountPercent,
      'duration': duration,
      'studentsCount': studentsCount,
      'rating': rating,
      'ratingCount': ratingCount,
      'tag': tag,
      'hasVideoPreview': hasVideoPreview,
      'description': description,
      'image': image,
      'modules': modules,
      'totalModules': moduleCount,
    };
  }
}

typedef CourseModel = Course;
