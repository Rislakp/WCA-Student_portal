import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:student_frontend/core/utils/watermarked_pdf_theme.dart';
import 'package:student_frontend/utils/document_viewer_utils.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

class AnswerKeyPdfSummary {
  final int totalQuestions;
  final int correct;
  final int wrong;
  final int unanswered;

  const AnswerKeyPdfSummary({
    required this.totalQuestions,
    required this.correct,
    required this.wrong,
    required this.unanswered,
  });
}

/// Service responsible for generating watermarked Exam Answer Sheet / Answer Key PDFs
/// with clean, dynamically formatted option labels:
///
/// Example:
/// Q1. testing courses
///
/// [ Option A ] mcq (CORRECT ANSWER)
/// [ Option B ] lpj
/// [ Option C ] cwaecs
/// [ Option D ] cswds
class AnswerKeyPdfService {
  /// Derives the PDF overview from the complete answer-key dataset.  Callers
  /// supply every exam question in [items], including skipped questions.
  static AnswerKeyPdfSummary summarizeItems(List<AnswerKeyItem> items) {
    final answered = items.where((item) => item.isAnswered).toList();
    final correct = answered.where((item) => item.isCorrect).length;
    return AnswerKeyPdfSummary(
      totalQuestions: items.length,
      correct: correct,
      wrong: answered.length - correct,
      unanswered: items.length - answered.length,
    );
  }

  /// Formats the option bracket label dynamically from index or key.
  /// Index 0 -> Option A
  /// Index 1 -> Option B
  /// Index 2 -> Option C
  /// Extracts the canonical single-letter option key (e.g. 'A', 'B', 'C', 'D')
  /// displayed for the option at [index] with [rawKey].
  static String formatOptionKey(int index, [String? rawKey]) {
    if (rawKey != null && rawKey.trim().isNotEmpty) {
      final clean = rawKey.trim();
      final upper = clean.toUpperCase();

      // If key already starts with "OPTION " (e.g. "Option A", "Option 1")
      if (upper.startsWith('OPTION ') && upper.length > 7) {
        final remainder = clean.substring(7).trim().toUpperCase();
        if (remainder.length == 1 && RegExp(r'[A-Za-z]').hasMatch(remainder)) {
          return remainder;
        }
        final parsed = int.tryParse(remainder);
        if (parsed != null && parsed >= 0) {
          return String.fromCharCode(65 + (parsed % 26));
        }
        return remainder;
      }

      // If key is a single alphabetical character (e.g. "A", "B", "C", "D")
      if (clean.length == 1 && RegExp(r'[A-Za-z]').hasMatch(clean)) {
        return clean.toUpperCase();
      }

      // If key is a numeric index (e.g. "0", "1", "2")
      if (RegExp(r'^[0-9]+$').hasMatch(clean)) {
        final parsedIdx = int.tryParse(clean);
        if (parsedIdx != null && parsedIdx >= 0) {
          return String.fromCharCode(65 + (parsedIdx % 26));
        }
      }
    }

    // Dynamic fallback generated strictly from option index
    return String.fromCharCode(65 + (index % 26));
  }

  /// Formats the option bracket label dynamically from index or key.
  /// Index 0 -> Option A
  /// Index 1 -> Option B
  /// Index 2 -> Option C
  /// Index 3 -> Option D
  static String formatOptionLabel(int index, [String? rawKey]) {
    final key = formatOptionKey(index, rawKey);
    return 'Option $key';
  }

  /// Cleans redundant prefixes from option text (e.g. "Option A: mcq" -> "mcq")
  static String cleanOptionText(String rawText, int index, [String? rawKey]) {
    String text = rawText.trim();
    if (text.isEmpty) return text;

    final letter = String.fromCharCode(65 + (index % 26));
    final keyLetter = formatOptionKey(index, rawKey);

    // Remove prefixes like "Option A: ", "Option A - ", "Option A. ", "A: ", "A. ", "A) "
    final prefixPattern = RegExp(
      r'^(?:Option\s*[' +
          keyLetter +
          letter +
          r']\s*[:\.\-]?\s*|[' +
          keyLetter +
          letter +
          r']\s*[:\.\)\-]\s*)',
      caseSensitive: false,
    );

    final cleaned = text.replaceFirst(prefixPattern, '').trim();
    return cleaned.isNotEmpty ? cleaned : text;
  }

