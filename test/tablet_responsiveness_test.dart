import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_frontend/pages/courses/provider/course_provider.dart';
import 'package:student_frontend/responsive/extensions.dart';
import 'package:student_frontend/responsive/responsive_constants.dart';
import 'package:student_frontend/responsive/screen_type.dart';
import 'package:student_frontend/widgets/dashboard/appbar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box authBox;

  setUp(() async {
    tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'tablet_test_${DateTime.now().microsecondsSinceEpoch}',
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

  group('Tablet Responsiveness & Feature Verification Tests', () {
    testWidgets('ResponsiveContext extension correctly identifies tablet screen widths',
        (WidgetTester tester) async {
      late BuildContext capturedContext;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                capturedContext = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      // 1. Tablet portrait: 768 x 1024
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      await tester.pump();

      expect(capturedContext.isTablet, isTrue);
      expect(capturedContext.isMobile, isFalse);
      expect(capturedContext.isDesktop, isFalse);
      expect(capturedContext.isTabletOrMobile, isTrue);
      expect(capturedContext.isTabletOrDesktop, isTrue);
      expect(capturedContext.screenType, equals(ScreenType.tablet));

      // 2. Tablet boundary: 600px
      tester.view.physicalSize = const Size(ResponsiveConstants.tabletMin, 900);
      await tester.pump();
      expect(capturedContext.isTablet, isTrue);
      expect(capturedContext.isMobile, isFalse);

      // 3. Tablet upper boundary: 1023px
      tester.view.physicalSize = const Size(ResponsiveConstants.tabletMax, 768);
      await tester.pump();
      expect(capturedContext.isTablet, isTrue);
      expect(capturedContext.isDesktop, isFalse);

      // Reset
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets('Tablet AppBar renders Sign In button when not logged in and does not overflow',
        (WidgetTester tester) async {
      // Simulate tablet viewport (768 x 1024)
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CourseProvider>(
              create: (_) => CourseProvider(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              appBar: CustomAppBar(),
              body: Center(child: Text('Tablet Page Content')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Verify that Sign In button is visible on tablet
      expect(find.text('Sign In'), findsOneWidget);

      // Verify navigation links on tablet
      expect(find.text('Mock Tests'), findsOneWidget);
      expect(find.text('Courses'), findsOneWidget);
      expect(find.text('Faculty'), findsOneWidget);

      // Verify no RenderFlex overflow occurs
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tablet AppBar renders on narrow tablet (600 x 960) without overflow',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CourseProvider>(
              create: (_) => CourseProvider(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              appBar: CustomAppBar(),
              body: Center(child: Text('Narrow Tablet Content')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Sign In button and navigation items exist without overflow
      expect(find.text('Sign In'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
