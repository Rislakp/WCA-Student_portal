import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';
import 'package:student_frontend/responsive/mobile/dashboard_mobile.dart';
import 'package:student_frontend/responsive/tablet/dashboard_tablet.dart';
import 'package:student_frontend/responsive/desktop/dashboard_desktop.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/services/auth_service.dart';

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

  void _retryLoading(BuildContext context) {
    context.read<CourseProvider>().fetchCourses(forceRefresh: true);
    context.read<FacultyProvider>().fetchFaculties();
    context.read<PricingProvider>().fetchPlans();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CourseProvider>(
      builder: (context, courseProvider, _) {
        if (courseProvider.isLoading) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(
              child: CircularProgressIndicator(
                color: AppColors.primary,
              ),
            ),
          );
        }

        final error = courseProvider.errorMessage;
        if (error != null) {
          return _buildErrorScaffold(
            context,
            title: 'Unable to Load Student Profile',
            message: error,
            courseProvider: courseProvider,
          );
        }

        // A valid profile courseId may legitimately have no published content.
        // In that case keep rendering the existing dashboard/course empty state.
        if (courseProvider.resolvedCourseId == null ||
            courseProvider.resolvedCourseId!.trim().isEmpty) {
          return _buildErrorScaffold(
            context,
            title: 'Course Information Missing',
            message:
                'Your registered course information could not be found. Please contact the administrator or try reloading.',
            courseProvider: courseProvider,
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

  Widget _buildErrorScaffold(
    BuildContext context, {
    required String title,
    required String message,
    required CourseProvider courseProvider,
  }) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 20,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Icon badge
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primaryBorder.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Icon(
                      Icons.error_outline_rounded,
                      size: 36,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Title
                  Text(
                    title,
                    style: AppTextStyles.headlineSmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),

                  // Error Message
                  Text(
                    message,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),

                  // Action Buttons
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      // Retry Button
                      ElevatedButton.icon(
                        onPressed: () => _retryLoading(context),
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        label: const Text(
                          'Retry',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.textOnPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),

                      // Sign in again / Switch account
                      OutlinedButton.icon(
                        onPressed: () async {
                          await AuthService().logout(context);
                        },
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text(
                          'Sign In Again',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

