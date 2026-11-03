/// Enumeration of supported document formats across White Coat Academy.
enum DocumentFormat {
  pdf,
  docx,
  doc,
  excel,
  unknown,
}

/// Utility for detecting and classifying document types by URL, S3 key, title,
/// filename, MIME type, and binary magic bytes.
class DocumentTypeHelper {
  // Regex patterns matching compound Word extensions with duplicate download counters
  // or trailing .pdf artifact suffixes (e.g. "PHARMACY NOTES 5.docx (1).pdf",
  // "PHARMACY-NOTES-5.docx-1-.pdf", "notes.docx.pdf", "document.doc (1).pdf").
  static final RegExp _compoundDocxRegex = RegExp(
    r'\.docx([ _-]*(?:\(\d+\)|\d+))?\.pdf',
    caseSensitive: false,
  );
  static final RegExp _compoundDocRegex = RegExp(
    r'\.doc([ _-]*(?:\(\d+\)|\d+))?\.pdf',
    caseSensitive: false,
  );

  /// Detects the document format using the strict 4-level classification priority:
  /// 1. Actual file magic bytes when available (highest precedence).
  /// 2. Reliable MIME type from attachment metadata.
  /// 3. Original filename, stored filename, and compound extension checks.
  /// 4. Extension as the final fallback.
  static DocumentFormat detectFormat({
    String? url,
    String? s3Key,
    String? title,
    String? fileName,
    String? originalFileName,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    // -------------------------------------------------------------------------
    // PRIORITY 1: Binary Magic Bytes (highest priority when available)
    // -------------------------------------------------------------------------
    if (headerBytes != null && headerBytes.length >= 4) {
      // PDF: %PDF (0x25, 0x50, 0x44, 0x46)
      // Genuine PDF bytes ALWAYS indicate PDF regardless of any filename text.
      if (headerBytes[0] == 0x25 &&
          headerBytes[1] == 0x50 &&
          headerBytes[2] == 0x44 &&
          headerBytes[3] == 0x46) {
        return DocumentFormat.pdf;
      }

      // ZIP / DOCX / XLSX: PK\x03\x04 (0x50, 0x4B, 0x03, 0x04) or PK\x05\x06 / PK\x07\x08
      if (headerBytes[0] == 0x50 &&
          headerBytes[1] == 0x4B &&
          ((headerBytes[2] == 0x03 && headerBytes[3] == 0x04) ||
              (headerBytes[2] == 0x05 && headerBytes[3] == 0x06) ||
              (headerBytes[2] == 0x07 && headerBytes[3] == 0x08))) {
        if (_isExcelIndicator(
          url: url,
          s3Key: s3Key,
          title: title,
          fileName: fileName,
          originalFileName: originalFileName,
          mimeType: mimeType,
        )) {
          return DocumentFormat.excel;
        }
        return DocumentFormat.docx;
      }

      // Legacy Microsoft Compound File Binary (OLE2 / DOC / XLS): 0xD0 0xCF 0x11 0xE0
      if (headerBytes[0] == 0xD0 &&
          headerBytes[1] == 0xCF &&
          headerBytes[2] == 0x11 &&
          headerBytes[3] == 0xE0) {
        if (_isExcelIndicator(
          url: url,
          s3Key: s3Key,
          title: title,
          fileName: fileName,
          originalFileName: originalFileName,
          mimeType: mimeType,
        )) {
          return DocumentFormat.excel;
        }
        return DocumentFormat.doc;
      }
    }

    // -------------------------------------------------------------------------
    // PRIORITY 3 (Special Compound Word Guard before generic/default MIME):
    // Check if filename has an explicit compound Word extension (e.g.
    // "PHARMACY NOTES 5.docx (1).pdf" or "PHARMACY-NOTES-5.docx-1-.pdf").
    // In S3 / White Coat Academy, attachments uploaded under pdfNotes get
    // auto-assigned "application/pdf" purely due to the trailing ".pdf".
    // When no PDF magic bytes were found, an explicit compound Word name indicates
    // the document's true format is DOCX/DOC.
    // -------------------------------------------------------------------------
    final compoundFormat = _detectCompoundWordFormat(
      url: url,
      s3Key: s3Key,
      title: title,
      fileName: fileName,
      originalFileName: originalFileName,
    );
    if (compoundFormat != null) {
      return compoundFormat;
    }

    // -------------------------------------------------------------------------
    // PRIORITY 2: Reliable MIME Type from Attachment Metadata
    // -------------------------------------------------------------------------
    final mime = (mimeType ?? '').toLowerCase().trim();
    if (mime.isNotEmpty && !_isGenericMimeType(mime)) {
      if (mime.contains('wordprocessingml') ||
          mime.contains('officedocument.word') ||
          mime == 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' ||
          mime == 'application/vnd.ms-word.document.macroenabled.12') {
        return DocumentFormat.docx;
      }
      if (mime == 'application/msword' || mime.contains('msword')) {
        return DocumentFormat.doc;
      }
      if (mime.contains('spreadsheet') ||
          mime.contains('excel') ||
          mime == 'application/vnd.ms-excel' ||
          mime == 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') {
        return DocumentFormat.excel;
      }
      if (mime == 'application/pdf' || mime == 'application/x-pdf') {
        return DocumentFormat.pdf;
      }
    }

    // -------------------------------------------------------------------------
    // PRIORITY 3: Original Filename, Stored Filename, S3 Key, Title, and URL
    // -------------------------------------------------------------------------
    final candidates = [fileName, originalFileName, title, s3Key, url];
    for (final candidate in candidates) {
      final ext = _extractCleanExtension(candidate);
      if (ext.isNotEmpty) {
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
        }
      }
    }

    // -------------------------------------------------------------------------
    // PRIORITY 4: Extension & Substring Fallback
    // -------------------------------------------------------------------------
    final combined = candidates
        .where((c) => c != null && c.trim().isNotEmpty)
        .join(' ')
        .toLowerCase();

    if (combined.contains('.docx')) {
      return DocumentFormat.docx;
    }
    if (combined.contains('.doc') &&
        !combined.contains('.document') &&
        !combined.contains('.docx')) {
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
    String? fileName,
    String? originalFileName,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    final fmt = detectFormat(
      url: url,
      s3Key: s3Key,
      title: title,
      fileName: fileName,
      originalFileName: originalFileName,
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
    String? fileName,
    String? originalFileName,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    final fmt = detectFormat(
      url: url,
      s3Key: s3Key,
      title: title,
      fileName: fileName,
      originalFileName: originalFileName,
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
    String? fileName,
    String? originalFileName,
    String? mimeType,
    List<int>? headerBytes,
  }) {
    final fmt = detectFormat(
      url: url,
      s3Key: s3Key,
      title: title,
      fileName: fileName,
      originalFileName: originalFileName,
      mimeType: mimeType,
      headerBytes: headerBytes,
    );
    return fmt == DocumentFormat.doc;
  }

  /// Detects compound Word duplicate filenames such as "PHARMACY NOTES 5.docx (1).pdf"
  /// or "PHARMACY-NOTES-5.docx-1-.pdf" across all candidate names.
  static DocumentFormat? _detectCompoundWordFormat({
    String? url,
    String? s3Key,
    String? title,
    String? fileName,
    String? originalFileName,
  }) {
    for (final candidate in [fileName, originalFileName, title, s3Key, url]) {
      if (candidate == null || candidate.trim().isEmpty) continue;
      final clean = candidate.trim().split('?').first.split('#').first;
      String decoded = clean;
      try {
        decoded = Uri.decodeComponent(clean);
      } catch (_) {}

      if (_compoundDocxRegex.hasMatch(clean) || _compoundDocxRegex.hasMatch(decoded)) {
        return DocumentFormat.docx;
      }
      if (_compoundDocRegex.hasMatch(clean) || _compoundDocRegex.hasMatch(decoded)) {
        return DocumentFormat.doc;
      }
    }
    return null;
  }

  /// Checks whether metadata indicates an Excel spreadsheet.
  static bool _isExcelIndicator({
    String? url,
    String? s3Key,
    String? title,
    String? fileName,
    String? originalFileName,
    String? mimeType,
  }) {
    final mime = (mimeType ?? '').toLowerCase().trim();
    if (mime.contains('spreadsheet') ||
        mime.contains('excel') ||
        mime == 'application/vnd.ms-excel' ||
        mime == 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') {
      return true;
    }
    for (final candidate in [fileName, originalFileName, title, s3Key, url]) {
      final ext = _extractCleanExtension(candidate);
      if (ext == '.xlsx' || ext == '.xls' || ext == '.csv') {
        return true;
      }
    }
    return false;
  }

  /// Determines whether a MIME type is a generic fallback that lacks document specificity.
  static bool _isGenericMimeType(String mime) {
    return mime.isEmpty ||
        mime == 'application/octet-stream' ||
        mime == 'binary/octet-stream' ||
        mime == 'application/x-download' ||
        mime == 'application/force-download' ||
        mime == 'text/plain' ||
        mime == 'unknown';
  }

  /// Extracts the effective lower-case file extension (e.g. '.docx', '.pdf').
  static String _extractCleanExtension(String? candidate) {
    if (candidate == null || candidate.trim().isEmpty) return '';
    final clean = candidate.trim().split('?').first.split('#').first;
    final segment = clean.contains('/') ? clean.split('/').last.trim() : clean;
    final lastDot = segment.lastIndexOf('.');
    if (lastDot != -1 && lastDot < segment.length - 1) {
      final ext = segment.substring(lastDot).toLowerCase().trim();
      if (ext.length >= 3 && ext.length <= 6 && !ext.contains(' ') && !ext.contains('/')) {
        return ext;
      }
    }
    return '';
  }

  /// Resolves a user-friendly filename from available metadata.
  static String resolveFileName({
    String? url,
    String? s3Key,
    String? title,
    String? fileName,
    String? originalFileName,
    String defaultName = 'document.docx',
  }) {
    for (final candidate in [title, fileName, originalFileName]) {
      final t = (candidate ?? '').trim();
      if (t.isNotEmpty) {
        return t;
      }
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
