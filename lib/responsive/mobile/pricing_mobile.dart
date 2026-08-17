import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class PricingMobile extends StatelessWidget {
  final Widget body;

  const PricingMobile({super.key, required this.body});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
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
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: AppColors.accent),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  const CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.water_drop, color: AppColors.primary, size: 28),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "White Coat Academy",
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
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
