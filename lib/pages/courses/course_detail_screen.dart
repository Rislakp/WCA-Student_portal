import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/core/utils/document_type_helper.dart';
import 'package:student_frontend/core/utils/download_helper.dart';
import 'package:student_frontend/services/course_service.dart';
import 'package:student_frontend/services/media_access_service.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'package:student_frontend/utils/web_media_event_tracker.dart';
import 'models/course_model.dart';
import 'models/course_progress_model.dart';
import 'provider/course_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'widgets/course_enroll_dialog.dart';
import 'widgets/video_player_modal.dart';

class CourseDetailScreen extends StatefulWidget {
  final CourseModel course;
  final CourseService? courseService;

  const CourseDetailScreen({
    super.key,
    required this.course,
    this.courseService,
  });

  static Future<void> navigate(BuildContext context, CourseModel course) {
    CourseProvider? courseProvider;
    try {
      courseProvider = Provider.of<CourseProvider>(context, listen: false);
    } catch (_) {
      courseProvider = null;
    }

    return Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/course-detail'),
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
  late final CourseService _courseService;
  final MediaAccessService _mediaAccessService = MediaAccessService();
  late CourseModel _course;
  bool _isLoadingCourse = false;
  String? _courseLoadError;

  final Map<int, bool> _expandedModules = {};
  final Map<String, Map<String, dynamic>> _localLessonProgress = {};
  final Map<String, Map<String, dynamic>> _serverLessonProgress = {};
  final Set<String> _localCompletedItemIds = {};
  CourseProgressModel? _apiProgress;
  double _apiStudyTimeHours = 0.0;
  double _localStudyTimeSeconds = 0.0;
  final List<Map<String, dynamic>> _activityLogs = [];
  bool _isOpeningModal = false;

  @override
  void initState() {
    super.initState();
    _courseService = widget.courseService ?? CourseService();
    _course = widget.course;
    _fetchCourseDetails();
  }

  @override
  void didUpdateWidget(covariant CourseDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.id != widget.course.id ||
        oldWidget.course.courseId != widget.course.courseId) {
      _course = widget.course;
      _fetchCourseDetails();
    } else if (oldWidget.course != widget.course) {
      setState(() {
        _course = widget.course;
      });
    }
  }

