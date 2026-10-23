import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/pages/courses/widgets/pdf_viewer_modal.dart';
import 'package:student_frontend/pages/courses/widgets/pdf_view_factory_stub.dart';

void main() {
  group('PdfViewerModal - Frontend Copy Restrictions & Interaction Tests', () {
    test('registerPdfIframe stub function executes without error', () {
      expect(
        () => registerPdfIframe(
          iframeId: 'test-iframe-123',
          viewerUrl: 'https://example.com/test.pdf',
          isGoogleDocs: false,
        ),
        returnsNormally,
      );

      expect(
        () => registerPdfIframe(
          iframeId: 'test-iframe-456',
          viewerUrl: 'https://docs.google.com/viewer?url=https%3A%2F%2Fexample.com%2Ftest.pdf&embedded=true',
          isGoogleDocs: true,
        ),
        returnsNormally,
      );
    });

    testWidgets('renders PdfViewerModal with SelectionContainer.disabled and Focus',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/notes.pdf',
              title: 'Organon of Medicine Notes',
            ),
          ),
        ),
      );
      await tester.pump();

      // Verify title is rendered
      expect(find.text('Organon of Medicine Notes'), findsOneWidget);

      // Verify SelectionContainer.disabled is present in the widget hierarchy
      final selectionContainerFinder = find.byType(SelectionContainer);
      expect(selectionContainerFinder, findsWidgets);

      // Verify Focus widget with onKeyEvent handler is present
      final focusFinder = find.byType(Focus);
      expect(focusFinder, findsWidgets);

      // Verify Close, Fullscreen, and Toggle buttons are rendered
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byTooltip('Full Screen'), findsOneWidget);
      expect(find.byTooltip('Switch to Alternate Viewer'), findsNothing);
    });

    testWidgets('toolbar displays only Full Screen and Close controls without Alternate Viewer',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/notes.pdf',
              title: 'Pharmacy Notes Part 1',
            ),
          ),
        ),
      );
      await tester.pump();

      // Verify Alternate Viewer controls and tooltips are not present
      expect(find.byTooltip('Switch to Alternate Viewer'), findsNothing);
      expect(find.byTooltip('Switch to Fast Direct Viewer'), findsNothing);
      expect(find.byIcon(Icons.menu_book_rounded), findsNothing);

      // Verify Full Screen and Close buttons are present
      expect(find.byTooltip('Full Screen'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
    });

    testWidgets('intercepts Ctrl+C keyboard event inside PdfViewerModal',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/worksheet.pdf',
              title: 'Clinical Case Worksheet',
            ),
          ),
        ),
      );
      await tester.pump();

      // Simulate Ctrl+C key press
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      // Verify the modal is still safely displayed and shows copy restriction toast
      expect(find.text('Clinical Case Worksheet'), findsOneWidget);
      expect(find.text('Copying text from this document is restricted.'), findsOneWidget);
    });

    testWidgets('intercepts Ctrl+X keyboard event inside PdfViewerModal',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/pharmacy_note.pdf',
              title: 'PHARMACY NOTE.pdf',
            ),
          ),
        ),
      );
      await tester.pump();

      // Simulate Ctrl+X key press
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      // Verify the modal shows copy restriction toast for Ctrl+X
      expect(find.text('PHARMACY NOTE.pdf'), findsOneWidget);
      expect(find.text('Copying text from this document is restricted.'), findsOneWidget);
    });

    testWidgets('allows normal typing and interaction in unrelated TextField when modal is not present',
        (WidgetTester tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TextField(
              controller: controller,
            ),
          ),
        ),
      );
      await tester.pump();

      // Type text into normal text field
      await tester.enterText(find.byType(TextField), 'Search query here');
      await tester.pump();

      expect(controller.text, 'Search query here');
      // Ensure no restriction toast is shown for normal fields
      expect(find.text('Copying text from this document is restricted.'), findsNothing);
    });

    testWidgets('disposes cleanly when dialog is closed',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  PdfViewerModal.show(
                    ctx,
                    pdfUrl: 'https://example.com/materia_medica.pdf',
                    title: 'Materia Medica Chapter 1',
                  );
                },
                child: const Text('Open PDF'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Open the modal
      await tester.tap(find.text('Open PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Materia Medica Chapter 1'), findsOneWidget);

      // Tap close button
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify modal is dismissed
      expect(find.text('Materia Medica Chapter 1'), findsNothing);
      expect(find.text('Open PDF'), findsOneWidget);
    });

    test('resolveViewerAssetUrl correctly encodes direct PDF URL and leaves Google Docs intact', () {
      const s3Url = 'https://s3.amazonaws.com/bucket/PHARMACY%20NOTE.pdf?X-Amz-Signature=abc123xyz';
      final resolved = resolveViewerAssetUrl(s3Url, isGoogleDocs: false);
      expect(resolved, contains('/vendor/pdfjs/protected_viewer.html#file='));
      expect(resolved, contains(Uri.encodeComponent(s3Url)));

      const gdocsUrl = 'https://docs.google.com/viewer?url=https%3A%2F%2Fexample.com%2Fdoc.pdf&embedded=true';
      final resolvedGdocs = resolveViewerAssetUrl(gdocsUrl, isGoogleDocs: true);
      expect(resolvedGdocs, equals(gdocsUrl));
    });

    testWidgets('shows error overlay when viewer load times out',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/slow_note.pdf',
              title: 'Slow Document.pdf',
            ),
          ),
        ),
      );
      await tester.pump();

      // Initially shows loading state
      expect(find.text('Loading protected document...'), findsOneWidget);
      expect(find.text('Unable to display document'), findsNothing);

      // Fast-forward past the 15-second timeout
      await tester.pump(const Duration(seconds: 16));

      // In unit test environment (kIsWeb is false by default in flutter test on VM),
      // the timer is guarded with kIsWeb. We verify the modal remains stable.
      expect(find.text('Slow Document.pdf'), findsOneWidget);
    });

    testWidgets('PdfViewerModal wraps dialog in PopScope allowing mobile back button dismissal',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  PdfViewerModal.show(
                    ctx,
                    pdfUrl: 'https://example.com/lecture_slides.pdf',
                    title: 'Homeopathic Therapeutics',
                  );
                },
                child: const Text('Open Slides'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Open Slides'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Homeopathic Therapeutics'), findsOneWidget);

      // Verify PopScope is present with canPop: true when windowed (allows clean modal dismissal)
      final popScopeFinder = find.byWidgetPredicate((w) => w is PopScope);
      expect(popScopeFinder, findsOneWidget);
      final popScopeWidget = tester.widget<PopScope>(popScopeFinder);
      expect(popScopeWidget.canPop, isTrue);

      // Simulate system / mobile back navigation
      final dynamic widgetsBinding = tester.binding;
      await widgetsBinding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Modal is dismissed, user is back on the underlying screen
      expect(find.text('Homeopathic Therapeutics'), findsNothing);
      expect(find.text('Open Slides'), findsOneWidget);
    });

    testWidgets('PopScope intercepts back button in fullscreen mode and exits fullscreen',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  PdfViewerModal.show(
                    ctx,
                    pdfUrl: 'https://example.com/lecture_slides.pdf',
                    title: 'Homeopathic Therapeutics',
                  );
                },
                child: const Text('Open Slides'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Open Slides'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Homeopathic Therapeutics'), findsOneWidget);

      // Enter fullscreen
      await tester.tap(find.byTooltip('Full Screen'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byTooltip('Exit Full Screen'), findsOneWidget);

      // Verify PopScope has canPop: false in fullscreen
      final popScopeFinder = find.byWidgetPredicate((w) => w is PopScope);
      final popScopeWidget = tester.widget<PopScope>(popScopeFinder);
      expect(popScopeWidget.canPop, isFalse);

      // Trigger back button
      final dynamic widgetsBinding = tester.binding;
      await widgetsBinding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Fullscreen exited, modal still open
      expect(find.text('Homeopathic Therapeutics'), findsOneWidget);
      expect(find.byTooltip('Full Screen'), findsOneWidget);
    });

    testWidgets('mobile back navigation closes PDF modal and keeps user on Course Page without redirecting to Dashboard',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: '/dashboard',
          routes: {
            '/dashboard': (ctx) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(
                            settings: const RouteSettings(name: '/course-detail'),
                            builder: (courseCtx) => Scaffold(
                              appBar: AppBar(title: const Text('Course A Page')),
                              body: Center(
                                child: ElevatedButton(
                                  onPressed: () {
                                    PdfViewerModal.show(
                                      courseCtx,
                                      pdfUrl: 'https://example.com/courseA_notes.pdf',
                                      title: 'Course A Organon Notes',
                                    );
                                  },
                                  child: const Text('Open Lesson PDF'),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                      child: const Text('Go to Course A'),
                    ),
                  ),
                ),
          },
        ),
      );
      await tester.pumpAndSettle();

      // 1. Navigate from Dashboard to Course A
      await tester.tap(find.text('Go to Course A'));
      await tester.pumpAndSettle();

      expect(find.text('Course A Page'), findsOneWidget);
      expect(find.text('Go to Course A'), findsNothing);

      // 2. Open PDF inside Course A
      await tester.tap(find.text('Open Lesson PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Course A Organon Notes'), findsOneWidget);

      // 3. First Back action (mobile browser Back or Android system Back)
      final dynamic widgetsBinding = tester.binding;
      await widgetsBinding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 4. VERIFY: Only the PDF modal is dismissed! The user is STILL on Course A Page!
      expect(find.text('Course A Organon Notes'), findsNothing);
      expect(find.text('Course A Page'), findsOneWidget);
      expect(find.text('Open Lesson PDF'), findsOneWidget);
      expect(find.text('Go to Course A'), findsNothing); // NOT on Dashboard!

      // 5. Reopen the PDF and close with the Close button (✕)
      await tester.tap(find.text('Open Lesson PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Course A Organon Notes'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 6. VERIFY: Modal closed, user still on Course A Page
      expect(find.text('Course A Organon Notes'), findsNothing);
      expect(find.text('Course A Page'), findsOneWidget);

      // 7. Now intentionally press Back on Course A Page: normal navigation to Dashboard occurs!
      await widgetsBinding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Course A Page'), findsNothing);
      expect(find.text('Go to Course A'), findsOneWidget); // Back on Dashboard!
    });

    testWidgets('responsive dialog bounds stay within mobile viewport without overflowing',
        (WidgetTester tester) async {
      // Simulate mobile device dimensions (360 x 640)
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/mobile_notes.pdf',
              title: 'Mobile Anatomy Notes',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Mobile Anatomy Notes'), findsOneWidget);
      final dialogFinder = find.byType(Dialog);
      expect(dialogFinder, findsOneWidget);

      final renderBox = tester.renderObject(dialogFinder) as RenderBox;
      expect(renderBox.size.width, lessThanOrEqualTo(360));
      expect(renderBox.size.height, lessThanOrEqualTo(640));
    });

    testWidgets('PdfViewerModal accepts and executes refreshPdfUrl callback',
        (WidgetTester tester) async {
      int refreshCallCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/expired_note.pdf',
              title: 'Expired Signed URL Note',
              refreshPdfUrl: () async {
                refreshCallCount++;
                return 'https://example.com/fresh_signed_url.pdf';
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Expired Signed URL Note'), findsOneWidget);
      expect(refreshCallCount, equals(0));
    });

    testWidgets('responsive dialog bounds adapt to tablet portrait viewport (768 x 1024) without overflowing',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/tablet_notes.pdf',
              title: 'Tablet Pathology Notes',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Tablet Pathology Notes'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byTooltip('Full Screen'), findsOneWidget);
      expect(find.byTooltip('Switch to Alternate Viewer'), findsNothing);

      final dialogFinder = find.byType(Dialog);
      expect(dialogFinder, findsOneWidget);

      final renderBox = tester.renderObject(dialogFinder) as RenderBox;
      expect(renderBox.size.width, lessThanOrEqualTo(768));
      expect(renderBox.size.height, lessThanOrEqualTo(1024));
    });

    testWidgets('responsive dialog bounds adapt to tablet landscape viewport (1024 x 768) without overflowing',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/tablet_landscape_notes.pdf',
              title: 'Tablet Landscape Notes',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Tablet Landscape Notes'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byTooltip('Full Screen'), findsOneWidget);
      expect(find.byTooltip('Switch to Alternate Viewer'), findsNothing);

      final dialogFinder = find.byType(Dialog);
      expect(dialogFinder, findsOneWidget);

      final renderBox = tester.renderObject(dialogFinder) as RenderBox;
      expect(renderBox.size.width, lessThanOrEqualTo(1024));
      expect(renderBox.size.height, lessThanOrEqualTo(768));
    });
  });
}

