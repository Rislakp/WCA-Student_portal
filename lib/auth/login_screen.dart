import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/auth/pending_approval_screen.dart';
import 'package:student_frontend/auth/widgets/custom_text_field.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';
import 'package:http/http.dart' as http;

/// Login Screen UI in Flutter that strictly follows the design system
/// and visual language of the existing Sign-up modal.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  /// Displays the Login Modal Dialog with a darkened, semi-transparent backdrop.
  static Future<void> show(BuildContext context) {
    // Capture the root navigator before entering the dialog, so post-login
    // navigation goes through the MaterialApp navigator (inside MultiProvider).
    final NavigatorState rootNav = Navigator.of(context, rootNavigator: true);
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      barrierDismissible: true,
      builder: (dialogContext) => LoginDialog(rootNav: rootNav),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A).withValues(alpha: 0.5),
      body: const SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            child: LoginModalCard(),
          ),
        ),
      ),
    );
  }
}

/// Dialog wrapper for the Login Modal Card.
class LoginDialog extends StatelessWidget {
  /// The root navigator captured before the dialog was shown.
  /// Used to navigate post-login through MaterialApp's navigator,
  /// which is inside MultiProvider (so all providers are available).
  final NavigatorState rootNav;

  const LoginDialog({super.key, required this.rootNav});

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final isMobile = mediaQuery.size.width < 600;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 24,
        vertical: isMobile ? 16 : 24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: mediaQuery.size.height * 0.92,
        ),
        child: LoginModalCard(rootNav: rootNav),
      ),
    );
  }
}

/// Modal Card containing the Login UI form and in-place Password Reset section.
class LoginModalCard extends StatefulWidget {
  /// The root navigator captured before the dialog was shown.
  /// Pass this down so post-login navigation goes through the
  /// MaterialApp navigator (inside MultiProvider).
  final NavigatorState? rootNav;

  const LoginModalCard({super.key, this.rootNav});

  @override
  State<LoginModalCard> createState() => _LoginModalCardState();
}

