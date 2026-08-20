import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/auth/forgot_password_screen.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'core/theme/app_theme.dart';
import 'pages/home/dashboard.dart';
import 'provider/course_provider.dart';
import 'provider/faculty_provider.dart';
import 'provider/journey_provider.dart';
import 'provider/pricing_provider.dart';
import 'provider/stats_provider.dart';
import 'provider/student_result_provider.dart';
import 'provider/subscription/subscription_provider.dart';

class WhiteCoatStudentPortal extends StatelessWidget {
  const WhiteCoatStudentPortal({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CourseProvider()),
        ChangeNotifierProvider(create: (_) => FacultyProvider()),
        ChangeNotifierProvider(create: (_) => SubscriptionProvider()),
        ChangeNotifierProvider(create: (_) => JourneyProvider()),
        ChangeNotifierProvider(create: (_) => PricingProvider()),
        ChangeNotifierProvider(create: (_) => StatsProvider()),
        ChangeNotifierProvider(create: (_) => StudentResultProvider()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'White Coat Academy',
        theme: AppTheme.studentTheme,
        home: const StudentDashboardScreen(),
        routes: {
          '/dashboard': (context) => const StudentDashboardScreen(),
          '/login': (context) => const LoginScreen(),
          '/forgot-password': (context) => const ForgotPasswordScreen(),
        },
      ),
    );
  }
}
