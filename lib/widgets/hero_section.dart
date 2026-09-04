import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class HeroSection extends StatelessWidget {
  const HeroSection({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = MediaQuery.of(context).size.width;
        final double width = constraints.maxWidth;
        final bool isMobile = screenWidth < 600 || width < 480;
        final bool isDesktop = screenWidth >= 1024 && width >= 500;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Top Badge ("INDIA'S #1 MEDICAL ENTRANCE AUTHORITY")
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 14 : 16,
                vertical: isMobile ? 7 : 8.5,
              ),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.primaryBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.stars_rounded,
                    size: isMobile ? 16 : 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "INDIA'S #1 MEDICAL ENTRANCE AUTHORITY",
                    style: GoogleFonts.inter(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w700,
                      fontSize: isMobile ? 16 : 17.5,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: isMobile ? 18 : 22),

            // 2. Main Heading (Scaled up font size & commanding weight)
            RichText(
              textAlign: TextAlign.left,
              text: TextSpan(
                style: GoogleFonts.inter(
                  fontSize: isMobile ? 40 : (isDesktop ? 58 : 48),
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                  height: 1.12,
                  letterSpacing: isMobile ? -0.8 : -1.2,
                ),
                children: const [
                  TextSpan(text: "Master Medicine.\n"),
                  TextSpan(
                    text: "Clear Every Exam.",
                    style: TextStyle(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: isMobile ? 16 : 20),

            // 3. Subtitle Description (Enhanced font size & superior legibility)
            Text(
              "Live classes, timed grand mock test series and personal mentorship from India's top medical faculty — for AIAPGET, PG, NTET, Exit Exam,UG Class,Clinical Sessions,NHM OR NAAM,MOH/DHA, UPSC and State PSC aspirants.",
              style: GoogleFonts.inter(
                fontSize: isMobile ? 19.5 : (isDesktop ? 22 : 20.5),
                fontWeight: FontWeight.w400,
                color:
                    const Color(0xFF334155), // Slate 700 for high readability
                height: 1.65,
                letterSpacing: -0.2,
              ),
              textAlign: TextAlign.left,
            ),

            SizedBox(height: isMobile ? 26 : 32),

            // 4. Action Buttons (Scaled up button labels & padding)
            const ActionButtons(),

            SizedBox(height: isMobile ? 26 : 32),

            // 5. Learners Trust & Social Proof Indicator at bottom baseline
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildAvatarBadge(Icons.person, AppColors.primaryLight,
                          AppColors.primary),
                      _buildAvatarBadge(Icons.school, const Color(0xFFFAEBED),
                          const Color(0xFF5F0515)),
                      _buildAvatarBadge(Icons.star, AppColors.primaryLight,
                          AppColors.primaryDark),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded,
                          size: 20, color: Color(0xFFFFB300)),
                      const SizedBox(width: 5),
                      Text(
                        "4.9/5 Rating",
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 17.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "1,20,000+ Enrolled Aspirants",
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w500,
                          fontSize: 17.5,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAvatarBadge(IconData icon, Color bgColor, Color iconColor) {
    return Container(
      margin: const EdgeInsets.only(right: 4),
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: Center(
        child: Icon(icon, size: 15, color: iconColor),
      ),
    );
  }
}
