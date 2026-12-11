import 'package:flutter/material.dart';
import 'package:student_frontend/auth/student_portal_login_screen.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

/// Route Guard & Wrapper Widget that checks student authentication before
/// granting access to the main dashboard. Approval is enforced server-side.
class AuthWrapper extends StatefulWidget {
  final Widget? child;

  const AuthWrapper({super.key, this.child});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final AuthService _authService = AuthService();
  bool _isLoading = true;
  bool _isLoggedIn = false;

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
      var loggedIn = await _authService.isLoggedIn();
      if (loggedIn) {
        final currentUser = await _authService.getCurrentUser();
        if (currentUser != null &&
            !currentUser.isAdmin &&
            currentUser.isUnaniStudent) {
          await _authService.handleAccountRemoved(
            message: AuthService.unaniAccountBlockedMessage,
          );
          loggedIn = false;
        }
      }

      if (mounted) {
        setState(() {
          _isLoggedIn = loggedIn;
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
    // ── Loading ──────────────────────────────────────────────────────────
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFF5F0E8),
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF800020),
          ),
        ),
      );
    }

    // ── Case 1 / 6: No valid session → show Login gate ───────────────────
    if (!_isLoggedIn) {
      return const StudentPortalLoginScreen();
    }

    // ── Case 2 / 5: Valid session → Destination or Dashboard ──────────────
    return widget.child ?? const StudentDashboardScreen();
  }
}
