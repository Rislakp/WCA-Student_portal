import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/auth/login_screen.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/models/auth_model.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/responsive/extensions.dart';
import 'package:student_frontend/services/auth_service.dart';
import 'package:student_frontend/widgets/dashboard/brand_title.dart';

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
      automaticallyImplyLeading: false,
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 70,
      titleSpacing: 16,
      title: _buildLogoSection(isMobile: true),
      actions: [
        _buildMobileNavMenu(context),
        const SizedBox(width: 4),
        if (_isLoggedIn && _currentUser != null)
          _buildUserAvatarOnly(context, _currentUser!)
        else
          IconButton(
            icon: const Icon(Icons.login_rounded, color: AppColors.primary),
            tooltip: 'Sign In',
            onPressed: () => LoginScreen.show(context),
          ),
        const SizedBox(width: 10),
      ],
    );
  }

  // Widget: Mobile website navigation menu
  Widget _buildMobileNavMenu(BuildContext context) {
    final currentRoute = ModalRoute.of(context)?.settings.name;

    return PopupMenuButton<String>(
      tooltip: 'Navigation Menu',
      offset: const Offset(0, 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.primaryLight.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.menu_rounded,
          color: AppColors.primary,
          size: 22,
        ),
      ),
      onSelected: (routePath) {
        if (currentRoute != routePath) {
          if (routePath == '/dashboard') {
            Navigator.pushNamedAndRemoveUntil(
                context, '/dashboard', (route) => false);
          } else {
            Navigator.pushNamed(context, routePath);
          }
        }
      },
      itemBuilder: (context) => [
        _buildNavPopupItem(
          context,
          routePath: '/dashboard',
          title: 'Dashboard',
          icon: Icons.dashboard_rounded,
          isActive: currentRoute == '/dashboard' || currentRoute == '/',
        ),
        _buildNavPopupItem(
          context,
          routePath: '/dashboard/mocktest',
          title: 'Mock Tests',
          icon: Icons.quiz_rounded,
          isActive: currentRoute == '/dashboard/mocktest' ||
              currentRoute == '/mocktest',
        ),
        _buildNavPopupItem(
          context,
          routePath: '/dashboard/courses',
          title: 'Courses',
          icon: Icons.menu_book_rounded,
          isActive: currentRoute == '/dashboard/courses' ||
              currentRoute == '/courses',
        ),
        _buildNavPopupItem(
          context,
          routePath: '/dashboard/faculty',
          title: 'Faculty',
          icon: Icons.people_alt_rounded,
          isActive: currentRoute == '/dashboard/faculty' ||
              currentRoute == '/faculty',
        ),
      ],
    );
  }

  PopupMenuItem<String> _buildNavPopupItem(
    BuildContext context, {
    required String routePath,
    required String title,
    required IconData icon,
    required bool isActive,
  }) {
    return PopupMenuItem<String>(
      value: routePath,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isActive ? AppColors.primary : AppColors.textSecondary,
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: isActive ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
          if (isActive) ...[
            const Spacer(),
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // --- TABLET LAYOUT (600px - 1023px) ---
  Widget _buildTabletAppBar(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 76,
      titleSpacing: 16,
      title: Row(
        children: [
          _buildLogoSection(),
          const Spacer(),
          const _NavMenuItem(
              title: "Mock Tests", routePath: "/dashboard/mocktest"),
          const SizedBox(width: 4),
          const _NavMenuItem(title: "Courses", routePath: "/dashboard/courses"),
          const SizedBox(width: 4),
          const _NavMenuItem(title: "Faculty", routePath: "/dashboard/faculty"),
        ],
      ),
      actions: [
        _buildSearchIcon(context),
        const SizedBox(width: 10),
        if (_isLoggedIn && _currentUser != null)
          _buildUserProfileCard(context, _currentUser!, isCompact: true),
        const SizedBox(width: 16),
      ],
    );
  }

  // --- DESKTOP LAYOUT (>=1024px) ---
  Widget _buildDesktopAppBar(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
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
                    _NavMenuItem(
                        title: "Mock Tests", routePath: "/dashboard/mocktest"),
                    SizedBox(width: 8),
                    _NavMenuItem(
                        title: "Courses", routePath: "/dashboard/courses"),
                    SizedBox(width: 8),
                    _NavMenuItem(
                        title: "Faculty", routePath: "/dashboard/faculty"),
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
        ],
        const SizedBox(width: 30),
      ],
    );
  }

  /// Extracts all unique assigned/enrolled course titles for the student
  List<String> _getEnrolledCourseTitles(
    CourseProvider courseProvider,
    UserModel user,
  ) {
    final List<String> titles = [];
    final Set<String> seen = {};

    void addTitle(String? title) {
      if (title == null) return;
      final trimmed = title.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed.toLowerCase())) {
        titles.add(trimmed);
      }
    }

    // 1. Primary source: enrolled CourseModel objects from CourseProvider
    for (final course in courseProvider.enrolledCourseObjects) {
      addTitle(course.title);
    }

    // 2. If enrolledCourseObjects has fewer items than student's enrolledCourseIds, match against allCourses
    if (titles.length < user.enrolledCourseIds.length &&
        courseProvider.allCourses.isNotEmpty) {
      final userIds =
          user.enrolledCourseIds.map((id) => id.trim().toLowerCase()).toSet();
      for (final course in courseProvider.allCourses) {
        if (userIds.contains(course.canonicalCourseId.trim().toLowerCase()) ||
            userIds.contains(course.id.trim().toLowerCase())) {
          addTitle(course.title);
        }
      }
    }

    // 3. Fallback: selectedCourse title
    if (titles.isEmpty) {
      addTitle(courseProvider.selectedCourse?.title);
    }

    // 4. Fallback: subscriptions in UserModel
    if (titles.isEmpty) {
      for (final sub in user.subscriptions) {
        if (sub is Map) {
          for (final key in [
            'title',
            'courseTitle',
            'course_title',
            'name',
            'courseName',
            'course_name',
            'packageName',
            'planName',
          ]) {
            final val = sub[key]?.toString();
            if (val != null && val.isNotEmpty && val != '[object Object]') {
              addTitle(val);
            }
          }
        } else if (sub is String) {
          addTitle(sub);
        }
      }
    }

    // 5. Fallback: user.course and user.enrolledCourse
    if (titles.isEmpty) {
      addTitle(user.course);
      addTitle(user.enrolledCourse);
    }

    return titles;
  }

  /// Builds profile dropdown items: student name, all enrolled courses (read-only), and Logout
  List<PopupMenuEntry<String>> _buildProfileDropdownItems(
    BuildContext context,
    CourseProvider courseProvider,
    UserModel user,
  ) {
    final items = <PopupMenuEntry<String>>[];
    final enrolledTitles = _getEnrolledCourseTitles(courseProvider, user);
    final bool isLoading = courseProvider.isLoading && enrolledTitles.isEmpty;

    // ── Header: student name + all enrolled courses (read-only) ───
    items.add(PopupMenuItem(
      enabled: false,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
          const SizedBox(height: 4),
          if (isLoading)
            Text(
              'Loading courses...',
              style: GoogleFonts.inter(
                color: AppColors.textSecondary,
                fontSize: 14,
                fontStyle: FontStyle.italic,
              ),
            )
          else if (enrolledTitles.isEmpty)
            Text(
              'No program selected',
              style: GoogleFonts.inter(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            )
          else
            for (final title in enrolledTitles)
              Padding(
                padding: const EdgeInsets.only(top: 3, bottom: 1),
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
        ],
      ),
    ));

    // ── Logout ────────────────────────────────────────────────────
    items.add(const PopupMenuDivider());
    items.add(PopupMenuItem<String>(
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
    ));

    return items;
  }

  // Widget: Clean Logged-in User Profile Card (desktop / tablet)
  Widget _buildUserProfileCard(
    BuildContext context,
    UserModel user, {
    bool isCompact = false,
  }) {
    return Consumer<CourseProvider>(
      builder: (context, courseProvider, _) {
        final enrolledTitles = _getEnrolledCourseTitles(courseProvider, user);
        final String triggerProgramName = enrolledTitles.isNotEmpty
            ? (enrolledTitles.length > 1
                ? enrolledTitles.join(', ')
                : enrolledTitles.first)
            : (courseProvider.selectedCourse?.title ??
                (user.course?.trim().isNotEmpty == true
                    ? user.course!.trim()
                    : (user.enrolledCourse?.trim().isNotEmpty == true
                        ? user.enrolledCourse!.trim()
                        : 'No program selected')));

        return PopupMenuButton<String>(
          tooltip: 'Student Account',
          offset: const Offset(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          onSelected: (value) async {
            if (value == 'logout') {
              courseProvider.clearSession();
              await _authService.logout(context);
              CustomAppBar.authNotifier.value++;
            }
          },
          itemBuilder: (context) =>
              _buildProfileDropdownItems(context, courseProvider, user),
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
                  Container(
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
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (!isCompact) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          user.name,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: AppColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          triggerProgramName,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(width: 6),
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
      },
    );
  }

  // Widget: Mobile compact Avatar button
  Widget _buildUserAvatarOnly(BuildContext context, UserModel user) {
    return Consumer<CourseProvider>(
      builder: (context, courseProvider, _) {
        return PopupMenuButton<String>(
          tooltip: 'Student Account',
          offset: const Offset(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          onSelected: (value) async {
            if (value == 'logout') {
              courseProvider.clearSession();
              await _authService.logout(context);
              CustomAppBar.authNotifier.value++;
            }
          },
          itemBuilder: (context) =>
              _buildProfileDropdownItems(context, courseProvider, user),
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
      },
    );
  }

  // Widget: Logo Section
  Widget _buildLogoSection({bool isMobile = false}) {
    final double containerSize = isMobile ? 48.0 : 56.0;
    final double imageSize = isMobile ? 44.0 : 52.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          Navigator.pushNamedAndRemoveUntil(
              context, '/dashboard', (route) => false);
        },
        child: Row(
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
            BrandTitle(
              isMobile: isMobile,
              textColor: AppColors.textPrimary,
              academyColor: AppColors.primary,
            ),
          ],
        ),
      ),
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
}

// Custom Navigation link with active state highlight and Web hover scaling
class _NavMenuItem extends StatefulWidget {
  final String title;
  final String routePath;

  const _NavMenuItem({
    required this.title,
    required this.routePath,
  });

  @override
  State<_NavMenuItem> createState() => _NavMenuItemState();
}

class _NavMenuItemState extends State<_NavMenuItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final currentRoute = ModalRoute.of(context)?.settings.name;
    final bool isActive = currentRoute != null &&
        (currentRoute == widget.routePath ||
            currentRoute.startsWith('${widget.routePath}/'));

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScale(
        scale: _isHovered ? 1.02 : 1.0,
        duration: const Duration(milliseconds: 150),
        child: Container(
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.primaryLight
                : (_isHovered
                    ? AppColors.primaryLight.withValues(alpha: 0.5)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(20),
          ),
          child: TextButton(
            onPressed: () {
              if (currentRoute != widget.routePath) {
                Navigator.pushNamed(context, widget.routePath);
              }
            },
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: Text(
              widget.title,
              style: GoogleFonts.inter(
                color: isActive
                    ? AppColors.primary
                    : (_isHovered
                        ? AppColors.primary
                        : AppColors.textSecondary),
                fontSize: 18,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
