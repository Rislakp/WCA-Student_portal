// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;
import 'package:universal_html/html.dart' as html;

/// Injects CSS stylesheet once to prevent text selection and dragging across
/// document and attachment viewer containers on web.
void _ensureCopyProtectionStyleSheet() {
  const styleId = 'wca-pdf-copy-protection-styles';
  if (html.document.getElementById(styleId) != null) return;
  final style = html.StyleElement()
    ..id = styleId
    ..innerHtml = '''
      .protected-pdf-container,
      .protected-pdf-container * {
        -webkit-user-select: none !important;
        -moz-user-select: none !important;
        -ms-user-select: none !important;
        user-select: none !important;
        -webkit-touch-callout: none !important;
        -webkit-user-drag: none !important;
        user-drag: none !important;
      }
    ''';
  html.document.head?.children.add(style);
}

void _applyCopyProtectionStyles(html.Element element) {
  element.style
    ..setProperty('-webkit-user-select', 'none')
    ..setProperty('-moz-user-select', 'none')
    ..setProperty('-ms-user-select', 'none')
    ..setProperty('user-select', 'none')
    ..setProperty('-webkit-touch-callout', 'none')
    ..setProperty('-webkit-user-drag', 'none')
    ..setProperty('user-drag', 'none');
  element.setAttribute('unselectable', 'on');
}

/// Resolves the protected viewer HTML asset URL reliably relative to the deployed
/// application base path, preventing relative path failures on nested routes.
String resolveViewerAssetUrl(String viewerUrl, {bool isGoogleDocs = false}) {
  if (isGoogleDocs) return viewerUrl;

  if (viewerUrl.contains('protected_viewer.html')) return viewerUrl;

  String basePath = '/';
  try {
    final baseUriStr = html.document.baseUri;
    if (baseUriStr != null && baseUriStr.isNotEmpty) {
      final parsed = Uri.parse(baseUriStr);
      basePath = parsed.path.endsWith('/') ? parsed.path : '${parsed.path}/';
    }
  } catch (_) {}

  final viewerPath = '${basePath}vendor/pdfjs/protected_viewer.html'
      .replaceAll(RegExp(r'/+'), '/');

  final hashPayload = '#file=${Uri.encodeComponent(viewerUrl)}';

  String origin = '';
  try {
    origin = html.window.location.origin;
  } catch (_) {}

  if (origin.isNotEmpty && !origin.startsWith('null')) {
    return '$origin$viewerPath$hashPayload';
  }
  return '$viewerPath$hashPayload';
}

void registerPdfIframe({
  required String iframeId,
  required String viewerUrl,
  bool isGoogleDocs = false,
}) {
  _ensureCopyProtectionStyleSheet();

  ui_web.platformViewRegistry.registerViewFactory(
    iframeId,
    (int viewId) {
      final container = html.DivElement()
        ..id = 'protected-container-$iframeId'
        ..classes.add('protected-pdf-container')
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.maxWidth = '100%'
        ..style.maxHeight = '100%'
        ..style.position = 'relative'
        ..style.overflow = 'hidden'
        ..setAttribute('data-protected-viewer', 'true');
      _applyCopyProtectionStyles(container);

      final effectiveUrl = resolveViewerAssetUrl(viewerUrl, isGoogleDocs: isGoogleDocs);

      final iframe = html.IFrameElement()
        ..id = 'protected-iframe-$iframeId'
        ..src = effectiveUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.maxWidth = '100%'
        ..style.maxHeight = '100%'
        ..setAttribute('allowfullscreen', 'true')
        ..setAttribute('draggable', 'false');
      _applyCopyProtectionStyles(iframe);

      // Block right-click / context menu on the viewer container
      container.onContextMenu.listen((e) {
        e.preventDefault();
        e.stopPropagation();
      });

      // Block copy events on the viewer container
      container.onCopy.listen((e) {
        e.preventDefault();
        e.stopPropagation();
        try {
          (e as dynamic).clipboardData?.setData('text/plain', '');
        } catch (_) {}
      });

      // Block cut events on the viewer container
      container.onCut.listen((e) {
        e.preventDefault();
        e.stopPropagation();
        try {
          (e as dynamic).clipboardData?.setData('text/plain', '');
        } catch (_) {}
      });

      // Block mouse text selection initiation on the viewer container
      container.onSelectStart.listen((e) {
        e.preventDefault();
        e.stopPropagation();
      });

      // Block drag start on the viewer container
      container.onDragStart.listen((e) {
        e.preventDefault();
        e.stopPropagation();
      });

      // Block Ctrl+C, Ctrl+X, Ctrl+A, Ctrl+P, Ctrl+S on the viewer container
      container.tabIndex = -1;
      container.onKeyDown.listen((e) {
        final isCtrlOrCmd = e.ctrlKey || e.metaKey;
        if (isCtrlOrCmd) {
          final key = e.key?.toLowerCase();
          final code = e.keyCode;
          if (key == 'c' || code == 67 ||
              key == 'x' || code == 88 ||
              key == 'a' || code == 65 ||
              key == 'p' || code == 80 ||
              key == 's' || code == 83) {
            e.preventDefault();
            e.stopPropagation();
          }
        }
      });

      // Best-effort copy restriction for same-origin iframe content
      iframe.onLoad.listen((_) {
        try {
          final dynamic contentWin = iframe.contentWindow;
          final dynamic doc = contentWin?.document ?? (iframe as dynamic).contentDocument;
          if (doc != null) {
            _applyCopyProtectionStyles(doc.documentElement ?? doc.body ?? doc);
            if (doc.body != null) {
              _applyCopyProtectionStyles(doc.body!);
            }
            doc.onContextMenu.listen((e) {
              e.preventDefault();
              e.stopPropagation();
            });
            doc.onCopy.listen((e) {
              e.preventDefault();
              e.stopPropagation();
              try {
                (e as dynamic).clipboardData?.setData('text/plain', '');
              } catch (_) {}
            });
            doc.onCut.listen((e) {
              e.preventDefault();
              e.stopPropagation();
              try {
                (e as dynamic).clipboardData?.setData('text/plain', '');
              } catch (_) {}
            });
            doc.onSelectStart.listen((e) {
              e.preventDefault();
              e.stopPropagation();
            });
            doc.onDragStart.listen((e) {
              e.preventDefault();
              e.stopPropagation();
            });
            doc.onKeyDown.listen((e) {
              if ((e.ctrlKey || e.metaKey) &&
                  (e.key?.toLowerCase() == 'c' ||
                      e.keyCode == 67 ||
                      e.key?.toLowerCase() == 'x' ||
                      e.keyCode == 88 ||
                      e.key?.toLowerCase() == 'a' ||
                      e.keyCode == 65 ||
                      e.key?.toLowerCase() == 'p' ||
                      e.keyCode == 80 ||
                      e.key?.toLowerCase() == 's' ||
                      e.keyCode == 83)) {
                e.preventDefault();
                e.stopPropagation();
              }
            });
          }
        } catch (_) {
          // Cross-origin iframe (e.g. S3 presigned URL or Google Docs Viewer).
          // Access to contentDocument is restricted by browser Same-Origin Policy.
        }
      });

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
        _applyCopyProtectionStyles(popoutMask);

        popoutMask.onClick.listen((e) {
          e.stopPropagation();
          e.preventDefault();
        });
        popoutMask.onContextMenu.listen((e) {
          e.stopPropagation();
          e.preventDefault();
        });
        popoutMask.onDragStart.listen((e) {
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
