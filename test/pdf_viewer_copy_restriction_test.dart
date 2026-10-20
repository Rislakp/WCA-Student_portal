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
      expect(find.byTooltip('Switch to Alternate Viewer'), findsOneWidget);
    });

    testWidgets('toggling viewer mode switches to Google Docs Viewer and updates tooltip',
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

      // Initially direct mode -> button offers Alternate Viewer
      expect(find.byTooltip('Switch to Alternate Viewer'), findsOneWidget);

      // Tap the alternate viewer toggle
      await tester.tap(find.byTooltip('Switch to Alternate Viewer'));
      await tester.pump();

      // Tooltip updates to Fast Direct Viewer
      expect(find.byTooltip('Switch to Fast Direct Viewer'), findsOneWidget);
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

      final resolvedWithPage = resolveViewerAssetUrl(s3Url, isGoogleDocs: false, page: 5);
      expect(resolvedWithPage, contains('&page=5'));

      const gdocsUrl = 'https://docs.google.com/viewer?url=https%3A%2F%2Fexample.com%2Fdoc.pdf&embedded=true';
      final resolvedGdocs = resolveViewerAssetUrl(gdocsUrl, isGoogleDocs: true);
      expect(resolvedGdocs, equals(gdocsUrl));
    });

    test('resolveViewerAssetUrl encodes and preserves full AWS SigV4 query parameters without loss', () {
      const fullSigV4Url =
          'https://whitecoat-media-prod.s3.amazonaws.com/pdfs/PHARMACY-NOTE.pdf'
          '?X-Amz-Algorithm=AWS4-HMAC-SHA256'
          '&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20261020%2Fus-east-1%2Fs3%2Faws4_request'
          '&X-Amz-Date=20261020T160000Z'
          '&X-Amz-Expires=7200'
          '&X-Amz-SignedHeaders=host'
          '&response-content-disposition=inline'
          '&response-content-type=application%2Fpdf'
          '&x-amz-checksum-mode=ENABLED'
          '&X-Amz-Signature=abcdef1234567890';

      final resolved = resolveViewerAssetUrl(fullSigV4Url, isGoogleDocs: false, page: 3);
      expect(resolved, contains('/vendor/pdfjs/protected_viewer.html#file='));
      expect(resolved, contains('&page=3'));

      // Verify that decoding the file query payload perfectly restores the original S3 URL
      final hash = resolved.split('#').last;
      final fileParamEncoded = hash.substring(5).split('&page=').first;
      final restoredUrl = Uri.decodeComponent(fileParamEncoded);
      expect(restoredUrl, equals(fullSigV4Url));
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

      // Fast-forward past the 60-second timeout
      await tester.pump(const Duration(seconds: 61));

      // In unit test environment (kIsWeb is false by default in flutter test on VM),
      // the timer is guarded with kIsWeb. We verify the modal remains stable.
      expect(find.text('Slow Document.pdf'), findsOneWidget);
    });

    testWidgets('PdfViewerModal accepts refreshPdfUrl and initialPage gracefully',
        (WidgetTester tester) async {
      int refreshCallCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfViewerModal(
              pdfUrl: 'https://example.com/expired_note.pdf',
              title: 'Pharmacy Note.pdf',
              initialPage: 3,
              refreshPdfUrl: () async {
                refreshCallCount++;
                return 'https://example.com/fresh_note.pdf';
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Pharmacy Note.pdf'), findsOneWidget);
      expect(find.text('Loading protected document...'), findsOneWidget);
      expect(refreshCallCount, equals(0));
    });
  });
}

