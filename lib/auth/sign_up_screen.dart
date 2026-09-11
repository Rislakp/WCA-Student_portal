import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/auth/pending_approval_screen.dart';
import 'package:student_frontend/auth/widgets/custom_text_field.dart';
import 'package:student_frontend/core/constants/api_constants.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';
import 'package:http/http.dart' as http;

// IMPORTANT:
// This is SIGN UP, so use REGISTER API, not LOGIN API.
String get kStudentRegisterApiUrl => ApiConstants.register;

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      barrierDismissible: true,
      builder: (_) => const SignInDialog(),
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
            child: SignInModalCard(),
          ),
        ),
      ),
    );
  }
}

class SignInDialog extends StatelessWidget {
  const SignInDialog({super.key});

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
        child: const SignInModalCard(),
      ),
    );
  }
}

class SignInModalCard extends StatefulWidget {
  const SignInModalCard({super.key});

  @override
  State<SignInModalCard> createState() => _SignInModalCardState();
}

class _SignInModalCardState extends State<SignInModalCard> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _dobController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _customQualificationController =
      TextEditingController();

  String? _selectedQualification;
  String? _selectedPreferredCourse;
  List<String> _preferredCourseOptions = [];
  bool _isLoadingCourses = true;
  String? _courseLoadError;

  final AuthService _authService = AuthService();
  final CourseService _courseService = CourseService();
  bool _isLoading = false;

  static const List<String> _qualificationOptions = [
    'BHMS',
    'MD (Hom)',
    'PhD (Hom)',
    'DHMS',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    setState(() {
      _isLoadingCourses = true;
      _courseLoadError = null;
    });

    try {
      final courses = await _courseService.getActiveCourses();
      if (!mounted) return;
      setState(() {
        _preferredCourseOptions =
            courses.map((course) => course.title).toList();
        _isLoadingCourses = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingCourses = false;
        _courseLoadError = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _dobController.dispose();
    _passwordController.dispose();
    _customQualificationController.dispose();
    super.dispose();
  }

  // ============================================================
  // DATE PICKER
  // ============================================================

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2000, 1, 1),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFFBD851E),
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final day = picked.day.toString().padLeft(2, '0');
      final month = picked.month.toString().padLeft(2, '0');
      final year = picked.year.toString();

      setState(() {
        _dobController.text = '$day/$month/$year';
      });
    }
  }

  // ============================================================
  // SIGN UP API
  // ============================================================

  Future<void> _handleSignUp() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final String name = _nameController.text.trim();
    final String contactNumber = _phoneController.text.trim();
    final String email = _emailController.text.trim();
    final String dateOfBirth = _dobController.text.trim();
    final String password = _passwordController.text.trim();
    final String qualification = _selectedQualification ?? '';
    final String customQualification =
        _customQualificationController.text.trim();
    final String preferredCourse = _selectedPreferredCourse ?? '';

    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
    });

    try {
      await _authService.registerStudent(
        name: name,
        email: email,
        password: password,
        dateOfBirth: dateOfBirth,
        contactNumber: contactNumber,
        qualification: qualification,
        customQualification:
            qualification == 'Other' ? customQualification : null,
        preferredCourse: preferredCourse,
      );

      if (!mounted) return;

      _showSnackBar(
        'Account registered successfully! Your account is pending admin approval.',
        isError: false,
      );

      // Trigger AppBar auth state refresh
      CustomAppBar.authNotifier.value++;

      // Close dialog if open as a popup modal
      Navigator.of(context).maybePop();

      // Navigate user to Pending Approval Landing Screen
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => const PendingApprovalScreen(),
        ),
      );
    } on http.ClientException catch (e) {
      _showSnackBar(
        e.message.startsWith('Network error') ||
                e.message.startsWith('Unable to')
            ? e.message
            : 'Network error: ${e.message}',
        isError: true,
      );
    } catch (e) {
      debugPrint('SIGN UP ERROR: $e');

      final String errorMessage =
          e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');

      _showSnackBar(
        errorMessage,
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
  // SNACKBAR
  // ============================================================

  void _showSnackBar(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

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

  // ============================================================
  // DROPDOWN BUILDER HELPER
  // ============================================================

  Widget _buildDropdownField({
    required String label,
    required String hintText,
    required IconData prefixIcon,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    required String? Function(String?)? validator,
    required bool isSmallScreen,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: isSmallScreen ? 14 : 15,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          value: items.contains(value) ? value : null,
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: Color(0xFF94A3B8),
          ),
          dropdownColor: Colors.white,
          style: GoogleFonts.inter(
            fontSize: isSmallScreen ? 15 : 16,
            color: const Color(0xFF0F172A),
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            hintText: hintText,
            hintStyle: GoogleFonts.inter(
              fontSize: isSmallScreen ? 14 : 15,
              color: const Color(0xFF94A3B8),
            ),
            prefixIcon: Icon(
              prefixIcon,
              color: const Color(0xFF94A3B8),
              size: isSmallScreen ? 18 : 20,
            ),
            contentPadding: EdgeInsets.symmetric(
              horizontal: isSmallScreen ? 12 : 14,
              vertical: isSmallScreen ? 12 : 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide:
                  const BorderSide(color: Color(0xFFBD851E), width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide: const BorderSide(color: Color(0xFFEF4444)),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.0),
              borderSide:
                  const BorderSide(color: Color(0xFFEF4444), width: 1.5),
            ),
          ),
          items: items.map((item) {
            return DropdownMenuItem<String>(
              value: item,
              child: Text(
                item,
                style: GoogleFonts.inter(
                  fontSize: isSmallScreen ? 14 : 15,
                  color: const Color(0xFF0F172A),
                ),
              ),
            );
          }).toList(),
          onChanged: onChanged,
          validator: validator,
        ),
      ],
    );
  }

  // ============================================================
  // UI
  // ============================================================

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
            color: Colors.black.withValues(
              alpha: 0.15,
            ),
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
                // HEADER
                // ==================================================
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
                        Icons.person,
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
                            'Sign up',
                            style: GoogleFonts.inter(
                              fontSize: isSmallScreen ? 22 : 24,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Create your student account.',
                            style: GoogleFonts.inter(
                              fontSize: isSmallScreen ? 14 : 15,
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

                SizedBox(height: isSmallScreen ? 18 : 24),

                // ==================================================
                // 1. NAME
                // ==================================================
                CustomTextFormField(
                  label: 'Name',
                  controller: _nameController,
                  hintText: 'Enter your full name',
                  prefixIcon: Icons.person_outline,
                  isSmallScreen: isSmallScreen,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your name';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 14),

                // ==================================================
                // 2. CONTACT NUMBER
                // ==================================================
                CustomTextFormField(
                  label: 'Contact Number',
                  controller: _phoneController,
                  hintText: 'Enter your contact number',
                  prefixIcon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  isSmallScreen: isSmallScreen,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your contact number';
                    }
                    if (!RegExp(r'^\d{10}$').hasMatch(value.trim())) {
                      return 'Phone number must be exactly 10 digits';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 14),

                // ==================================================
                // 3. EMAIL ID
                // ==================================================
                CustomTextFormField(
                  label: 'Email ID',
                  controller: _emailController,
                  hintText: 'student@gmail.com',
                  prefixIcon: Icons.mail_outline,
                  keyboardType: TextInputType.emailAddress,
                  isSmallScreen: isSmallScreen,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your email ID';
                    }
                    if (!value.trim().endsWith('@gmail.com')) {
                      return 'Email must end with @gmail.com';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 14),

                // ==================================================
                // 4. DATE OF BIRTH
                // ==================================================
                CustomTextFormField(
                  label: 'Date of Birth',
                  controller: _dobController,
                  hintText: 'DD / MM / YYYY',
                  prefixIcon: Icons.calendar_today_outlined,
                  trailingIcon: Icons.calendar_month,
                  readOnly: true,
                  onTap: () => _selectDate(context),
                  onTrailingTap: () => _selectDate(context),
                  isSmallScreen: isSmallScreen,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please select your date of birth';
                    }
                    try {
                      final parts = value.trim().split('/');
                      if (parts.length == 3) {
                        final day = int.parse(parts[0]);
                        final month = int.parse(parts[1]);
                        final year = int.parse(parts[2]);
                        final dob = DateTime(year, month, day);
                        final age =
                            DateTime.now().difference(dob).inDays ~/ 365;
                        if (age < 18) {
                          return 'You must be at least 18 years old';
                        }
                      }
                    } catch (_) {
                      return 'Invalid date format';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 14),

                // ==================================================
                // 5. PASSWORD
                // ==================================================
                CustomTextFormField(
                  label: 'Password',
                  controller: _passwordController,
                  hintText: 'Enter your password',
                  prefixIcon: Icons.lock_outline,
                  keyboardType: TextInputType.visiblePassword,
                  isPassword: true,
                  obscureText: true,
                  isSmallScreen: isSmallScreen,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter your password';
                    }
                    if (value.length < 6) {
                      return 'Password must be at least 6 characters';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 14),

                // ==================================================
                // 6. QUALIFICATION DROPDOWN
                // ==================================================
                _buildDropdownField(
                  label: 'Qualification',
                  hintText: 'Select qualification',
                  prefixIcon: Icons.school_outlined,
                  value: _selectedQualification,
                  items: _qualificationOptions,
                  onChanged: (val) {
                    setState(() {
                      _selectedQualification = val;
                      if (val != 'Other') {
                        _customQualificationController.clear();
                      }
                    });
                  },
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'Please select your qualification';
                    }
                    return null;
                  },
                  isSmallScreen: isSmallScreen,
                ),

                // ==================================================
                // 7. CUSTOM QUALIFICATION FIELD (WHEN 'OTHER' SELECTED)
                // ==================================================
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  child: _selectedQualification == 'Other'
                      ? Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: CustomTextFormField(
                            label: 'Specify Qualification',
                            controller: _customQualificationController,
                            hintText: 'Please specify your qualification...',
                            prefixIcon: Icons.edit_note_outlined,
                            isSmallScreen: isSmallScreen,
                            validator: (value) {
                              if (_selectedQualification == 'Other' &&
                                  (value == null || value.trim().isEmpty)) {
                                return 'Please specify your qualification';
                              }
                              return null;
                            },
                          ),
                        )
                      : const SizedBox.shrink(),
                ),

                const SizedBox(height: 14),

                // ==================================================
                // 8. PREFERRED COURSE SELECTION FIELD
                // ==================================================
                _buildDropdownField(
                  label: 'Which course do you prefer?',
                  hintText: _isLoadingCourses
                      ? 'Loading courses...'
                      : 'Select preferred course',
                  prefixIcon: Icons.auto_awesome_outlined,
                  value: _selectedPreferredCourse,
                  items: _preferredCourseOptions,
                  onChanged: (val) {
                    setState(() {
                      _selectedPreferredCourse = val;
                    });
                  },
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'Please select your preferred course';
                    }
                    return null;
                  },
                  isSmallScreen: isSmallScreen,
                ),
                if (_courseLoadError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _courseLoadError!,
                            style: const TextStyle(
                                color: Color(0xFFEF4444), fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed: _loadCourses,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),

                SizedBox(height: isSmallScreen ? 20 : 26),

                // ==================================================
                // SIGN UP BUTTON
                // ==================================================
                SizedBox(
                  height: isSmallScreen ? 46 : 50,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleSignUp,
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
                            'Sign Up',
                            style: GoogleFonts.inter(
                              fontSize: isSmallScreen ? 17 : 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),

                SizedBox(height: isSmallScreen ? 16 : 20),

                // ==================================================
                // FOOTER: TERMS & PRIVACY
                // ==================================================
                RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: GoogleFonts.inter(
                      fontSize: isSmallScreen ? 13 : 14,
                      color: const Color(0xFF64748B),
                      height: 1.45,
                    ),
                    children: [
                      const TextSpan(
                        text: 'By continuing, you agree to our ',
                      ),
                      TextSpan(
                        text: 'Terms & Conditions',
                        style: GoogleFonts.inter(
                          color: const Color(0xFFBD851E),
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        recognizer: TapGestureRecognizer()..onTap = () {},
                      ),
                      const TextSpan(
                        text: ' and ',
                      ),
                      TextSpan(
                        text: 'Privacy Policy',
                        style: GoogleFonts.inter(
                          color: const Color(0xFFBD851E),
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        recognizer: TapGestureRecognizer()..onTap = () {},
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                Center(
                  child: RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: GoogleFonts.inter(
                        fontSize: isSmallScreen ? 14 : 15,
                        color: const Color(0xFF64748B),
                      ),
                      children: [
                        const TextSpan(
                          text: 'Already have an account? ',
                        ),
                        TextSpan(
                          text: 'Sign in',
                          style: GoogleFonts.inter(
                            color: const Color(0xFFBD851E),
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                          ),
                          recognizer: TapGestureRecognizer()
                            ..onTap = () {
                              Navigator.of(context).maybePop();
                              LoginScreen.show(context);
                            },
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
