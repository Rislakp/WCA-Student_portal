import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class DashboardDesktop extends StatelessWidget {
  const DashboardDesktop({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF7F2),
      appBar: const CustomAppBar(),

      body: SingleChildScrollView(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1360),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      CategoryScreen(),

                      SizedBox(height: 48),
                      MockTestSection(),
                      
                      SizedBox(height: 80),
                      FacultySection(),

                      SizedBox(height: 30),
                      JourneySection(),

                      SizedBox(height: 60),
                      PricingSection(),
                      SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),
            // const AppFooter(),
          ],
        ),
      ),
    );
  }
}
