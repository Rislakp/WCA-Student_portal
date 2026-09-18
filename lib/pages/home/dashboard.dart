import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';
import 'package:student_frontend/responsive/mobile/dashboard_mobile.dart';
import 'package:student_frontend/responsive/tablet/dashboard_tablet.dart';
import 'package:student_frontend/responsive/desktop/dashboard_desktop.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/services/auth_service.dart';

class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() => StudentDashboardScreenState();
}

class StudentDashboardScreenState extends State<StudentDashboardScreen> {
  late final Future<UserModel?> _userProfileFuture;

  @override
  void initState() {
    super.initState();
    _userProfileFuture = AuthService().fetchUserProfile();

    Future.microtask(() {
      if (!mounted) return;
      context.read<FacultyProvider>().fetchFaculties();
      context.read<PricingProvider>().fetchPlans();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserModel?>(
      future: _userProfileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final user = snapshot.data;
        if (user == null ||
            user.registeredCourseId == null ||
            user.registeredCourseId!.trim().isEmpty) {
          return const Scaffold(
            body: Center(
              child: Text(
                'Your registered course could not be loaded.',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.red),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return const ResponsiveLayout(
          mobile: DashboardMobile(),
          tablet: DashboardTablet(),
          desktop: DashboardDesktop(),
        );
      },
    );
  }
}
