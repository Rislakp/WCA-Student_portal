import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/auth/sign_up_screen.dart';
import 'package:student_frontend/pages/blog/blog_screen.dart';
import 'package:student_frontend/pages/courses/courses_screen.dart';
import 'package:student_frontend/pages/faculty/faculty.dart';
import 'package:student_frontend/pages/mock_test/mock_test.dart';
import 'package:student_frontend/pages/pricing/pricing_screen.dart';
import 'package:student_frontend/pages/stories/sucess_stories.dart';
import 'package:student_frontend/widgets/dashboard/categories/screens/aiapget_screen.dart';
import 'package:student_frontend/widgets/dashboard/categories/screens/exit_exam_screen.dart';
import 'package:student_frontend/widgets/dashboard/categories/screens/mcq_test_series_screen.dart';
import 'package:student_frontend/widgets/dashboard/categories/screens/neet_pg_screen.dart';
import 'package:student_frontend/widgets/dashboard/categories/screens/ntet_screen.dart';
import 'package:student_frontend/widgets/dashboard/categories/screens/upsc_psc_screen.dart';

class AppFooter extends StatefulWidget {
  const AppFooter({super.key});

  @override
  State<AppFooter> createState() => _AppFooterState();
}

class _AppFooterState extends State<AppFooter> {
  final TextEditingController _newsletterController = TextEditingController();
  bool _isSubscribed = false;

  @override
  void dispose() {
    _newsletterController.dispose();
    super.dispose();
  }

