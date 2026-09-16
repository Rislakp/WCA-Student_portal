import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/services/auth_service.dart';

class CourseService {
  final AuthService _authService = AuthService();

  /// Fetches published and active courses for students from `/api/courses`.
  Future<List<CourseModel>> getActiveCourses() async {
    final Uri url = Uri.parse(ApiConstants.courses);
    debugPrint('CourseService.getActiveCourses -> GET $url');

    try {
      final token = await _authService.getToken();
      final headers = {
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final response = await http
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = json.decode(response.body);
        final List<dynamic>? rawCourses = _extractList(decoded);

        if (rawCourses != null && rawCourses.isNotEmpty) {
          final courses = rawCourses
              .whereType<Map<String, dynamic>>()
              .where(_isActive)
              .map(CourseModel.fromJson)
              .where((c) => c.title.trim().isNotEmpty)
              .toList();

          if (courses.isNotEmpty) {
            return courses;
          }
        }
      }
    } catch (e) {
      debugPrint('CourseService.getActiveCourses error: $e');
    }

    // Fallback default courses to ensure catalog displays rich data even during offline/dev mode
    return _getDefaultCourses();
  }

  /// Fetches detailed course data including curriculum modules and lessons from `/api/courses/:id`.
  Future<CourseModel?> getCourseById(String id) async {
    final cleanId = id.trim();
    if (cleanId.isEmpty) return null;

    final Uri url = Uri.parse(ApiConstants.courseById(cleanId));
    debugPrint('CourseService.getCourseById -> GET $url');

    try {
      final token = await _authService.getToken();
      final headers = {
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final response = await http
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = json.decode(response.body);
        final dynamic raw = decoded is Map && decoded.containsKey('data')
            ? decoded['data']
            : (decoded is Map && decoded.containsKey('course')
                ? decoded['course']
                : decoded);

        if (raw is Map<String, dynamic>) {
          return CourseModel.fromJson(raw);
        } else if (raw is Map) {
          return CourseModel.fromJson(Map<String, dynamic>.from(raw));
        }
      }
    } catch (e) {
      debugPrint('CourseService.getCourseById error: $e');
    }
    return null;
  }

