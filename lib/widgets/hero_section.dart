import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class HeroSection extends StatelessWidget {
  const HeroSection({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final bool isCompact = width < 500;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.primaryBorder),
              ),
              child: Text(
                "India's #1 Medical Education Platform",
                style: GoogleFonts.inter(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w600,
                  fontSize: isCompact ? 12 : 13,
                ),
              ),
            ),

            SizedBox(height: isCompact ? 16 : 24),

            // Hero Main Titles with responsive font sizes
            Text(
              "Master Medicine.",
              style: GoogleFonts.inter(
                fontSize: isCompact ? 30 : (width < 800 ? 40 : 48),
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Clear Every Exam.",
              style: GoogleFonts.inter(
                fontSize: isCompact ? 32 : (width < 800 ? 44 : 56),
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
                letterSpacing: -0.5,
                height: 1.12,
              ),
            ),

            SizedBox(height: isCompact ? 14 : 20),

            // Subtitle Description
            Text(
              "Live classes, mock tests and personal mentorship from India's top medical faculty — for AIAPGET, NHM/NAAM, PG, Clinical Sessions, NTET, Exit Exam, UPSC and PSC aspirants.",
              style: GoogleFonts.inter(
                fontSize: isCompact ? 14 : 16,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),

            SizedBox(height: isCompact ? 20 : 28),

            // Search bar
           // const SearchBarWidget(),

            //SizedBox(height: isCompact ? 18 : 24),

            // Action buttons (wrap)
            const ActionButtons(),

            SizedBox(height: isCompact ? 18 : 24),

            // Learners Trust Banner
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: AppColors.primaryLight,
                      child: Icon(Icons.person, size: 14, color: AppColors.primary),
                    ),
                    SizedBox(width: 4),
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: AppColors.primaryLight,
                      child: Icon(Icons.person, size: 14, color: AppColors.primaryDark),
                    ),
                    SizedBox(width: 4),
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: AppColors.primary,
                      child: Icon(Icons.star, size: 13, color: Colors.white),
                    ),
                  ],
                ),
                Text(
                  "1,20,000+ medical aspirants enrolled",
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: isCompact ? 13 : 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
