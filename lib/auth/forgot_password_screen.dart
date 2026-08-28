import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/auth/widgets/custom_text_field.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:http/http.dart' as http;

/// Forgot Password Screen widget (can be used as full-screen page or opened as a modal dialog).
class ForgotPasswordScreen extends StatelessWidget {
  final String? initialEmail;

  const ForgotPasswordScreen({
    super.key,
    this.initialEmail,
  });

  /// Displays the Forgot Password Modal Dialog with a darkened backdrop.
  static Future<void> show(BuildContext context, {String? initialEmail}) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      barrierDismissible: true,
      builder: (_) => ForgotPasswordDialog(initialEmail: initialEmail),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A).withValues(alpha: 0.5),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            child: ForgotPasswordModalCard(initialEmail: initialEmail),
          ),
        ),
      ),
    );
  }
}

/// Dialog wrapper for the Forgot Password Modal Card.
class ForgotPasswordDialog extends StatelessWidget {
  final String? initialEmail;

  const ForgotPasswordDialog({
    super.key,
    this.initialEmail,
  });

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
        child: ForgotPasswordModalCard(initialEmail: initialEmail),
      ),
    );
  }
}

/// Modal Card containing the direct Password Reset form.
class ForgotPasswordModalCard extends StatefulWidget {
  final String? initialEmail;

  const ForgotPasswordModalCard({
    super.key,
    this.initialEmail,
  });

  @override
  State<ForgotPasswordModalCard> createState() =>
      _ForgotPasswordModalCardState();
}

class _ForgotPasswordModalCardState extends State<ForgotPasswordModalCard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  final AuthService _authService = AuthService();

  bool _isLoading = false;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail != null && widget.initialEmail!.trim().isNotEmpty) {
      _emailController.text = widget.initialEmail!.trim();
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // ============================================================
  // DIRECT PASSWORD RESET SUBMIT HANDLER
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

      // Return to sign in modal
      _navigateToSignIn();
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
  // NAVIGATION HELPERS
  // ============================================================

  void _navigateToSignIn() {
    Navigator.of(context).maybePop();
    LoginScreen.show(context);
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
                // Header Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: isSmallScreen ? 40 : 46,
                      height: isSmallScreen ? 40 : 46,
                      decoration: const BoxDecoration(
                        color: Color(0xFF5F0515),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.lock_reset_rounded,
                        color: Colors.white,
                        size: isSmallScreen ? 22 : 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reset Password',
                            style: GoogleFonts.inter(
                              fontSize: isSmallScreen ? 22 : 24,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Enter your email and create a new password.',
                            style: GoogleFonts.inter(
                              fontSize: isSmallScreen ? 15 : 16,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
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

                SizedBox(height: isSmallScreen ? 20 : 24),

                // 1. Email ID Field
                CustomTextField(
                  label: 'Email ID',
                  controller: _emailController,
                  hintText: 'Enter your registered email',
                  prefixIcon: Icons.mail_outline,
                  keyboardType: TextInputType.emailAddress,
                  isSmallScreen: isSmallScreen,
                  borderRadius: 8.0,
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

                SizedBox(height: isSmallScreen ? 20 : 24),

                // 4. Action Button (Reset Password)
                SizedBox(
                  height: isSmallScreen ? 46 : 50,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleResetPassword,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFBD851E),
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

                SizedBox(height: isSmallScreen ? 16 : 20),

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
                            color: const Color(0xFFBD851E),
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                          ),
                          recognizer: TapGestureRecognizer()
                            ..onTap = _navigateToSignIn,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
