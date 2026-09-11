import 'package:flutter/material.dart';
import 'package:student_frontend/auth/pending_approval_screen.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

/// Route Guard & Wrapper Widget that checks student authentication and
/// account approval status before granting access to the main dashboard.
class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final AuthService _authService = AuthService();
  bool _isLoading = true;
  bool _isLoggedIn = false;
  UserModel? _currentUser;

  @override
  void initState() {
    super.initState();
    _checkAuthState();

    // Listen to login/logout changes triggered across the app
    CustomAppBar.authNotifier.addListener(_checkAuthState);
  }

  @override
  void dispose() {
    CustomAppBar.authNotifier.removeListener(_checkAuthState);
    super.dispose();
  }

  Future<void> _checkAuthState() async {
    try {
      final loggedIn = await _authService.isLoggedIn();
      UserModel? user;

      if (loggedIn) {
        user = await _authService.getCurrentUser();
        // Background update check if token exists
        _authService.fetchUserProfile().then((refreshedUser) {
          if (mounted && refreshedUser != null && refreshedUser.checkIsApproved != user?.checkIsApproved) {
            setState(() {
              _currentUser = refreshedUser;
            });
          }
        }).catchError((_) {});
      }

      if (mounted) {
        setState(() {
          _isLoggedIn = loggedIn;
          _currentUser = user;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F172A),
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFFBD851E),
          ),
        ),
      );
    }

    // If user is logged in as a student but NOT approved -> restrict to Pending Landing Screen
    if (_isLoggedIn && _currentUser != null && _currentUser!.isStudent && !_currentUser!.checkIsApproved) {
      return const PendingApprovalScreen();
    }

    // Otherwise render normal main dashboard
    return const StudentDashboardScreen();
  }
}
