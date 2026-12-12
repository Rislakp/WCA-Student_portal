import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/auth/auth_wrapper.dart';
import 'package:student_frontend/auth/forgot_password_screen.dart';
import 'package:student_frontend/auth/pending_approval_screen.dart';
import 'package:student_frontend/auth/student_portal_login_screen.dart';
import 'package:student_frontend/core/theme/app_theme.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/services/auth_service.dart';

import 'package:student_frontend/provider/faculty_provider.dart';
import 'package:student_frontend/provider/journey_provider.dart';
import 'package:student_frontend/provider/pricing_provider.dart';
import 'package:student_frontend/provider/stats_provider.dart';
import 'package:student_frontend/provider/student_result_provider.dart';
import 'package:student_frontend/provider/subscription/subscription_provider.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart' as courses_feature;

import 'package:student_frontend/pages/courses/course_detail_screen.dart';
import 'package:student_frontend/pages/courses/models/course_model.dart';
import 'package:student_frontend/pages/mock_test/mock_test.dart';
import 'package:student_frontend/pages/courses/courses_screen.dart';
import 'package:student_frontend/pages/faculty/faculty.dart';

class WhiteCoatStudentPortal extends StatelessWidget {
  const WhiteCoatStudentPortal({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<courses_feature.CourseProvider>(create: (_) => courses_feature.CourseProvider()),
        ChangeNotifierProvider<FacultyProvider>(create: (_) => FacultyProvider()),
        ChangeNotifierProvider<SubscriptionProvider>(create: (_) => SubscriptionProvider()),
        ChangeNotifierProvider<JourneyProvider>(create: (_) => JourneyProvider()),
        ChangeNotifierProvider<PricingProvider>(create: (_) => PricingProvider()),
        ChangeNotifierProvider<StatsProvider>(create: (_) => StatsProvider()),
        ChangeNotifierProvider<StudentResultProvider>(create: (_) => StudentResultProvider()),
      ],
      child: MaterialApp(
        navigatorKey: AuthService.navigatorKey,
        debugShowCheckedModeBanner: false,
        title: 'White Coat Academy',
        theme: AppTheme.studentTheme,
        initialRoute: '/dashboard',
        routes: {
          '/': (context) => const AuthWrapper(child: StudentDashboardScreen()),
          '/dashboard': (context) => const AuthWrapper(child: StudentDashboardScreen()),
          '/dashboard/mocktest': (context) => const AuthWrapper(child: MockTest()),
          '/dashboard/mocktest/': (context) => const AuthWrapper(child: MockTest()),
          '/mocktest': (context) => const AuthWrapper(child: MockTest()),
          '/dashboard/courses': (context) => const AuthWrapper(child: CoursesScreen()),
          '/dashboard/faculty': (context) => const AuthWrapper(child: FacultyScreen()),
          '/login': (context) => const StudentPortalLoginScreen(),
          '/forgot-password': (context) => const ForgotPasswordScreen(),
          '/pending-approval': (context) => const PendingApprovalScreen(),
        },
        onGenerateRoute: (settings) {
          if (settings.name == '/course-detail') {
            final args = settings.arguments;
            if (args is CourseModel) {
              return MaterialPageRoute(
                builder: (_) => CourseDetailScreen(course: args),
                settings: settings,
              );
            }
          }

          final String rawName = settings.name ?? '/dashboard';
          final uri = Uri.tryParse(rawName) ?? Uri(path: '/dashboard');
          final rawPath = uri.path.trim();
          final path = (rawPath.endsWith('/') && rawPath.length > 1)
              ? rawPath.substring(0, rawPath.length - 1)
              : rawPath;

          Widget page;
          if (path == '/dashboard/mocktest' || path == '/mocktest') {
            page = const AuthWrapper(child: MockTest());
          } else if (path == '/dashboard/courses' || path == '/courses') {
            page = const AuthWrapper(child: CoursesScreen());
          } else if (path == '/dashboard/faculty' || path == '/faculty') {
            page = const AuthWrapper(child: FacultyScreen());
          } else if (path == '/dashboard' || path == '/') {
            page = const AuthWrapper(child: StudentDashboardScreen());
          } else if (path == '/login') {
            page = const StudentPortalLoginScreen();
          } else if (path == '/forgot-password') {
            page = const ForgotPasswordScreen();
          } else if (path == '/pending-approval') {
            page = const PendingApprovalScreen();
          } else {
            page = const AuthWrapper(child: StudentDashboardScreen());
          }

          return MaterialPageRoute(
            builder: (_) => page,
            settings: settings,
          );
        },
      ),
    );
  }
}
