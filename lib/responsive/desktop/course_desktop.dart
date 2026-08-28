import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class CourseDesktop extends StatelessWidget {
  final Widget body;

  const CourseDesktop({super.key, required this.body});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Row(
        children: [
          Container(
            width: 250,
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/images/WCA_LOGO.jpg',
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            errorBuilder: (context, error, stackTrace) => const Icon(
                              Icons.school_rounded,
                              color: AppColors.primary,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "White Coat",
                              style: GoogleFonts.inter(
                                color: Colors.black,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              "ACADEMY",
                              style: GoogleFonts.inter(
                                color: AppColors.primary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFE2E8F0),
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _sidebarTile(
                        context,
                        Icons.dashboard_rounded,
                        "Dashboard",
                        null,
                      ),
                      _sidebarTile(
                        context,
                        Icons.menu_book_rounded,
                        "Courses",
                        null,
                        isSelected: true,
                      ),
                      _sidebarTile(
                        context,
                        Icons.live_tv_rounded,
                        "Live Classes",
                        LiveClassesSection(),
                      ),
                      _sidebarTile(
                        context,
                        Icons.quiz_rounded,
                        "Mock Tests",
                        const MockTest(),
                      ),
                      _sidebarTile(
                        context,
                        Icons.school_rounded,
                        "Faculty",
                        const FacultyScreen(),
                      ),
                      _sidebarTile(
                        context,
                        Icons.monetization_on_rounded,
                        "Pricing",
                        const PricingScreen(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const VerticalDivider(
            thickness: 1,
            width: 1,
            color: Color(0xFFE2E8F0),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _sidebarTile(
    BuildContext context,
    IconData icon,
    String title,
    Widget? targetScreen, {
    bool isSelected = false,
  }) {
    final activeColor = AppColors.primary;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected ? AppColors.primaryLight : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListTile(
        leading: Icon(icon, color: isSelected ? activeColor : AppColors.textSecondary),
        title: Text(
          title,
          style: GoogleFonts.outfit(
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? AppColors.primaryDark : AppColors.textPrimary,
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        onTap: () {
          if (isSelected) return;
          if (targetScreen != null) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => targetScreen),
            );
          } else {
            Navigator.popUntil(context, (route) => route.isFirst);
          }
        },
      ),
    );
  }
}
