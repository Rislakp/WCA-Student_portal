// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;
import 'package:universal_html/html.dart' as html;

void registerPdfIframe({
  required String iframeId,
  required String viewerUrl,
  bool isGoogleDocs = false,
}) {
  ui_web.platformViewRegistry.registerViewFactory(
    iframeId,
    (int viewId) {
      final container = html.DivElement()
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.position = 'relative'
        ..style.overflow = 'hidden';

      final iframe = html.IFrameElement()
        ..src = viewerUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..setAttribute('allowfullscreen', 'true');

      if (isGoogleDocs) {
        iframe.setAttribute('sandbox', 'allow-scripts allow-same-origin allow-forms');

        // Overlay mask placed exactly over the top-right "Pop-out" button of Google Docs Viewer
        final popoutMask = html.DivElement()
          ..style.position = 'absolute'
          ..style.top = '0'
          ..style.right = '0'
          ..style.width = '56px'
          ..style.height = '48px'
          ..style.backgroundColor = '#323639'
          ..style.zIndex = '9999'
          ..style.pointerEvents = 'all'
          ..style.cursor = 'default';

        popoutMask.onClick.listen((e) {
          e.stopPropagation();
          e.preventDefault();
        });

        container.children = [iframe, popoutMask];
      } else {
        container.children = [iframe];
      }

      return container;
    },
  );
}
