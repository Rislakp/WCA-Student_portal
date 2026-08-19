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
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Top Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.primaryBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.stars_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "INDIA'S #1 MEDICAL ENTRANCE ACADEMY",
                    style: GoogleFonts.inter(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w700,
                      fontSize: isCompact ? 11 : 12,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 2. Main Heading (Fixed typography, line-height & crisp left alignment)
            RichText(
              textAlign: TextAlign.left,
              text: TextSpan(
                style: GoogleFonts.inter(
                  fontSize: isCompact ? 32 : (width < 800 ? 40 : 48),
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  height: 1.15,
                  letterSpacing: -0.8,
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

            const SizedBox(height: 18),

            // 3. Subtitle Description (High readability, perfect left alignment)
            Text(
              "Live classes, timed grand mock test series and personal mentorship from India's top medical faculty — for AIAPGET, NEET PG, NTET, Exit Exam, UPSC and State PSC aspirants.",
              style: GoogleFonts.inter(
                fontSize: isCompact ? 14 : 15,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF475569), // Slate 600
                height: 1.6,
              ),
              textAlign: TextAlign.left,
            ),

            const SizedBox(height: 28),

            // 4. Action Buttons
            const ActionButtons(),

            const SizedBox(height: 28),

            // 5. Learners Trust & Social Proof Indicator at bottom baseline
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                      _buildAvatarBadge(Icons.person, AppColors.primaryLight, AppColors.primary),
                      _buildAvatarBadge(Icons.school, const Color(0xFFFAEBED), const Color(0xFF5F0515)),
                      _buildAvatarBadge(Icons.star, AppColors.primaryLight, AppColors.primaryDark),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, size: 18, color: Color(0xFFFFB300)),
                      const SizedBox(width: 4),
                      Text(
                        "4.9/5 Rating",
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(width: 4, height: 4, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF94A3B8))),
                      const SizedBox(width: 8),
                      Text(
                        "1,20,000+ Enrolled Aspirants",
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w500,
                          fontSize: 13,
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
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: Center(
        child: Icon(icon, size: 14, color: iconColor),
      ),
    );
  }
}
