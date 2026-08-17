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
  });

  factory Course.fromJson(Map<String, dynamic> json) {
    return Course(
      id: (json['courseId'] ?? json['id'] ?? '') as String,
      title: (json['courseTitle'] ?? json['title'] ?? '') as String,
      instructor: (json['instructor'] ?? '') as String,
      category: json['category'] as String?,
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      originalPrice: (json['originalPrice'] as num?)?.toDouble(),
      discountPercent: (json['discountPercent'] as num?)?.toInt(),
      duration: json['duration'] as String?,
      studentsCount: json['studentsCount']?.toString() ?? json['students']?.toString(),
      rating: (json['rating'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt(),
      tag: json['tag'] as String?,
      hasVideoPreview: json['hasVideoPreview'] == true,
      description: json['description'] as String?,
      image: json['image'] as String?,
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
    };
  }
}

typedef CourseModel = Course;
