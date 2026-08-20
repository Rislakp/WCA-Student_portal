import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class ActionButtons extends StatelessWidget {
  const ActionButtons({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = MediaQuery.of(context).size.width;
        final bool isMobile = screenWidth < 480;

        return Wrap(
          spacing: 16,
          runSpacing: 14,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CoursesScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 3,
                shadowColor: AppColors.primary.withValues(alpha: 0.35),
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 22 : 28,
                  vertical: isMobile ? 14 : 17,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              icon: Icon(Icons.arrow_forward_rounded, size: isMobile ? 18 : 20),
              label: Text(
                "Explore Courses",
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: isMobile ? 14.5 : 16,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MockTest()),
                );
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF5F0515), // Deep Wine
                side: const BorderSide(color: Color(0xFF5F0515), width: 1.8),
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 20 : 26,
                  vertical: isMobile ? 14 : 17,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              icon: Icon(Icons.quiz_outlined, size: isMobile ? 18 : 20),
              label: Text(
                "Attend Mock Test",
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: isMobile ? 14.5 : 16,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}