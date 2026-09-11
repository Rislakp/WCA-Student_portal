import 'package:flutter/material.dart';
import '../models/course_model.dart';
import '../course_detail_screen.dart';

/// Legacy bridge for course details that previously showed a constrained popup dialog.
/// Now fully transitions to the full-screen [CourseDetailScreen] route without any
/// modal or 680x720 dimension constraints.
class CourseDetailDialog extends StatelessWidget {
  final CourseModel course;

  const CourseDetailDialog({super.key, required this.course});

  /// Navigates to the full-screen Course Detail route.
  static Future<void> show(BuildContext context, CourseModel course) {
    return CourseDetailScreen.navigate(context, course);
  }

  @override
  Widget build(BuildContext context) {
    // If rendered directly as a page or dialog, render the full-screen screen
    return CourseDetailScreen(course: course);
  }
}
