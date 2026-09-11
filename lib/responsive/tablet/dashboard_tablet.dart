import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class DashboardTablet extends StatelessWidget {
  const DashboardTablet({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const CustomAppBar(),
      body: LayoutBuilder(
        builder: (context, constraints) {

          return SingleChildScrollView(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CategoryScreen(),
                      const SizedBox(height: 60),
                      const MockTestSection(),
                      const SizedBox(height: 60),
                      const FacultySection(),
                      const SizedBox(height: 30),
                      const JourneySection(),
                      const SizedBox(height: 60),
                      const StatsSection(),
                      const SizedBox(height: 60),
                      const PricingSection(),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
                // const AppFooter(),
              ],
            ),
          );
        },
      ),
    );
  }
}
