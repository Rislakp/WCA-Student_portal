void registerPdfIframe({
  required String iframeId,
  required String viewerUrl,
  bool isGoogleDocs = false,
}) {
  // Non-web platforms (e.g. unit tests running on VM) do not register HtmlElementView.
}
