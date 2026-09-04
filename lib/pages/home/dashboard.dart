import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';
import 'package:student_frontend/responsive/mobile/dashboard_mobile.dart';
import 'package:student_frontend/responsive/tablet/dashboard_tablet.dart';
import 'package:student_frontend/responsive/desktop/dashboard_desktop.dart';

class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() => StudentDashboardScreenState();
}

class StudentDashboardScreenState extends State<StudentDashboardScreen> {
  @override
  void initState() {
    super.initState();

    Future.microtask(() {
      if (!mounted) return;
      context.read<FacultyProvider>().fetchFaculties();
      context.read<PricingProvider>().fetchPlans();
    });
  }

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobile: DashboardMobile(),
      tablet: DashboardTablet(),
      desktop: DashboardDesktop(),
    );
  }
}