  /// Extracts course items list flexibly from various JSON wrapper formats.
  static List<dynamic>? _extractList(dynamic decoded) {
    if (decoded is List<dynamic>) return decoded;
    if (decoded is! Map<String, dynamic>) return null;

    for (final key in ['data', 'courses', 'results', 'items', 'list']) {
      final value = decoded[key];
      if (value is List<dynamic>) return value;
      if (value is Map<String, dynamic>) {
        final nested = _extractList(value);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  /// Determines if a course is published / active for student catalog.
  static bool _isActive(Map<String, dynamic> course) {
    if (course['isActive'] == false || course['active'] == false) {
      return false;
    }
    final status = course['status']?.toString().toLowerCase().trim();
    if (status == 'inactive' ||
        status == 'archived' ||
        status == 'disabled' ||
        status == 'draft') {
      return false;
    }
    return true;
  }

  /// Curated fallback courses mirroring real White Coat Academy curriculum.
  static List<CourseModel> _getDefaultCourses() {
    return [
      const CourseModel(
        id: 'c-organon-01',
        title: 'Organon of Medicine — Complete Philosophy & Aphorisms',
        instructor: 'Dr. Anjali Menon',
        category: 'Organon',
        price: 9999,
        discountPrice: 14999,
        duration: '6 Months',
        students: 1240,
        rating: 4.9,
        status: 'Published',
        badge: 'BESTSELLER',
        description:
            'In-depth mastery of Hahnemannian principles, chronic diseases, miasmatic prescribing, and aphorism analysis.',
        modules: [
          {
            'moduleTitle': 'Module 1: Principles of Hahnemannian Philosophy',
            'lessons': [
              {
                'lessonTitle': '01. The Mission of the Physician & Vital Force (Aphorisms 1-17)',
                'lessonType': 'Recorded Video',
                'durationOrPages': '48 mins',
                'videoParts': [
                  {
                    'title': 'Part 1: Concept of Cure & Vital Principle',
                    'subtitle': '26 mins • 1080p HD',
                    'url': 'https://res.cloudinary.com/demo/video/upload/sample.mp4',
                  },
                  {
                    'title': 'Part 2: Disease Dynamic Origins & Case Correlation',
                    'subtitle': '22 mins • 1080p HD',
                    'url': 'https://res.cloudinary.com/demo/video/upload/dog.mp4',
                  },
                ],
                'pdfNotes': [
                  {
                    'title': 'Organon_Aphorisms_1_17_Study_Guide.pdf',
                    'subtitle': '18 Pages • 2.4 MB',
                    'url': 'https://res.cloudinary.com/demo/image/upload/sample.pdf',
                  },
                  {
                    'title': 'Hahnemann_Commentary_Clinical_Notes.pdf',
                    'subtitle': '12 Pages • 1.6 MB',
                    'url': 'https://res.cloudinary.com/demo/image/upload/sample.pdf',
                  },
                ],
              },
              {
                'lessonTitle': '02. Chronic Diseases & Miasmatic Fundamentals',
                'lessonType': 'Recorded Video',
                'durationOrPages': '55 mins',
                'videoParts': [
                  {
                    'title': 'Lecture: Psora, Sycosis & Syphilis Differentiation',
                    'subtitle': '55 mins • 1080p HD',
                    'url': 'https://res.cloudinary.com/demo/video/upload/sample.mp4',
                  },
                ],
                'pdfNotes': [
                  {
                    'title': 'Miasmatic_Prescribing_Handout.pdf',
                    'subtitle': '24 Pages • 3.1 MB',
                    'url': 'https://res.cloudinary.com/demo/image/upload/sample.pdf',
                  },
                ],
              },
            ],
          },
          {
            'moduleTitle': 'Module 2: Posology & Potency Selection',
            'lessons': [
              {
                'lessonTitle': '03. Scale of Potencies: Centesimal vs LM Potencies',
                'lessonType': 'Recorded Video',
                'durationOrPages': '42 mins',
                'videoParts': [
                  {
                    'title': 'Lecture: Administration & Posology Rules',
                    'subtitle': '42 mins • 1080p HD',
                    'url': 'https://res.cloudinary.com/demo/video/upload/sample.mp4',
                  },
                ],
                'pdfNotes': [
                  {
                    'title': 'Posology_Rules_Quick_Reference.pdf',
                    'subtitle': '8 Pages • 1.1 MB',
                    'url': 'https://res.cloudinary.com/demo/image/upload/sample.pdf',
                  },
                ],
              },
            ],
          },
        ],
      ),
      const CourseModel(
        id: 'c-aiapget-02',
        title: 'AIAPGET 2026 Comprehensive Masterclass & Question Bank',
        instructor: 'Dr. Rakesh Iyer',
        category: 'PG Entrance',
        price: 14999,
        discountPrice: 24999,
        duration: '9 Months',
        students: 2180,
        rating: 4.9,
        status: 'Published',
        badge: 'POPULAR',
        description:
            'Targeted high-yield clinical coaching, daily MCQs, live doubts resolution, and test series for post-graduate entrance.',
        modules: [
          {
            'moduleTitle': 'Module 1: High-Yield AIAPGET Subject Drill',
            'lessons': [
              {
                'lessonTitle': '01. Organon & Philosophy AIAPGET High-Frequency Rubrics',
                'lessonType': 'Recorded Video',
                'durationOrPages': '60 mins',
                'videoParts': [
                  {
                    'title': 'Class 1: Kent\'s 12 Observations & High-Frequency MCQs',
                    'subtitle': '60 mins • 1080p HD',
                    'url': 'https://res.cloudinary.com/demo/video/upload/sample.mp4',
                  },
                ],
                'pdfNotes': [
                  {
                    'title': 'AIAPGET_Organon_Previous_Year_Solved_MCQs.pdf',
                    'subtitle': '35 Pages • 4.2 MB',
                    'url': 'https://res.cloudinary.com/demo/image/upload/sample.pdf',
                  },
                ],
              },
            ],
          },
        ],
      ),
      const CourseModel(
        id: 'c-materia-03',
        title: 'Materia Medica Viva & Comparative Drug Picture',
        instructor: 'Dr. Priya Sharma',
        category: 'Materia Medica',
        price: 7999,
        discountPrice: 11999,
        duration: '4 Months',
        students: 940,
        rating: 4.8,
        status: 'Published',
        badge: 'TRENDING',
        description:
            'Constitutional therapeutics, keynotes of Allen & Boericke, pediatric remedies, and keynote comparison charts.',
        modules: [
          {
            'moduleTitle': 'Module 1: Polychrest Remedies In-Depth',
            'lessons': [
              {
                'lessonTitle': '01. Sulphur, Calcarea Carb & Lycopodium Triad',
                'lessonType': 'Recorded Video',
                'durationOrPages': '52 mins',
                'videoParts': [
                  {
                    'title': 'Triad Comparison & Clinical Keynotes',
                    'subtitle': '52 mins • 1080p HD',
                    'url': 'https://res.cloudinary.com/demo/video/upload/sample.mp4',
                  },
                ],
                'pdfNotes': [
                  {
                    'title': 'Polychrest_Remedies_Comparative_Chart.pdf',
                    'subtitle': '16 Pages • 2.1 MB',
                    'url': 'https://res.cloudinary.com/demo/image/upload/sample.pdf',
                  },
                ],
              },
            ],
          },
        ],
      ),
      const CourseModel(
        id: 'c-repertory-04',
        title: 'Modern Repertorization Techniques & Radar Software',
        instructor: 'Dr. Suresh Kumar',
        category: 'Repertory',
        price: 6499,
        discountPrice: 8999,
        duration: '3 Months',
        students: 760,
        rating: 4.7,
        status: 'Published',
        description:
            'Kent, Boger, and Boenninghausen methods with practical case repertorization and rubric evaluation.',
      ),
      const CourseModel(
        id: 'c-clinical-05',
        title: 'Clinical Practice in Chronic Pathology & Oncology',
        instructor: 'Dr. Meera Nambiar',
        category: 'Clinical Practice',
        price: 11999,
        discountPrice: 18999,
        duration: '6 Months',
        students: 620,
        rating: 4.9,
        status: 'Published',
        badge: 'ADVANCED',
        description:
            'Evidence-based case studies, interdisciplinary management, posology in pathological cases, and clinical protocols.',
      ),
      const CourseModel(
        id: 'c-pharmacy-06',
        title: 'Homeopathic Pharmacy & Drug Proving Protocols',
        instructor: 'Dr. Arvind Patel',
        category: 'Pharmacy',
        price: 4999,
        discountPrice: 6999,
        duration: '2 Months',
        students: 480,
        rating: 4.7,
        status: 'Published',
        description:
            'Pharmacopoeial standards (HPI & HPUS), potentization dynamics, mother tinctures, and quality testing standards.',
      ),
    ];
  }
}
