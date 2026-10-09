import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class DashboardMobile extends StatelessWidget {
  const DashboardMobile({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),
      appBar: const CustomAppBar(),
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
          ],
        ),
      ),
    );
  }
}
