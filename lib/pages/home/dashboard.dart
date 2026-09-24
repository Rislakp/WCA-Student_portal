import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';
import 'package:student_frontend/responsive/mobile/dashboard_mobile.dart';
import 'package:student_frontend/responsive/tablet/dashboard_tablet.dart';
import 'package:student_frontend/responsive/desktop/dashboard_desktop.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';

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
    return Consumer<CourseProvider>(
      builder: (context, courseProvider, _) {
        if (courseProvider.isLoading) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final error = courseProvider.errorMessage;
        if (error != null) {
          return Scaffold(
            body: Center(
              child: Text(
                error,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.red),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        // A valid profile courseId may legitimately have no published content.
        // In that case keep rendering the existing dashboard/course empty state.
        if (courseProvider.resolvedCourseId == null ||
            courseProvider.resolvedCourseId!.trim().isEmpty) {
          return const Scaffold(
            body: Center(
              child: Text(
                'Your registered course information is missing. Please contact the administrator.',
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
