import 'package:flutter/foundation.dart';
import 'package:student_frontend/models/student_result_model.dart';
import 'package:student_frontend/services/student_result_service.dart';

/// Provider for managing student exam results state across the student portal.
class StudentResultProvider extends ChangeNotifier {
  final StudentResultService _service = StudentResultService();

  List<StudentResult> _results = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<StudentResult> get results => _results;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Returns the most recent result if available.
  StudentResult? get latestResult => _results.isNotEmpty ? _results.first : null;

  /// Retrieves a specific result matching [examId] or [resultId].
  /// Retrieves a specific result matching [resultId].
  StudentResult? getResultById(String? resultId) {
    if (resultId == null || resultId.trim().isEmpty) return null;
    try {
      return _results.firstWhere((res) => res.id == resultId);
    } catch (_) {
      return null;
    }
  }

  /// Retrieves all results for a given [examId].
  List<StudentResult> getResultsForExam(String? examId) {
    if (examId == null || examId.trim().isEmpty) return const [];
    return _results.where((res) => res.exam.id == examId).toList();
  }

  StudentResult? getResultByExamId(String? examId) {
    if (examId == null || examId.trim().isEmpty) {
      return latestResult;
    }

    try {
      return _results.firstWhere(
        (res) => res.exam.id == examId || res.id == examId,
      );
    } catch (_) {
      return latestResult;
    }
  }

  /// Fetches all exam results from the API, optionally filtered by [testType].
  Future<void> fetchStudentResults({String? testType}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _results = await _service.getStudentResults(testType: testType);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      _results = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