class _LoginModalCardState extends State<LoginModalCard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  final AuthService _authService = AuthService();

  bool _isResetPasswordMode = false;
  bool _isLoading = false;
  bool _isWakingServer = false;
  bool _obscurePassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // ============================================================
  // LOGIN SUBMIT HANDLER
  // ============================================================

  Future<void> _handleSignIn() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final String email = _emailController.text.trim();
    final String password = _passwordController.text; // Do not trim password

    if (email.isEmpty || password.isEmpty) {
      _showSnackBar(
        message: 'Please enter both email and password.',
        isError: true,
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _isWakingServer = false;
    });
    final Timer wakeUpTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && _isLoading) setState(() => _isWakingServer = true);
    });

    try {
      final res = await _authService.loginStudent(
        email: email,
        password: password,
      );

      if (!mounted) return;

      final String accountStatus = (res['accountStatus'] ?? res['status'] ?? '')
          .toString()
          .toLowerCase()
          .trim();
      final bool isRejected = accountStatus == 'rejected';

      if (isRejected) {
        await _authService.logout();
        if (!mounted) return;
        _showRejectionDialog(
          'Your account has been rejected by the admin. You cannot log in.',
        );
        return;
      }

      final String? token = res['token']?.toString();
      final String? loginTimestamp = res['loginTimestamp']?.toString();
      final bool isApproved = res['isApproved'] == true;

      debugPrint(
        'Student authenticated successfully. Token: $token | Timestamp: $loginTimestamp | Approved: $isApproved',
      );

      _showSnackBar(
        message: isApproved
            ? 'Sign in successful! Welcome back.'
            : 'Sign in successful. Your account is pending admin approval.',
        isError: false,
      );

      // Trigger AppBar auth state refresh
      CustomAppBar.authNotifier.value++;

      // Close modal on success and navigate.
      // Use rootNav (captured before the dialog opened) so that the new route
      // is pushed through the MaterialApp navigator, which IS inside
      // MultiProvider. This prevents the ProviderNotFoundException for
      // FacultyProvider (and all other providers) in post-login screens.
      Navigator.of(context).maybePop();
      final NavigatorState nav =
          widget.rootNav ?? Navigator.of(context, rootNavigator: true);
      nav.pushReplacement(
        MaterialPageRoute(
          builder: (_) => isApproved
              ? const StudentDashboardScreen()
              : const PendingApprovalScreen(),
        ),
      );
    } on http.ClientException catch (e) {
      if (!mounted) return;
      _showSnackBar(
        message: e.message.startsWith('Network error') ||
                e.message.startsWith('Unable to')
            ? e.message
            : 'Network error: ${e.message}',
        isError: true,
      );
    } catch (e) {
      if (!mounted) return;

      if (e is SessionExpiredException && e.isAccountRemoved) {
        _showSnackBar(message: e.message, isError: true);
      } else {
        final String errorMessage =
            e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');

        final bool isRejectedError =
            errorMessage.toLowerCase().contains('reject') ||
                errorMessage.toLowerCase().contains('403') ||
                errorMessage.toLowerCase().contains('forbidden') ||
                errorMessage.toLowerCase().contains('denied');

        if (isRejectedError) {
          _showRejectionDialog(
            'Your account has been rejected by the admin. You cannot log in.',
          );
        } else {
          _showSnackBar(
            message: errorMessage.isEmpty
                ? 'Sign in failed. Please check your credentials.'
                : errorMessage,
            isError: true,
          );
        }
      }
    } finally {
      wakeUpTimer.cancel();
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isWakingServer = false;
        });
      }
    }
  }

  void _showRejectionDialog(String message) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        backgroundColor: Colors.white,
        contentPadding: const EdgeInsets.all(24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                  width: 3,
                ),
              ),
              child: const Icon(
                Icons.gpp_bad_rounded,
                color: Color(0xFFDC2626),
                size: 36,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Account Application Rejected',
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: const Color(0xFF64748B),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'Dismiss',
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // RESET PASSWORD SUBMIT HANDLER (DIRECT - NO OTP)
  // ============================================================

  Future<void> _handleResetPassword() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final String email = _emailController.text.trim();
    final String newPassword = _newPasswordController.text;
    final String confirmPassword = _confirmPasswordController.text;

    if (newPassword != confirmPassword) {
      _showSnackBar(
        message: 'Passwords do not match. Please verify.',
        isError: true,
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
    });

    try {
      final res = await _authService.resetPassword(
        email: email,
        newPassword: newPassword,
        confirmPassword: confirmPassword,
      );

      if (!mounted) return;

      final String message = res['message']?.toString() ??
          res['msg']?.toString() ??
          'Password updated successfully! Please sign in with your new password.';

      _showSnackBar(
        message: message,
        isError: false,
      );

      // Clear reset password fields and return to Sign-in view
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      _passwordController.clear();

      setState(() {
        _isResetPasswordMode = false;
      });
    } on http.ClientException catch (e) {
      if (!mounted) return;
      _showSnackBar(
        message: e.message.startsWith('Network error') ||
                e.message.startsWith('Unable to')
            ? e.message
            : 'Network error: ${e.message}',
        isError: true,
      );
    } catch (e) {
      if (!mounted) return;

      final String errorMessage =
          e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');

      _showSnackBar(
        message: errorMessage.isEmpty
            ? 'Password reset failed. Please check your email and try again.'
            : errorMessage,
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // SWITCH VIEW MODES
  // ============================================================

  void _switchToResetPasswordMode() {
    _formKey.currentState?.reset();
    setState(() {
      _isResetPasswordMode = true;
    });
  }

  void _switchToSignInMode() {
    _formKey.currentState?.reset();
    setState(() {
      _isResetPasswordMode = false;
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    });
  }

  // ============================================================
  // SNACKBAR UTILITY
  // ============================================================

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
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        backgroundColor:
            isError ? const Color(0xFFEF4444) : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.of(context).size.width;
    final bool isSmallScreen = width < 480;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(
        maxWidth: 500,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.all(
            isSmallScreen ? 20 : 28,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ==================================================
                // HEADER SECTION (Dynamic based on mode)
                // ==================================================
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Solid dark burgundy circular icon
                    Container(
                      width: isSmallScreen ? 40 : 46,
                      height: isSmallScreen ? 40 : 46,
                      decoration: const BoxDecoration(
                        color: Color(0xFF711322),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _isResetPasswordMode
                            ? Icons.lock_reset_rounded
                            : Icons.person,
                        color: Colors.white,
                        size: isSmallScreen ? 22 : 26,
                      ),
                    ),

                    const SizedBox(width: 14),

                    // Header Titles
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isResetPasswordMode ? 'Reset Password' : 'Sign in',
                            style: GoogleFonts.inter(
                              fontSize: isSmallScreen ? 22 : 24,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF17222F),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _isResetPasswordMode
                                ? 'Enter your email and create a new password.'
                                : 'Welcome back to your account.',
                            style: GoogleFonts.inter(
                              fontSize: isSmallScreen ? 15 : 16,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Top-right circular close "X" icon
                    GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF1F5F9),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),

                SizedBox(
                  height: isSmallScreen ? 20 : 24,
                ),

                // ==================================================
                // FORM INPUT FIELDS (Dynamic based on mode)
                // ==================================================
                if (!_isResetPasswordMode)
                  _buildSignInFields(isSmallScreen)
                else
                  _buildResetPasswordFields(isSmallScreen),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // SIGN IN VIEW FIELDS & ACTIONS
  // ============================================================

  Widget _buildSignInFields(bool isSmallScreen) {
    return Column(
      key: const ValueKey('sign_in_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Email ID Field
        CustomTextField(
          label: 'Email / Username',
          controller: _emailController,
          hintText: 'Enter your email or username',
          prefixIcon: Icons.mail_outline,
          keyboardType: TextInputType.emailAddress,
          isSmallScreen: isSmallScreen,
          borderRadius: 8.0,
          labelColor: const Color(0xFF17222F),
          textColor: const Color(0xFF17222F),
          focusedBorderColor: const Color(0xFF711322),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter your email or username';
            }
            return null;
          },
        ),

        const SizedBox(height: 16),

        // 2. Password Field
        CustomTextField(
          label: 'Password',
          controller: _passwordController,
          hintText: 'Enter your password',
          prefixIcon: Icons.lock_outline,
          keyboardType: TextInputType.visiblePassword,
          isPassword: true,
          obscureText: _obscurePassword,
          trailingIcon: _obscurePassword
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          onTrailingTap: () {
            setState(() {
              _obscurePassword = !_obscurePassword;
            });
          },
          isSmallScreen: isSmallScreen,
          borderRadius: 8.0,
          labelColor: const Color(0xFF17222F),
          textColor: const Color(0xFF17222F),
          focusedBorderColor: const Color(0xFF711322),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter your password';
            }
            return null;
          },
        ),

        const SizedBox(height: 8),

        // 3. Forgot Password Link
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _switchToResetPasswordMode,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Forgot Password?',
              style: GoogleFonts.inter(
                fontSize: isSmallScreen ? 14 : 15,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF711322),
              ),
            ),
          ),
        ),

        SizedBox(
          height: isSmallScreen ? 20 : 24,
        ),

        // 4. Action Button (Sign In)
        SizedBox(
          height: isSmallScreen ? 46 : 50,
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleSignIn,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF711322),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _isLoading
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      ),
                      if (_isWakingServer) ...[
                        const SizedBox(width: 10),
                        Text('Waking up the server…',
                            style: GoogleFonts.inter(
                                fontSize: isSmallScreen ? 13 : 14,
                                fontWeight: FontWeight.w600)),
                      ],
                    ],
                  )
                : Text(
                    'Sign In',
                    style: GoogleFonts.inter(
                      fontSize: isSmallScreen ? 17 : 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // RESET PASSWORD VIEW FIELDS & ACTIONS (DIRECT)
  // ============================================================

  Widget _buildResetPasswordFields(bool isSmallScreen) {
    return Column(
      key: const ValueKey('reset_password_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Email ID Field
        CustomTextField(
          label: 'Email ID',
          controller: _emailController,
          hintText: 'Enter your registered email',
          prefixIcon: Icons.mail_outline,
          keyboardType: TextInputType.emailAddress,
          isSmallScreen: isSmallScreen,
          borderRadius: 8.0,
          labelColor: const Color(0xFF17222F),
          textColor: const Color(0xFF17222F),
          focusedBorderColor: const Color(0xFF711322),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter your email';
            }
            final emailRegex = RegExp(
              r'^[\w\.-]+@([\w-]+\.)+[\w-]{2,4}$',
            );
            if (!emailRegex.hasMatch(value.trim())) {
              return 'Please enter a valid email address';
            }
            return null;
          },
        ),

        const SizedBox(height: 16),

        // 2. New Password Field
        CustomTextField(
          label: 'New Password',
          controller: _newPasswordController,
          hintText: 'Enter new password',
          prefixIcon: Icons.lock_outline,
          keyboardType: TextInputType.visiblePassword,
          isPassword: true,
          obscureText: _obscureNewPassword,
          trailingIcon: _obscureNewPassword
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          onTrailingTap: () {
            setState(() {
              _obscureNewPassword = !_obscureNewPassword;
            });
          },
          isSmallScreen: isSmallScreen,
          borderRadius: 8.0,
          labelColor: const Color(0xFF17222F),
          textColor: const Color(0xFF17222F),
          focusedBorderColor: const Color(0xFF711322),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter a new password';
            }
            if (value.length < 6) {
              return 'Password must be at least 6 characters';
            }
            return null;
          },
        ),

        const SizedBox(height: 16),

        // 3. Confirm New Password Field
        CustomTextField(
          label: 'Confirm New Password',
          controller: _confirmPasswordController,
          hintText: 'Re-enter new password',
          prefixIcon: Icons.lock_outline,
          keyboardType: TextInputType.visiblePassword,
          isPassword: true,
          obscureText: _obscureConfirmPassword,
          trailingIcon: _obscureConfirmPassword
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          onTrailingTap: () {
            setState(() {
              _obscureConfirmPassword = !_obscureConfirmPassword;
            });
          },
          isSmallScreen: isSmallScreen,
          borderRadius: 8.0,
          labelColor: const Color(0xFF17222F),
          textColor: const Color(0xFF17222F),
          focusedBorderColor: const Color(0xFF711322),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please confirm your new password';
            }
            if (value != _newPasswordController.text) {
              return 'Passwords do not match';
            }
            return null;
          },
        ),

        SizedBox(
          height: isSmallScreen ? 20 : 24,
        ),

        // 4. Action Button (Reset Password)
        SizedBox(
          height: isSmallScreen ? 46 : 50,
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleResetPassword,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF711322),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _isLoading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Colors.white,
                      ),
                    ),
                  )
                : Text(
                    'Reset Password',
                    style: GoogleFonts.inter(
                      fontSize: isSmallScreen ? 17 : 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),

        SizedBox(
          height: isSmallScreen ? 16 : 20,
        ),

        // 5. Footer (Remember your password? Sign in)
        Center(
          child: RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: GoogleFonts.inter(
                fontSize: isSmallScreen ? 14 : 15,
                color: const Color(0xFF64748B),
                height: 1.4,
              ),
              children: [
                const TextSpan(
                  text: 'Remember your password? ',
                ),
                TextSpan(
                  text: 'Sign in',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF711322),
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = _switchToSignInMode,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
