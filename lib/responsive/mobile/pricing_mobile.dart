import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class PricingMobile extends StatelessWidget {
  final Widget body;

  const PricingMobile({super.key, required this.body});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAF7F2),
        elevation: 0,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu, color: Colors.black),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Text(
          "Pricing",
          style: GoogleFonts.outfit(
            color: Colors.black,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: AppColors.primaryDark),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/images/WCA_LOGO.jpg',
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            errorBuilder: (context, error, stackTrace) => const Icon(
                              Icons.school_rounded,
                              color: AppColors.primary,
                              size: 32,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "White Coat",
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          "ACADEMY",
                          style: GoogleFonts.inter(
                            color: AppColors.accent,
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
            _drawerTile(context, Icons.dashboard_rounded, "Dashboard", null),
            _drawerTile(context, Icons.menu_book_rounded, "Courses", const CoursesScreen()),
            _drawerTile(context, Icons.live_tv_rounded, "Live Classes", LiveClassesSection()),
            _drawerTile(context, Icons.quiz_rounded, "Mock Tests", const MockTest()),
            _drawerTile(context, Icons.school_rounded, "Faculty", const FacultyScreen()),
            _drawerTile(context, Icons.monetization_on_rounded, "Pricing", null, isCurrent: true),
          ],
        ),
      ),
      body: SafeArea(child: body),
    );
  }

  Widget _drawerTile(BuildContext context, IconData icon, String title, Widget? targetScreen, {bool isCurrent = false}) {
    return ListTile(
      leading: Icon(icon, color: isCurrent ? AppColors.primary : AppColors.textSecondary),
      title: Text(
        title,
        style: GoogleFonts.outfit(
          fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
          color: isCurrent ? AppColors.primary : AppColors.textPrimary,
        ),
      ),
      onTap: () {
        Navigator.pop(context);
        if (isCurrent) return;
        if (targetScreen != null) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => targetScreen),
          );
        } else {
          Navigator.popUntil(context, (route) => route.isFirst);
        }
      },
    );
  }
}
