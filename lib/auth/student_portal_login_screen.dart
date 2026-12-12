import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:student_frontend/auth/widgets/custom_text_field.dart';
import 'package:student_frontend/core/errors/session_expired_exception.dart';
import 'package:student_frontend/pages/home/dashboard.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

class StudentPortalLoginScreen extends StatefulWidget {
  final AuthService? authService;

  const StudentPortalLoginScreen({super.key, this.authService});

  @override
  State<StudentPortalLoginScreen> createState() =>
      _StudentPortalLoginScreenState();
}

class _StudentPortalLoginScreenState extends State<StudentPortalLoginScreen>
    with SingleTickerProviderStateMixin {
  static const Color _navy = Color(0xFF162236);
  static const Color _gold = Color(0xFFC89422);
  static const Color _maroon = Color(0xFF800020);
  static const Color _bgColor = Color(0xFFFAF7F2);
  static const Color _cardColor = Colors.white;
  static const Color _errorColor = Color(0xFFDC2626);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  late final AuthService _authService;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  bool _isLoading = false;
  bool _isWakingServer = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    AuthService.isLoginScreenActive = true;
    final pendingNotice = AuthService.pendingAuthNotice;
    if (pendingNotice != null && pendingNotice.isNotEmpty) {
      _errorMessage = pendingNotice;
    }
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
  }

  @override
  void dispose() {
    AuthService.isLoginScreenActive = false;
    _emailController.dispose();
    _passwordController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    AuthService.clearPendingAuthNotice();
    final String email = _emailController.text.trim();
    final String password = _passwordController.text; // Do not trim password
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _isWakingServer = false;
      _errorMessage = null;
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
            'Your account application has been rejected by the administrator.');
        return;
      }
      // Navigate directly to Dashboard regardless of approval status.
      // Backend enforces access control; frontend must not block on pending.
      CustomAppBar.authNotifier.value++;
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const StudentDashboardScreen()),
      );
    } on http.ClientException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message.startsWith('Unable to')
            ? e.message
            : 'Network error. Please check your connection.';
        _isLoading = false;
        _isWakingServer = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (e is SessionExpiredException && e.isAccountRemoved) {
        setState(() {
          _errorMessage = e.message;
        });
      } else {
        final String raw =
            e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
        final bool isRejectedError = raw.toLowerCase().contains('reject') ||
            raw.toLowerCase().contains('forbidden') ||
            raw.toLowerCase().contains('denied');
        if (isRejectedError) {
          _showRejectionDialog(
              'Your account application has been rejected by the administrator.');
        } else {
          setState(() {
            _errorMessage = raw.isEmpty
                ? 'Invalid email or password. Please try again.'
                : raw;
          });
        }
      }
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isWakingServer = false;
        });
      }
    } finally {
      wakeUpTimer.cancel();
    }
  }

  void _showRejectionDialog(String message) {
    if (mounted) setState(() => _isLoading = false);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: Colors.white,
        contentPadding: const EdgeInsets.all(28),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                border: Border.all(
                    color: _errorColor.withValues(alpha: 0.4), width: 3),
              ),
              child: const Icon(Icons.gpp_bad_rounded,
                  color: _errorColor, size: 38),
            ),
            const SizedBox(height: 18),
            Text('Account Rejected',
                style: GoogleFonts.inter(
                    fontSize: 18, fontWeight: FontWeight.w800, color: _navy),
                textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Text(message,
                style: GoogleFonts.inter(
                    fontSize: 14, color: const Color(0xFF64748B), height: 1.5),
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _errorColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                child: Text('Dismiss',
                    style: GoogleFonts.inter(
                        fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bool isMobile = size.width < 600;
    return Scaffold(
      backgroundColor: _bgColor,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 20 : 24,
                vertical: 32,
              ),
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: isMobile ? double.infinity : 460),
                child: _buildCard(isMobile),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(bool isMobile) {
    return Container(
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 32,
              offset: const Offset(0, 8)),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 24 : 40,
          vertical: isMobile ? 32 : 44,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildLogo(),
              const SizedBox(height: 24),
              Text(
                'STUDENT PORTAL',
                style: GoogleFonts.inter(
                  fontSize: isMobile ? 22 : 26,
                  fontWeight: FontWeight.w900,
                  color: _navy,
                  letterSpacing: 1.8,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Container(
                width: 56,
                height: 3,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [_maroon, _gold]),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Login to access your learning dashboard.',
                style: GoogleFonts.inter(
                    fontSize: 14, color: const Color(0xFF64748B), height: 1.5),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              CustomTextField(
                label: 'Email / Username',
                controller: _emailController,
                hintText: 'Enter your email or username',
                prefixIcon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                isSmallScreen: isMobile,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Please enter your email or username';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 18),
              CustomTextField(
                label: 'Password',
                controller: _passwordController,
                hintText: 'Enter your password',
                prefixIcon: Icons.lock_outline_rounded,
                isPassword: true,
                obscureText: _obscurePassword,
                isSmallScreen: isMobile,
                trailingIcon: _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                onTrailingTap: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                validator: (v) {
                  if (v == null || v.isEmpty) {
                    return 'Please enter your password';
                  }
                  if (v.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _isLoading
                      ? null
                      : () =>
                          Navigator.of(context).pushNamed('/forgot-password'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Forgot Password?',
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _maroon),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_errorMessage != null) ...[
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        Border.all(color: _errorColor.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          color: _errorColor, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              color: _errorColor,
                              fontWeight: FontWeight.w500,
                              height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _maroon,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _maroon.withValues(alpha: 0.55),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: _isLoading
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2.5),
                            ),
                            if (_isWakingServer) ...[
                              const SizedBox(width: 10),
                              Text('Waking up the server…',
                                  style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'LOGIN',
                              style: GoogleFonts.inter(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded, size: 18),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F0E8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE8DDD0)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        size: 15, color: Color(0xFF9E8C7A)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'New student? Register through the landing page first.',
                        style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF6B5744),
                            height: 1.4),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return SizedBox(
      width: 88,
      height: 88,
      child: Image.asset(
        'assets/images/wca_logo.png',
        width: 88,
        height: 88,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Center(
          child: Text(
            'WCA',
            style: GoogleFonts.inter(
                color: _gold,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5),
          ),
        ),
      ),
    );
  }
}
