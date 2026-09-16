import 'package:flutter/material.dart';
import 'package:student_frontend/pages/mock_test/student_mock_test_screen.dart';

export 'package:student_frontend/pages/mock_test/student_mock_test_screen.dart';

/// Dedicated full-catalog screen that displays all available mock tests
/// from the backend database in a responsive grid.
class AllMockTestsScreen extends StatelessWidget {
  const AllMockTestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const StudentMockTestScreen();
  }
}
