/// Enumeration of supported document formats across White Coat Academy.
enum DocumentFormat {
  pdf,
  docx,
  doc,
  excel,
  unknown,
}

/// Utility for detecting and classifying document types by URL, S3 key, title,
/// MIME type, and binary magic bytes.
class DocumentTypeHelper {
  /// Detects the document format using available metadata and optional magic bytes.
  static DocumentFormat detectFormat({
    String? url,
    String? s3Key,
    String? title,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    // 1. Check binary magic bytes first if available (most reliable)
    if (headerBytes != null && headerBytes.length >= 4) {
      // PDF: %PDF (0x25, 0x50, 0x44, 0x46)
      if (headerBytes[0] == 0x25 &&
          headerBytes[1] == 0x50 &&
          headerBytes[2] == 0x44 &&
          headerBytes[3] == 0x46) {
        return DocumentFormat.pdf;
      }

      // ZIP / DOCX / XLSX: PK\x03\x04 (0x50, 0x4B, 0x03, 0x04)
      if (headerBytes[0] == 0x50 &&
          headerBytes[1] == 0x4B &&
          headerBytes[2] == 0x03 &&
          headerBytes[3] == 0x04) {
        // If extension says xlsx, it's excel; otherwise default to docx for PK zip
        final ext = _extractExtension(url: url, s3Key: s3Key, title: title);
        if (ext == '.xlsx' || ext == '.xls') {
          return DocumentFormat.excel;
        }
        return DocumentFormat.docx;
      }

      // Legacy Microsoft Compound File Binary (OLE2 / DOC): 0xD0 0xCF 0x11 0xE0
      if (headerBytes[0] == 0xD0 &&
          headerBytes[1] == 0xCF &&
          headerBytes[2] == 0x11 &&
          headerBytes[3] == 0xE0) {
        final ext = _extractExtension(url: url, s3Key: s3Key, title: title);
        if (ext == '.xls') {
          return DocumentFormat.excel;
        }
        return DocumentFormat.doc;
      }
    }

    // 2. Check MIME type if provided
    final mime = (mimeType ?? '').toLowerCase().trim();
    if (mime.isNotEmpty) {
      if (mime == 'application/pdf' || mime.contains('pdf')) {
        return DocumentFormat.pdf;
      }
      if (mime.contains('wordprocessingml') ||
          mime.contains('officedocument.word') ||
          mime == 'application/vnd.openxmlformats-officedocument.wordprocessingml.document') {
        return DocumentFormat.docx;
      }
      if (mime == 'application/msword' || mime.contains('msword')) {
        return DocumentFormat.doc;
      }
      if (mime.contains('spreadsheet') ||
          mime.contains('excel') ||
          mime == 'application/vnd.ms-excel') {
        return DocumentFormat.excel;
      }
    }

    // 3. Check filename extension from title, s3Key, and URL
    final ext = _extractExtension(url: url, s3Key: s3Key, title: title);
    switch (ext) {
      case '.docx':
        return DocumentFormat.docx;
      case '.doc':
        return DocumentFormat.doc;
      case '.pdf':
        return DocumentFormat.pdf;
      case '.xlsx':
      case '.xls':
      case '.csv':
        return DocumentFormat.excel;
      default:
        // Check for compound names like "filename.docx (1).pdf" -> that's PDF
        // But if title is "Document.docx", ext is ".docx"
        break;
    }

    // 4. Substring checks for URLs with parameters or paths containing .docx/.doc/.pdf
    final combined = '${url ?? ''} ${s3Key ?? ''} ${title ?? ''}'.toLowerCase();
    if (combined.contains('.docx')) {
      // Guard against ".docx.pdf" or ".docx (1).pdf"
      if (!combined.contains('.docx.pdf') && !combined.contains('.docx (1).pdf') && !combined.contains('.docx%20(1).pdf')) {
        return DocumentFormat.docx;
      }
    }
    if (combined.contains('.doc') && !combined.contains('.doc.') && !combined.contains('.docx')) {
      return DocumentFormat.doc;
    }
    if (combined.contains('.pdf')) {
      return DocumentFormat.pdf;
    }
    if (combined.contains('.xlsx') || combined.contains('.xls')) {
      return DocumentFormat.excel;
    }

    return DocumentFormat.unknown;
  }

  /// Returns true if the file is a Microsoft Word document (.docx or .doc).
  static bool isWordDocument({
    String? url,
    String? s3Key,
    String? title,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    final fmt = detectFormat(
      url: url,
      s3Key: s3Key,
      title: title,
      mimeType: mimeType,
      headerBytes: headerBytes,
    );
    return fmt == DocumentFormat.docx || fmt == DocumentFormat.doc;
  }

  /// Returns true if the file is specifically a modern OpenXML DOCX document.
  static bool isDocx({
    String? url,
    String? s3Key,
    String? title,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    final fmt = detectFormat(
      url: url,
      s3Key: s3Key,
      title: title,
      mimeType: mimeType,
      headerBytes: headerBytes,
    );
    return fmt == DocumentFormat.docx;
  }

  /// Returns true if the file is a legacy Word 97-2003 binary .doc document.
  static bool isLegacyDoc({
    String? url,
    String? s3Key,
    String? title,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    final fmt = detectFormat(
      url: url,
      s3Key: s3Key,
      title: title,
      mimeType: mimeType,
      headerBytes: headerBytes,
    );
    return fmt == DocumentFormat.doc;
  }

  /// Extracts the effective lower-case file extension (e.g. '.docx', '.pdf').
  static String _extractExtension({String? url, String? s3Key, String? title}) {
    for (final candidate in [title, s3Key, url]) {
      if (candidate == null || candidate.trim().isEmpty) continue;
      final clean = candidate.trim().split('?').first.split('#').first;
      final lastDot = clean.lastIndexOf('.');
      if (lastDot != -1 && lastDot < clean.length - 1) {
        final ext = clean.substring(lastDot).toLowerCase().trim();
        // Check if extension is 2-5 chars (e.g. .doc, .docx, .pdf, .xls)
        if (ext.length >= 3 && ext.length <= 6 && !ext.contains('/') && !ext.contains(' ')) {
          return ext;
        }
      }
    }
    return '';
  }

  /// Resolves a user-friendly filename from URL, key, or title.
  static String resolveFileName({
    String? url,
    String? s3Key,
    String? title,
    String defaultName = 'document.docx',
  }) {
    final t = (title ?? '').trim();
    if (t.isNotEmpty) {
      final ext = _extractExtension(url: url, s3Key: s3Key, title: title);
      if (ext.isNotEmpty && t.toLowerCase().endsWith(ext)) {
        return t;
      }
      return ext.isNotEmpty ? '$t$ext' : '$t.docx';
    }
    for (final candidate in [s3Key, url]) {
      if (candidate == null || candidate.trim().isEmpty) continue;
      final clean = candidate.trim().split('?').first.split('#').first;
      if (clean.contains('/')) {
        final last = clean.split('/').last.trim();
        if (last.isNotEmpty) return last;
      }
    }
    return defaultName;
  }
}

