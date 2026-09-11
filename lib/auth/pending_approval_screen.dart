import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

/// Full-screen Pending Landing Screen displayed to students whose accounts
/// have not yet been approved by an administrator.
class PendingApprovalScreen extends StatefulWidget {
  const PendingApprovalScreen({super.key});

  @override
  State<PendingApprovalScreen> createState() => _PendingApprovalScreenState();
}

class _PendingApprovalScreenState extends State<PendingApprovalScreen> {
  final AuthService _authService = AuthService();
  UserModel? _currentUser;
  bool _isCheckingStatus = false;
  bool _isLoadingUser = true;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final user = await _authService.getCurrentUser();
    if (mounted) {
      setState(() {
        _currentUser = user;
        _isLoadingUser = false;
      });
    }

    // Proactively verify real-time backend status on page mount
    final freshUser = await _authService.fetchUserProfile();
    if (!mounted || freshUser == null) return;

    setState(() {
      _currentUser = freshUser;
    });

    if (freshUser.checkIsApproved) {
      CustomAppBar.authNotifier.value++;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => const StudentDashboardScreen(),
        ),
      );
    } else if (freshUser.isRejected) {
      await _authService.logout();
      CustomAppBar.authNotifier.value++;
      if (mounted) {
        _showSnackBar(
          message: 'Account Rejected: Access has been restricted by an administrator.',
          isError: true,
        );
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
        LoginScreen.show(context);
      }
    }
  }

  // ============================================================
  // CHECK APPROVAL STATUS HANDLER
  // ============================================================
  Future<void> _handleCheckApprovalStatus() async {
    setState(() {
      _isCheckingStatus = true;
    });

    try {
      final updatedUser = await _authService.checkApprovalStatus();

      if (!mounted) return;

      setState(() {
        _currentUser = updatedUser;
      });

      if (updatedUser != null && updatedUser.checkIsApproved) {
        // 1. Approved or Active -> Navigate to Dashboard
        CustomAppBar.authNotifier.value++;

        _showSnackBar(
          message: 'Account Approved! Welcome to White Coat Academy.',
          isError: false,
        );

        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => const StudentDashboardScreen(),
          ),
        );
      } else if (updatedUser != null && updatedUser.isRejected) {
        // 2. Explicitly Rejected -> Force Logout & Redirect to Login Screen
        await _authService.logout();
        CustomAppBar.authNotifier.value++;

        if (!mounted) return;

        _showSnackBar(
          message: 'Account Rejected: Your account application was rejected by an administrator.',
          isError: true,
        );

        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
        LoginScreen.show(context);
      } else {
        // 3. Still Pending
        _showSnackBar(
          message: 'Your account is still pending admin review. Please try again shortly.',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnackBar(
        message: 'Unable to check approval status. Please check your internet connection.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingStatus = false;
        });
      }
    }
  }

  // ============================================================
  // LOGOUT HANDLER
  // ============================================================
  Future<void> _handleLogout() async {
    try {
      await _authService.logout(context);
      CustomAppBar.authNotifier.value++;
    } catch (e) {
      if (mounted) {
        _showSnackBar(
          message: 'Logout failed. Please try again.',
          isError: true,
        );
      }
    }
  }

  void _showSnackBar({
    required String message,
    required bool isError,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.info_outline_rounded
                  : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        backgroundColor:
            isError ? const Color(0xFFE11D48) : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isSmallScreen = size.width < 600;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Dark slate blue background
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: isSmallScreen ? 20 : 32,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Card(
                elevation: 12,
                shadowColor: Colors.black.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                color: Colors.white,
                child: Padding(
                  padding: EdgeInsets.all(isSmallScreen ? 24 : 36),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ==================================================
                      // PENDING ANIMATED ICON BADGE
                      // ==================================================
                      Container(
                        width: isSmallScreen ? 72 : 88,
                        height: isSmallScreen ? 72 : 88,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7), // Soft amber background
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                            width: 3,
                          ),
                        ),
                        child: Icon(
                          Icons.hourglass_top_rounded,
                          size: isSmallScreen ? 36 : 44,
                          color: const Color(0xFFD97706), // Warm amber accent
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ==================================================
                      // TITLE & DESCRIPTION
                      // ==================================================
                      Text(
                        'Account Pending Approval',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: isSmallScreen ? 22 : 26,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                          letterSpacing: -0.5,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        'Your account is currently pending admin approval. Please wait for an administrator to review and activate your account.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: isSmallScreen ? 14 : 15,
                          height: 1.55,
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w400,
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ==================================================
                      // USER DETAILS & STATUS CARD
                      // ==================================================
                      if (!_isLoadingUser && _currentUser != null)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Row(
                            children: [
                              // Avatar Badge
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: const Color(0xFF5F0515),
                                child: Text(
                                  _currentUser!.initials,
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              // Name & Email
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _currentUser!.name,
                                      style: GoogleFonts.inter(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF0F172A),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _currentUser!.email,
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: const Color(0xFF64748B),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Status Pill Tag
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: const Color(0xFFF59E0B).withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  'Pending',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 28),

                      // ==================================================
                      // ACTION BUTTONS
                      // ==================================================
                      // 1. "Check Approval Status" Primary Button
                      SizedBox(
                        width: double.infinity,
                        height: isSmallScreen ? 48 : 52,
                        child: ElevatedButton(
                          onPressed: _isCheckingStatus
                              ? null
                              : _handleCheckApprovalStatus,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFBD851E), // Gold theme color
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isCheckingStatus
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.refresh_rounded,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Check Approval Status',
                                      style: GoogleFonts.inter(
                                        fontSize: isSmallScreen ? 15 : 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // 2. "Logout" Secondary Button
                      SizedBox(
                        width: double.infinity,
                        height: isSmallScreen ? 44 : 48,
                        child: OutlinedButton(
                          onPressed: _handleLogout,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF64748B),
                            side: const BorderSide(
                              color: Color(0xFFCBD5E1),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.logout_rounded,
                                size: 18,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Logout',
                                style: GoogleFonts.inter(
                                  fontSize: isSmallScreen ? 14 : 15,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ==================================================
                      // FOOTER HELP TEXT
                      // ==================================================
                      Text(
                        'Need help? Contact support at support@whitecoat.academy',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: const Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
