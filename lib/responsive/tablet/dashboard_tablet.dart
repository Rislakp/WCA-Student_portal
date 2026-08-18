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
          final bool isWideTablet = constraints.maxWidth >= 850;

          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isWideTablet)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Expanded(flex: 5, child: HeroSection()),
                        SizedBox(width: 24),
                        Expanded(flex: 5, child: DemoClassVideo()),
                      ],
                    )
                  else ...[
                    const HeroSection(),
                    const SizedBox(height: 32),
                    const DemoClassVideo(),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
