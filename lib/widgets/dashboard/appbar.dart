import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/auth/sign_up_screen.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/courses_screen.dart';
import 'package:student_frontend/pages/faculty/faculty.dart';
import 'package:student_frontend/pages/mock_test/mock_test.dart';
import 'package:student_frontend/responsive/extensions.dart';
import 'package:student_frontend/services/auth_service.dart';

class CustomAppBar extends StatefulWidget implements PreferredSizeWidget {
  const CustomAppBar({super.key});

  /// Global notifier to trigger AppBar refresh across the application when auth changes
  static final ValueNotifier<int> authNotifier = ValueNotifier<int>(0);

  static const Color primaryBlue = AppColors.primary;
  static const Color textDarkGrey = AppColors.textSecondary;

  @override
  State<CustomAppBar> createState() => _CustomAppBarState();

  @override
  Size get preferredSize => const Size.fromHeight(80);
}

class _CustomAppBarState extends State<CustomAppBar> {
  final AuthService _authService = AuthService();
  UserModel? _currentUser;
  bool _isLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _loadAuthState();
    CustomAppBar.authNotifier.addListener(_loadAuthState);
  }

  @override
  void dispose() {
    CustomAppBar.authNotifier.removeListener(_loadAuthState);
    super.dispose();
  }

  Future<void> _loadAuthState() async {
    final bool loggedIn = await _authService.isLoggedIn();
    UserModel? user;
    if (loggedIn) {
      user = await _authService.getCurrentUser();
    }
    if (mounted) {
      setState(() {
        _isLoggedIn = loggedIn;
        _currentUser = user;
      });
    }
  }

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
        //_buildSearchIcon(context),
        const SizedBox(width: 8),
        if (_isLoggedIn && _currentUser != null)
          _buildUserAvatarOnly(context, _currentUser!)
        else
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
          const _NavMenuItem(title: "Courses", page: CoursesScreen()),
          const _NavMenuItem(title: "Faculty", page: FacultyScreen()),
        ],
      ),
      actions: [
        _buildSearchIcon(context),
        const SizedBox(width: 10),
        if (_isLoggedIn && _currentUser != null)
          _buildUserProfileCard(context, _currentUser!, isCompact: true)
        else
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
                    SizedBox(width: 8),
                    _NavMenuItem(title: "Courses", page: CoursesScreen()),
                    SizedBox(width: 8),
                    _NavMenuItem(title: "Faculty", page: FacultyScreen()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
       // _buildSearchIcon(context),
        const SizedBox(width: 14),
        if (_isLoggedIn && _currentUser != null) ...[
          _buildUserProfileCard(context, _currentUser!),
        ] else ...[
          _buildSignInButton(context),
          const SizedBox(width: 14),
          _buildStartLearningButton(context),
        ],
        const SizedBox(width: 30),
      ],
    );
  }

  // Widget: Clean Logged-in User Profile Card
  Widget _buildUserProfileCard(
    BuildContext context,
    UserModel user, {
    bool isCompact = false,
  }) {
    return PopupMenuButton<String>(
      tooltip: 'Student Account',
      offset: const Offset(0, 50),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      onSelected: (value) async {
        if (value == 'logout') {
          await _authService.logout(context);
          CustomAppBar.authNotifier.value++;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                user.name,
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                user.email.isNotEmpty ? user.email : user.displaySubtitle,
                style: GoogleFonts.inter(
                  color: AppColors.textSecondary,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'logout',
          child: Row(
            children: [
              const Icon(Icons.logout_rounded, size: 18, color: Colors.red),
              const SizedBox(width: 10),
              Text(
                'Logout',
                style: GoogleFonts.inter(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                  fontSize: 17,
                ),
              ),
            ],
          ),
        ),
      ],
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 8 : 12,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Circular avatar badge with student initials and warm amber/orange gradient
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFFF59E0B), // Amber 500
                      Color(0xFFD97706), // Amber 600
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  user.initials,
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Student Name & Subtitle column
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    user.name,
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    user.displaySubtitle,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Widget: Mobile compact Avatar button
  Widget _buildUserAvatarOnly(BuildContext context, UserModel user) {
    return PopupMenuButton<String>(
      tooltip: 'Student Account',
      offset: const Offset(0, 44),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      onSelected: (value) async {
        if (value == 'logout') {
          await _authService.logout(context);
          CustomAppBar.authNotifier.value++;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                user.name,
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                user.displaySubtitle,
                style: GoogleFonts.inter(
                  color: AppColors.textSecondary,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'logout',
          child: Row(
            children: [
              const Icon(Icons.logout_rounded, size: 18, color: Colors.red),
              const SizedBox(width: 10),
              Text(
                'Logout',
                style: GoogleFonts.inter(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                  fontSize: 17,
                ),
              ),
            ],
          ),
        ),
      ],
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                Color(0xFFF59E0B),
                Color(0xFFD97706),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            user.initials,
            style: GoogleFonts.inter(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
        ),
      ),
    );
  }

  // Widget: Logo Section
  Widget _buildLogoSection({bool isMobile = false}) {
    final double containerSize = isMobile ? 48.0 : 56.0;
    final double imageSize = isMobile ? 44.0 : 52.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: containerSize,
          height: containerSize,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: SizedBox(
              width: imageSize,
              height: imageSize,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/WCA_LOGO.jpg',
                  fit: BoxFit.contain,
                  alignment: Alignment.center,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    Icons.school_rounded,
                    color: AppColors.primary,
                    size: isMobile ? 32 : 38,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "White Coat",
              style: GoogleFonts.inter(
                color: AppColors.textPrimary,
                fontSize: isMobile ? 21 : 26,
                fontWeight: FontWeight.bold,
                height: 1.1,
              ),
            ),
            Text(
              "ACADEMY",
              style: GoogleFonts.inter(
                color: AppColors.primary,
                fontSize: isMobile ? 12 : 14,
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
            fontSize: 19,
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
                fontSize: isCompact ? 17 : 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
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
              fontSize: 19,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
