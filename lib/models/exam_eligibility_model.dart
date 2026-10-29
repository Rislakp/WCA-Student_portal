/// Model representing exam reattempt eligibility response from
/// GET `/api/student/exams/:id/eligibility`.
class ExamEligibilityModel {
  final bool eligible;
  final bool isReattempt;
  final int totalAttempts;
  final int? maxAttempts;
  final int? attemptsRemaining;
  final bool hasInProgressAttempt;
  final num? latestScore;
  final num? bestScore;
  final String? message;
  final String? reason;

  const ExamEligibilityModel({
    required this.eligible,
    this.isReattempt = false,
    this.totalAttempts = 0,
    this.maxAttempts,
    this.attemptsRemaining,
    this.hasInProgressAttempt = false,
    this.latestScore,
    this.bestScore,
    this.message,
    this.reason,
  });

  /// Factory constructor to parse eligibility data from backend JSON response.
  /// Handles both direct payload and `{ success: true, data: { ... } }` shapes.
  factory ExamEligibilityModel.fromJson(Map<String, dynamic> json) {
    final dynamic data = json['data'] is Map<String, dynamic> ? json['data'] : json;
    final Map<String, dynamic> map =
        data is Map<String, dynamic> ? data : <String, dynamic>{};

    final bool eligibleVal = map['eligible'] == true ||
        map['isEligible'] == true ||
        (json['eligible'] == true || json['isEligible'] == true);

    final bool isReattemptVal = map['isReattempt'] == true ||
        map['is_reattempt'] == true ||
        json['isReattempt'] == true;

    final int totalAttemptsVal = (map['totalAttempts'] ??
            map['total_attempts'] ??
            json['totalAttempts'] ??
            json['total_attempts'] ??
            map['attemptsCount'] as num?)
        ?.toInt() ??
        0;

    final int? maxAttemptsVal = (map['maxAttempts'] ??
            map['max_attempts'] ??
            json['maxAttempts'] ??
            json['max_attempts'] as num?)
        ?.toInt();

    final int? attemptsRemainingVal = (map['attemptsRemaining'] ??
            map['attempts_remaining'] ??
            json['attemptsRemaining'] ??
            json['attempts_remaining'] as num?)
        ?.toInt();

    final bool inProgressVal = map['hasInProgressAttempt'] == true ||
        map['has_in_progress_attempt'] == true ||
        json['hasInProgressAttempt'] == true ||
        map['inProgress'] == true;

    final num? latestScoreVal = (map['latestScore'] ??
        map['latest_score'] ??
        map['previousScore'] ??
        map['score'] ??
        json['latestScore'] as num?);

    final num? bestScoreVal = (map['bestScore'] ??
        map['best_score'] ??
        json['bestScore'] as num?);

    final String? messageVal = (map['message'] ?? json['message']) as String?;
    final String? reasonVal = (map['reason'] ??
        map['ineligibleReason'] ??
        json['reason'] ??
        map['message'] ??
        json['message']) as String?;

    return ExamEligibilityModel(
      eligible: eligibleVal,
      isReattempt: isReattemptVal,
      totalAttempts: totalAttemptsVal,
      maxAttempts: maxAttemptsVal,
      attemptsRemaining: attemptsRemainingVal,
      hasInProgressAttempt: inProgressVal,
      latestScore: latestScoreVal,
      bestScore: bestScoreVal,
      message: messageVal,
      reason: reasonVal,
    );
  }

  String get displayReason =>
      (reason != null && reason!.trim().isNotEmpty)
          ? reason!.trim()
          : ((message != null && message!.trim().isNotEmpty) ? message!.trim() : '');

  Map<String, dynamic> toJson() {
    return {
      'eligible': eligible,
      'isReattempt': isReattempt,
      'totalAttempts': totalAttempts,
      if (maxAttempts != null) 'maxAttempts': maxAttempts,
      if (attemptsRemaining != null) 'attemptsRemaining': attemptsRemaining,
      'hasInProgressAttempt': hasInProgressAttempt,
      if (latestScore != null) 'latestScore': latestScore,
      if (bestScore != null) 'bestScore': bestScore,
      if (message != null) 'message': message,
      if (reason != null) 'reason': reason,
    };
  }

  @override
  String toString() {
    return 'ExamEligibilityModel(eligible: $eligible, isReattempt: $isReattempt, attempts: $totalAttempts, max: $maxAttempts, remaining: $attemptsRemaining, inProgress: $hasInProgressAttempt, latestScore: $latestScore, bestScore: $bestScore, reason: $reason)';
  }
}
