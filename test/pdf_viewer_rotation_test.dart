import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/pages/courses/widgets/pdf_viewer_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('iOS Safari PDF Viewer Rotation & Responsiveness Tests', () {
    testWidgets('Portrait -> Landscape -> Portrait rotation on iPhone Safari executes cleanly without clamp errors or overflow', (tester) async {
      // 1. Start in iPhone Portrait (390 x 844)
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              title: 'Organon of Medicine - Lecture Notes',
              pdfUrl: 'https://my-bucket.s3.amazonaws.com/pdfs/organon.pdf',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify portrait render
      expect(find.text('Organon of Medicine - Lecture Notes'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);

      // Verify Dialog size in portrait fits 390 x 844
      final portraitDialog = tester.getSize(find.byType(Dialog));
      expect(portraitDialog.width, lessThanOrEqualTo(390));
      expect(portraitDialog.height, lessThanOrEqualTo(844));

      // 2. Rotate to iPhone Landscape with browser bars (844 x 340)
      // On iOS Safari in landscape, Safari toolbar reduces height below 360px
      tester.view.physicalSize = const Size(844, 340);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // In the previous implementation, availableHeight.clamp(360.0, 340.0) threw:
      // ArgumentError: lowerLimit cannot be greater than upperLimit
      // Verify that the widget survived rotation cleanly without throwing any exceptions
      expect(find.text('Organon of Medicine - Lecture Notes'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);

      final landscapeDialog = tester.getSize(find.byType(Dialog));
      expect(landscapeDialog.width, equals(844));
      expect(landscapeDialog.height, lessThanOrEqualTo(340));

      // 3. Rotate back to iPhone Portrait (390 x 844)
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Organon of Medicine - Lecture Notes'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      final restoredPortraitDialog = tester.getSize(find.byType(Dialog));
      expect(restoredPortraitDialog.width, lessThanOrEqualTo(390));
      expect(restoredPortraitDialog.height, lessThanOrEqualTo(844));
    });

    testWidgets('iPad Safari Portrait (768x1024) and Landscape (1024x768) maintain centered proportional dialog', (tester) async {
      // 1. iPad Portrait
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              title: 'Repertory Study Guide',
              pdfUrl: 'https://my-bucket.s3.amazonaws.com/pdfs/repertory.pdf',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Repertory Study Guide'), findsOneWidget);
      final ipadPortraitSize = tester.getSize(find.byType(Dialog));
      expect(ipadPortraitSize.width, lessThanOrEqualTo(768));
      expect(ipadPortraitSize.height, lessThanOrEqualTo(1024));

      // 2. iPad Landscape
      tester.view.physicalSize = const Size(1024, 768);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Repertory Study Guide'), findsOneWidget);
      final ipadLandscapeSize = tester.getSize(find.byType(Dialog));
      expect(ipadLandscapeSize.width, lessThanOrEqualTo(1024));
      expect(ipadLandscapeSize.height, lessThanOrEqualTo(768));
    });

    testWidgets('Extremely small viewport in phone landscape (600x260) does not overflow or crash', (tester) async {
      tester.view.physicalSize = const Size(600, 260);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              title: 'Small Screen Notes',
              pdfUrl: 'https://my-bucket.s3.amazonaws.com/pdfs/small.pdf',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Small Screen Notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Closing the PDF viewer modal in landscape restores previous route', (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  PdfViewerModal.show(
                    context,
                    title: 'Rotated Document',
                    pdfUrl: 'https://my-bucket.s3.amazonaws.com/pdfs/test.pdf',
                  );
                },
                child: const Text('Open PDF'),
              ),
            ),
          ),
        ),
      );

      // Click button to open modal
      await tester.tap(find.text('Open PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Rotated Document'), findsOneWidget);

      // Tap close button in landscape
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Modal is dismissed, original page is restored
      expect(find.text('Rotated Document'), findsNothing);
      expect(find.text('Open PDF'), findsOneWidget);
    });
  });
}
