void registerPdfIframe({
  required String iframeId,
  required String viewerUrl,
  bool isGoogleDocs = false,
  int? page,
}) {
  // Non-web platforms (e.g. unit tests running on VM) do not register HtmlElementView.
}

String resolveViewerAssetUrl(String viewerUrl, {bool isGoogleDocs = false, int? page}) {
  if (isGoogleDocs) return viewerUrl;
  if (viewerUrl.contains('protected_viewer.html')) return viewerUrl;
  final pageQuery = (page != null && page > 1) ? '&page=$page' : '';
  return '/vendor/pdfjs/protected_viewer.html#file=${Uri.encodeComponent(viewerUrl)}$pageQuery';
}

