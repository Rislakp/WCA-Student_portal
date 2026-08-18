import 'package:flutter/material.dart';
import 'package:student_frontend/models/course_model.dart';
import 'package:provider/provider.dart';
import '../provider/course_provider.dart';
import 'course_card.dart';
import 'empty_state.dart';

class CourseGrid extends StatelessWidget {
  const CourseGrid({super.key, required List<CourseModel> courses});

  @override
  Widget build(BuildContext context) {
    return Consumer<CourseProvider>(
      builder: (context, provider, child) {
        final filteredCourses = provider.courses;

        if (filteredCourses.isEmpty) {
          return const Padding(
            padding: EdgeInsets.only(top: 40.0),
            child: EmptyState(),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            int columns = 4;
            const double imageAspectRatio = 16 / 9;
            const double cardHeightText = 250.0;

            final double gridWidth = constraints.maxWidth;
            if (gridWidth < 640) {
              columns = 1;
            } else if (gridWidth < 960) {
              columns = 2;
            } else if (gridWidth < 1280) {
              columns = 3;
            }

            const double gap = 20.0;
            final double cardWidth = (gridWidth - (gap * (columns - 1))) / columns;
            final double cardHeight = (cardWidth / imageAspectRatio) + cardHeightText;
            final double childAspectRatio = (cardWidth / cardHeight).clamp(0.4, 2.0);

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredCourses.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: gap,
                mainAxisSpacing: gap,
                childAspectRatio: childAspectRatio,
              ),
              itemBuilder: (context, index) {
                final course = filteredCourses[index];
                return CourseCard(course: course);
              },
            );
          },
        );
      },
    );
  }
}