  Future<void> _launchExternalUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Opening $url...'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _handleSubscribe() {
    final email = _newsletterController.text.trim();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please enter a valid email address.'),
          backgroundColor: const Color(0xFF5F0515),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    setState(() {
      _isSubscribed = true;
    });
    _newsletterController.clear();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Thank you for subscribing to White Coat Academy updates!',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFBD851E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _showInfoDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: GoogleFonts.inter(
            fontWeight: FontWeight.bold,
            color: const Color(0xFF5F0515),
            fontSize: 24,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            content,
            style: GoogleFonts.inter(
              fontSize: 18,
              color: const Color(0xFF334155),
              height: 1.6,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Close',
              style: GoogleFonts.inter(
                color: const Color(0xFFBD851E),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final bool isMobile = width < 640;
        final bool isTablet = width >= 640 && width < 1080;

        return Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Color(0xFF140306), // Deep rich wine-dark background
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF220409), // Soft wine top gradient
                Color(0xFF120205), // Deep dark base
              ],
            ),
            border: Border(
              top: BorderSide(
                color: Color(0xFF3D0C14),
                width: 1.5,
              ),
            ),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 20 : (isTablet ? 36 : 48),
                  vertical: isMobile ? 40 : 64,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // =========================================================
                    // 1. TOP NEWSLETTER / CTA BANNER
                    // =========================================================
                    _buildNewsletterCard(isMobile, isTablet),
                    SizedBox(height: isMobile ? 40 : 60),

                    // =========================================================
                    // 2. MAIN FOOTER CONTENT COLUMNS
                    // =========================================================
                    _buildFooterColumns(isMobile, isTablet),
                    SizedBox(height: isMobile ? 40 : 56),

                    // =========================================================
                    // 3. DIVIDER
                    // =========================================================
                    const Divider(
                      color: Color(0xFF330911),
                      height: 1,
                      thickness: 1,
                    ),
                    const SizedBox(height: 28),

                    // =========================================================
                    // 4. BOTTOM BAR: COPYRIGHT, STATUS & SOCIAL ICONS
                    // =========================================================
                    _buildBottomBar(isMobile),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Widget: Newsletter Card
  // ---------------------------------------------------------------------------
  Widget _buildNewsletterCard(bool isMobile, bool isTablet) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 20 : 36,
        vertical: isMobile ? 24 : 32,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF2C070E),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF5F0515), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFBD851E).withValues(alpha: 0.08),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildNewsletterText(),
                const SizedBox(height: 20),
                _buildNewsletterInput(isFullWidth: true),
              ],
            )
          : Row(
              children: [
                Expanded(flex: 6, child: _buildNewsletterText()),
                const SizedBox(width: 32),
                Expanded(flex: 5, child: _buildNewsletterInput(isFullWidth: false)),
              ],
            ),
    );
  }

  Widget _buildNewsletterText() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.mark_email_read_rounded,
              color: Color(0xFFBD851E),
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              "WEEKLY MEDICAL DIGEST",
              style: GoogleFonts.outfit(
                color: const Color(0xFFBD851E),
                fontSize: 15,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          "Stay Ahead in Your Medical Preparation",
          style: GoogleFonts.outfit(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          "Receive high-yield MCQs, exam notifications and free lecture previews directly in your inbox.",
          style: GoogleFonts.inter(
            fontSize: 17,
            color: const Color(0xFFCBD5E1),
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildNewsletterInput({required bool isFullWidth}) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFF190307),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF4A0A14)),
            ),
            child: TextField(
              controller: _newsletterController,
              keyboardType: TextInputType.emailAddress,
              style: GoogleFonts.inter(color: Colors.white, fontSize: 17),
              decoration: InputDecoration(
                hintText: "Enter your email address",
                hintStyle: GoogleFonts.inter(
                  color: const Color(0xFF64748B),
                  fontSize: 17,
                ),
                prefixIcon: const Icon(
                  Icons.email_outlined,
                  color: Color(0xFF94A3B8),
                  size: 18,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
              ),
              onSubmitted: (_) => _handleSubscribe(),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _handleSubscribe,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBD851E),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              _isSubscribed ? "Subscribed!" : "Subscribe",
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Widget: Main Footer Columns
  // ---------------------------------------------------------------------------
  Widget _buildFooterColumns(bool isMobile, bool isTablet) {
    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildBrandColumn(),
          const SizedBox(height: 36),
          _buildColumnTitle("TARGET COURSES"),
          const SizedBox(height: 14),
          _buildCourseLinks(),
          const SizedBox(height: 32),
          _buildColumnTitle("STUDENT PLATFORM"),
          const SizedBox(height: 14),
          _buildPlatformLinks(),
          const SizedBox(height: 32),
          _buildColumnTitle("COMPANY & ACADEMY"),
          const SizedBox(height: 14),
          _buildCompanyLinks(),
          const SizedBox(height: 32),
          _buildColumnTitle("LEGAL & SUPPORT"),
          const SizedBox(height: 14),
          _buildLegalLinks(),
        ],
      );
    }

    if (isTablet) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildBrandColumn(),
          const SizedBox(height: 40),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildColumnTitle("TARGET COURSES"),
                    const SizedBox(height: 16),
                    _buildCourseLinks(),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildColumnTitle("STUDENT PLATFORM"),
                    const SizedBox(height: 16),
                    _buildPlatformLinks(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 36),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildColumnTitle("COMPANY & ACADEMY"),
                    const SizedBox(height: 16),
                    _buildCompanyLinks(),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildColumnTitle("LEGAL & SUPPORT"),
                    const SizedBox(height: 16),
                    _buildLegalLinks(),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Desktop Layout (5 Columns)
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 4, child: _buildBrandColumn()),
        const SizedBox(width: 36),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildColumnTitle("TARGET COURSES"),
              const SizedBox(height: 18),
              _buildCourseLinks(),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildColumnTitle("STUDENT PLATFORM"),
              const SizedBox(height: 18),
              _buildPlatformLinks(),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildColumnTitle("COMPANY & ACADEMY"),
              const SizedBox(height: 18),
              _buildCompanyLinks(),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildColumnTitle("LEGAL & SUPPORT"),
              const SizedBox(height: 18),
              _buildLegalLinks(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBrandColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: SizedBox(
                  width: 50,
                  height: 50,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/images/WCA_LOGO.jpg',
                      fit: BoxFit.contain,
                      alignment: Alignment.center,
                      errorBuilder: (context, error, stackTrace) => Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFBD851E),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "White Coat",
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Text(
                  "ACADEMY",
                  style: GoogleFonts.inter(
                    color: const Color(0xFFBD851E),
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.0,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          "India's modern homeopathy learning platform. Master AIAPGET, PG, NTET, Exit Exam, UPSC & PSC with the country's top faculty.",
          style: GoogleFonts.inter(
            fontSize: 17,
            color: const Color(0xFF94A3B8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 20),
        _buildContactRow(Icons.location_on_outlined, "Kerala, India"),
        const SizedBox(height: 8),
        _buildContactRow(Icons.email_outlined, "Whitecoatacademy8@gmail.com"),
        const SizedBox(height: 8),
        _buildContactRow(Icons.phone_in_talk_outlined, "+91 7012178283"),
      ],
    );
  }

  Widget _buildContactRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFFBD851E)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.inter(
              fontSize: 16,
              color: const Color(0xFFCBD5E1),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColumnTitle(String title) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: const Color(0xFFBD851E),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }

  Widget _buildCourseLinks() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FooterLink(
          label: "AIAPGET (Homeopathy)",
          onTap: () => _navigate(const AIAPGETScreen()),
        ),
        _FooterLink(
          label: "NEET PG Foundation",
          onTap: () => _navigate(const NeetPGScreen()),
        ),
        _FooterLink(
          label: "NTET Teacher Eligibility",
          onTap: () => _navigate(const NTETScreen()),
        ),
        _FooterLink(
          label: "NExT / Exit Exam",
          onTap: () => _navigate(const ExitExamScreen()),
        ),
        _FooterLink(
          label: "UPSC & State PSC (MO)",
          onTap: () => _navigate(const UPSCPSCScreen()),
        ),
        _FooterLink(
          label: "Grand Mock Series",
          onTap: () => _navigate(const MCQTestSeriesScreen()),
        ),
        _FooterLink(
          label: "Explore All Courses →",
          isHighlighted: true,
          onTap: () => _navigate(const CoursesScreen()),
        ),
      ],
    );
  }

  Widget _buildPlatformLinks() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FooterLink(
          label: "Live Interactive Classes",
          onTap: () => _navigate(const CoursesScreen()),
        ),
        _FooterLink(
          label: "Grand Mock Test Center",
          onTap: () => _navigate(const MockTest()),
        ),
        _FooterLink(
          label: "Free Demo Lectures",
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Free Demo Lectures are available in the top hero demo player!'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
        ),
        _FooterLink(
          label: "Course Pricing & Plans",
          onTap: () => _navigate(const PricingScreen()),
        ),
        _FooterLink(
          label: "Student Results & Analytics",
          onTap: () => _navigate(const MockTest()),
        ),
        _FooterLink(
          label: "Student Portal Login",
          onTap: () => LoginScreen.show(context),
        ),
        _FooterLink(
          label: "Create New Account",
          isHighlighted: true,
          onTap: () => SignupScreen.show(context),
        ),
      ],
    );
  }

  Widget _buildCompanyLinks() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FooterLink(
          label: "About White Coat Academy",
          onTap: () => _showInfoDialog(
            "About White Coat Academy",
            "White Coat Academy is India's dedicated medical entrance and clinical learning ecosystem. Led by national top-rankers and distinguished professors, our mission is to make quality clinical education and entrance prep accessible to every medical student across India.",
          ),
        ),
        _FooterLink(
          label: "Expert Medical Faculty",
          onTap: () => _navigate(const FacultyScreen()),
        ),
        _FooterLink(
          label: "Student Success Stories & AIRs",
          onTap: () => _navigate(const SucessStories()),
        ),
        _FooterLink(
          label: "Clinical Blog & Study Notes",
          onTap: () => _navigate(const BlogScreen()),
        ),
        _FooterLink(
          label: "Careers & Educator Openings",
          onTap: () => _showInfoDialog(
            "Educator & Team Openings",
            "We are always looking for passionate subject-matter experts, AIR rankers, and curriculum specialists. Email your CV to careers@whitecoatacademy.in",
          ),
        ),
        _FooterLink(
          label: "Contact Student Support",
          onTap: () => _showInfoDialog(
            "Contact Support",
            "Helpline: +91 98765 43210 (Mon-Sat, 9 AM - 8 PM)\nEmail: whitecoatacademy8@gmail.com\nWhatsApp: +91 98765 43210",
          ),
        ),
      ],
    );
  }

  Widget _buildLegalLinks() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FooterLink(
          label: "Privacy Policy",
          onTap: () => _showInfoDialog(
            "Privacy Policy",
            "Your privacy is critically important to us. White Coat Academy does not sell, rent, or trade your personal data with third parties. All personal login details, exam attempts, and payment transactions are secured with 256-bit encryption.",
          ),
        ),
        _FooterLink(
          label: "Terms of Service",
          onTap: () => _showInfoDialog(
            "Terms of Service",
            "By enrolling in White Coat Academy courses or attempting mock examinations, you agree to our standard academic code of conduct. All videos, test questions, and study materials are the copyrighted property of White Coat Academy.",
          ),
        ),
        _FooterLink(
          label: "Refund & Cancellation Policy",
          onTap: () => _showInfoDialog(
            "Refund Policy",
            "We provide a 7-day satisfaction guarantee on select flagship courses. If you are not satisfied with course quality, you may request a refund within 7 days of purchase by writing to billing@whitecoatacademy.in.",
          ),
        ),
        _FooterLink(
          label: "Academic Honor Code",
          onTap: () => _showInfoDialog(
            "Academic Honor Code",
            "Students are expected to maintain strict integrity during timed mock test simulations and not engage in multi-device account sharing or screen recording.",
          ),
        ),
        _FooterLink(
          label: "FAQ & Help Center",
          onTap: () => _showInfoDialog(
            "Help Center",
            "Find quick answers about test series validity, video playback resolutions, lecture notes download, and subscription renewals.",
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Widget: Bottom Bar (Copyright, Social Icons)
  // ---------------------------------------------------------------------------
  Widget _buildBottomBar(bool isMobile) {
    if (isMobile) {
      return Column(
        children: [
          // Social Media Icons
          _buildSocialMediaRow(),
          const SizedBox(height: 20),

          // Copyright
          Text(
            "© 2026 White Coat Academy. All rights reserved.",
            style: GoogleFonts.inter(
              fontSize: 16,
              color: const Color(0xFF64748B),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            "Crafted with precision for medical & homeopathy aspirants.",
            style: GoogleFonts.inter(
              fontSize: 15,
              color: const Color(0xFF475569),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "© 2026 White Coat Academy. All rights reserved.",
              style: GoogleFonts.inter(
                fontSize: 17,
                color: const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Crafted with precision for medical & homeopathy aspirants.",
              style: GoogleFonts.inter(
                fontSize: 16,
                color: const Color(0xFF475569),
              ),
            ),
          ],
        ),
        _buildSocialMediaRow(),
      ],
    );
  }

  Widget _buildSocialMediaRow() {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        _SocialIconButton(
          icon: Icons.chat_rounded,
          tooltip: "WhatsApp Community",
          hoverColor: const Color(0xFF25D366),
          onTap: () => _launchExternalUrl("https://chat.whatsapp.com/KfPjKFomOUTCm2L8hJBTMb?s=sw&p=a&mlu=4"),
        ),
        _SocialIconButton(
          icon: Icons.camera_alt_rounded,
          tooltip: "Instagram",
          hoverColor: const Color(0xFFE4405F),
          onTap: () => _launchExternalUrl("https://www.instagram.com/_whitecoatacademy_?igsi=NnNpbjc3bnZnOWpy"),
        ),
        
        // _SocialIconButton(
        //   icon: Icons.alternate_email_rounded,
        //   tooltip: "Twitter / X",
        //   hoverColor: const Color(0xFF1DA1F2),
        //   onTap: () => _launchExternalUrl("https://twitter.com/whitecoatacad"),
        // ),
        // _SocialIconButton(
        //   icon: Icons.business_center_rounded,
        //   tooltip: "LinkedIn",
        //   hoverColor: const Color(0xFF0A66C2),
        //   onTap: () => _launchExternalUrl("https://linkedin.com/company/whitecoatacademy"),
        // ),
      ],
    );
  }

  void _navigate(Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }
}

// -----------------------------------------------------------------------------
// Helper: Interactive Footer Link
// -----------------------------------------------------------------------------
class _FooterLink extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final bool isHighlighted;

  const _FooterLink({
    required this.label,
    required this.onTap,
    this.isHighlighted = false,
  });

  @override
  State<_FooterLink> createState() => _FooterLinkState();
}

