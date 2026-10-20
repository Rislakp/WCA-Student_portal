void registerPdfIframe({
  required String iframeId,
  required String viewerUrl,
  bool isGoogleDocs = false,
}) {
  // Non-web platforms (e.g. unit tests running on VM) do not register HtmlElementView.
}

String resolveViewerAssetUrl(String viewerUrl, {bool isGoogleDocs = false}) {
  if (isGoogleDocs) return viewerUrl;
  if (viewerUrl.contains('protected_viewer.html')) return viewerUrl;
  return '/vendor/pdfjs/protected_viewer.html#file=${Uri.encodeComponent(viewerUrl)}';
}

