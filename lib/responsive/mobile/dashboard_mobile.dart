import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class DashboardMobile extends StatelessWidget {
  const DashboardMobile({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu_rounded, color: AppColors.textPrimary),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Row(
          children: [
            const CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.primary,
              child: Icon(Icons.local_hospital_rounded, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 8),
            Text(
              "White Coat",
              style: GoogleFonts.inter(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.login_rounded, color: AppColors.primary),
            onPressed: () => SignupScreen.show(context),
          ),
        ],
      ),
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
                  const CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.local_hospital_rounded, color: AppColors.primary, size: 28),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "White Coat Academy",
                    style: GoogleFonts.inter(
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
            _drawerTile(context, Icons.quiz_rounded, "Mock Tests", const MockTest()),
            _drawerTile(context, Icons.monetization_on_rounded, "Pricing", const PricingScreen()),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.login_rounded, color: AppColors.primary),
              title: Text(
                "Sign In",
                style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.primary),
              ),
              onTap: () {
                Navigator.pop(context);
                SignupScreen.show(context);
              },
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const HeroSection(),
              const SizedBox(height: 24),
              const DemoClassVideo(),
              
              const SizedBox(height: 40),
              const CategoryScreen(),
              
              const SizedBox(height: 40),
              SectionHeader(),
              const SizedBox(height: 20),
              Consumer<CourseProvider>(
                builder: (context, courseProvider, child) {
                  if (courseProvider.courses.isEmpty) {
                    return const Text("No courses found");
                  }
                  return SizedBox(
                    height: 460,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: courseProvider.courses.length,
                      itemBuilder: (context, index) {
                        final course = courseProvider.courses[index];
                        return Padding(
                          padding: const EdgeInsets.only(right: 16),
                          child: SizedBox(
                            width: 320,
                            child: CourseCard(course: course),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
              const SizedBox(height: 30),
              LiveClassesSection(),
              
              const SizedBox(height: 40),
              const FacultySection(),
              
              const SizedBox(height: 30),
              const JourneySection(),
              
              const SizedBox(height: 40),
              const StatsSection(),
              
              const SizedBox(height: 40),
              const PricingSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drawerTile(BuildContext context, IconData icon, String title, Widget? targetScreen) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(
        title,
        style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
      ),
      onTap: () {
        Navigator.pop(context); // close drawer
        if (targetScreen != null) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => targetScreen),
          );
        }
      },
    );
  }
}