class _FooterLinkState extends State<_FooterLink> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 150),
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: widget.isHighlighted || _isHovered
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: _isHovered
                  ? const Color(0xFFBD851E)
                  : (widget.isHighlighted
                      ? const Color(0xFFE8CF98)
                      : const Color(0xFF94A3B8)),
              height: 1.3,
            ),
            child: Text(widget.label),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Helper: Social Media Icon Button with Hover scaling & colors
// -----------------------------------------------------------------------------
class _SocialIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final Color hoverColor;
  final VoidCallback onTap;

  const _SocialIconButton({
    required this.icon,
    required this.tooltip,
    required this.hoverColor,
    required this.onTap,
  });

  @override
  State<_SocialIconButton> createState() => _SocialIconButtonState();
}

class _SocialIconButtonState extends State<_SocialIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _isHovered
                  ? widget.hoverColor.withValues(alpha: 0.18)
                  : const Color(0xFF24060B),
              shape: BoxShape.circle,
              border: Border.all(
                color: _isHovered
                    ? widget.hoverColor
                    : const Color(0xFF420B13),
                width: 1.2,
              ),
              boxShadow: [
                if (_isHovered)
                  BoxShadow(
                    color: widget.hoverColor.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
              ],
            ),
            child: Icon(
              widget.icon,
              size: 18,
              color: _isHovered ? widget.hoverColor : const Color(0xFFCBD5E1),
            ),
          ),
        ),
      ),
    );
  }
}