  /// Safely downloads or decodes image bytes for a question image.
  static Future<Uint8List?> fetchImageBytes(
    String rawUrl, {
    http.Client? client,
  }) async {
    try {
      final trimmed = rawUrl.trim();
      if (trimmed.isEmpty) return null;

      if (trimmed.startsWith('data:image')) {
        final commaIdx = trimmed.indexOf(',');
        if (commaIdx != -1) {
          final b64 = trimmed.substring(commaIdx + 1);
          return base64Decode(b64);
        }
      }

      final resolved = DocumentViewerUtils.resolveUrl(trimmed);
      if (resolved.isEmpty) return null;

      final uri = Uri.tryParse(resolved);
      if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
        return null;
      }

      final c = client ?? http.Client();
      try {
        final response = await c.get(uri).timeout(const Duration(seconds: 8));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
      } finally {
        if (client == null) {
          c.close();
        }
      }
    } catch (e) {
      debugPrint('[PDF IMAGE FETCH] Error loading image for PDF: $e (url: $rawUrl)');
    }
    return null;
  }

  /// Safely creates a pdf [pw.MemoryImage] from binary bytes.
  static pw.MemoryImage? tryCreatePdfImage(Uint8List bytes) {
    try {
      return pw.MemoryImage(bytes);
    } catch (e) {
      debugPrint('[PDF IMAGE PARSE] Failed to create MemoryImage: $e');
      return null;
    }
  }

  /// Generates the watermarked Answer Key PDF binary data.
  static Future<Uint8List> generateAnswerKeyPdf({
    required String examTitle,
    required List<AnswerKeyItem> items,
    String? studentName,
    int? totalCorrect,
    int? totalQuestions,
    double? percentage,
    double? score,
    double? totalMarks,
    DateTime? date,
    pw.ImageProvider? customWatermarkLogo,
    Map<String, pw.ImageProvider>? preloadedImages,
    http.Client? httpClient,
  }) async {
    final pdf = pw.Document();
    final pageTheme = await WatermarkedPdfTheme.create(
      customLogo: customWatermarkLogo,
    );

    // Pre-load question images before PDF finalization
    final Map<String, pw.ImageProvider> loadedImages = {};
    if (preloadedImages != null) {
      loadedImages.addAll(preloadedImages);
    }

    final List<Future<void>> loadTasks = [];
    for (final item in items) {
      final imgUrl = item.imageUrl?.trim();
      if (imgUrl != null && imgUrl.isNotEmpty && !loadedImages.containsKey(imgUrl)) {
        loadTasks.add(() async {
          final bytes = await fetchImageBytes(imgUrl, client: httpClient);
          if (bytes != null) {
            final pdfImage = tryCreatePdfImage(bytes);
            if (pdfImage != null) {
              loadedImages[imgUrl] = pdfImage;
            }
          }
        }());
      }
    }
    if (loadTasks.isNotEmpty) {
      await Future.wait(loadTasks);
    }

    final title =
        examTitle.trim().isNotEmpty ? examTitle.trim() : 'Exam Answer Key';
    final examDate = date ?? DateTime.now();
    final dateString =
        '${examDate.day.toString().padLeft(2, '0')}-${examDate.month.toString().padLeft(2, '0')}-${examDate.year}';

    // Never derive the PDF summary from submitted answers or server counters.
    // [items] is the complete-question + submitted-answer merge used by the
    // on-screen Answer Key, so its length is the source of truth.

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        header: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 16),
          padding: const pw.EdgeInsets.only(bottom: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey300, width: 1),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'WHITE COAT ACADEMY',
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue900,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Official Exam Answer Sheet & Solution Key',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Date: $dateString',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                  if (studentName != null && studentName.trim().isNotEmpty)
                    pw.Text(
                      'Student: ${studentName.trim()}',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey800,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 16),
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey300, width: 1),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'White Coat Academy Student Portal',
                style:
                    const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style:
                    const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
        build: (context) {
          final List<pw.Widget> widgets = [];

          // Exam Title
          widgets.add(
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 20),
              child: pw.Text(
                title,
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey900,
                ),
              ),
            ),
          );

          // Questions List
          for (int qIdx = 0; qIdx < items.length; qIdx++) {
            final item = items[qIdx];
            final qNum = item.index > 0 ? item.index : (qIdx + 1);

            final pw.ImageProvider? qImage = (item.hasImage && item.imageUrl != null)
                ? loadedImages[item.imageUrl!.trim()]
                : null;

            widgets.add(
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 16),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // Question Header: Q1. testing courses
                    pw.Text(
                      'Q$qNum. ${item.questionText}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey900,
                      ),
                    ),
                    pw.SizedBox(height: 8),

                    // Optional Question Image
                    if (qImage != null) ...[
                      pw.Container(
                        margin: const pw.EdgeInsets.only(bottom: 8),
                        constraints: const pw.BoxConstraints(
                          maxHeight: 180,
                          maxWidth: 380,
                        ),
                        alignment: pw.Alignment.centerLeft,
                        child: pw.ClipRRect(
                          horizontalRadius: 4,
                          verticalRadius: 4,
                          child: pw.Image(
                            qImage,
                            fit: pw.BoxFit.contain,
                          ),
                        ),
                      ),
                    ],

                    // Options List
                    ...() {
                      final List<pw.Widget> optWidgets = [];
                      final optEntries = item.options.entries.toList();

                      for (int optIdx = 0;
                          optIdx < optEntries.length;
                          optIdx++) {
                        final entry = optEntries[optIdx];
                        final label = formatOptionLabel(optIdx, entry.key);
                        final cleanText =
                            cleanOptionText(entry.value, optIdx, entry.key);

                        final correctKey = item.correctOptionKey.trim().toUpperCase();
                        final displayedOptionKey =
                            formatOptionKey(optIdx, entry.key).trim().toUpperCase();
                        final rawKey = entry.key.trim().toUpperCase();
                        final bool isCorrect = correctKey.isNotEmpty &&
                            (displayedOptionKey == correctKey ||
                                rawKey == correctKey);
                        optWidgets.add(
                          pw.Padding(
                            padding:
                                const pw.EdgeInsets.symmetric(vertical: 2.5),
                            child: pw.Row(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                // [ Option A ] bracket label
                                pw.Text(
                                  '[ $label ] ',
                                  style: pw.TextStyle(
                                    fontSize: 10,
                                    fontWeight: pw.FontWeight.bold,
                                    color: isCorrect
                                        ? PdfColors.green900
                                        : PdfColors.grey800,
                                  ),
                                ),
                                // Option Text
                                pw.Expanded(
                                  child: pw.RichText(
                                    text: pw.TextSpan(
                                      children: [
                                        pw.TextSpan(
                                          text: cleanText,
                                          style: pw.TextStyle(
                                            fontSize: 10,
                                            fontWeight: isCorrect
                                                ? pw.FontWeight.bold
                                                : pw.FontWeight.normal,
                                            color: isCorrect
                                                ? PdfColors.green900
                                                : PdfColors.grey900,
                                          ),
                                        ),
                                        if (isCorrect)
                                          pw.TextSpan(
                                            text: ' (CORRECT ANSWER)',
                                            style: pw.TextStyle(
                                              fontSize: 9,
                                              fontWeight: pw.FontWeight.bold,
                                              color: PdfColors.green700,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      return optWidgets;
                    }(),

                    // Optional Explanation
                    if (item.explanation != null &&
                        item.explanation!.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 6),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: const pw.BoxDecoration(
                          color: PdfColors.grey100,
                          borderRadius:
                              pw.BorderRadius.all(pw.Radius.circular(4)),
                        ),
                        child: pw.Text(
                          'Explanation: ${item.explanation!.trim()}',
                          style: const pw.TextStyle(
                            fontSize: 9,
                            fontStyle: pw.FontStyle.italic,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ),
                    ],

                    pw.SizedBox(height: 8),
                    pw.Divider(color: PdfColors.grey200, thickness: 0.5),
                  ],
                ),
              ),
            );
          }

          return widgets;
        },
      ),
    );

    return pdf.save();
  }
}
