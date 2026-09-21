import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/core/utils/download_helper.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'models/course_model.dart';
import 'provider/course_provider.dart';
import 'widgets/course_enroll_dialog.dart';
import 'widgets/video_player_modal.dart';

class CourseDetailScreen extends StatefulWidget {
  final CourseModel course;

  const CourseDetailScreen({super.key, required this.course});

  static Future<void> navigate(BuildContext context, CourseModel course) {
    CourseProvider? courseProvider;
    try {
      courseProvider = Provider.of<CourseProvider>(context, listen: false);
    } catch (_) {
      courseProvider = null;
    }

    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => courseProvider != null
            ? ChangeNotifierProvider.value(
                value: courseProvider,
                child: CourseDetailScreen(course: course),
              )
            : CourseDetailScreen(course: course),
      ),
    );
  }

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  final CourseService _courseService = CourseService();
  late CourseModel _course;
  bool _isLoadingCourse = false;
  String? _courseLoadError;

  final Map<int, bool> _expandedModules = {};
  final Set<String> _completedLessons = {};
  double _studyTimeHours = 0.0;
  final List<Map<String, dynamic>> _activityLogs = [];

  @override
  void initState() {
    super.initState();
    _course = widget.course;
    _expandedModules[0] = true;
    _fetchCourseDetails();
  }

  Future<void> _fetchCourseDetails() async {
    setState(() {
      _isLoadingCourse = true;
      _courseLoadError = null;
    });
    try {
      final detailedCourse = await _courseService.getCourseById(_course.id);
      final progressData = await _courseService.getCourseProgress(_course.id);
      if (detailedCourse != null && mounted) {
        setState(() {
          _course = detailedCourse;
          _courseLoadError = null;
          if (_course.modules.isNotEmpty) {
            _expandedModules[0] = true;
          }
          if (progressData != null && progressData['progress'] != null) {
            debugPrint('[PROGRESS] progress records: ${progressData['progress']}');
          }
        });
      } else if (mounted) {
        setState(() {
          _courseLoadError = 'Course content could not be loaded. Please try again.';
        });
      }
    } catch (e) {
      debugPrint('Error loading course details: $e');
      if (mounted) {
        setState(() {
          _courseLoadError = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingCourse = false);
      }
    }
  }

  void _recordLessonProgress({
    required String moduleId,
    required String lessonId,
    double? videoProgress,
    double? videoDuration,
    bool? videoWatched,
    bool? pdfDownloaded,
  }) {
    if (moduleId.isEmpty || lessonId.isEmpty) return;
    _courseService.updateLessonProgress(
      courseId: _course.id,
      moduleId: moduleId,
      lessonId: lessonId,
      videoProgress: videoProgress,
      videoDuration: videoDuration,
      videoWatched: videoWatched,
      pdfDownloaded: pdfDownloaded,
    );
  }

  void _recordActivity({
    required String type,
    required String title,
    required String subtitle,
  }) {
    setState(() {
      _completedLessons.add(subtitle);
      _studyTimeHours += 0.5;

      IconData icon = Icons.play_circle_filled_rounded;
      Color iconBg = const Color(0xFFEFF6FF);
      Color iconColor = const Color(0xFF2563EB);

      if (type == 'download') {
        icon = Icons.download_rounded;
        iconBg = const Color(0xFFF0FDF4);
        iconColor = const Color(0xFF16A34A);
      } else if (type == 'preview') {
        icon = Icons.visibility_rounded;
        iconBg = const Color(0xFFFEF2F2);
        iconColor = const Color(0xFFDC2626);
      }

      _activityLogs.insert(0, {
        'icon': icon,
        'iconBg': iconBg,
        'iconColor': iconColor,
        'title': title,
        'subtitle': subtitle,
        'time': 'Just now',
      });
      if (_activityLogs.length > 8) {
        _activityLogs.removeLast();
      }
    });
  }

  void _promptEnrollment(String action) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.lock_rounded, color: AppColors.primary, size: 22),
            SizedBox(width: 10),
            Text('Enrollment Required'),
          ],
        ),
        content: Text(
          'Please enroll in "${_course.title}" to $action and unlock lifetime access to all learning materials.',
          style: GoogleFonts.inter(fontSize: 14, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              CourseEnrollDialog.show(context, _course);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Enroll Now'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final course = _course;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1024;
    final isTablet = screenWidth >= 700 && screenWidth < 1024;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: _buildTopAppBar(context, course),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Full-Width Hero Banner
            _buildHeroHeader(course, screenWidth),

            // Content Area with generous responsive container
            Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 1320),
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 32 : (isTablet ? 24 : 16),
                  vertical: 24,
                ),
                child: isDesktop
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Left Column: Curriculum Modules & Content (68% width)
                          Expanded(
                            flex: 68,
                            child: _buildMainCurriculumContent(course),
                          ),
                          const SizedBox(width: 32),
                          // Right Column: Course Info & Highlights Sidebar (32% width)
                          Expanded(
                            flex: 32,
                            child: _buildSidebar(course),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildMainCurriculumContent(course),
                          const SizedBox(height: 32),
                          _buildSidebar(course),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Top App Bar
  // ─────────────────────────────────────────────────────────────────────────────
  PreferredSizeWidget _buildTopAppBar(BuildContext context, CourseModel course) {
    final isEnrolled = context.watch<CourseProvider>().isEnrolled(course);

    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 1,
      surfaceTintColor: Colors.transparent,
      leadingWidth: 180,
      leading: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: TextButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(
            Icons.arrow_back_rounded,
            size: 18,
            color: AppColors.textPrimary,
          ),
          label: Text(
            'Back to Courses',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
      title: Text(
        course.title,
        style: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        if (isEnrolled)
          // Enrolled Badge
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF86EFAC)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: Color(0xFF15803D),
                ),
                const SizedBox(width: 6),
                Text(
                  'Enrolled & Active',
                  style: GoogleFonts.inter(
                    color: const Color(0xFF15803D),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          )
        else
          // Enroll Action Button in App Bar
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            child: ElevatedButton.icon(
              onPressed: () => CourseEnrollDialog.show(context, course),
              icon: const Icon(Icons.school_rounded, size: 16),
              label: Text(
                course.price > 0
                    ? 'Enroll Now • ₹${course.price.toStringAsFixed(0)}'
                    : 'Enroll Free',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textOnPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: AppColors.divider),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Hero Header Banner
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildHeroHeader(CourseModel course, double screenWidth) {
    final bannerImage = course.courseBanner;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF0F172A),
            Color(0xFF1E293B),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          // Background Image with subtle overlay if banner exists
          if (bannerImage != null && bannerImage.isNotEmpty)
            Positioned.fill(
              child: Opacity(
                opacity: 0.22,
                child: Image.network(
                  bannerImage,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),

          // Header Content Container (Aligned to the left)
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 1320),
              padding: EdgeInsets.symmetric(
                horizontal: screenWidth >= 1024 ? 40 : (screenWidth >= 600 ? 28 : 20),
                vertical: 36,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Course Title
                  Text(
                    course.title,
                    style: GoogleFonts.inter(
                      fontSize: screenWidth >= 768 ? 28 : 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Brief Description preview
                  if (course.description.isNotEmpty)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Text(
                        course.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          color: Colors.white70,
                          height: 1.5,
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),

                  // Meta Info Badges Row
                  Wrap(
                    spacing: 16,
                    runSpacing: 10,
                    alignment: WrapAlignment.start,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Instructor Badge
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircleAvatar(
                            radius: 14,
                            backgroundColor: AppColors.primary,
                            child: Icon(
                              Icons.person_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            course.instructor,
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      // Duration Pill
                      _buildHeaderMetaChip(
                        icon: Icons.schedule_rounded,
                        label: course.duration.isNotEmpty
                            ? course.duration
                            : 'Self-Paced',
                      ),
                      // Modules Count
                      _buildHeaderMetaChip(
                        icon: Icons.folder_copy_rounded,
                        label: '${course.moduleCount} Modules',
                      ),
                      // Lifetime Access
                      _buildHeaderMetaChip(
                        icon: Icons.verified_user_rounded,
                        label: 'Full Lifetime Access',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderMetaChip({
    required IconData icon,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white70),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Main Curriculum Content Section
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildMainCurriculumContent(CourseModel course) {
    final isEnrolled = context.watch<CourseProvider>().isEnrolled(course);
    final modules = course.modules;
    int totalLessonsCount = 0;
    int totalVideosCount = 0;
    int totalDocsCount = 0;

    for (var m in modules) {
      final lessons = m['lessons'] as List? ?? [];
      totalLessonsCount += lessons.length;
      for (var l in lessons) {
        final lMap = l is Map ? l : {};
        
        final videoUrl = lMap['videoUrl']?.toString().trim() ?? '';
        if (videoUrl.isNotEmpty) {
          totalVideosCount++;
        }
        
        final pdfNotes = lMap['pdfNotes'];
        if (pdfNotes is List) {
          totalDocsCount += pdfNotes.length;
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Real-time backend loading indicator
        if (_isLoadingCourse)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: const LinearProgressIndicator(
                backgroundColor: Color(0xFFE2E8F0),
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                minHeight: 4,
              ),
            ),
          ),

        // Access Control Verification Banner
        if (!isEnrolled)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFDE68A)),
              boxShadow: [
                BoxShadow(
                  color: Colors.amber.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.lock_person_rounded,
                    color: Color(0xFFD97706),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Course Access Restricted (Preview Mode)',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Enroll or subscribe to unlock lifetime access to all interactive HD video lectures and downloadable PDF notes.',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: const Color(0xFFB45309),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: () => CourseEnrollDialog.show(context, course),
                  icon: const Icon(Icons.school_rounded, size: 16),
                  label: const Text('Enroll Now'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Section Header & Navigation Tabs
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.school_rounded,
                        color: AppColors.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Curriculum Modules & Materials',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (modules.isNotEmpty)
                    TextButton.icon(
                      onPressed: () {
                        final bool anyCollapsed = modules.asMap().keys.any(
                              (i) => !(_expandedModules[i] ?? false),
                            );
                        setState(() {
                          for (int i = 0; i < modules.length; i++) {
                            _expandedModules[i] = anyCollapsed;
                          }
                        });
                      },
                      icon: const Icon(Icons.unfold_more_rounded, size: 16),
                      label: Text(
                        modules.asMap().keys.any(
                              (i) => !(_expandedModules[i] ?? false),
                            )
                            ? 'Expand All'
                            : 'Collapse All',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Explore all recorded video lectures, live sessions, and downloadable study notes included with this course.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 14),

              // Statistics Row
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _buildStatTag(
                    icon: Icons.layers_rounded,
                    label: '${modules.isNotEmpty ? modules.length : course.moduleCount} Modules',
                    color: AppColors.primary,
                  ),
                  _buildStatTag(
                    icon: Icons.menu_book_rounded,
                    label: '$totalLessonsCount Lessons',
                    color: const Color(0xFF0D9488),
                  ),
                  _buildStatTag(
                    icon: Icons.play_circle_outline_rounded,
                    label: '$totalVideosCount Video Lectures',
                    color: const Color(0xFF2563EB),
                  ),
                  _buildStatTag(
                    icon: Icons.description_outlined,
                    label: '$totalDocsCount Study Notes / PDFs',
                    color: const Color(0xFFDC2626),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Modules List
        if (modules.isNotEmpty) ...[
          ...modules.asMap().entries.map((entry) {
            final modIndex = entry.key;
            final mod = entry.value;
            final isExpanded = _expandedModules[modIndex] ?? false;

            return _buildModuleCard(
              context: context,
              course: course,
              moduleIndex: modIndex + 1,
              moduleData: mod,
              isExpanded: isExpanded,
              isEnrolled: isEnrolled,
              onToggle: () {
                setState(() {
                  _expandedModules[modIndex] = !isExpanded;
                });
              },
            );
          }),
        ] else if (_courseLoadError != null) ...[
          _buildErrorCard(_courseLoadError!),
        ] else ...[
          _buildEmptyCurriculumCard(),
        ],
      ],
    );
  }

  Widget _buildStatTag({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.inter(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Module Card Component
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildModuleCard({
    required BuildContext context,
    required CourseModel course,
    required int moduleIndex,
    required Map<String, dynamic> moduleData,
    required bool isExpanded,
    required bool isEnrolled,
    required VoidCallback onToggle,
  }) {
    final String title = (moduleData['moduleTitle'] ??
            moduleData['title'] ??
            'Module $moduleIndex')
        .toString();
    final lessons = moduleData['lessons'] as List? ?? [];

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isExpanded
              ? AppColors.primary.withValues(alpha: 0.35)
              : AppColors.border,
        ),
        boxShadow: isExpanded
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Module Header Tile
          InkWell(
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              color: isExpanded
                  ? AppColors.primary.withValues(alpha: 0.04)
                  : Colors.white,
              child: Row(
                children: [
                  // Module Number Badge
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isExpanded
                          ? AppColors.primary
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        '$moduleIndex',
                        style: GoogleFonts.inter(
                          color: isExpanded
                              ? Colors.white
                              : AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Title and Lessons count
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${lessons.length} Lessons Available',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Expand/Collapse Chevron
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textMuted,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),

          // Expanded Lessons List
          if (isExpanded) ...[
            const Divider(height: 1, color: AppColors.divider),
            if (lessons.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'No lessons currently available in this module.',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: AppColors.textMuted,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: lessons.length,
                separatorBuilder: (context, idx) =>
                    const Divider(height: 1, color: AppColors.divider),
                itemBuilder: (context, lessonIdx) {
                  final lesson = lessons[lessonIdx] as Map? ?? {};
                  return _buildLessonItem(
                    context: context,
                    lessonIndex: lessonIdx + 1,
                    lesson: lesson,
                    isEnrolled: isEnrolled,
                    moduleId: (moduleData['_id'] ?? moduleData['id'] ?? '').toString(),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildLessonItem({
    required BuildContext context,
    required int lessonIndex,
    required Map lesson,
    required bool isEnrolled,
    required String moduleId,
  }) {
    final rawType = (lesson['lessonType'] ?? lesson['type'] ?? 'Recorded Video').toString();
    final isVideoOrLive = rawType.toLowerCase().contains('video') ||
        rawType.toLowerCase().contains('live') ||
        rawType.toLowerCase().contains('lecture');
    final mediaUrlOrPath = (lesson['mediaUrlOrPath'] ??
            lesson['mediaUrl'] ??
            lesson['videoUrl'] ??
            lesson['fileUrl'] ??
            '')
        .toString();
    final fileOrLink = (lesson['fileOrLink'] ?? '').toString();
    final lessonTitle = (lesson['lessonTitle'] ?? lesson['title'] ?? 'Lesson $lessonIndex').toString();
    final durationOrPages = (lesson['durationOrPages'] ?? lesson['duration'] ?? '').toString();
    final meetingUrl = (lesson['meetingUrl'] ??
            lesson['liveLink'] ??
            lesson['meetingLink'] ??
            lesson['zoomLink'] ??
            '')
        .toString()
        .trim();

    // 1. Extract or synthesize video parts
    List<Map<String, dynamic>> videoParts = [];
    final rawVideoKeys = [
      lesson['videoParts'],
      lesson['videos'],
      lesson['videoList'],
    ];

    for (var key in rawVideoKeys) {
      if (key is List && key.isNotEmpty) {
        for (var vp in key) {
          if (vp is Map) {
            final normalized = Map<String, dynamic>.from(vp);
            final url = (vp['url'] ??
                    vp['secure_url'] ??
                    vp['secureUrl'] ??
                    vp['videoUrl'] ??
                    vp['fileUrl'] ??
                    vp['path'] ??
                    '')
                .toString()
                .trim();
            final title = (vp['title'] ??
                    vp['name'] ??
                    'Lecture Part ${videoParts.length + 1}')
                .toString();
            final subtitle = (vp['subtitle'] ??
                    vp['duration'] ??
                    'HD Video Lecture')
                .toString();

            if (url.isNotEmpty && !videoParts.any((v) => v['url'] == url)) {
              normalized['url'] = url;
              normalized['title'] = title;
              normalized['subtitle'] = subtitle;
              videoParts.add(normalized);
            }
          } else if (vp is String && vp.trim().isNotEmpty) {
            final url = vp.trim();
            if (!videoParts.any((v) => v['url'] == url)) {
              videoParts.add({
                'title': 'Video Lecture ${videoParts.length + 1}',
                'subtitle': 'HD Video Lecture',
                'url': url,
              });
            }
          }
        }
      }
    }

    // Direct lesson video URL property if not already added
    final directVideoUrl = (lesson['videoUrl'] ?? '').toString().trim();
    if (directVideoUrl.isNotEmpty && !videoParts.any((v) => v['url'] == directVideoUrl)) {
      videoParts.add({
        'title': lessonTitle,
        'subtitle': durationOrPages.isNotEmpty ? durationOrPages : 'HD Video Lecture',
        'url': directVideoUrl,
      });
    }

    // 2. Extract PDF Notes & Documents
    List<Map<String, dynamic>> pdfNotes = [];
    final rawPdfKeys = [
      lesson['pdfNotes'],
      lesson['pdfFiles'],
      lesson['pdfAttachments'],
      lesson['attachments'],
      lesson['documents'],
      lesson['materials'],
      lesson['notes'],
    ];

    for (var key in rawPdfKeys) {
      if (key is List && key.isNotEmpty) {
        for (var doc in key) {
          if (doc is Map) {
            final normalized = Map<String, dynamic>.from(doc);
            final docUrl = (doc['url'] ??
                    doc['secure_url'] ??
                    doc['secureUrl'] ??
                    doc['fileUrl'] ??
                    doc['pdfUrl'] ??
                    doc['path'] ??
                    '')
                .toString()
                .trim();
            final docType = (doc['type'] ?? doc['fileType'] ?? '').toString().toLowerCase();
            final docTitle = (doc['name'] ??
                    doc['title'] ??
                    'Study Notes ${pdfNotes.length + 1}')
                .toString();
            final docSubtitle = (doc['size'] ??
                    doc['subtitle'] ??
                    doc['pages'] ??
                    'PDF Study Material')
                .toString();

            // Route video files from generic attachments to videoParts
            if (docType.contains('video') ||
                docUrl.toLowerCase().endsWith('.mp4') ||
                docUrl.toLowerCase().endsWith('.webm') ||
                docUrl.toLowerCase().endsWith('.mov')) {
              if (docUrl.isNotEmpty && !videoParts.any((v) => v['url'] == docUrl)) {
                videoParts.add({
                  'title': docTitle,
                  'subtitle': docSubtitle.contains('PDF') ? 'HD Video Lecture' : docSubtitle,
                  'url': docUrl,
                });
              }
            } else if (docUrl.isNotEmpty && !pdfNotes.any((p) => p['url'] == docUrl)) {
              normalized['url'] = docUrl;
              normalized['title'] = docTitle;
              normalized['subtitle'] = docSubtitle;
              pdfNotes.add(normalized);
            }
          } else if (doc is String && doc.trim().isNotEmpty) {
            final s = doc.trim();
            if (s.toLowerCase().endsWith('.mp4') ||
                s.toLowerCase().endsWith('.webm') ||
                s.toLowerCase().endsWith('.mov')) {
              if (!videoParts.any((v) => v['url'] == s)) {
                videoParts.add({
                  'title': 'Video Lecture ${videoParts.length + 1}',
                  'subtitle': 'HD Video Lecture',
                  'url': s,
                });
              }
            } else if (!pdfNotes.any((p) => p['url'] == s)) {
              pdfNotes.add({
                'title': s.contains('/') ? s.split('/').last.split('?').first : 'Study Notes.pdf',
                'subtitle': 'PDF Document',
                'url': s,
              });
            }
          }
        }
      }
    }

    // Inspect files array: lesson['files']
    if (lesson['files'] is List && (lesson['files'] as List).isNotEmpty) {
      for (var f in lesson['files']) {
        if (f is Map) {
          final fUrl = (f['url'] ?? f['secure_url'] ?? f['fileUrl'] ?? f['path'] ?? '').toString().trim();
          final fType = (f['type'] ?? f['fileType'] ?? '').toString().toLowerCase();
          final fName = (f['name'] ?? f['title'] ?? 'Material ${pdfNotes.length + 1}').toString();
          final fSize = (f['size'] ?? f['pages'] ?? '').toString();

          if (fType.contains('video') ||
              fUrl.toLowerCase().endsWith('.mp4') ||
              fUrl.toLowerCase().endsWith('.webm') ||
              fUrl.toLowerCase().endsWith('.mov')) {
            if (fUrl.isNotEmpty && !videoParts.any((v) => v['url'] == fUrl)) {
              videoParts.add({
                'title': fName,
                'subtitle': fSize.isNotEmpty ? fSize : 'HD Video Lecture',
                'url': fUrl,
              });
            }
          } else if (fUrl.isNotEmpty && !pdfNotes.any((p) => p['url'] == fUrl)) {
            pdfNotes.add({
              'title': fName,
              'subtitle': fSize.isNotEmpty ? fSize : 'PDF Document',
              'url': fUrl,
            });
          }
        }
      }
    }

    // Direct lesson PDF URL property
    final directPdfUrl = (lesson['pdfUrl'] ?? lesson['documentUrl'] ?? '').toString().trim();
    if (directPdfUrl.isNotEmpty && !pdfNotes.any((p) => p['url'] == directPdfUrl)) {
      pdfNotes.add({
        'title': '${lessonTitle}_Notes.pdf',
        'subtitle': durationOrPages.isNotEmpty ? durationOrPages : 'PDF Document',
        'url': directPdfUrl,
      });
    }

    // Fallback for single video or single document from mediaUrlOrPath / fileOrLink
    if (videoParts.isEmpty && isVideoOrLive && meetingUrl.isEmpty) {
      final fallbackUrl = mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink;
      if (fallbackUrl.trim().isNotEmpty) {
        videoParts.add({
          'title': lessonTitle,
          'subtitle': durationOrPages.isNotEmpty ? durationOrPages : 'HD Video Lecture',
          'url': fallbackUrl.trim(),
        });
      }
    }

    if (pdfNotes.isEmpty && !isVideoOrLive && meetingUrl.isEmpty) {
      final fallbackUrl = mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink;
      if (fallbackUrl.trim().isNotEmpty) {
        final fileName = fileOrLink.isNotEmpty
            ? fileOrLink
            : (mediaUrlOrPath.isNotEmpty
                ? mediaUrlOrPath
                : '${lessonTitle}_Notes.pdf');
        pdfNotes.add({
          'title': fileName.contains('/') ? fileName.split('/').last.split('?').first : fileName,
          'subtitle': durationOrPages.isNotEmpty ? durationOrPages : 'PDF Document',
          'url': fallbackUrl.trim(),
        });
      }
    }

    final bool hasSubResources =
        videoParts.isNotEmpty || pdfNotes.isNotEmpty || meetingUrl.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Main Lesson Header Row
          Row(
            children: [
              // Lesson Leading Type Icon
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isVideoOrLive
                      ? AppColors.primaryLight
                      : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Icon(
                    isVideoOrLive
                        ? Icons.play_circle_fill_rounded
                        : Icons.description_rounded,
                    size: 18,
                    color: isVideoOrLive ? AppColors.primary : const Color(0xFFDC2626),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Lesson Title & Type Badge
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lessonTitle,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rawType,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              // Duration / Pages Badge
              if (durationOrPages.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    durationOrPages,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),

          // Subparts breakdown (Videos with PLAY, PDFs with PREVIEW + DOWNLOAD, Meeting link)
          if (hasSubResources) ...[
            const SizedBox(height: 12),

            // Live Class Meeting Link
            if (meetingUrl.isNotEmpty) ...[
              _buildMeetingLinkTile(context, meetingUrl, isEnrolled),
              const SizedBox(height: 8),
            ],

            // Video Parts - Displays proper "Play" action button (access gated)
            if (videoParts.isNotEmpty) ...[
              ...videoParts.map((vp) {
                final vpTitle = vp['title'] ?? 'Video Lecture';
                final vpSubtitle = vp['subtitle'] ?? 'HD Video Stream';
                final vpUrl = vp['url'] ?? '';

                return _buildVideoPartActionTile(
                  context: context,
                  title: vpTitle,
                  subtitle: vpSubtitle,
                  videoUrl: vpUrl,
                  isEnrolled: isEnrolled,
                  moduleId: moduleId,
                  lessonId: (lesson['_id'] ?? lesson['id'] ?? '').toString(),
                );
              }),
            ],

            // PDF Notes & Documents - Displays both "Preview" and "Download" action buttons (access gated)
            if (pdfNotes.isNotEmpty) ...[
              ...pdfNotes.map((pdf) {
                final pdfTitle = pdf['title'] ?? 'Study Notes.pdf';
                final pdfSubtitle = pdf['subtitle'] ?? 'PDF Document';
                final pdfUrl = pdf['url'] ?? '';

                return _buildPdfActionTile(
                  context: context,
                  title: pdfTitle,
                  subtitle: pdfSubtitle,
                  pdfUrl: pdfUrl,
                  isEnrolled: isEnrolled,
                  moduleId: moduleId,
                  lessonId: (lesson['_id'] ?? lesson['id'] ?? '').toString(),
                );
              }),
            ],
          ] else ...[
            // Fallback action tile if lesson has no explicit subparts
            const SizedBox(height: 10),
            if (isVideoOrLive)
              _buildVideoPartActionTile(
                context: context,
                title: lessonTitle,
                subtitle: durationOrPages.isNotEmpty
                    ? durationOrPages
                    : 'HD Video Stream',
                videoUrl: mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink,
                isEnrolled: isEnrolled,
                moduleId: moduleId,
                lessonId: (lesson['_id'] ?? lesson['id'] ?? '').toString(),
              )
            else
              _buildPdfActionTile(
                context: context,
                title: lessonTitle,
                subtitle: durationOrPages.isNotEmpty
                    ? durationOrPages
                    : 'PDF Document',
                pdfUrl: mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink,
                isEnrolled: isEnrolled,
                moduleId: moduleId,
                lessonId: (lesson['_id'] ?? lesson['id'] ?? '').toString(),
              ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Action Tiles: Video (Play) & PDF (Preview + Download) Matching Admin Panel
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildVideoPartActionTile({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String videoUrl,
    required bool isEnrolled,
    required String moduleId,
    required String lessonId,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isEnrolled ? AppColors.primaryLight : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(
                isEnrolled ? Icons.play_circle_fill_rounded : Icons.lock_outline_rounded,
                size: 20,
                color: isEnrolled ? AppColors.primary : AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFDBEAFE)),
                      ),
                      child: Text(
                        'VIDEO',
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1D4ED8),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // PLAY Action Button (Gated & triggers Cloudinary streaming modal)
          ElevatedButton.icon(
            onPressed: () {
              if (!isEnrolled) {
                _promptEnrollment('stream "$title"');
                return;
              }
              if (videoUrl.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Video link is currently being processed.'),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }
              final resolvedUrl = DocumentViewerUtils.resolveUrl(videoUrl);
              _recordActivity(
                type: 'video',
                title: 'Watched Video Lecture',
                subtitle: title,
              );
              _recordLessonProgress(
                moduleId: moduleId,
                lessonId: lessonId,
                videoWatched: true,
              );
              VideoPlayerModal.show(
                context,
                videoUrl: resolvedUrl,
                title: title,
                onProgress: (pos, dur) {
                  final bool isWatched = dur > 0 && (pos / dur) >= 0.9;
                  _recordLessonProgress(
                    moduleId: moduleId,
                    lessonId: lessonId,
                    videoProgress: pos,
                    videoDuration: dur,
                    videoWatched: isWatched,
                  );
                },
              );
            },
            icon: Icon(
              isEnrolled ? Icons.play_arrow_rounded : Icons.lock_rounded,
              size: 18,
            ),
            label: Text(
              isEnrolled ? 'Play' : 'Locked',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: isEnrolled ? AppColors.primary : const Color(0xFF94A3B8),
              foregroundColor: AppColors.textOnPrimary,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfActionTile({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String pdfUrl,
    required bool isEnrolled,
    required String moduleId,
    required String lessonId,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isEnrolled ? const Color(0xFFFEE2E2) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(
                isEnrolled ? Icons.picture_as_pdf_rounded : Icons.lock_outline_rounded,
                size: 18,
                color: isEnrolled ? const Color(0xFFDC2626) : AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Text(
                        'PDF',
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFB91C1C),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),

          // PREVIEW Action Button
          OutlinedButton.icon(
            onPressed: () {
              if (!isEnrolled) {
                _promptEnrollment('preview "$title"');
                return;
              }
              if (pdfUrl.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Document preview is currently unavailable.'),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }
              final resolvedUrl = DocumentViewerUtils.resolveUrl(pdfUrl);
              _recordActivity(
                type: 'preview',
                title: 'Previewed Study Notes',
                subtitle: title,
              );
              _recordLessonProgress(
                moduleId: moduleId,
                lessonId: lessonId,
                pdfDownloaded: true,
              );
              FileDownloadHelper.previewDocument(
                context,
                resolvedUrl,
                title: title,
              );
            },
            icon: Icon(
              isEnrolled ? Icons.visibility_rounded : Icons.lock_outline_rounded,
              size: 15,
            ),
            label: Text(
              isEnrolled ? 'Preview' : 'Locked',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: isEnrolled ? AppColors.primary : AppColors.textMuted,
              side: BorderSide(
                color: isEnrolled ? AppColors.primary : const Color(0xFFCBD5E1),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // DOWNLOAD Action Button
          ElevatedButton.icon(
            onPressed: () {
              if (!isEnrolled) {
                _promptEnrollment('download "$title"');
                return;
              }
              if (pdfUrl.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Document download is currently unavailable.'),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }
              final resolvedUrl = DocumentViewerUtils.resolveUrl(pdfUrl);
              _recordActivity(
                type: 'download',
                title: 'Downloaded Study Material',
                subtitle: title,
              );
              _recordLessonProgress(
                moduleId: moduleId,
                lessonId: lessonId,
                pdfDownloaded: true,
              );
              FileDownloadHelper.downloadFromUrl(
                context,
                resolvedUrl,
                fileName: title,
              );
            },
            icon: Icon(
              isEnrolled ? Icons.download_rounded : Icons.lock_rounded,
              size: 15,
            ),
            label: Text(
              isEnrolled ? 'Download' : 'Locked',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: isEnrolled ? const Color(0xFF0F766E) : const Color(0xFF94A3B8),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMeetingLinkTile(BuildContext context, String meetingUrl, bool isEnrolled) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFC7D2FE)),
      ),
      child: Row(
        children: [
          const Icon(Icons.videocam_rounded, color: Color(0xFF4F46E5), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Live Interactive Class Link',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF3730A3),
              ),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              if (!isEnrolled) {
                _promptEnrollment('join the live session');
                return;
              }
              _recordActivity(
                type: 'live',
                title: 'Joined Live Class',
                subtitle: 'Live Interactive Session',
              );
              FileDownloadHelper.previewDocument(
                context,
                meetingUrl,
                title: 'Live Class Session',
              );
            },
            icon: Icon(
              isEnrolled ? Icons.open_in_new_rounded : Icons.lock_rounded,
              size: 14,
            ),
            label: Text(isEnrolled ? 'Join Class' : 'Locked'),
            style: ElevatedButton.styleFrom(
              backgroundColor: isEnrolled ? const Color(0xFF4F46E5) : const Color(0xFF94A3B8),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String errorMsg) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 20),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Center(
        child: Column(
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 44),
            const SizedBox(height: 12),
            Text(
              'Unable to Load Course Curriculum',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF991B1B),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              errorMsg,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFFB91C1C),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _fetchCourseDetails,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCurriculumCard() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Icons.auto_stories_rounded,
              size: 48,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              'Curriculum modules are being updated',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Detailed lecture syllabus and study materials will appear here.',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Right Sidebar: Course Info & Highlights
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildSidebar(CourseModel course) {
    final isEnrolled = context.watch<CourseProvider>().isEnrolled(course);

    return Column(
      children: [
        // Enrollment Status Card
        if (isEnrolled)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF86EFAC)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF22C55E).withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.verified_user_rounded,
                        color: Color(0xFF15803D),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Enrolled & Active',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF15803D),
                            ),
                          ),
                          Text(
                            'Lifetime Access Granted',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'You have unrestricted access to all modules, high-definition video lectures, and clinical notes.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primaryBorder),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      course.price > 0
                          ? '₹${course.price.toStringAsFixed(0)}'
                          : 'FREE',
                      style: GoogleFonts.inter(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (course.discountPrice > course.price) ...[
                      const SizedBox(width: 10),
                      Text(
                        '₹${course.discountPrice.toStringAsFixed(0)}',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          color: AppColors.textMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Instant lifetime portal access upon enrollment.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => CourseEnrollDialog.show(context, course),
                    icon: const Icon(Icons.school_rounded, size: 18),
                    label: const Text('Enroll in This Course'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textOnPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      textStyle: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Progress History & Student Activity Card (Replaced About Course Card)
        _buildProgressHistoryCard(course, isEnrolled),
        const SizedBox(height: 16),
                            
      ],
    );
  }


  // ─────────────────────────────────────────────────────────────────────────────
  // Progress History & Student Activity Card
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildProgressHistoryCard(CourseModel course, bool isEnrolled) {
    int totalLessons = 0;
    int apiCompletedLessons = 0;
    double totalWatchedSeconds = 0.0;

    for (var m in course.modules) {
      final lessons = m['lessons'] as List? ?? [];
      totalLessons += lessons.length;
      for (var l in lessons) {
        final lMap = l is Map ? l : {};
        final pMap = lMap['progress'] is Map ? lMap['progress'] as Map : {};
        final bool isWatched = pMap['videoWatched'] == true ||
            pMap['completedAt'] != null ||
            ((pMap['watchedPercent'] is num) && (pMap['watchedPercent'] as num) >= 90) ||
            pMap['pdfDownloaded'] == true;
        if (isWatched) {
          apiCompletedLessons++;
        }
        if (pMap['videoProgress'] is num) {
          totalWatchedSeconds += (pMap['videoProgress'] as num).toDouble();
        }
      }
    }

    final int completedLessons = isEnrolled
        ? (apiCompletedLessons + _completedLessons.length).clamp(0, totalLessons > 0 ? totalLessons : 1)
        : 0;
    final double progressRatio = isEnrolled && totalLessons > 0
        ? (completedLessons / totalLessons).clamp(0.0, 1.0)
        : 0.0;
    final int progressPercent = (progressRatio * 100).toInt();
    final double effectiveStudyHours = totalWatchedSeconds > 0
        ? (totalWatchedSeconds / 3600.0)
        : _studyTimeHours;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.trending_up_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Progress History',
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Course Activity & Metrics',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isEnrolled
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isEnrolled ? '$progressPercent% Done' : 'Not Started',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isEnrolled
                        ? const Color(0xFF15803D)
                        : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progressRatio,
              minHeight: 8,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
          const SizedBox(height: 14),

          // Summary Metrics Badges
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMetricCol(
                  label: 'Completed',
                  value: '$completedLessons / $totalLessons',
                  icon: Icons.task_alt_rounded,
                  color: AppColors.primary,
                ),
                Container(width: 1, height: 26, color: const Color(0xFFCBD5E1)),
                _buildMetricCol(
                  label: 'Study Time',
                  value: isEnrolled ? '${effectiveStudyHours.toStringAsFixed(1)} hrs' : '0 hrs',
                  icon: Icons.access_time_rounded,
                  color: const Color(0xFF2563EB),
                ),
                Container(width: 1, height: 26, color: const Color(0xFFCBD5E1)),
                _buildMetricCol(
                  label: 'Status',
                  value: isEnrolled
                      ? (totalLessons > 0 && completedLessons >= totalLessons
                          ? 'Completed'
                          : (completedLessons > 0 ? 'In Progress' : 'Not Started'))
                      : 'Pending',
                  icon: Icons.flag_rounded,
                  color: isEnrolled && completedLessons > 0
                      ? const Color(0xFF16A34A)
                      : AppColors.textMuted,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Recent Activity Section
          Text(
            'Recent Activity',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),

          if (isEnrolled && _activityLogs.isNotEmpty) ...[
            ..._activityLogs.asMap().entries.map((entry) {
              final idx = entry.key;
              final act = entry.value;
              return _buildActivityItem(
                icon: act['icon'] as IconData? ?? Icons.history_edu_rounded,
                iconBg: act['iconBg'] as Color? ?? const Color(0xFFEFF6FF),
                iconColor: act['iconColor'] as Color? ?? AppColors.primary,
                title: (act['title'] ?? 'Course Activity').toString(),
                subtitle: (act['subtitle'] ?? '').toString(),
                time: (act['time'] ?? 'Recent').toString(),
                isLast: idx == _activityLogs.length - 1,
              );
            }),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Enroll in this course to track your lectures, completed topics, and clinical activity history.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppColors.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricCol({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildActivityItem({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String time,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 14, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      time,
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
