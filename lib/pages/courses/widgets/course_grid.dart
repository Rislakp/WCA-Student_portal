import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/core/theme/app_text_styles.dart';
import 'package:student_frontend/services/auth_service.dart';
import '../models/course_model.dart';
import '../provider/course_provider.dart';
import 'course_card.dart';
import 'empty_state.dart';

class CourseGrid extends StatelessWidget {
  final List<CourseModel>? courses;

  const CourseGrid({super.key, this.courses});

  @override
  Widget build(BuildContext context) {
    return Consumer<CourseProvider>(
      builder: (context, provider, child) {
        if (provider.isLoading) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: CircularProgressIndicator(
                color: AppColors.primary,
                strokeWidth: 3,
              ),
            ),
          );
        }

        if (provider.errorMessage != null && provider.courses.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 48, color: AppColors.danger),
                  const SizedBox(height: 12),
                  Text(
                    provider.errorMessage!,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      if (!provider.isSessionExpired)
                        ElevatedButton.icon(
                          onPressed: provider.fetchCourses,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Retry'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.textOnPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      if (provider.isSessionExpired)
                        ElevatedButton.icon(
                          onPressed: () async {
                            await AuthService().logout(context);
                          },
                          icon: const Icon(Icons.login_rounded, size: 18),
                          label: const Text('Sign In Again'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.textOnPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        final displayedCourses = courses ?? provider.courses;

        if (displayedCourses.isEmpty) {
          if (courses == null && provider.isEnrolledCourseDeleted) {
            return _buildDeletedCourseNotice(context, provider);
          }
          return const Padding(
            padding: EdgeInsets.only(top: 20.0, bottom: 40.0),
            child: EmptyState(),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final double width = constraints.maxWidth;
            int crossAxisCount = 3;
            if (width < 680) {
              crossAxisCount = 1; // Mobile
            } else if (width < 1200) {
              crossAxisCount = 2; // Tablet / Small Desktop
            } else {
              crossAxisCount = 3; // Large Desktop
            }

            const double spacing = 16.0;
            final double itemWidth = crossAxisCount == 1
                ? width
                : ((width - (crossAxisCount - 1) * spacing) / crossAxisCount)
                    .floorToDouble();

            return Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: displayedCourses.map((course) {
                  return SizedBox(
                    width: itemWidth,
                    child: CourseCard(course: course),
                  );
                }).toList(),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDeletedCourseNotice(
    BuildContext context,
    CourseProvider provider,
  ) {
    final deletedName = provider.deletedCourseName;
    return Padding(
      padding: const EdgeInsets.only(top: 20.0, bottom: 40.0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.25)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.menu_book_rounded,
                size: 32,
                color: AppColors.danger,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              CourseProvider.deletedCourseMessage,
              style: AppTextStyles.headlineSmall.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              deletedName != null && deletedName.isNotEmpty
                  ? 'The assigned course "$deletedName" is no longer available in the catalog.'
                  : 'Your assigned course is no longer available in the catalog.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => provider.fetchCourses(forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primaryBorder),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
