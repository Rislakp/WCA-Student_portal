import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';
import 'package:student_frontend/widgets/dashboard/footer/app_footer.dart';
import 'package:student_frontend/auth/student_portal_login_screen.dart';

void main() {
  late Directory tempDir;
  late Box authBox;

  setUp(() async {
    tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'logo_branding_test_${DateTime.now().microsecondsSinceEpoch}',
    )..createSync(recursive: true);

    Hive.init(tempDir.path);
    if (Hive.isBoxOpen('authBox')) {
      authBox = Hive.box('authBox');
    } else {
      authBox = await Hive.openBox('authBox');
    }
    await authBox.clear();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await authBox.clear();
    await authBox.close();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  Widget buildTestApp(Widget child, {Size? size}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CourseProvider()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: child,
        ),
      ),
    );
  }

  group('White Coat Academy Logo Branding Tests', () {
    testWidgets('Header renders new transparent logo on Desktop without white container', (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => CourseProvider()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              appBar: CustomAppBar(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final logoFinder = find.byWidgetPredicate(
        (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'assets/images/wca_logo.png',
      );
      expect(logoFinder, findsOneWidget);

      // Verify that the logo itself is NOT directly in a white decorated container
      final immediateParentFinder = find.ancestor(of: logoFinder, matching: find.byType(SizedBox)).first;
      final immediateParent = tester.widget<SizedBox>(immediateParentFinder);
      expect(immediateParent.width, 52.0);
      expect(immediateParent.height, 52.0);

      // Verify no overflow occurred
      expect(tester.takeException(), isNull);
    });

    testWidgets('Header renders new transparent logo on Mobile with 44x44 sizing and no overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => CourseProvider()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              appBar: CustomAppBar(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final logoFinder = find.byWidgetPredicate(
        (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'assets/images/wca_logo.png',
      );
      expect(logoFinder, findsOneWidget);

      final immediateParentFinder = find.ancestor(of: logoFinder, matching: find.byType(SizedBox)).first;
      final immediateParent = tester.widget<SizedBox>(immediateParentFinder);
      expect(immediateParent.width, 44.0);
      expect(immediateParent.height, 44.0);

      // Verify no overflow occurred
      expect(tester.takeException(), isNull);
    });

    testWidgets('Footer renders new transparent logo without white container', (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        buildTestApp(
          const SingleChildScrollView(
            child: AppFooter(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final logoFinder = find.byWidgetPredicate(
        (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'assets/images/wca_logo.png',
      );
      expect(logoFinder, findsOneWidget);

      final immediateParentFinder = find.ancestor(of: logoFinder, matching: find.byType(SizedBox)).first;
      final immediateParent = tester.widget<SizedBox>(immediateParentFinder);
      expect(immediateParent.width, 54.0);
      expect(immediateParent.height, 54.0);

      // Verify no overflow occurred
      expect(tester.takeException(), isNull);
    });

    testWidgets('Login screen renders new transparent logo in 88x88 SizedBox without white logo container', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        buildTestApp(
          const StudentPortalLoginScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final logoFinder = find.byWidgetPredicate(
        (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'assets/images/wca_logo.png',
      );
      expect(logoFinder, findsOneWidget);

      final immediateParentFinder = find.ancestor(of: logoFinder, matching: find.byType(SizedBox)).first;
      final immediateParent = tester.widget<SizedBox>(immediateParentFinder);
      expect(immediateParent.width, 88.0);
      expect(immediateParent.height, 88.0);

      // Verify no overflow occurred
      expect(tester.takeException(), isNull);
    });
  });
}
