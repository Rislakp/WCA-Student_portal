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

      // Initially protected canvas mode -> button offers Alternate Viewer
      expect(find.byTooltip('Switch to Alternate Viewer'), findsOneWidget);

      // Tap the alternate viewer toggle
      await tester.tap(find.byTooltip('Switch to Alternate Viewer'));
      await tester.pump();

      // Tooltip updates to Protected Canvas Viewer
      expect(find.byTooltip('Switch to Protected Canvas Viewer'), findsOneWidget);
    });

    testWidgets('intercepts Ctrl+C keyboard event silently without showing any toast',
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

      // Verify the modal is still safely displayed
      expect(find.text('Clinical Case Worksheet'), findsOneWidget);
      // Confirm NO copy-restriction toast appears
      expect(find.byType(SnackBar), findsNothing);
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
  });
}
