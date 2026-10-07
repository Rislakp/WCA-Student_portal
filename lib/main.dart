import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:student_frontend/services/auth_storage.dart';
import 'package:student_frontend/student_app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthStorage.initialize();

  runApp(
    ScreenUtilInit(
      designSize: const Size(1440, 900),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return const WhiteCoatStudentPortal();
      },
    ),
  );
}

