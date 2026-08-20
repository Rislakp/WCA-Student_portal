import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class DashboardDesktop extends StatelessWidget {
  const DashboardDesktop({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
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
                      // Sided row of Hero and Demo Video on Desktop
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: HeroSection()),
                          SizedBox(width: 48),
                          Expanded(flex: 5, child: DemoClassVideo()),
                        ],
                      ),

                      SizedBox(height: 60),
                      CategoryScreen(),

                      SizedBox(height: 80),
                      MockTestSection(),
                      
                      SizedBox(height: 80),
                      FacultySection(),

                      SizedBox(height: 30),
                      JourneySection(),

                      SizedBox(height: 80),
                      StatsSection(),
                      
                      SizedBox(height: 60),
                      PricingSection(),
                      SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),
            const AppFooter(),
          ],
        ),
      ),
    );
  }
}
