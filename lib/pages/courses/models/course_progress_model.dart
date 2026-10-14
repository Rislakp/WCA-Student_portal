import 'course_model.dart';

class CourseProgressModel {
  final String courseId;
  final int totalItems;
  final int completedItems;
  final List<String> completedItemIds;
  final int totalLessons;
  final int completedLessons;
  final List<String> completedLessonIds;
  final double progressPercentage;
  final double progress; // 0.0 to 1.0
  final String status;
  final double studyTimeSeconds;
  final double studyTimeHours;
  final double? totalDurationMinutes;

  const CourseProgressModel({
    this.courseId = '',
    this.totalItems = 0,
    this.completedItems = 0,
    this.completedItemIds = const [],
    this.totalLessons = 0,
    this.completedLessons = 0,
    this.completedLessonIds = const [],
    this.progressPercentage = 0.0,
    this.progress = 0.0,
    this.status = 'Not Started',
    this.studyTimeSeconds = 0.0,
    this.studyTimeHours = 0.0,
    this.totalDurationMinutes,
  });

  factory CourseProgressModel.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> map = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : (json['progress'] is Map
            ? Map<String, dynamic>.from(json['progress'] as Map)
            : (json['courseProgress'] is Map
                ? Map<String, dynamic>.from(json['courseProgress'] as Map)
                : json));

    int parseInt(dynamic v, [int defaultVal = 0]) {
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v.trim()) ?? defaultVal;
      return defaultVal;
    }

    double parseDouble(dynamic v, [double defaultVal = 0.0]) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v.trim()) ?? defaultVal;
      return defaultVal;
    }

    final totalItems = parseInt(
      map['totalItems'] ??
          map['total_items'] ??
          map['totalContentItems'] ??
          map['totalItemCount'] ??
          map['itemCount'],
      0,
    );

    final completedItems = parseInt(
      map['completedItems'] ??
          map['completed_items'] ??
          map['completedContentItems'] ??
          map['completedItemCount'],
      0,
    );

    List<String> itemIds = [];
    final rawItemIds = map['completedItemIds'] ??
        map['completed_item_ids'] ??
        map['completedItemsList'];
    if (rawItemIds is List) {
      itemIds = rawItemIds
          .map((e) =>
              (e is Map ? (e['itemId'] ?? e['id'] ?? e['_id']) : e)
                  ?.toString()
                  .trim() ??
              '')
          .where((id) => id.isNotEmpty)
          .toList();
    }

    final totalLessons = parseInt(
      map['totalLessons'] ??
          map['total_lessons'] ??
          map['totalLessonCount'] ??
          map['lessonCount'],
      0,
    );

    final completedLessons = parseInt(
      map['completedLessons'] ??
          map['completed_lessons'] ??
          map['completedLessonCount'],
      0,
    );

    List<String> lessonIds = [];
    final rawIds = map['completedLessonIds'] ??
        map['completed_lesson_ids'] ??
        map['completedLessonsList'];
    if (rawIds is List) {
      lessonIds = rawIds
          .map((e) =>
              (e is Map ? (e['lessonId'] ?? e['id'] ?? e['_id']) : e)
                  ?.toString()
                  .trim() ??
              '')
          .where((id) => id.isNotEmpty)
          .toList();
    }

    double progressPct = parseDouble(
      map['progressPercentage'] ??
          map['completionPercentage'] ??
          map['progress_percentage'] ??
          map['completion_percentage'],
      -1.0,
    );

    double progressVal =
        parseDouble(map['progress'] ?? map['progressRatio'], -1.0);

    if (progressPct >= 0) {
      if (progressVal < 0) {
        progressVal = (progressPct / 100.0).clamp(0.0, 1.0);
      }
    } else if (progressVal >= 0) {
      progressPct = progressVal <= 1.0 ? progressVal * 100.0 : progressVal;
      progressVal = (progressPct / 100.0).clamp(0.0, 1.0);
    } else if (totalItems > 0) {
      progressVal = (completedItems / totalItems).clamp(0.0, 1.0);
      progressPct = progressVal * 100.0;
    } else if (totalLessons > 0) {
      progressVal = (completedLessons / totalLessons).clamp(0.0, 1.0);
      progressPct = progressVal * 100.0;
    } else {
      progressPct = 0.0;
      progressVal = 0.0;
    }

    String rawStatus =
        (map['status'] ?? map['progressStatus'] ?? '').toString().trim();
    if (rawStatus.isEmpty) {
      if (progressVal >= 1.0 ||
          (totalItems > 0 && completedItems >= totalItems) ||
          (totalLessons > 0 && completedLessons >= totalLessons)) {
        rawStatus = 'Completed';
      } else if (completedItems > 0 ||
          completedLessons > 0 ||
          progressVal > 0) {
        rawStatus = 'In Progress';
      } else {
        rawStatus = 'Not Started';
      }
    }

    final rawStudyHours = parseDouble(
      map['studyTimeHours'] ??
          map['study_time_hours'] ??
          map['studyHours'] ??
          map['totalStudyHours'],
      -1.0,
    );

    final studyTime = parseDouble(
      map['studyTimeSeconds'] ??
          map['study_time_seconds'] ??
          map['totalStudySeconds'] ??
          map['watchTimeSeconds'],
      0.0,
    );

    final studyHours = rawStudyHours >= 0
        ? rawStudyHours
        : (studyTime > 0 ? studyTime / 3600.0 : 0.0);

    final rawTotalDuration = map['totalDurationMinutes'] ??
        map['total_duration_minutes'] ??
        map['durationMinutes'] ??
        map['duration_minutes'] ??
        (map['totalDuration'] is num ? map['totalDuration'] : null);
    final double? parsedTotalDurationMinutes = rawTotalDuration != null
        ? CourseModel.parseDurationToMinutes(rawTotalDuration)
        : null;

    return CourseProgressModel(
      courseId: (map['courseId'] ?? map['course_id'] ?? '').toString(),
      totalItems: totalItems,
      completedItems: completedItems,
      completedItemIds: itemIds,
      totalLessons: totalLessons,
      completedLessons: completedLessons,
      completedLessonIds: lessonIds,
      progressPercentage: progressPct,
      progress: progressVal,
      status: rawStatus,
      studyTimeSeconds: studyTime,
      studyTimeHours: studyHours,
      totalDurationMinutes: parsedTotalDurationMinutes,
    );
  }
}
