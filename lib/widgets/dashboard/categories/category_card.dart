import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/pages/courses/course_detail_screen.dart';
import 'category_model.dart';
import 'category_provider.dart';

class CategoryCard extends StatelessWidget {
  final CategoryModel category;

  const CategoryCard({super.key, required this.category});

  Widget _buildDefaultIcon(bool isSelected) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isSelected
            ? Colors.white.withValues(alpha: 0.2)
            : AppColors.primaryLight,
        shape: BoxShape.circle,
      ),
      child: Icon(
        category.icon,
        size: 20,
        color: isSelected ? Colors.white : AppColors.primary,
      ),
    );
  }

  Widget _buildLeading(BuildContext context, bool isSelected) {
    final bannerUrl = category.imageUrl?.trim();
    if (bannerUrl != null && bannerUrl.isNotEmpty) {
      return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white.withValues(alpha: 0.2)
              : AppColors.primaryLight,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? Colors.white30
                : AppColors.primary.withValues(alpha: 0.15),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.network(
          bannerUrl,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isSelected ? Colors.white : AppColors.primary,
                  ),
                ),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) =>
              _buildDefaultIcon(isSelected),
        ),
      );
    }
    return _buildDefaultIcon(isSelected);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CategoryUIProvider>(
      builder: (context, provider, child) {
        final isSelected = provider.selectedIndex == category.id;
        final isHovered = provider.hoveredIndex == category.id;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => provider.setHoveredIndex(category.id),
          onExit: (_) => provider.clearHoveredIndex(),
          child: AnimatedScale(
            scale: isHovered ? 1.03 : 1.00,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isSelected
                      ? AppColors.primaryDark
                      : (isHovered ? AppColors.primaryBorder : AppColors.border),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isHovered
                        ? AppColors.primary.withValues(alpha: 0.12)
                        : const Color(0xFF0F172A).withValues(alpha: 0.04),
                    blurRadius: isHovered ? 18 : 10,
                    offset: isHovered ? const Offset(0, 8) : const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    if (category.course != null) {
                      CourseDetailScreen.navigate(context, category.course!);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildLeading(context, isSelected),
                        const SizedBox(height: 12),

                        Text(
                          category.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            height: 1.2,
                            color: isSelected ? Colors.white : AppColors.textPrimary,
                          ),
                        ),

                        const SizedBox(height: 10),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Colors.white24
                                : AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            category.testCountText ??
                                "${category.courseCount} Courses",
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
