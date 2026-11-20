import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/core/theme/app_text_styles.dart';
import '../../../../utils/document_viewer_utils.dart';
import '../models/course_model.dart';
import '../provider/course_provider.dart';
import '../course_detail_screen.dart';
import 'course_enroll_dialog.dart';

class CourseCard extends StatefulWidget {
  final CourseModel course;

  const CourseCard({
    super.key,
    required this.course,
  });

  @override
  State<CourseCard> createState() => _CourseCardState();
}

class _CourseCardState extends State<CourseCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final provider = context.watch<CourseProvider>();
    final bool isEnrolled = provider.isEnrolled(course) ||
        course.isEnrolledFromApi ||
        course.completedItems > 0 ||
        course.progressPercentage > 0 ||
        const {'not started', 'in progress', 'completed'}
            .contains(course.progressStatus.toLowerCase().trim()) ||
        (course.status.isNotEmpty &&
            const {'not started', 'in progress', 'completed'}
                .contains(course.status.toLowerCase().trim()));

    final String badgeLabel;
    final Color badgeBg;
    final Color badgeDot;
    final Color badgeText;

    if (isEnrolled) {
      if (course.isCompleted) {
        badgeLabel = 'Completed';
        badgeBg = AppColors.successBg;
        badgeDot = AppColors.success;
        badgeText = AppColors.successText;
      } else if (course.isInProgress) {
        badgeLabel = 'In Progress';
        badgeBg = const Color(0xFFEFF6FF);
        badgeDot = const Color(0xFF2563EB);
        badgeText = const Color(0xFF1D4ED8);
      } else {
        badgeLabel = 'Not Started';
        badgeBg = AppColors.warningBg;
        badgeDot = AppColors.warning;
        badgeText = AppColors.warningText;
      }
    } else {
      if (course.isPublished) {
        badgeLabel = 'Published';
        badgeBg = AppColors.successBg;
        badgeDot = AppColors.success;
        badgeText = AppColors.successText;
      } else {
        badgeLabel = course.publicationStatus.isNotEmpty
            ? course.publicationStatus
            : (course.status.isNotEmpty ? course.status : 'Published');
        badgeBg = AppColors.warningBg;
        badgeDot = AppColors.warning;
        badgeText = AppColors.warningText;
      }
    }

    final priceStr =
        course.price > 0 ? '₹${course.price.toStringAsFixed(0)}' : 'Free';

    final String? bannerImage = course.bannerUrl ??
        course.courseBanner ??
        (course.image.isNotEmpty ? DocumentViewerUtils.resolveUrl(course.image) : null);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0.0, _isHovered ? -4.0 : 0.0, 0.0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isHovered ? AppColors.primaryBorder : AppColors.border,
          ),
          boxShadow: _isHovered ? AppColors.hoverShadow : AppColors.softShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            await CourseDetailScreen.navigate(context, course);
            if (context.mounted) {
              Provider.of<CourseProvider>(context, listen: false)
                  .fetchCourses(forceRefresh: true);
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Banner Area (height: 155)
              Stack(
                children: [
                  Container(
                    height: 155,
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDark],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: bannerImage != null && bannerImage.isNotEmpty
                        ? Image.network(
                            bannerImage,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white.withValues(alpha: 0.7),
                                    ),
                                    value: loadingProgress.expectedTotalBytes != null
                                        ? loadingProgress.cumulativeBytesLoaded /
                                            loadingProgress.expectedTotalBytes!
                                        : null,
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) =>
                                _buildFallbackBanner(),
                          )
                        : _buildFallbackBanner(),
                  ),

                  // Status Badge (Top Left)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: badgeDot,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            badgeLabel,
                            style: AppTextStyles.caption.copyWith(
                              color: badgeText,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Price Badge (Top Right)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        priceStr,
                        style: AppTextStyles.titleSmall.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              // Content Area
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Title
                    Text(
                      course.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleSmall.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        height: 1.25,
                      ),
                    ),
                    if (course.instructor.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.person_outline_rounded,
                            size: 14,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              course.instructor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),

                    // Duration & Module Count Row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warningBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 12,
                                color: AppColors.warningText,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                course.duration.isNotEmpty
                                    ? course.duration
                                    : 'Self-Paced',
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.warningText,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.folder_copy_rounded,
                                size: 12,
                                color: AppColors.primaryDark,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${course.moduleCount} ${course.moduleCount == 1 ? 'Module' : 'Modules'}',
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!isEnrolled) ...[
                      const SizedBox(height: 8),
                      const Divider(height: 1, color: AppColors.divider),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              CourseEnrollDialog.show(context, course),
                          icon: const Icon(Icons.school_rounded, size: 15),
                          label: const Text('Enroll'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.textOnPrimary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            textStyle: AppTextStyles.caption.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildFallbackBanner() {
    return Center(
      child: Icon(
        Icons.workspace_premium_rounded,
        size: 46,
        color: AppColors.textOnPrimary.withValues(alpha: 0.85),
      ),
    );
  }
}