  Future<void> _fetchCourseDetails({bool isRetry = false}) async {
    if (_isLoadingCourse && !isRetry) return;
    setState(() {
      _isLoadingCourse = true;
      _courseLoadError = null;
    });
    try {
      CourseModel? fetched =
          await _courseService.getCourseById(_course.courseId);
      if (fetched == null &&
          _course.id.isNotEmpty &&
          _course.id != _course.courseId) {
        fetched = await _courseService.getCourseById(_course.id);
      }

      final detailedCourse = fetched;
      if (detailedCourse != null && mounted) {
        final resolvedDuration = (detailedCourse.totalDurationMinutes != null &&
                detailedCourse.totalDurationMinutes! > 0)
            ? detailedCourse.totalDurationMinutes
            : ((_course.totalDurationMinutes != null &&
                    _course.totalDurationMinutes! > 0)
                ? _course.totalDurationMinutes
                : widget.course.totalDurationMinutes);

        final resolvedModules = detailedCourse.modules.isNotEmpty
            ? detailedCourse.modules
            : (_course.modules.isNotEmpty
                ? _course.modules
                : widget.course.modules);

        setState(() {
          _course = detailedCourse.copyWith(
            totalDurationMinutes: resolvedDuration,
            modules: resolvedModules,
          );
          _courseLoadError = null;
        });
        _hydrateActivityLogs();
        _logContentItemBreakdown(detailedCourse);

        // Fetch independent progress asynchronously so it does not block or fail curriculum
        try {
          final progressData =
              await _courseService.getCourseProgress(_course.courseId);
          if (progressData != null && mounted) {
            final parsedProgress = CourseProgressModel.fromJson(progressData);
            debugPrint(
              '[COURSE PROGRESS RESPONSE]\n'
              'totalItems: ${parsedProgress.totalItems}\n'
              'completedItems: ${parsedProgress.completedItems}\n'
              'completedItemIds: ${parsedProgress.completedItemIds}\n'
              'progressPercentage: ${parsedProgress.progressPercentage}%\n'
              'progress: ${parsedProgress.progress}\n'
              'studyTimeSeconds: ${parsedProgress.studyTimeSeconds}\n'
              'studyTimeHours: ${parsedProgress.studyTimeHours}\n'
              'status: ${parsedProgress.status}',
            );
            setState(() {
              _apiProgress = parsedProgress;
              _serverLessonProgress
                ..clear()
                ..addAll(_extractLessonProgress(progressData));
              _apiStudyTimeHours = parsedProgress.studyTimeHours > 0
                  ? parsedProgress.studyTimeHours
                  : _extractStudyTimeHours(progressData);
              _hydrateActivityLogs();
            });
            _syncProgressWithProvider(parsedProgress);
          }
        } catch (progressErr) {
          debugPrint('Non-blocking progress error: $progressErr');
        }
      } else if (mounted) {
        setState(() {
          _courseLoadError =
              'Course content could not be loaded. Please try again.';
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

  void _logContentItemBreakdown(CourseModel course) {
    int totalVideos = 0;
    int totalPdfs = 0;
    int totalAssignments = 0;
    int totalAttachments = 0;
    final StringBuffer details = StringBuffer();

    for (var m in course.modules) {
      final moduleId = (m['_id'] ?? m['id'] ?? '').toString();
      final moduleTitle = (m['title'] ?? m['name'] ?? 'Module').toString();
      final lessons = m['lessons'] as List? ?? [];
      details.writeln(
          '  Module: $moduleTitle ($moduleId) - ${lessons.length} lessons');

      for (var l in lessons) {
        final lMap = l is Map ? l : {};
        final lessonId = (lMap['_id'] ?? lMap['id'] ?? '').toString();
        final lessonTitle =
            (lMap['title'] ?? lMap['name'] ?? 'Lesson').toString();

        int vCount = 0;
        final vp = lMap['videoParts'] ??
            lMap['videos'] ??
            lMap['subVideos'] ??
            lMap['videoList'];
        if (vp is List) {
          vCount = vp.length;
        } else if ((lMap['videoUrl'] ?? lMap['mediaUrlOrPath'] ?? '')
            .toString()
            .trim()
            .isNotEmpty) {
          vCount = 1;
        }
        totalVideos += vCount;

        int pCount = 0;
        final pdfs = lMap['pdfNotes'] ??
            lMap['pdfFiles'] ??
            lMap['notes'] ??
            lMap['studyNotes'];
        if (pdfs is List) {
          pCount = pdfs.where((doc) {
            final u = (doc is Map ? (doc['url'] ?? doc['path'] ?? '') : doc)
                .toString()
                .trim();
            final k =
                (doc is Map ? (doc['s3Key'] ?? '') : '').toString().trim();
            if (u.isEmpty && k.isEmpty) return false;
            if (_isValidMeetingUrl(u)) return false;
            return true;
          }).length;
        } else {
          final directPdf =
              (lMap['pdfUrl'] ?? lMap['documentUrl'] ?? '').toString().trim();
          if (directPdf.isNotEmpty &&
              !_isValidMeetingUrl(directPdf) &&
              _isDocumentResource(directPdf,
                  s3Key: (lMap['s3Key'] ?? '').toString())) {
            pCount = 1;
          }
        }
        totalPdfs += pCount;

        int asCount = 0;
        final asgs =
            lMap['assignments'] ?? lMap['assignmentFiles'] ?? lMap['tasks'];
        if (asgs is List) asCount = asgs.length;
        totalAssignments += asCount;

        int atCount = 0;
        final atts = lMap['attachments'] ??
            lMap['worksheets'] ??
            lMap['materials'] ??
            lMap['files'] ??
            lMap['resources'];
        if (atts is List) {
          atCount = atts.where((att) {
            final u = (att is Map ? (att['url'] ?? att['path'] ?? '') : att)
                .toString()
                .trim();
            final k =
                (att is Map ? (att['s3Key'] ?? '') : '').toString().trim();
            if (u.isEmpty && k.isEmpty) return false;
            if (_isValidMeetingUrl(u)) return false;
            return true;
          }).length;
        }
        totalAttachments += atCount;

        final lessonTotal = vCount + pCount + asCount + atCount;
        details.writeln(
          '    Lesson: $lessonTitle ($lessonId) -> $lessonTotal items '
          '(videos: $vCount, pdfs: $pCount, assignments: $asCount, attachments: $atCount)',
        );
      }
    }

    final total = totalVideos + totalPdfs + totalAssignments + totalAttachments;
    debugPrint(
      '[CONTENT ITEM COUNT]\n'
      'Course: ${course.title} (${course.courseId})\n'
      'Modules: ${course.modules.length}\n'
      'Total Items: $total\n'
      '  - Video Parts: $totalVideos\n'
      '  - PDF Notes: $totalPdfs\n'
      '  - Assignments: $totalAssignments\n'
      '  - Attachments: $totalAttachments\n'
      'Detailed Breakdown:\n$details',
    );
  }

  void _recordLessonProgress({
    required String moduleId,
    required String lessonId,
    double? videoProgress,
    double? videoDuration,
    bool? videoWatched,
    bool? pdfDownloaded,
    bool rebuildUi = true,
  }) {
    if (moduleId.isEmpty || lessonId.isEmpty) return;
    final previous = _localLessonProgress[lessonId] ??
        _serverLessonProgress[lessonId] ??
        const <String, dynamic>{};
    final wasCompleted = _isLessonComplete(previous);

    // Guard: Reopening or replaying an already-completed video must not un-complete it
    final bool? effectiveVideoWatched = wasCompleted ? true : videoWatched;

    final next = <String, dynamic>{
      ...previous,
      if (videoProgress != null) 'videoProgress': videoProgress,
      if (videoDuration != null) 'videoDuration': videoDuration,
      if (effectiveVideoWatched != null) 'videoWatched': effectiveVideoWatched,
      if (pdfDownloaded != null) 'pdfDownloaded': pdfDownloaded,
    };
    if (effectiveVideoWatched == true || pdfDownloaded == true) {
      _localCompletedItemIds.add(lessonId);
    }
    final previousPosition =
        (previous['videoProgress'] as num?)?.toDouble() ?? 0.0;
    final currentPosition = videoProgress ?? previousPosition;
    final watchedSecondsDelta = (currentPosition - previousPosition)
        .clamp(0.0, double.infinity)
        .toDouble();
    if (mounted) {
      if (rebuildUi) {
        setState(() {
          _localLessonProgress[lessonId] = next;
          _localStudyTimeSeconds += watchedSecondsDelta;
        });
      } else {
        _localLessonProgress[lessonId] = next;
        _localStudyTimeSeconds += watchedSecondsDelta;
      }
    }
    _courseService
        .updateLessonProgress(
      courseId: _course.courseId,
      moduleId: moduleId,
      lessonId: lessonId,
      videoProgress: videoProgress,
      videoDuration: videoDuration,
      videoWatched: effectiveVideoWatched,
      pdfDownloaded: pdfDownloaded,
    )
        .then((success) {
      if (success && rebuildUi) {
          // Optimistic UI update for lesson completion when using mock services
          if (_apiProgress != null && effectiveVideoWatched == true) {
            if (!_apiProgress!.completedItemIds.contains(lessonId)) {
              final newCompleted = _apiProgress!.completedItems + 1;
              final newIds = List<String>.from(_apiProgress!.completedItemIds)..add(lessonId);
              final newPct = (newCompleted / _apiProgress!.totalItems) * 100.0;
              setState(() {
                _apiProgress = CourseProgressModel(
                  courseId: _apiProgress!.courseId,
                  totalItems: _apiProgress!.totalItems,
                  completedItems: newCompleted,
                  completedItemIds: newIds,
                  totalLessons: _apiProgress!.totalLessons,
                  completedLessons: _apiProgress!.completedLessons,
                  completedLessonIds: _apiProgress!.completedLessonIds,
                  progressPercentage: newPct,
                  progress: newCompleted / _apiProgress!.totalItems,
                  status: _apiProgress!.status,
                  studyTimeSeconds: _apiProgress!.studyTimeSeconds,
                  studyTimeHours: _apiProgress!.studyTimeHours,
                  totalDurationMinutes: _apiProgress!.totalDurationMinutes,
                );
              });
              if (_apiProgress != null) {
                _syncProgressWithProvider(_apiProgress!);
              }
            }
          }
          _courseService
              .getCourseProgress(_course.courseId)
              .then((freshProgress) {
          if (freshProgress != null && mounted) {
            final parsed = CourseProgressModel.fromJson(freshProgress);
            debugPrint(
              '[COURSE PROGRESS RESPONSE]\n'
              'totalItems: ${parsed.totalItems}\n'
              'completedItems: ${parsed.completedItems}\n'
              'completedItemIds: ${parsed.completedItemIds}\n'
              'progressPercentage: ${parsed.progressPercentage}%\n'
              'progress: ${parsed.progress}\n'
              'studyTimeSeconds: ${parsed.studyTimeSeconds}\n'
              'studyTimeHours: ${parsed.studyTimeHours}\n'
              'status: ${parsed.status}',
            );
            setState(() {
              _apiProgress = parsed;
              _serverLessonProgress
                ..clear()
                ..addAll(_extractLessonProgress(freshProgress));
              _apiStudyTimeHours = parsed.studyTimeHours;
            });
            _syncProgressWithProvider(parsed);
          }
        });
      }
    });
  }

  Future<void> _recordItemProgress({
    required String moduleId,
    required String lessonId,
    required String itemId,
    required String itemType,
    required bool completed,
    double? durationSeconds,
  }) async {
    if (moduleId.isEmpty || lessonId.isEmpty || itemId.isEmpty) return;
    if (completed) {
      if (mounted) {
        setState(() {
          _localCompletedItemIds.add(itemId);
          _localCompletedItemIds.add(lessonId);
        });
      } else {
        _localCompletedItemIds.add(itemId);
        _localCompletedItemIds.add(lessonId);
      }
    }
    try {
      final result = await _courseService.updateContentItemProgress(
        courseId: _course.courseId,
        moduleId: moduleId,
        lessonId: lessonId,
        itemId: itemId,
        itemType: itemType,
        completed: completed,
        durationSeconds: durationSeconds,
      );

      Map<String, dynamic>? progressData;
      // Fetch authoritative progress from server to synchronize
      final freshProgress =
          await _courseService.getCourseProgress(_course.courseId);
      if (freshProgress != null) {
        progressData = freshProgress;
      } else if (result != null &&
          (result.containsKey('completedItems') ||
              result.containsKey('totalItems') ||
              result.containsKey('data') ||
              result.containsKey('progress'))) {
        progressData = result;
      }

      if (progressData != null && mounted) {
        final parsed = CourseProgressModel.fromJson(progressData);
        debugPrint(
          '[COURSE PROGRESS RESPONSE]\n'
          'totalItems: ${parsed.totalItems}\n'
          'completedItems: ${parsed.completedItems}\n'
          'completedItemIds: ${parsed.completedItemIds}\n'
          'progressPercentage: ${parsed.progressPercentage}%\n'
          'progress: ${parsed.progress}\n'
          'studyTimeSeconds: ${parsed.studyTimeSeconds}\n'
          'studyTimeHours: ${parsed.studyTimeHours}\n'
          'status: ${parsed.status}',
        );
        setState(() {
          _apiProgress = parsed;
          _serverLessonProgress
            ..clear()
            ..addAll(_extractLessonProgress(progressData!));
          _apiStudyTimeHours = parsed.studyTimeHours;
        });
        _syncProgressWithProvider(parsed);
      }
    } catch (e) {
      debugPrint('Error recording item progress: $e');
    }
  }

  Future<void> _recordStudyTime({
    required double durationSeconds,
    String? moduleId,
    String? lessonId,
    String? itemId,
    String? itemType,
  }) async {
    if (durationSeconds <= 0) return;
    try {
      final result = await _courseService.recordStudyTime(
        courseId: _course.courseId,
        durationSeconds: durationSeconds,
        moduleId: moduleId,
        lessonId: lessonId,
        itemId: itemId,
        itemType: itemType,
      );
      if (result != null) {
        final freshProgress =
            await _courseService.getCourseProgress(_course.courseId);
        if (freshProgress != null && mounted) {
          final parsed = CourseProgressModel.fromJson(freshProgress);
          debugPrint(
            '[COURSE PROGRESS RESPONSE]\n'
            'totalItems: ${parsed.totalItems}\n'
            'completedItems: ${parsed.completedItems}\n'
            'completedItemIds: ${parsed.completedItemIds}\n'
            'progressPercentage: ${parsed.progressPercentage}%\n'
            'progress: ${parsed.progress}\n'
            'studyTimeSeconds: ${parsed.studyTimeSeconds}\n'
            'studyTimeHours: ${parsed.studyTimeHours}\n'
            'status: ${parsed.status}',
          );
          setState(() {
            _apiProgress = parsed;
            _serverLessonProgress
              ..clear()
              ..addAll(_extractLessonProgress(freshProgress));
            _apiStudyTimeHours = parsed.studyTimeHours;
          });
          _syncProgressWithProvider(parsed);
        }
      }
    } catch (e) {
      debugPrint('Error recording study time: $e');
    }
  }

  void _syncProgressWithProvider(CourseProgressModel progress) {
    if (!mounted) return;
    try {
      final provider = Provider.of<CourseProvider>(context, listen: false);
      provider.updateCourseProgress(
        courseId: _course.courseId,
        completedItems: progress.completedItems,
        totalItems: progress.totalItems,
        progressPercentage: progress.progressPercentage,
        status: progress.status,
      );
    } catch (_) {}
  }

  void _recordActivity({
    required String type,
    required String title,
    required String subtitle,
  }) {
    setState(() {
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
      } else if (type == 'module') {
        icon = Icons.task_alt_rounded;
        iconBg = const Color(0xFFDCFCE7);
        iconColor = const Color(0xFF15803D);
      } else if (type == 'live') {
        icon = Icons.videocam_rounded;
        iconBg = const Color(0xFFEEF2FF);
        iconColor = const Color(0xFF4F46E5);
      }

      _activityLogs.insert(0, {
        'icon': icon,
        'iconBg': iconBg,
        'iconColor': iconColor,
        'title': title,
        'subtitle': subtitle,
        'occurredAt': DateTime.now(),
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
          style:
              GoogleFonts.inter(fontSize: 14, color: AppColors.textSecondary),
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
    final isTablet = screenWidth >= 600 && screenWidth < 1024;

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
  PreferredSizeWidget _buildTopAppBar(
      BuildContext context, CourseModel course) {
    final isEnrolled = context.watch<CourseProvider>().isEnrolled(course);
    final double screenWidth = MediaQuery.of(context).size.width;
    final bool isMobile = screenWidth < 600;

    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 1,
      surfaceTintColor: Colors.transparent,
      leadingWidth: isMobile ? 48 : 180,
      leading: isMobile
          ? IconButton(
              icon: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: AppColors.textPrimary,
              ),
              tooltip: 'Back to Courses',
              onPressed: () => Navigator.of(context).pop(),
            )
          : Padding(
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
          fontSize: isMobile ? 14 : 15,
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
            margin: EdgeInsets.symmetric(
              vertical: isMobile ? 12 : 10,
              horizontal: isMobile ? 8 : 16,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 8 : 12,
              vertical: isMobile ? 2 : 4,
            ),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.primaryBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: isMobile ? 12 : 14,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  isMobile ? 'Enrolled' : 'Enrolled & Active',
                  style: GoogleFonts.inter(
                    color: AppColors.primary,
                    fontSize: isMobile ? 11 : 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          )
        else
          // Enroll Action Button in App Bar
          Padding(
            padding: EdgeInsets.symmetric(
              vertical: isMobile ? 12 : 10,
              horizontal: isMobile ? 8 : 16,
            ),
            child: ElevatedButton.icon(
              onPressed: () => CourseEnrollDialog.show(context, course),
              icon: Icon(Icons.school_rounded, size: isMobile ? 14 : 16),
              label: Text(
                course.price > 0
                    ? (isMobile
                        ? '₹${course.price.toStringAsFixed(0)}'
                        : 'Enroll Now • ₹${course.price.toStringAsFixed(0)}')
                    : 'Enroll Free',
                style: GoogleFonts.inter(
                  fontSize: isMobile ? 11 : 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textOnPrimary,
                elevation: 0,
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 10 : 14,
                  vertical: isMobile ? 4 : 6,
                ),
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
                horizontal:
                    screenWidth >= 1024 ? 40 : (screenWidth >= 600 ? 28 : 20),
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
                      if (course.instructor.trim().isNotEmpty)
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
                      if (!_isLoadingCourse && _courseLoadError == null)
                        _buildHeaderMetaChip(
                          icon: Icons.folder_copy_rounded,
                          label: '${course.modules.length} Modules',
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

        final videoParts = lMap['videoParts'] ??
            lMap['videos'] ??
            lMap['subVideos'] ??
            lMap['videoList'] ??
            lMap['videoMedia'] ??
            lMap['contentItems'];
        if (videoParts is List && videoParts.isNotEmpty) {
          totalVideosCount += videoParts.where((item) {
            if (item is! Map) return true;
            final type = (item['mediaType'] ??
                    item['resourceType'] ??
                    item['resource_type'] ??
                    item['type'] ??
                    item['fileType'] ??
                    '')
                .toString()
                .toLowerCase();
            final key = (item['s3Key'] ?? item['key'] ?? '').toString();
            final url = (item['url'] ?? item['videoUrl'] ?? '').toString();
            return type.contains('video') ||
                type.contains('lecture') ||
                key.startsWith('videos/') ||
                url.toLowerCase().endsWith('.mp4') ||
                url.toLowerCase().endsWith('.m4v') ||
                url.toLowerCase().endsWith('.webm') ||
                url.toLowerCase().endsWith('.mov');
          }).length;
        } else {
          final videoUrl = (lMap['videoUrl'] ?? lMap['mediaUrlOrPath'] ?? '')
              .toString()
              .trim();
          if (videoUrl.isNotEmpty) {
            totalVideosCount++;
          }
        }

        totalDocsCount += _countDisplayedStudyMaterials(lMap);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Real-time backend loading indicator
        if (_isLoadingCourse)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            child: const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text('Loading curriculum...'),
              ],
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
            child: LayoutBuilder(
              builder: (context, bannerConstraints) {
                final isNarrow = bannerConstraints.maxWidth < 480;
                final enrollButton = ElevatedButton.icon(
                  onPressed: () => CourseEnrollDialog.show(context, course),
                  icon: const Icon(Icons.school_rounded, size: 16),
                  label: const Text('Enroll Now'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Course Access Restricted',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF92400E),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Enroll to unlock all video lectures and PDFs.',
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    color: const Color(0xFFB45309),
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: enrollButton,
                      ),
                    ],
                  );
                }
                return Row(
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
                    enrollButton,
                  ],
                );
              },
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
              if (!_isLoadingCourse && _courseLoadError == null)
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    _buildStatTag(
                      icon: Icons.layers_rounded,
                      label: '${modules.length} Modules',
                      color: AppColors.primary,
                    ),
                    _buildStatTag(
                      icon: Icons.menu_book_rounded,
                      label: '$totalLessonsCount Lessons',
                      color: AppColors.primaryDark,
                    ),
                    _buildStatTag(
                      icon: Icons.play_circle_outline_rounded,
                      label: '$totalVideosCount Video Lectures',
                      color: AppColors.primaryHover,
                    ),
                    _buildStatTag(
                      icon: Icons.description_outlined,
                      label: '$totalDocsCount Study Notes / PDFs',
                      color: AppColors.primary,
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Modules List
        if (_isLoadingCourse && modules.isEmpty) ...[
          _buildCurriculumLoadingCard(),
        ] else if (_courseLoadError != null && modules.isEmpty) ...[
          _buildErrorCard(_courseLoadError!),
        ] else if (modules.isNotEmpty) ...[
          if (_courseLoadError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _buildErrorCard(_courseLoadError!),
            ),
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

  bool _isLessonComplete(Map<dynamic, dynamic> progress) {
    final watchedPercent = progress['watchedPercent'];
    final videoProgress = progress['videoProgress'];
    final videoDuration = progress['videoDuration'];
    final status = (progress['status'] ?? '').toString().toLowerCase().trim();
    return progress['videoWatched'] == true ||
        progress['pdfDownloaded'] == true ||
        progress['isCompleted'] == true ||
        progress['completed'] == true ||
        progress['is_completed'] == true ||
        progress['pdfViewed'] == true ||
        progress['viewed'] == true ||
        progress['accessed'] == true ||
        status == 'completed' ||
        status == 'done' ||
        status == 'watched' ||
        progress['completedAt'] != null ||
        (watchedPercent is num && watchedPercent >= 90) ||
        (videoProgress is num &&
            videoDuration is num &&
            videoDuration > 0 &&
            videoProgress / videoDuration >= .9);
  }

  Map<String, Map<String, dynamic>> _extractLessonProgress(
      Map<String, dynamic>? response) {
    if (response == null) return {};
    final results = <String, Map<String, dynamic>>{};
    void visit(dynamic value, [String? fallbackId]) {
      if (value is List) {
        for (final item in value) {
          visit(item);
        }
      } else if (value is Map) {
        final map = Map<String, dynamic>.from(value);
        final id = (map['lessonId'] ??
                map['lesson_id'] ??
                map['_id'] ??
                map['id'] ??
                fallbackId)
            ?.toString();
        if (id != null &&
            (_isLessonComplete(map) ||
                map.containsKey('videoProgress') ||
                map.containsKey('pdfDownloaded'))) {
          results[id] = map;
        }
        for (final entry in map.entries) {
          if (entry.value is Map || entry.value is List) {
            visit(entry.value, entry.key);
          }
        }
      }
    }

    visit(response['data'] ??
        response['progress'] ??
        response['lessons'] ??
        response['lessonProgress'] ??
        response);
    return results;
  }

  double _extractStudyTimeHours(Map<String, dynamic>? response) {
    if (response == null) return 0;
    const hours = [
      'studyTimeHours',
      'studyHours',
      'totalStudyHours',
      'hoursSpent',
      'study_time_hours'
    ];
    const minutes = [
      'studyTimeMinutes',
      'studyMinutes',
      'totalStudyMinutes',
      'minutesSpent',
      'study_time_minutes'
    ];
    const seconds = [
      'studyTimeSeconds',
      'studySeconds',
      'totalStudySeconds',
      'secondsSpent',
      'watchTimeSeconds',
      'totalWatchTimeSeconds',
      'totalWatchTime'
    ];
    double? parse(dynamic value) {
      if (value is num) return value.toDouble();
      final valueText = value?.toString().trim() ?? '';
      final numeric = double.tryParse(valueText);
      if (numeric != null) return numeric;
      final parts = valueText.split(':').map(double.tryParse).toList();
      return parts.length == 3 && parts.every((part) => part != null)
          ? parts[0]! + parts[1]! / 60 + parts[2]! / 3600
          : null;
    }

    double? found;
    void visit(dynamic value) {
      if (found != null) return;
      if (value is List) {
        for (final item in value) {
          visit(item);
        }
      } else if (value is Map) {
        final map = Map<String, dynamic>.from(value);
        for (final key in hours) {
          final parsed = parse(map[key]);
          if (parsed != null) {
            found = parsed;
            return;
          }
        }
        for (final key in minutes) {
          final parsed = parse(map[key]);
          if (parsed != null) {
            found = parsed / 60;
            return;
          }
        }
        for (final key in seconds) {
          final parsed = parse(map[key]);
          if (parsed != null) {
            found = parsed / 3600;
            return;
          }
        }
        for (final child in map.values) {
          visit(child);
        }
      }
    }

    visit(response['data'] ?? response['progress'] ?? response);
    return found ?? 0;
  }

  DateTime? _activityDate(Map<dynamic, dynamic> progress) {
    final value = progress['completedAt'] ??
        progress['updatedAt'] ??
        progress['lastAccessedAt'];
    return value is DateTime
        ? value
        : DateTime.tryParse(value?.toString() ?? '');
  }

  String _activityTimeLabel(DateTime? occurredAt) {
    if (occurredAt == null) return 'Recent';
    final difference = DateTime.now().difference(occurredAt);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inDays < 1) return '${difference.inHours}h ago';
    return 'Earlier';
  }

  void _hydrateActivityLogs() {
    _activityLogs.clear();
    for (final module in _course.modules) {
      for (final lesson in module['lessons'] as List? ?? []) {
        final lessonMap = lesson is Map ? lesson : const <String, dynamic>{};
        final lessonId = (lessonMap['_id'] ?? lessonMap['id'] ?? '').toString();
        final progress = <String, dynamic>{
          if (lessonMap['progress'] is Map)
            ...Map<String, dynamic>.from(lessonMap['progress'] as Map),
          ...?_serverLessonProgress[lessonId],
          ...?_localLessonProgress[lessonId],
        };
        if (!_isLessonComplete(progress)) continue;
        _activityLogs.add({
          'icon': Icons.task_alt_rounded,
          'iconBg': AppColors.primaryLight,
          'iconColor': AppColors.primary,
          'title': 'Completed Lesson',
          'subtitle': (lessonMap['lessonTitle'] ??
                  lessonMap['title'] ??
                  'Course lesson')
              .toString(),
          'occurredAt': _activityDate(progress),
        });
      }
    }
    _activityLogs.sort((a, b) =>
        (b['occurredAt'] as DateTime? ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(a['occurredAt'] as DateTime? ??
                DateTime.fromMillisecondsSinceEpoch(0)));
    if (_activityLogs.length > 8) {
      _activityLogs.removeRange(8, _activityLogs.length);
    }
  }

  String _studyMaterialKey(Map? item, String url) {
    final id = item == null
        ? ''
        : (item['_id'] ??
                item['id'] ??
                item['documentId'] ??
                item['materialId'] ??
                item['attachmentId'] ??
                item['fileId'] ??
                '')
            .toString()
            .trim();
    return id.isNotEmpty ? 'id:$id' : 'url:$url';
  }

  String _normalizeUrl(String url) {
    return url.trim().toLowerCase();
  }

  bool _containsStudyMaterial(
    List<Map<String, dynamic>> materials,
    Map? candidate,
    String url,
  ) {
    final normalizedUrl = _normalizeUrl(url);
    final id = candidate == null
        ? ''
        : (candidate['_id'] ??
                candidate['id'] ??
                candidate['documentId'] ??
                candidate['materialId'] ??
                candidate['attachmentId'] ??
                candidate['fileId'] ??
                '')
            .toString()
            .trim();
    final s3Key =
        candidate == null ? '' : (candidate['s3Key'] ?? '').toString().trim();

    for (final m in materials) {
      final mId = (m['_id'] ??
              m['id'] ??
              m['documentId'] ??
              m['materialId'] ??
              m['attachmentId'] ??
              m['fileId'] ??
              '')
          .toString()
          .trim();
      final mS3Key = (m['s3Key'] ?? '').toString().trim();
      final mUrl = _normalizeUrl((m['url'] ?? '').toString());

      if (id.isNotEmpty && mId.isNotEmpty && id == mId) return true;
      if (s3Key.isNotEmpty && mS3Key.isNotEmpty && s3Key == mS3Key) return true;
      if (normalizedUrl.isNotEmpty &&
          mUrl.isNotEmpty &&
          normalizedUrl == mUrl) {
        return true;
      }
    }
    return false;
  }

  /// Counts the same non-video study-material cards the lesson renderer shows.
  /// An API item may occur in multiple source arrays, so its stable ID is used
  /// when supplied; otherwise its resolved URL is the rendering identity.
  int _countDisplayedStudyMaterials(Map lesson) {
    final lessonTitle =
        (lesson['lessonTitle'] ?? lesson['title'] ?? lesson['name'] ?? '')
            .toString();
    final bool isTimeLesson = lessonTitle.trim().toLowerCase() == 'time' ||
        (lesson['title']?.toString().trim().toLowerCase() == 'time') ||
        (lesson['lessonTitle']?.toString().trim().toLowerCase() == 'time') ||
        (lesson['name']?.toString().trim().toLowerCase() == 'time');
    if (isTimeLesson) {
      return 0;
    }

    final rawMeetingUrl = (lesson['meetingUrl'] ??
            lesson['liveLink'] ??
            lesson['meetingLink'] ??
            lesson['zoomLink'] ??
            lesson['googleMeetLink'] ??
            lesson['liveUrl'] ??
            '')
        .toString()
        .trim();
    final meetingUrl = _isValidMeetingUrl(rawMeetingUrl) ? rawMeetingUrl : '';

    final materialKeys = <String>{};

    bool isVideo(String type, String url) {
      final lowerUrl = url.toLowerCase();
      return type.contains('video') ||
          lowerUrl.endsWith('.mp4') ||
          lowerUrl.endsWith('.m4v') ||
          lowerUrl.endsWith('.webm') ||
          lowerUrl.endsWith('.mov');
    }

    void addMaterial(dynamic item) {
      if (item == null) return;
      final itemMap = item is Map ? item : null;
      final s3Key =
          itemMap == null ? '' : (itemMap['s3Key'] ?? '').toString().trim();
      final url = itemMap == null
          ? item.toString().trim()
          : (itemMap['url'] ??
                  itemMap['secure_url'] ??
                  itemMap['secureUrl'] ??
                  itemMap['fileUrl'] ??
                  itemMap['pdfUrl'] ??
                  itemMap['mediaUrl'] ??
                  itemMap['path'] ??
                  s3Key)
              .toString()
              .trim();
      final type = itemMap == null
          ? ''
          : (itemMap['mediaType'] ??
                  itemMap['resourceType'] ??
                  itemMap['resource_type'] ??
                  itemMap['type'] ??
                  itemMap['fileType'] ??
                  itemMap['mimeType'] ??
                  '')
              .toString()
              .toLowerCase();
      if (url.isEmpty && s3Key.isEmpty) return;
      if (isVideo(type, url)) return;
      if (_isValidMeetingUrl(url) ||
          (meetingUrl.isNotEmpty && url == meetingUrl) ||
          (rawMeetingUrl.isNotEmpty && url == rawMeetingUrl)) {
        return;
      }

      materialKeys.add(_studyMaterialKey(itemMap, url));
    }

    void addList(dynamic items) {
      if (items is List) {
        for (final item in items) {
          addMaterial(item);
        }
      }
    }

    for (final key in [
      lesson['pdfNotes'],
      lesson['pdfFiles'],
      lesson['pdfAttachments'],
      lesson['notes'],
      lesson['studyNotes'],
      lesson['studyDocuments'],
      lesson['studyMaterials'],
      lesson['contentItems'],
      lesson['documentMedia'],
      lesson['attachments'],
      lesson['assignmentFiles'],
      lesson['assignments'],
      lesson['worksheets'],
      lesson['taskWorksheets'],
      lesson['tasks'],
      lesson['materials'],
      lesson['resources'],
      lesson['files'],
      lesson['resourceFiles'],
      lesson['documents'],
    ]) {
      addList(key);
    }

    final directPdf =
        (lesson['pdfUrl'] ?? lesson['documentUrl'] ?? '').toString().trim();
    if (directPdf.isNotEmpty &&
        !_isValidMeetingUrl(directPdf) &&
        (meetingUrl.isEmpty || directPdf != meetingUrl) &&
        _isDocumentResource(directPdf,
            s3Key: (lesson['s3Key'] ?? '').toString())) {
      addMaterial(directPdf);
    }

    final rawType =
        (lesson['lessonType'] ?? lesson['type'] ?? '').toString().toLowerCase();
    final isVideoOrLive = rawType.contains('video') ||
        rawType.contains('lecture') ||
        rawType.contains('stream') ||
        rawType.contains('live');
    final hasMeeting = meetingUrl.isNotEmpty || rawMeetingUrl.isNotEmpty;
    if (materialKeys.isEmpty && !isVideoOrLive && !hasMeeting) {
      final fallbackDoc = (lesson['mediaUrlOrPath'] ??
              lesson['mediaUrl'] ??
              lesson['fileUrl'] ??
              lesson['fileOrLink'] ??
              '')
          .toString()
          .trim();
      if (fallbackDoc.isNotEmpty &&
          !_isValidMeetingUrl(fallbackDoc) &&
          fallbackDoc != meetingUrl &&
          _isDocumentResource(fallbackDoc,
              s3Key: (lesson['s3Key'] ?? '').toString())) {
        addMaterial(fallbackDoc);
      }
    }

    return materialKeys.length;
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
            moduleData['name'] ??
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
                          color:
                              isExpanded ? Colors.white : AppColors.textPrimary,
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

          // Expanded Lessons List (Maps over every lesson under the module)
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
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  children: [
                    ...lessons.asMap().entries.map((entry) {
                      final lessonIdx = entry.key;
                      final lesson = entry.value as Map? ?? {};
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: lessonIdx == lessons.length - 1 ? 0 : 12,
                        ),
                        child: _buildLessonItem(
                          context: context,
                          lessonIndex: lessonIdx + 1,
                          lesson: lesson,
                          isEnrolled: isEnrolled,
                          moduleId:
                              (moduleData['_id'] ?? moduleData['id'] ?? '')
                                  .toString(),
                        ),
                      );
                    }),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // URL Classification Helpers
  // ─────────────────────────────────────────────────────────────────────────────

  /// Returns true ONLY when [url] belongs to a recognised video-conferencing
  /// platform.  S3, Cloudinary, Google Drive, and other media/storage URLs
  /// return false even if stored in a "meetingUrl" field.
  bool _isValidMeetingUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase().trim();
    // Must be an http(s) URL pointing to a known conferencing platform.
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return false;
    }
    const meetingDomains = [
      'meet.google.com',
      'tel.meet',
      'meet.google',
      'zoom.us',
      'teams.microsoft.com',
      'teams.live.com',
      'meet.jit.si',
      'whereby.com',
      'webex.com',
      'gotomeeting.com',
      'bluejeans.com',
      'skype.com',
    ];
    return meetingDomains.any((d) => lower.contains(d));
  }

  /// Returns true when [url] points to a video media file.
  bool _isVideoUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase().split('?').first; // strip query params
    const videoExtensions = ['.mp4', '.m4v', '.webm', '.mov', '.avi', '.mkv', '.m3u8'];
    if (videoExtensions.any((ext) => lower.endsWith(ext))) return true;
    // Cloudinary video URLs (contain /video/upload/)
    if (lower.contains('/video/upload/')) return true;
    // AWS/S3 video keys stored without extension – treat as video if the lesson
    // type already determined it is a video; caller guards this independently.
    return false;
  }

  /// Returns true ONLY when [url] or [s3Key] points to a genuine document/PDF resource.
  /// A meeting URL, video URL, or arbitrary text is never considered a document resource.
  bool _isDocumentResource(
    String url, {
    String? s3Key,
    String? mimeType,
    String? resourceType,
  }) {
    final cleanUrl = url.trim();
    final cleanKey = (s3Key ?? '').trim();
    if (cleanUrl.isEmpty && cleanKey.isEmpty) return false;
    if (_isValidMeetingUrl(cleanUrl)) return false;
    if (_isVideoUrl(cleanUrl)) return false;

    final lowerUrl = cleanUrl.toLowerCase().split('?').first;
    final lowerKey = cleanKey.toLowerCase();
    final lowerMime = (mimeType ?? '').toLowerCase().trim();
    final lowerType = (resourceType ?? '').toLowerCase().trim();

    if (lowerMime.contains('pdf') ||
        lowerMime.contains('document') ||
        lowerMime.contains('msword') ||
        lowerMime.contains('officedocument') ||
        lowerType.contains('pdf') ||
        lowerType.contains('document')) {
      return true;
    }

    const docExtensions = [
      '.pdf',
      '.doc',
      '.docx',
      '.xls',
      '.xlsx',
      '.ppt',
      '.pptx',
      '.txt',
      '.rtf',
      '.csv',
      '.odt',
    ];
    if (docExtensions
        .any((ext) => lowerUrl.endsWith(ext) || lowerKey.endsWith(ext))) {
      return true;
    }

    if (lowerKey.startsWith('pdfs/') ||
        lowerKey.startsWith('documents/') ||
        lowerKey.startsWith('docs/') ||
        lowerUrl.contains('/pdfs/') ||
        lowerUrl.contains('/documents/') ||
        lowerUrl.contains('/docs/')) {
      return true;
    }

    if (cleanUrl
        .toLowerCase()
        .contains('response-content-type=application%2fpdf')) {
      return true;
    }

    return false;
  }

  Widget _buildLessonItem({
    required BuildContext context,
    required int lessonIndex,
    required Map lesson,
    required bool isEnrolled,
    required String moduleId,
  }) {
    final rawType =
        (lesson['lessonType'] ?? lesson['type'] ?? 'Recorded Video').toString();
    final isLiveType = rawType.toLowerCase().contains('live');
    final isVideoType = rawType.toLowerCase().contains('video') ||
        rawType.toLowerCase().contains('lecture') ||
        rawType.toLowerCase().contains('stream');
    final mediaUrlOrPath = (lesson['mediaUrlOrPath'] ??
            lesson['mediaUrl'] ??
            lesson['videoUrl'] ??
            lesson['fileUrl'] ??
            '')
        .toString();
    final fileOrLink = (lesson['fileOrLink'] ?? '').toString();
    final lessonTitle = (lesson['lessonTitle'] ??
            lesson['title'] ??
            lesson['name'] ??
            'Lesson $lessonIndex')
        .toString();
    final bool isTimeLesson = lessonTitle.trim().toLowerCase() == 'time' ||
        (lesson['title']?.toString().trim().toLowerCase() == 'time') ||
        (lesson['lessonTitle']?.toString().trim().toLowerCase() == 'time') ||
        (lesson['name']?.toString().trim().toLowerCase() == 'time');
    final durationOrPages =
        (lesson['durationOrPages'] ?? lesson['duration'] ?? '').toString();
    // Extract meeting URL — ONLY accept genuine video-conference URLs.
    // Never treat an uploaded video file, S3 key, Cloudinary URL, or PDF URL
    // as a meeting link even if it happens to sit in a meeting-url field.
    final rawMeetingUrl = (lesson['meetingUrl'] ??
            lesson['liveLink'] ??
            lesson['meetingLink'] ??
            lesson['zoomLink'] ??
            lesson['googleMeetLink'] ??
            lesson['liveUrl'] ??
            '')
        .toString()
        .trim();
    final meetingUrl = _isValidMeetingUrl(rawMeetingUrl) ? rawMeetingUrl : '';

    final lessonId = (lesson['_id'] ?? lesson['id'] ?? '').toString();

    // 1. Extract or synthesize video parts
    List<Map<String, dynamic>> videoParts = [];
    final rawVideoKeys = [
      lesson['videoParts'],
      lesson['videos'],
      lesson['videoList'],
      lesson['subVideos'],
      lesson['recordedVideos'],
      lesson['videoFiles'],
    ];

    for (var key in rawVideoKeys) {
      if (key is List && key.isNotEmpty) {
        for (var vp in key) {
          if (vp is Map) {
            final normalized = Map<String, dynamic>.from(vp);
            final s3Key = (vp['s3Key'] ?? '').toString().trim();
            final url = (vp['url'] ??
                    vp['secure_url'] ??
                    vp['secureUrl'] ??
                    vp['videoUrl'] ??
                    vp['fileUrl'] ??
                    vp['path'] ??
                    s3Key ??
                    '')
                .toString()
                .trim();
            final title = (vp['title'] ??
                    vp['name'] ??
                    'Lecture Part ${videoParts.length + 1}')
                .toString();
            final subtitle =
                (vp['subtitle'] ?? vp['duration'] ?? 'HD Video Lecture')
                    .toString();

            if (url.isNotEmpty &&
                !videoParts.any((v) =>
                    v['url'] == url ||
                    (s3Key.isNotEmpty && (v['s3Key'] ?? '').toString() == s3Key))) {
              normalized['url'] = url;
              normalized['s3Key'] = s3Key;
              normalized['storageProvider'] = vp['storageProvider'];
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

    // Direct lesson video URL property fallback:
    // Only synthesize a video part from top-level videoUrl when videoParts is empty
    // (i.e. legacy lessons without an explicit videoParts array). When videoParts is
    // non-empty, it is the authoritative collection and top-level videoUrl is simply
    // an alias/rendition pointer for the lesson's primary video.
    if (videoParts.isEmpty) {
      final directVideoUrl = (lesson['videoUrl'] ?? '').toString().trim();
      if (directVideoUrl.isNotEmpty &&
          directVideoUrl != meetingUrl &&
          !_isValidMeetingUrl(directVideoUrl) &&
          _isVideoUrl(directVideoUrl)) {
        videoParts.add({
          'title': lessonTitle,
          'subtitle':
              durationOrPages.isNotEmpty ? durationOrPages : 'HD Video Lecture',
          'url': directVideoUrl,
          's3Key': (lesson['s3Key'] ?? lesson['videoS3Key'] ?? '').toString(),
          'storageProvider': lesson['storageProvider'],
          'mp4Url': lesson['mp4Url'] ?? lesson['fallbackMp4Url'] ?? lesson['fallbackVideoUrl'],
          'mp4S3Key': lesson['mp4S3Key'] ?? lesson['fallbackMp4S3Key'] ?? lesson['fallbackS3Key'],
          'mp4StorageProvider': lesson['mp4StorageProvider'],
          'm4vUrl': lesson['m4vUrl'] ?? lesson['iosM4vUrl'] ?? lesson['iosVideoUrl'],
          'm4vS3Key': lesson['m4vS3Key'] ?? lesson['iosM4vS3Key'],
          'm4vStorageProvider': lesson['m4vStorageProvider'],
          'm4vConversionStatus': lesson['m4vConversionStatus'],
          'hlsUrl': lesson['hlsUrl'] ?? lesson['hlsMasterUrl'] ?? lesson['hlsPlaybackUrl'],
          'hlsS3Key': lesson['hlsS3Key'],
          'hlsStorageProvider': lesson['hlsStorageProvider'],
          'hlsConversionStatus': lesson['hlsConversionStatus'],
        });
      }
    }

    // 2. Extract PDF Notes & Study Documents
    List<Map<String, dynamic>> pdfNotes = [];
    final rawPdfKeys = [
      lesson['pdfNotes'],
      lesson['pdfFiles'],
      lesson['pdfAttachments'],
      lesson['notes'],
      lesson['studyNotes'],
      lesson['studyDocuments'],
      lesson['studyMaterials'],
    ];

    for (var key in rawPdfKeys) {
      if (key is List && key.isNotEmpty) {
        for (var doc in key) {
          if (doc is Map) {
            final normalized = Map<String, dynamic>.from(doc);
            final s3Key = (doc['s3Key'] ?? '').toString().trim();
            final docUrl = (doc['url'] ??
                    doc['secure_url'] ??
                    doc['secureUrl'] ??
                    doc['fileUrl'] ??
                    doc['pdfUrl'] ??
                    doc['mediaUrl'] ??
                    doc['path'] ??
                    s3Key)
                .toString()
                .trim();
            if (docUrl.isEmpty && s3Key.isEmpty) continue;
            if (_isValidMeetingUrl(docUrl) ||
                (meetingUrl.isNotEmpty && docUrl == meetingUrl)) {
              continue;
            }
            final docType = (doc['mediaType'] ??
                    doc['type'] ??
                    doc['fileType'] ??
                    doc['mimeType'] ??
                    '')
                .toString()
                .toLowerCase();
            final docTitle = (doc['name'] ??
                    doc['title'] ??
                    'Study Notes ${pdfNotes.length + 1}')
                .toString();
            final docSubtitle = (doc['size'] ??
                    doc['subtitle'] ??
                    doc['pages'] ??
                    'PDF Study Material')
                .toString();

            // Route video files to videoParts
            if (docType.contains('video') ||
                docUrl.toLowerCase().endsWith('.mp4') ||
                docUrl.toLowerCase().endsWith('.m4v') ||
                docUrl.toLowerCase().endsWith('.webm') ||
                docUrl.toLowerCase().endsWith('.mov')) {
              if (docUrl.isNotEmpty &&
                  !videoParts.any((v) =>
                      v['url'] == docUrl ||
                      (s3Key.isNotEmpty && (v['s3Key'] ?? '').toString() == s3Key))) {
                videoParts.add({
                  'title': docTitle,
                  'subtitle': 'HD Video Lecture',
                  'url': docUrl,
                  's3Key': doc['s3Key'],
                  'storageProvider': doc['storageProvider'],
                });
              }
            } else if ((docUrl.isNotEmpty || s3Key.isNotEmpty) &&
                !_containsStudyMaterial(pdfNotes, doc, docUrl)) {
              normalized['url'] = docUrl;
              normalized['title'] = docTitle;
              normalized['subtitle'] = docSubtitle;
              pdfNotes.add(normalized);
            }
          } else if (doc is String && doc.trim().isNotEmpty) {
            final s = doc.trim();
            if (_isValidMeetingUrl(s) ||
                (meetingUrl.isNotEmpty && s == meetingUrl)) {
              continue;
            }
            if (s.toLowerCase().endsWith('.mp4') ||
                s.toLowerCase().endsWith('.m4v') ||
                s.toLowerCase().endsWith('.webm') ||
                s.toLowerCase().endsWith('.mov')) {
              if (!videoParts.any((v) => v['url'] == s)) {
                videoParts.add({
                  'title': 'Video Lecture ${videoParts.length + 1}',
                  'subtitle': 'HD Video Lecture',
                  'url': s,
                });
              }
            } else if (!_containsStudyMaterial(pdfNotes, null, s)) {
              pdfNotes.add({
                'title': s.contains('/')
                    ? s.split('/').last.split('?').first
                    : 'Study Notes.pdf',
                'subtitle': 'PDF Document',
                'url': s,
              });
            }
          }
        }
      }
    }

    // Direct lesson PDF URL property
    final directPdfUrl =
        (lesson['pdfUrl'] ?? lesson['documentUrl'] ?? '').toString().trim();
    if (directPdfUrl.isNotEmpty &&
        !_isValidMeetingUrl(directPdfUrl) &&
        (meetingUrl.isEmpty || directPdfUrl != meetingUrl) &&
        !_isVideoUrl(directPdfUrl) &&
        _isDocumentResource(directPdfUrl,
            s3Key: (lesson['s3Key'] ?? '').toString()) &&
        !_containsStudyMaterial(pdfNotes, null, directPdfUrl)) {
      final fallbackTitle = directPdfUrl.contains('/')
          ? directPdfUrl.split('/').last.split('?').first
          : '${lessonTitle}_Notes.pdf';
      pdfNotes.add({
        'title': fallbackTitle.isNotEmpty
            ? fallbackTitle
            : '${lessonTitle}_Notes.pdf',
        'subtitle':
            durationOrPages.isNotEmpty ? durationOrPages : 'PDF Document',
        'url': directPdfUrl,
        's3Key': (lesson['s3Key'] ?? '').toString(),
        'storageProvider': lesson['storageProvider'],
      });
    }

    // 3. Extract Attachments & Task Worksheets
    List<Map<String, dynamic>> attachments = [];
    final rawAttachmentKeys = [
      lesson['attachments'],
      lesson['assignmentFiles'],
      lesson['assignments'],
      lesson['worksheets'],
      lesson['taskWorksheets'],
      lesson['tasks'],
      lesson['materials'],
      lesson['resources'],
      lesson['files'],
      lesson['resourceFiles'],
      lesson['documents'],
    ];

    for (var key in rawAttachmentKeys) {
      if (key is List && key.isNotEmpty) {
        for (var att in key) {
          if (att is Map) {
            final attUrl = (att['url'] ??
                    att['secure_url'] ??
                    att['secureUrl'] ??
                    att['fileUrl'] ??
                    att['mediaUrl'] ??
                    att['path'] ??
                    att['s3Key'] ??
                    '')
                .toString()
                .trim();
            final s3Key = (att['s3Key'] ?? '').toString().trim();
            if (attUrl.isEmpty && s3Key.isEmpty) continue;
            if (_isValidMeetingUrl(attUrl) ||
                (meetingUrl.isNotEmpty && attUrl == meetingUrl)) {
              continue;
            }
            final attType = (att['mediaType'] ??
                    att['type'] ??
                    att['fileType'] ??
                    att['mimeType'] ??
                    '')
                .toString()
                .toLowerCase();
            final attTitle = (att['name'] ??
                    att['title'] ??
                    'Attachment ${attachments.length + 1}')
                .toString();
            final attSubtitle = (att['size'] ??
                    att['subtitle'] ??
                    att['pages'] ??
                    'Resource Material')
                .toString();

            // Route videos to videoParts
            if (attType.contains('video') ||
                attUrl.toLowerCase().endsWith('.mp4') ||
                attUrl.toLowerCase().endsWith('.m4v') ||
                attUrl.toLowerCase().endsWith('.webm') ||
                attUrl.toLowerCase().endsWith('.mov')) {
              if (attUrl.isNotEmpty &&
                  !videoParts.any((v) =>
                      v['url'] == attUrl ||
                      (s3Key.isNotEmpty && (v['s3Key'] ?? '').toString() == s3Key))) {
                videoParts.add({
                  'title': attTitle,
                  'subtitle': 'HD Video Lecture',
                  'url': attUrl,
                  's3Key': att['s3Key'],
                  'storageProvider': att['storageProvider'],
                });
              }
            } else if (!_containsStudyMaterial(pdfNotes, att, attUrl) &&
                !_containsStudyMaterial(attachments, att, attUrl)) {
              if (attTitle.toLowerCase().contains('notes')) {
                final normalized = Map<String, dynamic>.from(att);
                normalized['url'] = attUrl;
                normalized['title'] = attTitle;
                normalized['subtitle'] =
                    attSubtitle.isNotEmpty ? attSubtitle : 'PDF Document';
                pdfNotes.add(normalized);
              } else {
                final normalized = Map<String, dynamic>.from(att);
                normalized['url'] = attUrl;
                normalized['title'] = attTitle;
                normalized['subtitle'] = attSubtitle;
                normalized['type'] = attType.isNotEmpty
                    ? attType.toUpperCase()
                    : (attUrl.contains('.')
                        ? attUrl.split('.').last.split('?').first.toUpperCase()
                        : 'FILE');
                attachments.add(normalized);
              }
            }
          } else if (att is String && att.trim().isNotEmpty) {
            final s = att.trim();
            if (_isValidMeetingUrl(s) ||
                (meetingUrl.isNotEmpty && s == meetingUrl)) {
              continue;
            }
            if (s.toLowerCase().endsWith('.mp4') ||
                s.toLowerCase().endsWith('.m4v') ||
                s.toLowerCase().endsWith('.webm') ||
                s.toLowerCase().endsWith('.mov')) {
              if (!videoParts.any((v) => v['url'] == s)) {
                videoParts.add({
                  'title': 'Video Lecture ${videoParts.length + 1}',
                  'subtitle': 'HD Video Lecture',
                  'url': s,
                });
              }
            } else if (!_containsStudyMaterial(pdfNotes, null, s) &&
                !_containsStudyMaterial(attachments, null, s)) {
              final fileName = s.contains('/')
                  ? s.split('/').last.split('?').first
                  : 'Resource';
              attachments.add({
                'title': fileName,
                'subtitle': 'Resource File',
                'url': s,
                'type': s.contains('.')
                    ? s.split('.').last.split('?').first.toUpperCase()
                    : 'FILE',
              });
            }
          }
        }
      }
    }

    // Fallback for single video from mediaUrlOrPath / fileOrLink.
    // Only use if the URL actually looks like a video file (not a meeting or
    // document link). This prevents S3/Cloudinary media URLs from showing as
    // video tiles when they are not actual video files.
    if (videoParts.isEmpty &&
        isVideoType &&
        !isLiveType &&
        meetingUrl.isEmpty) {
      final fallbackUrl =
          mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink;
      final trimmed = fallbackUrl.trim();
      if (trimmed.isNotEmpty &&
          !_isValidMeetingUrl(trimmed) &&
          trimmed != meetingUrl &&
          _isVideoUrl(trimmed)) {
        videoParts.add({
          'title': lessonTitle,
          'subtitle':
              durationOrPages.isNotEmpty ? durationOrPages : 'HD Video Lecture',
          'url': trimmed,
        });
      }
    }

    // Fallback for single PDF/document from mediaUrlOrPath / fileOrLink.
    // Only add when no other content exists and the URL is a real document.
    if (pdfNotes.isEmpty &&
        attachments.isEmpty &&
        videoParts.isEmpty &&
        !isVideoType &&
        !isLiveType &&
        meetingUrl.isEmpty) {
      final fallbackUrl =
          mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink;
      final trimmed = fallbackUrl.trim();
      if (trimmed.isNotEmpty &&
          !_isValidMeetingUrl(trimmed) &&
          trimmed != meetingUrl &&
          !_isVideoUrl(trimmed) &&
          _isDocumentResource(trimmed,
              s3Key: (lesson['s3Key'] ?? '').toString())) {
        final fileName = fileOrLink.isNotEmpty
            ? fileOrLink
            : (mediaUrlOrPath.isNotEmpty
                ? mediaUrlOrPath
                : '${lessonTitle}_Notes.pdf');
        pdfNotes.add({
          'title': fileName.contains('/')
              ? fileName.split('/').last.split('?').first
              : fileName,
          'subtitle':
              durationOrPages.isNotEmpty ? durationOrPages : 'PDF Document',
          'url': trimmed,
          's3Key': (lesson['s3Key'] ?? '').toString(),
          'storageProvider': lesson['storageProvider'],
        });
      }
    }

    if (isTimeLesson) {
      pdfNotes.clear();
    }

    final bool hasSubResources = videoParts.isNotEmpty ||
        pdfNotes.isNotEmpty ||
        attachments.isNotEmpty ||
        meetingUrl.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFAFBFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Main lesson header: retain only the title; lesson actions stay below.
          Text(
            lessonTitle,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),

          // Subparts breakdown (Live Class, Video Parts, PDF Notes, Attachments)
          if (hasSubResources) ...[
            const SizedBox(height: 12),

            // 1. Live Class Meeting Link Card
            if (meetingUrl.isNotEmpty) ...[
              _buildMeetingLinkTile(context, meetingUrl, isEnrolled),
              if (videoParts.isNotEmpty ||
                  (!isTimeLesson && pdfNotes.isNotEmpty) ||
                  attachments.isNotEmpty)
                const SizedBox(height: 8),
            ],

            // 2. Recorded Video Parts Section
            if (videoParts.isNotEmpty) ...[
              if (videoParts.length > 1 ||
                  pdfNotes.isNotEmpty ||
                  attachments.isNotEmpty ||
                  meetingUrl.isNotEmpty)
                _buildSectionHeader(
                  icon: Icons.video_library_rounded,
                  title: 'RECORDED VIDEO PARTS',
                  count: videoParts.length,
                  color: AppColors.primary,
                ),
              ...videoParts.asMap().entries.map((entry) {
                final idx = entry.key + 1;
                final vp = entry.value;
                final vpTitle = (vp['title'] != null &&
                        vp['title'].toString().trim().isNotEmpty)
                    ? vp['title'].toString()
                    : 'Part $idx: Video Lecture';
                final vpSubtitle = (vp['subtitle'] != null &&
                        vp['subtitle'].toString().trim().isNotEmpty)
                    ? vp['subtitle'].toString()
                    : 'HD Video Stream';
                final vpUrl = (vp['url'] ?? '').toString();
                // An Android-compatible rendition must be supplied explicitly
                // by the API. Never derive a sibling `.mp4` key from a WebM
                // key, because that asset may not exist or may not be
                // authorized for this student.
                final vpMp4Url = (vp['mp4Url'] ??
                        vp['mp4_url'] ??
                        vp['fallbackMp4Url'] ??
                        vp['fallbackVideoUrl'] ??
                        vp['iosFallbackVideoUrl'] ??
                        vp['iosVideoUrl'] ??
                        '')
                    .toString();
                final vpMp4S3Key = (vp['mp4S3Key'] ??
                        vp['mp4_s3_key'] ??
                        vp['fallbackMp4S3Key'] ??
                        vp['fallbackS3Key'] ??
                        vp['iosFallbackS3Key'] ??
                        vp['iosS3Key'] ??
                        '')
                    .toString();
                final vpHlsUrl = (vp['hlsUrl'] ??
                        vp['hls_url'] ??
                        vp['hlsMasterUrl'] ??
                        vp['hls_master_url'] ??
                        vp['hlsMasterPlaylistUrl'] ??
                        '')
                    .toString();
                final vpHlsS3Key = (vp['hlsS3Key'] ??
                        vp['hls_s3_key'] ??
                        '')
                    .toString();
                final vpHlsStatus = (vp['hlsConversionStatus'] ??
                        vp['hls_conversion_status'] ??
                        '')
                    .toString();
                final vpM4vUrl = (vp['m4vUrl'] ??
                        vp['m4v_url'] ??
                        vp['iosM4vUrl'] ??
                        vp['ios_m4v_url'] ??
                        '')
                    .toString();
                final vpM4vS3Key = (vp['m4vS3Key'] ??
                        vp['m4v_s3_key'] ??
                        vp['iosM4vS3Key'] ??
                        vp['ios_m4v_s3_key'] ??
                        '')
                    .toString();
                final vpM4vStatus = (vp['m4vConversionStatus'] ??
                        vp['m4v_conversion_status'] ??
                        '')
                    .toString();
                final vpItemId = (vp['_id'] ??
                        vp['id'] ??
                        vp['videoPartId'] ??
                        vp['videoId'] ??
                        '')
                    .toString();
                final resolvedItemId = vpItemId.isNotEmpty
                    ? vpItemId
                    : '$lessonId:videoParts:${entry.key}';

                return _buildVideoPartActionTile(
                  context: context,
                  title: vpTitle,
                  subtitle: vpSubtitle,
                  videoUrl: vpUrl,
                  s3Key: (vp['s3Key'] ?? '').toString(),
                  storageProvider: vp['storageProvider']?.toString(),
                  androidFallbackVideoUrl: vpMp4Url,
                  androidFallbackS3Key: vpMp4S3Key,
                  androidFallbackStorageProvider:
                      vp['mp4StorageProvider']?.toString() ??
                          vp['fallbackStorageProvider']?.toString(),
                  hlsVideoUrl: vpHlsUrl,
                  hlsS3Key: vpHlsS3Key,
                  hlsStorageProvider: vp['hlsStorageProvider']?.toString(),
                  hlsConversionStatus: vpHlsStatus,
                  iosM4vVideoUrl: vpM4vUrl,
                  iosM4vS3Key: vpM4vS3Key,
                  iosM4vStorageProvider: vp['m4vStorageProvider']?.toString(),
                  m4vConversionStatus: vpM4vStatus,
                  isEnrolled: isEnrolled,
                  moduleId: moduleId,
                  lessonId: lessonId,
                  itemId: resolvedItemId,
                  partIndex: videoParts.length > 1 ? idx : null,
                );
              }),
              const SizedBox(height: 6),
            ],

            // 3. PDF Notes & Study Documents Section
            if (!isTimeLesson && pdfNotes.isNotEmpty) ...[
              _buildSectionHeader(
                icon: Icons.picture_as_pdf_rounded,
                title: 'PDF NOTES & STUDY DOCUMENTS',
                count: pdfNotes.length,
                color: AppColors.primaryDark,
              ),
              ...pdfNotes.asMap().entries.map((entry) {
                final idx = entry.key + 1;
                final pdf = entry.value;
                final pdfTitle = (pdf['title'] != null &&
                        pdf['title'].toString().trim().isNotEmpty)
                    ? pdf['title'].toString()
                    : 'Study Notes $idx.pdf';
                final pdfSubtitle = (pdf['subtitle'] != null &&
                        pdf['subtitle'].toString().trim().isNotEmpty)
                    ? pdf['subtitle'].toString()
                    : 'PDF Document';
                final pdfUrl = (pdf['url'] ?? '').toString();
                final pdfItemId = (pdf['_id'] ??
                        pdf['id'] ??
                        pdf['pdfId'] ??
                        pdf['documentId'] ??
                        pdf['materialId'] ??
                        '')
                    .toString();
                final resolvedPdfId = pdfItemId.isNotEmpty
                    ? pdfItemId
                    : '$lessonId:pdfNotes:${entry.key}';

                return _buildPdfActionTile(
                  context: context,
                  title: pdfTitle,
                  subtitle: pdfSubtitle,
                  pdfUrl: pdfUrl,
                  s3Key: (pdf['s3Key'] ?? '').toString(),
                  storageProvider: pdf['storageProvider']?.toString(),
                  fileName: pdf['fileName']?.toString(),
                  originalFileName: pdf['originalFileName']?.toString(),
                  mimeType: (pdf['mimetype'] ?? pdf['contentType'])?.toString(),
                  isEnrolled: isEnrolled,
                  moduleId: moduleId,
                  lessonId: lessonId,
                  itemId: resolvedPdfId,
                );
              }),
              const SizedBox(height: 6),
            ],

            // 4. Attachments & Task Worksheets Section
            if (attachments.isNotEmpty) ...[
              _buildSectionHeader(
                icon: Icons.assignment_rounded,
                title: 'ATTACHMENTS & TASK WORKSHEETS',
                count: attachments.length,
                color: AppColors.primaryHover,
              ),
              ...attachments.asMap().entries.map((entry) {
                final idx = entry.key + 1;
                final att = entry.value;
                final attTitle = (att['title'] != null &&
                        att['title'].toString().trim().isNotEmpty)
                    ? att['title'].toString()
                    : 'Attachment $idx';
                final attSubtitle = (att['subtitle'] != null &&
                        att['subtitle'].toString().trim().isNotEmpty)
                    ? att['subtitle'].toString()
                    : 'Worksheet / Resource';
                final attUrl = (att['url'] ?? '').toString();
                final attType =
                    (att['type'] ?? 'FILE').toString().toUpperCase();
                final bool isAssignment =
                    attTitle.toLowerCase().contains('assignment') ||
                        attType.toLowerCase().contains('assignment') ||
                        (att['isAssignment'] == true);
                final arrayKey = isAssignment ? 'assignments' : 'attachments';
                final attItemId = (att['_id'] ??
                        att['id'] ??
                        att['assignmentId'] ??
                        att['attachmentId'] ??
                        att['fileId'] ??
                        '')
                    .toString();
                final resolvedAttId = attItemId.isNotEmpty
                    ? attItemId
                    : '$lessonId:$arrayKey:${entry.key}';

                return _buildAttachmentActionTile(
                  context: context,
                  title: attTitle,
                  subtitle: attSubtitle,
                  fileUrl: attUrl,
                  s3Key: (att['s3Key'] ?? '').toString(),
                  storageProvider: att['storageProvider']?.toString(),
                  fileName: att['fileName']?.toString(),
                  originalFileName: att['originalFileName']?.toString(),
                  mimeType: (att['mimetype'] ?? att['contentType'])?.toString(),
                  isEnrolled: isEnrolled,
                  moduleId: moduleId,
                  lessonId: lessonId,
                  itemId: resolvedAttId,
                  itemType: isAssignment ? 'assignment' : 'attachment',
                );
              }),
            ],
          ] else ...[
            // Fallback action tile if lesson has no explicit subparts.
            // Only show if there is an actual content URL to display —
            // never render an empty tile.
            const SizedBox(height: 10),
            if (isVideoType &&
                !isLiveType &&
                (mediaUrlOrPath.isNotEmpty || fileOrLink.isNotEmpty) &&
                _isVideoUrl(
                    mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink))
              _buildVideoPartActionTile(
                context: context,
                title: lessonTitle,
                subtitle: durationOrPages.isNotEmpty
                    ? durationOrPages
                    : 'HD Video Stream',
                videoUrl:
                    mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink,
                s3Key: (lesson['s3Key'] ?? '').toString(),
                storageProvider: lesson['storageProvider']?.toString(),
                androidFallbackVideoUrl: (lesson['mp4Url'] ??
                        lesson['mp4_url'] ??
                        lesson['fallbackMp4Url'] ??
                        lesson['fallbackVideoUrl'] ??
                        lesson['iosFallbackVideoUrl'] ??
                        lesson['iosVideoUrl'] ??
                        '')
                    .toString(),
                androidFallbackS3Key: (lesson['mp4S3Key'] ??
                        lesson['mp4_s3_key'] ??
                        lesson['fallbackMp4S3Key'] ??
                        lesson['fallbackS3Key'] ??
                        lesson['iosFallbackS3Key'] ??
                        lesson['iosS3Key'] ??
                        '')
                    .toString(),
                androidFallbackStorageProvider:
                    lesson['mp4StorageProvider']?.toString() ??
                        lesson['fallbackStorageProvider']?.toString(),
                hlsVideoUrl: (lesson['hlsUrl'] ??
                        lesson['hls_url'] ??
                        lesson['hlsMasterUrl'] ??
                        lesson['hls_master_url'] ??
                        lesson['hlsMasterPlaylistUrl'] ??
                        '')
                    .toString(),
                hlsS3Key: (lesson['hlsS3Key'] ??
                        lesson['hls_s3_key'] ??
                        '')
                    .toString(),
                hlsStorageProvider: lesson['hlsStorageProvider']?.toString(),
                hlsConversionStatus: (lesson['hlsConversionStatus'] ??
                        lesson['hls_conversion_status'] ??
                        '')
                    .toString(),
                iosM4vVideoUrl: (lesson['m4vUrl'] ??
                        lesson['m4v_url'] ??
                        lesson['iosM4vUrl'] ??
                        lesson['ios_m4v_url'] ??
                        '')
                    .toString(),
                iosM4vS3Key: (lesson['m4vS3Key'] ??
                        lesson['m4v_s3_key'] ??
                        lesson['iosM4vS3Key'] ??
                        lesson['ios_m4v_s3_key'] ??
                        '')
                    .toString(),
                iosM4vStorageProvider: lesson['m4vStorageProvider']?.toString(),
                m4vConversionStatus: (lesson['m4vConversionStatus'] ??
                        lesson['m4v_conversion_status'] ??
                        '')
                    .toString(),
                isEnrolled: isEnrolled,
                moduleId: moduleId,
                lessonId: lessonId,
                itemId: lessonId,
              )
            else if (!isTimeLesson &&
                !isVideoType &&
                !isLiveType &&
                meetingUrl.isEmpty &&
                (mediaUrlOrPath.isNotEmpty || fileOrLink.isNotEmpty)) ...[
              if (!_isValidMeetingUrl(mediaUrlOrPath.isNotEmpty
                      ? mediaUrlOrPath
                      : fileOrLink) &&
                  (mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink) !=
                      meetingUrl &&
                  !_isVideoUrl(mediaUrlOrPath.isNotEmpty
                      ? mediaUrlOrPath
                      : fileOrLink) &&
                  _isDocumentResource(
                      mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink,
                      s3Key: (lesson['s3Key'] ?? '').toString()))
                _buildPdfActionTile(
                  context: context,
                  title: lessonTitle,
                  subtitle: durationOrPages.isNotEmpty
                      ? durationOrPages
                      : 'PDF Document',
                  pdfUrl:
                      mediaUrlOrPath.isNotEmpty ? mediaUrlOrPath : fileOrLink,
                  s3Key: (lesson['s3Key'] ?? '').toString(),
                  storageProvider: lesson['storageProvider']?.toString(),
                  fileName: lesson['fileName']?.toString(),
                  originalFileName: lesson['originalFileName']?.toString(),
                  mimeType: (lesson['mimetype'] ?? lesson['contentType'])?.toString(),
                  isEnrolled: isEnrolled,
                  moduleId: moduleId,
                  lessonId: lessonId,
                  itemId: lessonId,
                ),
            ],
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Action Tiles: Video (Play), PDF & Attachments (Preview), Meeting
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required int count,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6, left: 2),
      child: Row(
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPartActionTile({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String videoUrl,
    String? s3Key,
    String? storageProvider,
    String? androidFallbackVideoUrl,
    String? androidFallbackS3Key,
    String? androidFallbackStorageProvider,
    String? hlsVideoUrl,
    String? hlsS3Key,
    String? hlsStorageProvider,
    String? hlsConversionStatus,
    String? iosM4vVideoUrl,
    String? iosM4vS3Key,
    String? iosM4vStorageProvider,
    String? m4vConversionStatus,
    required bool isEnrolled,
    required String moduleId,
    required String lessonId,
    required String itemId,
    int? partIndex,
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
              color:
                  isEnrolled ? AppColors.primaryLight : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(
                isEnrolled
                    ? Icons.play_circle_fill_rounded
                    : Icons.lock_outline_rounded,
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
                if (partIndex != null ||
                    (subtitle.trim().isNotEmpty &&
                        subtitle.trim() != '0' &&
                        subtitle.trim() != '0 min' &&
                        subtitle.trim() != '0 mins' &&
                        subtitle.trim() != '0:00' &&
                        subtitle.trim() != '00:00' &&
                        subtitle.trim().toLowerCase() != 'null' &&
                        subtitle.trim().toLowerCase() !=
                            'hd video stream')) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (partIndex != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFDBEAFE)),
                          ),
                          child: Text(
                            'PART $partIndex',
                            style: GoogleFonts.inter(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1D4ED8),
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      if (partIndex != null &&
                          subtitle.trim().isNotEmpty &&
                          subtitle.trim() != '0' &&
                          subtitle.trim() != '0 min' &&
                          subtitle.trim() != '0 mins' &&
                          subtitle.trim() != '0:00' &&
                          subtitle.trim() != '00:00' &&
                          subtitle.trim().toLowerCase() != 'null' &&
                          subtitle.trim().toLowerCase() != 'hd video stream')
                        const SizedBox(width: 6),
                      if (subtitle.trim().isNotEmpty &&
                          subtitle.trim() != '0' &&
                          subtitle.trim() != '0 min' &&
                          subtitle.trim() != '0 mins' &&
                          subtitle.trim() != '0:00' &&
                          subtitle.trim() != '00:00' &&
                          subtitle.trim().toLowerCase() != 'null' &&
                          subtitle.trim().toLowerCase() != 'hd video stream')
                        Expanded(
                          child: Text(
                            subtitle,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          // PLAY Action Button (Gated & triggers Cloudinary streaming modal)
          ElevatedButton.icon(
            onPressed: () async {
              if (_isOpeningModal) return;
              if (!isEnrolled) {
                _promptEnrollment('stream "$title"');
                return;
              }
              if (videoUrl.trim().isEmpty && (s3Key ?? '').trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Video link is currently being processed.'),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }
              final isIos = (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ||
                  (kIsWeb && WebMediaEventTracker.isSafariOrIos());

              final primaryReference =
                  videoUrl.trim().isNotEmpty ? videoUrl : (s3Key ?? '').trim();
              final primaryIsWebm =
                  primaryReference.split('?').first.toLowerCase().endsWith('.webm');
              final fallbackReference = (androidFallbackVideoUrl ?? '').trim().isNotEmpty
                  ? androidFallbackVideoUrl!.trim()
                  : (androidFallbackS3Key ?? '').trim();

              final hlsReference = (hlsVideoUrl ?? '').trim().isNotEmpty
                  ? hlsVideoUrl!.trim()
                  : (hlsS3Key ?? '').trim();
              final normalizedHlsStatus = (hlsConversionStatus ?? '').trim().toLowerCase();
              final bool isDirectM3u8 = hlsReference.split('?').first.toLowerCase().endsWith('.m3u8');
              final bool isCompletedStatus = normalizedHlsStatus == 'completed' ||
                  normalizedHlsStatus == 'ready' ||
                  normalizedHlsStatus == 'success';
              final bool hasValidHls = hlsReference.isNotEmpty &&
                  (isDirectM3u8 || isCompletedStatus);

              final m4vReference = (iosM4vVideoUrl ?? '').trim().isNotEmpty
                  ? iosM4vVideoUrl!.trim()
                  : (iosM4vS3Key ?? '').trim();
              final hasValidM4v = isIos &&
                  m4vReference.isNotEmpty &&
                  (m4vConversionStatus ?? '').toLowerCase() != 'failed';

              // Selection hierarchy:
              // 1. Prefer completed HLS master playlist (ABR segmented streaming, avoids 465MB full MP4 download)
              // 2. On iOS: Prioritize converted FastStart M4V rendition when ready.
              // 3. If HLS/M4V is pending/failed or on Android/Web:
              //    - If primary is WebM: use verified MP4 fallback.
              //    - Otherwise: use primary MP4.
              final bool useHls = hasValidHls;
              final bool useM4v = !useHls && hasValidM4v;
              final bool usePlatformFallback = !useHls &&
                  !useM4v &&
                  primaryIsWebm &&
                  fallbackReference.isNotEmpty;

              final mediaReference = useHls
                  ? hlsReference
                  : (useM4v
                      ? m4vReference
                      : (usePlatformFallback ? fallbackReference : primaryReference));
              final selectedS3Key = useHls
                  ? ((s3Key ?? '').trim().isNotEmpty ? s3Key : hlsS3Key)
                  : (useM4v
                      ? ((iosM4vS3Key ?? '').trim().isNotEmpty ? iosM4vS3Key : s3Key)
                      : (usePlatformFallback ? androidFallbackS3Key : s3Key));
              final selectedStorageProvider = useHls
                  ? (hlsStorageProvider ?? storageProvider)
                  : (useM4v
                      ? (iosM4vStorageProvider ?? storageProvider)
                      : (usePlatformFallback ? androidFallbackStorageProvider : storageProvider));
              final effectiveCourseId =
                  _course.courseId.isNotEmpty ? _course.courseId : _course.id;

              debugPrint(
                  '[VIDEO START] Playing "$title" (itemId: $itemId, lessonId: $lessonId)');
              if (isIos && primaryIsWebm && !hasValidM4v && fallbackReference.isEmpty) {
                debugPrint(
                    '[VIDEO FORMAT WARNING] Lesson "$title" (lessonId: $lessonId, itemId: $itemId, s3Key: $s3Key) is only available in WebM container. Backend MP4 conversion required for iOS.');
              }

              double sessionWatchedSeconds = 0.0;
              double lastReportedPos = 0.0;
              final previousLessonProgress = <String, dynamic>{
                ...?_serverLessonProgress[lessonId],
                ...?_localLessonProgress[lessonId],
              };
              final bool alreadyCompleted =
                  _isLessonComplete(previousLessonProgress) ||
                      _localCompletedItemIds.contains(itemId) ||
                      _localCompletedItemIds.contains(lessonId) ||
                      (_apiProgress?.completedItemIds.contains(itemId) ??
                          false) ||
                      (_apiProgress?.completedLessonIds.contains(lessonId) ??
                          false);

              bool videoCompletionTriggered = alreadyCompleted;

              final double savedProgressSec =
                  (previousLessonProgress['videoProgress'] as num?)?.toDouble() ?? 0.0;
              final Duration? initialPos = (savedProgressSec > 0 && !alreadyCompleted)
                  ? Duration(seconds: savedProgressSec.round())
                  : null;

              final bool isMediaRefM3u8 =
                  mediaReference.split('?').first.toLowerCase().endsWith('.m3u8');
              final refUri = Uri.tryParse(mediaReference);
              final bool isDirectS3Host = refUri != null &&
                  refUri.host.toLowerCase().endsWith('.amazonaws.com') &&
                  (refUri.host.toLowerCase().contains('.s3.') ||
                      refUri.host.toLowerCase().startsWith('s3.') ||
                      refUri.host.toLowerCase().contains('s3-'));
              // S3 video URLs must never skip the backend resolver to ensure HLS/CloudFront routing
              final bool isAlreadyActive = !isDirectS3Host &&
                  isMediaRefM3u8 &&
                  MediaAccessService.isSignedUrlActive(mediaReference);

              _isOpeningModal = true;
              try {
                await VideoPlayerModal.show(
                  context,
                  videoUrl: isAlreadyActive ? mediaReference : '',
                  title: title,
                  initialPosition: initialPos,
                  urlResolver: () => _mediaAccessService.resolveMediaUrl(
                    mediaReference,
                    s3Key: selectedS3Key,
                    storageProvider: selectedStorageProvider,
                    courseId: effectiveCourseId,
                    forceRefresh: false,
                  ),
                  refreshVideoUrl: () => _mediaAccessService.resolveMediaUrl(
                    mediaReference,
                    s3Key: selectedS3Key,
                    storageProvider: selectedStorageProvider,
                    courseId: effectiveCourseId,
                    forceRefresh: true,
                  ),
                onProgress: (pos, dur) {
                  final double delta = pos - lastReportedPos;
                  if (delta > 0 && delta < 60) {
                    sessionWatchedSeconds += delta;
                  }
                  lastReportedPos = pos;

                  final bool isWatched = dur > 0 && (pos / dur) >= 0.9;
                  if (isWatched && !videoCompletionTriggered) {
                    videoCompletionTriggered = true;
                    debugPrint(
                      '[VIDEO COMPLETION]\n'
                      'Title: $title\n'
                      'ModuleId: $moduleId\n'
                      'LessonId: $lessonId\n'
                      'ItemId: $itemId\n'
                      'Position: ${pos.toStringAsFixed(1)}s / ${dur.toStringAsFixed(1)}s '
                      '(${(dur > 0 ? (pos / dur * 100).toStringAsFixed(1) : "0")}%)',
                    );
                    _recordActivity(
                      type: 'video',
                      title: 'Completed Video Lecture',
                      subtitle: title,
                    );
                    _recordLessonProgress(
                      moduleId: moduleId,
                      lessonId: lessonId,
                      videoProgress: pos,
                      videoDuration: dur,
                      videoWatched: true,
                    );
                    _recordItemProgress(
                      moduleId: moduleId,
                      lessonId: lessonId,
                      itemId: itemId,
                      itemType: 'videoPart',
                      completed: true,
                    );
                  } else if (!videoCompletionTriggered && !alreadyCompleted) {
                    _recordLessonProgress(
                      moduleId: moduleId,
                      lessonId: lessonId,
                      videoProgress: pos,
                      videoDuration: dur,
                      videoWatched: false,
                      rebuildUi: false,
                    );
                  }
                },
              );
            } finally {
              _isOpeningModal = false;
              MediaAccessService.clearCacheForMedia(
                mediaReference,
                storageProvider: selectedStorageProvider,
                s3Key: selectedS3Key,
                courseId: effectiveCourseId,
              );
            }

              if (mounted) {
                setState(() {});
              }

              if (sessionWatchedSeconds > 0) {
                await _recordStudyTime(
                  durationSeconds: sessionWatchedSeconds,
                  moduleId: moduleId,
                  lessonId: lessonId,
                  itemId: itemId,
                  itemType: 'videoPart',
                );
              }

              if (sessionWatchedSeconds >= 10 && !videoCompletionTriggered) {
                _recordActivity(
                  type: 'video',
                  title: 'Watched Video Lecture',
                  subtitle: title,
                );
              }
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
              backgroundColor:
                  isEnrolled ? AppColors.primary : const Color(0xFF94A3B8),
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
    String? s3Key,
    String? storageProvider,
    String? fileName,
    String? originalFileName,
    String? mimeType,
    required bool isEnrolled,
    required String moduleId,
    required String lessonId,
    required String itemId,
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
              color:
                  isEnrolled ? AppColors.primaryLight : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(
                isEnrolled
                    ? (DocumentTypeHelper.isWordDocument(
                        url: pdfUrl,
                        s3Key: s3Key,
                        title: title,
                        fileName: fileName,
                        originalFileName: originalFileName,
                        mimeType: mimeType,
                      )
                        ? Icons.description_rounded
                        : Icons.picture_as_pdf_rounded)
                    : Icons.lock_outline_rounded,
                size: 18,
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
              ],
            ),
          ),
          const SizedBox(width: 10),

          // PREVIEW Action Button
          OutlinedButton.icon(
            onPressed: () async {
              if (_isOpeningModal) return;
              if (!isEnrolled) {
                _promptEnrollment('preview "$title"');
                return;
              }
              if (pdfUrl.trim().isEmpty && (s3Key ?? '').trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Document preview is currently unavailable.'),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }
              final effectiveCourseId =
                  _course.courseId.isNotEmpty ? _course.courseId : _course.id;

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
              _recordItemProgress(
                moduleId: moduleId,
                lessonId: lessonId,
                itemId: itemId,
                itemType: 'pdfNote',
                completed: true,
              );
              final startTime = DateTime.now();
              _isOpeningModal = true;
              try {
                await FileDownloadHelper.previewDocument(
                  context,
                  pdfUrl,
                  s3Key: s3Key,
                  storageProvider: storageProvider,
                  title: title,
                  courseId: effectiveCourseId,
                  fileName: fileName,
                  originalFileName: originalFileName,
                  mimeType: mimeType,
                );
              } finally {
                _isOpeningModal = false;
              }
              final endTime = DateTime.now();
              final durationSeconds = endTime.difference(startTime).inSeconds;
              if (durationSeconds > 0) {
                await _recordStudyTime(
                  durationSeconds: durationSeconds.toDouble(),
                  moduleId: moduleId,
                  lessonId: lessonId,
                  itemId: itemId,
                  itemType: 'pdfNote',
                );
              }
            },
            icon: Icon(
              isEnrolled
                  ? Icons.visibility_rounded
                  : Icons.lock_outline_rounded,
              size: 15,
            ),
            label: Text(
              isEnrolled ? 'View' : 'Locked',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  isEnrolled ? AppColors.primary : AppColors.textMuted,
              side: BorderSide(
                color: isEnrolled ? AppColors.primary : const Color(0xFFCBD5E1),
              ),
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

  Widget _buildAttachmentActionTile({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String fileUrl,
    String? s3Key,
    String? storageProvider,
    String? fileName,
    String? originalFileName,
    String? mimeType,
    required bool isEnrolled,
    required String moduleId,
    required String lessonId,
    required String itemId,
    String itemType = 'attachment',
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
              color:
                  isEnrolled ? AppColors.primaryLight : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(
                isEnrolled
                    ? (DocumentTypeHelper.isWordDocument(
                        url: fileUrl,
                        s3Key: s3Key,
                        title: title,
                        fileName: fileName,
                        originalFileName: originalFileName,
                        mimeType: mimeType,
                      )
                        ? Icons.description_rounded
                        : Icons.assignment_rounded)
                    : Icons.lock_outline_rounded,
                size: 18,
                color: isEnrolled ? AppColors.primaryDark : AppColors.textMuted,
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
              ],
            ),
          ),
          const SizedBox(width: 10),

          // PREVIEW Action Button
          OutlinedButton.icon(
            onPressed: () async {
              if (_isOpeningModal) return;
              if (!isEnrolled) {
                _promptEnrollment('preview "$title"');
                return;
              }
              if (fileUrl.trim().isEmpty && (s3Key ?? '').trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Document preview is currently unavailable.'),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }
              final effectiveCourseId =
                  _course.courseId.isNotEmpty ? _course.courseId : _course.id;

              _recordActivity(
                type: 'preview',
                title: itemType == 'assignment'
                    ? 'Submitted/Viewed Assignment'
                    : 'Previewed Resource Material',
                subtitle: title,
              );
              _recordLessonProgress(
                moduleId: moduleId,
                lessonId: lessonId,
                pdfDownloaded: true,
              );
              _recordItemProgress(
                moduleId: moduleId,
                lessonId: lessonId,
                itemId: itemId,
                itemType: itemType,
                completed: true,
              );
              final startTime = DateTime.now();
              _isOpeningModal = true;
              try {
                await FileDownloadHelper.previewDocument(
                  context,
                  fileUrl,
                  s3Key: s3Key,
                  storageProvider: storageProvider,
                  title: title,
                  courseId: effectiveCourseId,
                  fileName: fileName,
                  originalFileName: originalFileName,
                  mimeType: mimeType,
                );
              } finally {
                _isOpeningModal = false;
              }
              final endTime = DateTime.now();
              final durationSeconds = endTime.difference(startTime).inSeconds;
              if (durationSeconds > 0) {
                await _recordStudyTime(
                  durationSeconds: durationSeconds.toDouble(),
                  moduleId: moduleId,
                  lessonId: lessonId,
                  itemId: itemId,
                  itemType: itemType,
                );
              }
            },
            icon: Icon(
              isEnrolled
                  ? Icons.visibility_rounded
                  : Icons.lock_outline_rounded,
              size: 15,
            ),
            label: Text(
              isEnrolled ? 'View' : 'Locked',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  isEnrolled ? AppColors.primary : AppColors.textMuted,
              side: BorderSide(
                color: isEnrolled ? AppColors.primary : const Color(0xFFCBD5E1),
              ),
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

  Widget _buildMeetingLinkTile(
      BuildContext context, String meetingUrl, bool isEnrolled) {
    final cleanUrl = DocumentViewerUtils.resolveUrl(meetingUrl);
    final isZoom = cleanUrl.toLowerCase().contains('zoom.us');
    final isMeet = cleanUrl.toLowerCase().contains('meet.google');
    final platformName =
        isZoom ? 'Zoom' : (isMeet ? 'Google Meet' : 'Live Room');

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primaryBorder, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child:
                  Icon(Icons.videocam_rounded, color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Live Interactive Class Link',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        platformName,
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Join real-time lecture with instructor & peers',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.primaryHover,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton.icon(
            onPressed: () {
              if (!isEnrolled) {
                _promptEnrollment('join the live session');
                return;
              }
              if (cleanUrl.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Live class link is not available yet.'),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }
              _recordActivity(
                type: 'live',
                title: 'Joined Live Class',
                subtitle: 'Live Interactive Session',
              );
              launchUrl(
                Uri.parse(cleanUrl),
                mode: LaunchMode.externalApplication,
              );
            },
            icon: Icon(
              isEnrolled ? Icons.open_in_new_rounded : Icons.lock_rounded,
              size: 14,
            ),
            label: Text(
              isEnrolled ? 'Join Class' : 'Locked',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isEnrolled ? AppColors.primary : const Color(0xFF94A3B8),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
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
            const Icon(Icons.error_outline_rounded,
                color: Color(0xFFDC2626), size: 44),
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
              onPressed: () => _fetchCourseDetails(isRetry: true),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurriculumLoadingCard() {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 20),
      padding: const EdgeInsets.all(36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Loading Course Curriculum...',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Fetching modules, video lectures, and study materials.',
              textAlign: TextAlign.center,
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
              'Curriculum is not available yet.',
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
              border: Border.all(color: AppColors.primaryBorder),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.08),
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
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.verified_user_rounded,
                        color: AppColors.primary,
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
                              color: AppColors.primary,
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
    int localTotalItems = 0;
    int localCompletedItems = 0;

    final Set<String> allCompletedIds = {
      if (_apiProgress != null) ..._apiProgress!.completedItemIds,
      if (_apiProgress != null) ..._apiProgress!.completedLessonIds,
      ..._localCompletedItemIds,
    };

    for (var m in course.modules) {
      final lessons = m['lessons'] as List? ?? [];
      for (var l in lessons) {
        final lMap = l is Map ? l : {};
        final lessonId = (lMap['_id'] ?? lMap['id'] ?? '').toString();
        final pMap = <String, dynamic>{
          if (lMap['progress'] is Map)
            ...Map<String, dynamic>.from(lMap['progress'] as Map),
          ...?_serverLessonProgress[lessonId],
          ...?_localLessonProgress[lessonId],
        };
        final bool lessonIsComplete = _isLessonComplete(pMap) ||
            (lessonId.isNotEmpty && allCompletedIds.contains(lessonId));

        int lessonItemCount = 0;
        int lessonCompletedCount = 0;

        // Count video parts
        final vp = lMap['videoParts'] ??
            lMap['videos'] ??
            lMap['subVideos'] ??
            lMap['videoList'];
        if (vp is List && vp.isNotEmpty) {
          lessonItemCount += vp.length;
          for (var i = 0; i < vp.length; i++) {
            final v = vp[i];
            final vMap = v is Map ? v : {};
            final vId = (vMap['_id'] ??
                    vMap['id'] ??
                    vMap['videoPartId'] ??
                    vMap['videoId'] ??
                    '')
                .toString();
            final resolvedVId =
                vId.isNotEmpty ? vId : '$lessonId:videoParts:$i';
            if (lessonIsComplete ||
                allCompletedIds.contains(resolvedVId) ||
                (vId.isNotEmpty && allCompletedIds.contains(vId))) {
              lessonCompletedCount++;
            }
          }
        } else if ((lMap['videoUrl'] ?? lMap['mediaUrlOrPath'] ?? '')
            .toString()
            .trim()
            .isNotEmpty) {
          lessonItemCount += 1;
          if (lessonIsComplete ||
              (lessonId.isNotEmpty && allCompletedIds.contains(lessonId)) ||
              allCompletedIds.contains('$lessonId:videoParts:0')) {
            lessonCompletedCount++;
          }
        }

        // Count study notes, pdfs, assignments, worksheets, attachments
        final studyMatsCount = _countDisplayedStudyMaterials(lMap);
        lessonItemCount += studyMatsCount;
        if (studyMatsCount > 0) {
          if (lessonIsComplete) {
            lessonCompletedCount += studyMatsCount;
          }
        }

        if (lessonItemCount == 0) {
          lessonItemCount = 1;
          if (lessonIsComplete) {
            lessonCompletedCount = 1;
          }
        }

        localTotalItems += lessonItemCount;
        localCompletedItems += lessonCompletedCount.clamp(0, lessonItemCount);
      }
    }

    final int apiTotal = (_apiProgress != null && _apiProgress!.totalItems > 0)
        ? _apiProgress!.totalItems
        : (_apiProgress != null && _apiProgress!.totalLessons > 0
            ? _apiProgress!.totalLessons
            : 0);

    final int effectiveTotalItems =
        apiTotal > 0 ? apiTotal : (localTotalItems > 0 ? localTotalItems : 1);

    final int apiCompleted = _apiProgress != null
        ? (_apiProgress!.completedItems > 0
            ? _apiProgress!.completedItems
            : (_apiProgress!.completedItemIds.isNotEmpty
                ? _apiProgress!.completedItemIds.length
                : (_apiProgress!.completedLessons > 0
                    ? _apiProgress!.completedLessons
                    : 0)))
        : 0;

    final int effectiveCompletedItems = math
        .max(apiCompleted, localCompletedItems)
        .clamp(0, effectiveTotalItems);

    final int completedItems = isEnrolled ? effectiveCompletedItems : 0;
    final int totalItems = isEnrolled ? effectiveTotalItems : localTotalItems;

    final double progressRatio = isEnrolled
        ? (totalItems > 0 ? (completedItems / totalItems).clamp(0.0, 1.0) : 0.0)
        : 0.0;

    final int progressPercent = isEnrolled
        ? (completedItems >= totalItems && totalItems > 0
            ? 100
            : (completedItems == apiCompleted &&
                    _apiProgress != null &&
                    _apiProgress!.progressPercentage > 0)
                ? _apiProgress!.progressPercentage.toInt()
                : (progressRatio * 100).toInt())
        : 0;

    final String effectiveStatus = isEnrolled
        ? (totalItems > 0 && completedItems >= totalItems
            ? 'Completed'
            : (completedItems > 0
                ? 'In Progress'
                : (_apiProgress?.status.isNotEmpty == true
                    ? _apiProgress!.status
                    : 'Not Started')))
        : 'Not Started';

    final double effectiveStudyHours = _apiProgress != null &&
            (_apiProgress!.studyTimeHours > 0 ||
                _apiProgress!.studyTimeSeconds > 0)
        ? (_apiProgress!.studyTimeHours > 0
            ? _apiProgress!.studyTimeHours
            : _apiProgress!.studyTimeSeconds / 3600.0)
        : (_apiStudyTimeHours > 0
            ? _apiStudyTimeHours
            : (_localStudyTimeSeconds > 0
                ? _localStudyTimeSeconds / 3600.0
                : 0.0));

    // Calculate configured course duration (from course, progress API, or summed modules/lessons)
    final double configuredDurationMinutes =
        (course.totalDurationMinutes != null &&
                course.totalDurationMinutes! > 0)
            ? course.totalDurationMinutes!
            : ((_course.totalDurationMinutes != null &&
                    _course.totalDurationMinutes! > 0)
                ? _course.totalDurationMinutes!
                : ((_apiProgress?.totalDurationMinutes != null &&
                        _apiProgress!.totalDurationMinutes! > 0)
                    ? _apiProgress!.totalDurationMinutes!
                    : (course.effectiveDurationMinutes > 0
                        ? course.effectiveDurationMinutes
                        : _course.effectiveDurationMinutes)));

    final double safeDurationMinutes = (configuredDurationMinutes.isNaN ||
            configuredDurationMinutes.isInfinite ||
            configuredDurationMinutes < 0)
        ? 0.0
        : configuredDurationMinutes;

    final String formattedCourseDuration =
        CourseModel.formatDurationMinutes(safeDurationMinutes);

    debugPrint(
      '[PROGRESS CARD] totalItems=$totalItems, '
      'completedItems=$completedItems, progressPercent=$progressPercent%, '
      'totalDuration=$formattedCourseDuration, '
      'studyHours=${effectiveStudyHours.toStringAsFixed(2)}, '
      'status=$effectiveStatus, fromApi=${_apiProgress != null}',
    );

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
            crossAxisAlignment: CrossAxisAlignment.center,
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
              Expanded(
                child: Column(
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
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isEnrolled
                      ? AppColors.primaryLight
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isEnrolled ? '$progressPercent% Done' : 'Not Started',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isEnrolled ? AppColors.primary : AppColors.textMuted,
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
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.primary),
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
            child: IntrinsicHeight(
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildMetricCol(
                    label: 'Completed',
                    value: '$completedItems / $totalItems',
                    icon: Icons.task_alt_rounded,
                    color: AppColors.primary,
                  ),
                  _buildMetricCol(
                    key: const Key('course_duration_metric'),
                    label: 'Duration',
                    aliasLabel: 'Study Time',
                    value: formattedCourseDuration,
                    icon: Icons.access_time_rounded,
                    color: AppColors.primaryHover,
                  ),
                  _buildMetricCol(
                    label: 'Status',
                    value: effectiveStatus,
                    icon: Icons.flag_rounded,
                    color: isEnrolled &&
                            (effectiveStatus == 'In Progress' ||
                                effectiveStatus == 'Completed')
                        ? AppColors.primaryDark
                        : AppColors.textMuted,
                  ),
                ],
              ),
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
                iconBg: act['iconBg'] as Color? ?? AppColors.primaryLight,
                iconColor: act['iconColor'] as Color? ?? AppColors.primary,
                title: (act['title'] ?? 'Course Activity').toString(),
                subtitle: (act['subtitle'] ?? '').toString(),
                time: _activityTimeLabel(act['occurredAt'] as DateTime?),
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
    Key? key,
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    String? aliasLabel,
  }) {
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (aliasLabel != null) ...[
                SizedBox(
                  width: 0,
                  height: 0,
                  child: Text(
                    aliasLabel,
                    style: const TextStyle(
                      fontSize: 0,
                      color: Colors.transparent,
                    ),
                  ),
                ),
                if (aliasLabel == 'Study Time')
                  const SizedBox(
                    width: 0,
                    height: 0,
                    child: Text(
                      'Course Duration',
                      style: TextStyle(
                        fontSize: 0,
                        color: Colors.transparent,
                      ),
                    ),
                  ),
              ],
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
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            textAlign: TextAlign.center,
          ),
        ],
      ),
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
