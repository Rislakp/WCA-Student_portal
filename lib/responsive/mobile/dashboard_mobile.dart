import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class DashboardMobile extends StatelessWidget {
  const DashboardMobile({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),
      appBar: const CustomAppBar(),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: AppColors.primaryDark),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _buildDrawerLogo(),
                ],
              ),
            ),
            _drawerTile(
              context,
              Icons.dashboard_rounded,
              "Dashboard",
              null,
            ),
            _drawerTile(
              context,
              Icons.quiz_rounded,
              "Mock Tests",
              const MockTest(),
              routePath: '/dashboard/mocktest',
            ),
            _drawerTile(
              context,
              Icons.menu_book_rounded,
              "Courses",
              const CoursesScreen(),
              routePath: '/dashboard/courses',
            ),
            _drawerTile(
              context,
              Icons.people_alt_rounded,
              "Faculty",
              const FacultyScreen(),
              routePath: '/dashboard/faculty',
            ),
            _drawerTile(
              context,
              Icons.monetization_on_rounded,
              "Pricing",
              const PricingScreen(),
            ),

            const Divider(),
            ListTile(
              leading: const Icon(
                Icons.login_rounded,
                color: AppColors.primary,
              ),
              title: Text(
                "Sign In",
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                LoginScreen.show(context);
              },
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  CategoryScreen(),
                  SizedBox(height: 28),
                  MockTestSection(),
                  SizedBox(height: 48),
                  FacultySection(),
                  SizedBox(height: 24),
                  JourneySection(),
                  SizedBox(height: 40),
                  PricingSection(),
                  SizedBox(height: 20),
                ],
              ),
            ),
            // const AppFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerLogo() {
    return Row(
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
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "White Coat",
              style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
                height: 1.1,
              ),
            ),
            Text(
              "ACADEMY",
              style: GoogleFonts.inter(
                color: AppColors.accent,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _drawerTile(
    BuildContext context,
    IconData icon,
    String title,
    Widget? targetScreen, {
    String? routePath,
  }) {
    final currentRoute = ModalRoute.of(context)?.settings.name;
    final bool isActive = routePath != null && currentRoute == routePath;

    return ListTile(
      selected: isActive,
      selectedTileColor: AppColors.primaryLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      leading: Icon(
        icon,
        color: isActive ? AppColors.primary : AppColors.primary,
      ),
      title: Text(
        title,
        style: GoogleFonts.inter(
          fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
          color: isActive ? AppColors.primary : AppColors.textPrimary,
        ),
      ),
      onTap: () {
        Navigator.pop(context); // close drawer
        if (routePath != null) {
          if (currentRoute != routePath) {
            Navigator.pushNamed(context, routePath);
          }
        } else if (targetScreen != null) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => targetScreen),
          );
        }
      },
    );
  }
}
