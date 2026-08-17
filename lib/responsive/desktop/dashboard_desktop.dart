import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';

class DashboardDesktop extends StatelessWidget {
  const DashboardDesktop({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      appBar: CustomAppBar(),
      body: 
      SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 40, vertical: 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Sided row of Hero and Demo Video on Desktop
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: HeroSection()),
                  SizedBox(width: 40),
                  Expanded(flex: 4, child: DemoClassVideo()),
                ],
              ),
              Center(child: Text("COMMING SOON", style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold))),
             /* SizedBox(height: 80),
              CategoryScreen(),

              SizedBox(height: 80),
              SectionHeader(),
              SizedBox(height: 32),
              _CourseGridSection(),
              SizedBox(height: 20),
              _LiveClassesSection(),

              SizedBox(height: 80),
              FacultySection(),

              SizedBox(height: 30),
              JourneySection(),

              SizedBox(height: 80),
              StatsSection(),

              SizedBox(height: 60),
              PricingSection(), */
            ],
          ),
        ),
      ),
    );
  }
}
