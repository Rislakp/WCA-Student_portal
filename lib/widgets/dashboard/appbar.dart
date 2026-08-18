import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/auth/sign_up_screen.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/pages/mock_test/mock_test.dart';
import 'package:student_frontend/responsive/extensions.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  const CustomAppBar({super.key});

  static const Color primaryBlue = AppColors.primary;
  static const Color textDarkGrey = AppColors.textSecondary;

  @override
  Widget build(BuildContext context) {
    if (context.isMobile) {
      return _buildMobileAppBar(context);
    } else if (context.isTablet) {
      return _buildTabletAppBar(context);
    } else {
      return _buildDesktopAppBar(context);
    }
  }

  // --- MOBILE LAYOUT (<600px) ---
  Widget _buildMobileAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 70,
      leading: Builder(
        builder: (context) => IconButton(
          icon: const Icon(Icons.menu_rounded, color: AppColors.textPrimary),
          onPressed: () {
            Scaffold.of(context).openDrawer();
          },
        ),
      ),
      titleSpacing: 0,
      title: _buildLogoSection(isMobile: true),
      actions: [
        _buildSearchIcon(context),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.login_rounded, color: AppColors.primary),
          tooltip: 'Sign In',
          onPressed: () => LoginScreen.show(context),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  // --- TABLET LAYOUT (600px - 1023px) ---
  Widget _buildTabletAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 76,
      titleSpacing: 16,
      title: Row(
        children: [
          _buildLogoSection(),
          const Spacer(),
          const _NavMenuItem(title: "Mock Tests", page: MockTest()),
        ],
      ),
      actions: [
        _buildSearchIcon(context),
        const SizedBox(width: 10),
        _buildStartLearningButton(context, isCompact: true),
        const SizedBox(width: 16),
      ],
    );
  }

  // --- DESKTOP LAYOUT (>=1024px) ---
  Widget _buildDesktopAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 80,
      titleSpacing: 30,
      title: Row(
        children: [
          // Logo Area on far left
          _buildLogoSection(),

          // Horizontally Centered Navigation Links
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    _NavMenuItem(title: "Mock Tests", page: MockTest()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        _buildSearchIcon(context),
        const SizedBox(width: 14),
        _buildSignInButton(context),
        const SizedBox(width: 14),
        _buildStartLearningButton(context),
        const SizedBox(width: 30),
      ],
    );
  }

  // Widget: Logo Section
  Widget _buildLogoSection({bool isMobile = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/images/WCA_LOGO.jpg',
          height: isMobile ? 36 : 46,
          width: isMobile ? 36 : 46,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Icon(
            Icons.school_rounded,
            color: AppColors.primary,
            size: 32,
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "White Coat",
              style: GoogleFonts.inter(
                color: AppColors.textPrimary,
                fontSize: isMobile ? 17 : 22,
                fontWeight: FontWeight.bold,
                height: 1.1,
              ),
            ),
            Text(
              "ACADEMY",
              style: GoogleFonts.inter(
                color: AppColors.primary,
                fontSize: isMobile ? 8 : 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // Widget: Search icon circular container
  Widget _buildSearchIcon(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        height: 38,
        width: 38,
        decoration: BoxDecoration(
          color: AppColors.background,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border),
        ),
        child: const Icon(
          Icons.search_rounded,
          color: AppColors.textPrimary,
          size: 19,
        ),
      ),
    );
  }

  // Widget: Sign In text button
  Widget _buildSignInButton(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: TextButton(
        onPressed: () {
          LoginScreen.show(context);
        },
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        child: Text(
          "Sign In",
          style: GoogleFonts.inter(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // Widget: Primary Medical Blue Start Learning button
  Widget _buildStartLearningButton(BuildContext context, {bool isCompact = false}) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          elevation: 0,
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 14 : 20,
            vertical: isCompact ? 12 : 16,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
        ),
        onPressed: () {
          SignupScreen.show(context);
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.school, color: Colors.white, size: 17),
            const SizedBox(width: 6),
            Text(
              "Start Learning",
              style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: isCompact ? 13 : 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(80);
}

// Custom Navigation link with Web hover scaling and color shifts
class _NavMenuItem extends StatefulWidget {
  final String title;
  final Widget page;

  const _NavMenuItem({required this.title, required this.page});

  @override
  State<_NavMenuItem> createState() => _NavMenuItemState();
}

class _NavMenuItemState extends State<_NavMenuItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScale(
        scale: _isHovered ? 1.02 : 1.0,
        duration: const Duration(milliseconds: 150),
        child: TextButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => widget.page),
            );
          },
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          child: Text(
            widget.title,
            style: GoogleFonts.inter(
              color: _isHovered ? AppColors.primary : AppColors.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
