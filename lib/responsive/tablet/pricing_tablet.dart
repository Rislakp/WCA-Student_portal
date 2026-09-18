import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class PricingTablet extends StatelessWidget {
  final Widget body;

  const PricingTablet({super.key, required this.body});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),
      body: Row(
        children: [
          NavigationRail(
            backgroundColor: const Color(0xFFFAF7F2),
            indicatorColor: AppColors.primaryLight,
            selectedIndex: 5, // Pricing index is 5
            onDestinationSelected: (index) {
              if (index == 5) return;
              if (index == 0) {
                Navigator.popUntil(context, (route) => route.isFirst);
                return;
              }
              final screens = [
                null,
                const CoursesScreen(),
                LiveClassesSection(),
                const MockTest(),
                const FacultyScreen(),
                null,
              ];
              final target = screens[index];
              if (target != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => target),
                );
              }
            },
            labelType: NavigationRailLabelType.none,
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.dashboard_rounded, color: AppColors.primary),
                label: Text('Home'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.menu_book_rounded, color: AppColors.primary),
                label: Text('Courses'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.live_tv_rounded, color: AppColors.primary),
                label: Text('Live'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.quiz_rounded, color: AppColors.primary),
                label: Text('Tests'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.school_rounded, color: AppColors.primary),
                label: Text('Faculty'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.monetization_on_rounded, color: AppColors.primary),
                label: Text('Pricing'),
              ),
            ],
          ),
          const VerticalDivider(thickness: 1, width: 1, color: Color(0xFFE2E8F0)),
          Expanded(child: body),
        ],
      ),
    );
  }
}
