import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart' as cp;
import 'category_card.dart';
import 'category_model.dart';
import 'category_provider.dart';

class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => CategoryUIProvider(),
      child: const CategoryScreenContent(),
    );
  }
}

class CategoryScreenContent extends StatelessWidget {
  const CategoryScreenContent({super.key});

  IconData _getIconForCategory(String categoryName) {
    final lower = categoryName.toLowerCase();
    if (lower.contains('aiapget')) return Icons.school_rounded;
    if (lower.contains('ntet')) return Icons.co_present_rounded;
    if (lower.contains('exit exam')) return Icons.fact_check_rounded;
    if (lower.contains('upsc')) return Icons.account_balance_rounded;
    if (lower.contains('psc')) return Icons.menu_book_rounded;
    if (lower.contains('nhm')) return Icons.psychology_rounded;
    if (lower.contains('naam')) return Icons.table_view_rounded;
    if (lower.contains('clinical')) return Icons.medical_services_rounded;
    if (lower.contains('ug') || lower.contains('pathology')) return Icons.biotech_rounded;
    if (lower.contains('organon')) return Icons.auto_stories_rounded;
    if (lower.contains('materia medica')) return Icons.local_pharmacy_rounded;
    if (lower.contains('repertory')) return Icons.library_books_rounded;
    return Icons.category_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final courseProvider = Provider.of<cp.CourseProvider>(context);
    final isCourseDeleted = courseProvider.isEnrolledCourseDeleted;
    final List<CourseModel> visibleCourses = isCourseDeleted
        ? const <CourseModel>[]
        : (courseProvider.hasExplicitEnrollment
            ? courseProvider.enrolledCourseObjects
            : courseProvider.allCourses);

    final List<CategoryModel> categories = [];
    int idCounter = 0;

    for (var c in visibleCourses) {
      final title = c.title.trim();
      if (title.isEmpty) continue;
      
      final int count = c.moduleCount;
      final String unit = count == 1 ? "Module" : "Modules";
      final String testCountText = "$count $unit";
      
      debugPrint(
        '[DASHBOARD COURSE CARD] course ID = ${c.id}, '
        'course title = $title, '
        'banner field = ${c.courseBanner}',
      );

      categories.add(CategoryModel(
        id: idCounter++,
        title: title,
        subtitle: "", 
        courseCount: count,
        testCountText: testCountText,
        icon: _getIconForCategory(title),
        imageUrl: c.courseBanner,
        course: c,
      ));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        int crossAxisCount = 4;

        if (availableWidth < 520) {
          crossAxisCount = 1;
        } else if (availableWidth < 960) {
          crossAxisCount = 2;
        } else if (availableWidth < 1360) {
          crossAxisCount = 3;
        }

        const double spacing = 16.0;
        final double itemWidth = crossAxisCount == 1
            ? availableWidth
            : ((availableWidth - (crossAxisCount - 1) * spacing) / crossAxisCount).floorToDouble();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _FeaturedBadge(),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                "Learn What you love. Master What \nyou need",
                style: GoogleFonts.inter(
                  fontSize: availableWidth < 600 ? 28 : 36,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (isCourseDeleted)
              _buildDeletedCourseCard(context, courseProvider)
            else
              Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: categories.map((cat) {
                  return SizedBox(
                    width: itemWidth,
                    child: CategoryCard(
                      category: cat,
                    ),
                  );
                }).toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDeletedCourseCard(
    BuildContext context,
    cp.CourseProvider courseProvider,
  ) {
    final deletedName = courseProvider.deletedCourseName;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.25)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  size: 26,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cp.CourseProvider.deletedCourseMessage,
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      deletedName != null && deletedName.isNotEmpty
                          ? 'Your enrolled course "$deletedName" has been removed.'
                          : 'Your enrolled course is no longer available.',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => courseProvider.fetchCourses(forceRefresh: true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Refresh'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primaryBorder),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedBadge extends StatelessWidget {
  const _FeaturedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primaryBorder),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: AppColors.primary),
          SizedBox(width: 6),
          Text(
            'Popular Categories',
            style: TextStyle(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ],
      ),
    );
  }
}