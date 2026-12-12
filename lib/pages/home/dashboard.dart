import 'package:student_frontend/widgets/common_widgetts.dart/import.dart';
import 'package:student_frontend/responsive/mobile/dashboard_mobile.dart';
import 'package:student_frontend/responsive/tablet/dashboard_tablet.dart';
import 'package:student_frontend/responsive/desktop/dashboard_desktop.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/core/utils/network_diagnostics.dart';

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
        // 1. Initial loading without any usable data -> render skeleton placeholder
        if (courseProvider.isLoading && !courseProvider.hasUsableData) {
          return _buildDashboardSkeleton(context);
        }

        // 2. Fatal error when there is no usable/cached data to fall back on
        final error = courseProvider.errorMessage;
        if (error != null && !courseProvider.hasUsableData) {
          final isExpired = courseProvider.isSessionExpired;
          final isRemoved = error.toLowerCase().contains('removed');
          return _buildErrorScaffold(
            context,
            title: isRemoved
                ? 'Account Removed'
                : (isExpired
                    ? 'Session Expired'
                    : 'Unable to Load Student Profile'),
            message: error,
            courseProvider: courseProvider,
          );
        }

        // 3. Course information missing when not loading and no cached course
        if (courseProvider.resolvedCourseId == null ||
            courseProvider.resolvedCourseId!.trim().isEmpty) {
          if (!courseProvider.isLoading) {
            return _buildErrorScaffold(
              context,
              title: 'Course Information Missing',
              message:
                  'Your registered course information could not be found. Please contact the administrator or try reloading.',
              courseProvider: courseProvider,
            );
          }
        }

        // 4. Usable data available -> show responsive layout with background refresh bar/banner
        return Scaffold(
          backgroundColor: AppColors.background,
          body: Column(
            children: [
              if (courseProvider.isRefreshing)
                const LinearProgressIndicator(
                  minHeight: 3,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              if (courseProvider.refreshErrorMessage != null)
                _buildRefreshErrorBanner(context, courseProvider),
              const Expanded(
                child: ResponsiveLayout(
                  mobile: DashboardMobile(),
                  tablet: DashboardTablet(),
                  desktop: DashboardDesktop(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRefreshErrorBanner(
      BuildContext context, CourseProvider courseProvider) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFFFEF3C7),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 18, color: Color(0xFFB45309)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              courseProvider.refreshErrorMessage ??
                  'Failed to refresh latest updates. Showing cached profile.',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF92400E),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: () => _retryLoading(context),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Retry',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardSkeleton(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header placeholder
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 180,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.borderLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 240,
                        height: 16,
                        decoration: BoxDecoration(
                          color: AppColors.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              // Hero banner placeholder
              Container(
                width: double.infinity,
                height: 160,
                decoration: BoxDecoration(
                  color: AppColors.borderLight.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
              ),
              const SizedBox(height: 32),
              // Metrics cards placeholder
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 700;
                  final cards = List.generate(
                    3,
                    (index) => Expanded(
                      flex: isWide ? 1 : 0,
                      child: Container(
                        margin: EdgeInsets.only(
                          right: isWide && index < 2 ? 16 : 0,
                          bottom: isWide ? 0 : 16,
                        ),
                        height: 100,
                        decoration: BoxDecoration(
                          color: AppColors.borderLight.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                      ),
                    ),
                  );
                  return isWide ? Row(children: cards) : Column(children: cards);
                },
              ),
              const SizedBox(height: 32),
              // Section title placeholder
              Container(
                width: 140,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 16),
              // Course card placeholder
              Container(
                width: double.infinity,
                height: 200,
                decoration: BoxDecoration(
                  color: AppColors.borderLight.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorScaffold(
    BuildContext context, {
    required String title,
    required String message,
    required CourseProvider courseProvider,
  }) {
    final category = courseProvider.lastErrorCategory;
    final isSessionExpired = courseProvider.isSessionExpired;

    IconData errorIcon;
    Color iconColor;
    Color iconBg;

    switch (category) {
      case NetworkErrorCategory.sessionExpired:
        errorIcon = Icons.lock_clock_outlined;
        iconColor = const Color(0xFFD97706);
        iconBg = const Color(0xFFFEF3C7);
        break;
      case NetworkErrorCategory.timeout:
        errorIcon = Icons.timer_outlined;
        iconColor = AppColors.primary;
        iconBg = AppColors.primaryLight;
        break;
      case NetworkErrorCategory.offlineOrNetworkError:
        errorIcon = Icons.wifi_off_rounded;
        iconColor = AppColors.primary;
        iconBg = AppColors.primaryLight;
        break;
      case NetworkErrorCategory.serverError:
        errorIcon = Icons.cloud_off_rounded;
        iconColor = AppColors.primary;
        iconBg = AppColors.primaryLight;
        break;
      default:
        errorIcon = Icons.error_outline_rounded;
        iconColor = AppColors.primary;
        iconBg = AppColors.primaryLight;
        break;
    }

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
                      color: iconBg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: iconColor.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Icon(
                      errorIcon,
                      size: 36,
                      color: iconColor,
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

                      // Sign In Again (available, styled prominently on expired session)
                      if (isSessionExpired)
                        ElevatedButton.icon(
                          onPressed: () async {
                            await AuthService().logout(context);
                          },
                          icon: const Icon(Icons.login_rounded, size: 18),
                          label: const Text(
                            'Sign In Again',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD97706),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 14,
                            ),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        )
                      else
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
