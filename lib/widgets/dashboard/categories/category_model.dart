import 'package:flutter/material.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';

class CategoryModel {
  final int id;
  final String title;
  final String subtitle;
  final int courseCount;
  final IconData icon;
  final String? testCountText;
  final String? imageUrl;
  final CourseModel? course;

  const CategoryModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.courseCount,
    required this.icon,
    this.testCountText,
    this.imageUrl,
    this.course,
  });
}
