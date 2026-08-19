
class Faculty {
  final String id;
  final String name;
  final String qualification;
  final String? designation;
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
  final String? imageUrl;

  const Faculty({
    required this.id,
    required this.name,
    required this.qualification,
    this.designation,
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
    this.imageUrl,
  });

  factory Faculty.fromJson(Map<String, dynamic> json) {
    return Faculty(
      id: json['id'].toString(),
      name: json['name'] ?? '',
      qualification: json['qualification'] ?? '',
      designation: json['designation'],
      subjects: List<String>.from(json['subjects'] ?? []),
      courses: List<String>.from(json['courses'] ?? []),
      certifications: List<String>.from(json['certifications'] ?? []),
      ugCollege: json['ugCollege'],
      pgCollege: json['pgCollege'],
      additionalCertifications: json['additionalCertifications'],
      rating: (json['rating'] as num?)?.toDouble() ?? 4.9,
      experienceYears: json['experienceYears'] ?? 8,
      studentsCount: json['studentsCount'] ?? 3500,
      tags: List<String>.from(json['tags'] ?? []),
      imageUrl: json['imageUrl'],
    );
  }
}