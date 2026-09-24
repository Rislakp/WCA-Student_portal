import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:student_frontend/core/utils/watermarked_pdf_theme.dart';
import 'package:student_frontend/widgets/mock_test/answer_key_dialog.dart';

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
  /// Formats the option bracket label dynamically from index or key.
  /// Index 0 -> Option A
  /// Index 1 -> Option B
  /// Index 2 -> Option C
  /// Index 3 -> Option D
  static String formatOptionLabel(int index, [String? rawKey]) {
    if (rawKey != null && rawKey.trim().isNotEmpty) {
      final clean = rawKey.trim();
      final upper = clean.toUpperCase();

      // If key already starts with "OPTION " (e.g. "Option A", "Option 1")
      if (upper.startsWith('OPTION ') && upper.length > 7) {
        final remainder = clean.substring(7).trim().toUpperCase();
        if (remainder.length == 1 && RegExp(r'[A-Za-z]').hasMatch(remainder)) {
          return 'Option $remainder';
        }
        final parsed = int.tryParse(remainder);
        if (parsed != null && parsed >= 0) {
          return 'Option ${String.fromCharCode(65 + (parsed % 26))}';
        }
        return 'Option $remainder';
      }

      // If key is a single alphabetical character (e.g. "A", "B", "C", "D")
      if (clean.length == 1 && RegExp(r'[A-Za-z]').hasMatch(clean)) {
        return 'Option ${clean.toUpperCase()}';
      }

      // If key is a numeric index (e.g. "0", "1", "2")
      if (RegExp(r'^[0-9]+$').hasMatch(clean)) {
        final parsedIdx = int.tryParse(clean);
        if (parsedIdx != null && parsedIdx >= 0) {
          return 'Option ${String.fromCharCode(65 + (parsedIdx % 26))}';
        }
      }
    }

    // Dynamic fallback generated strictly from option index
    final letter = String.fromCharCode(65 + (index % 26));
    return 'Option $letter';
  }

  /// Cleans redundant prefixes from option text (e.g. "Option A: mcq" -> "mcq")
  static String cleanOptionText(String rawText, int index, [String? rawKey]) {
    String text = rawText.trim();
    if (text.isEmpty) return text;

    final letter = String.fromCharCode(65 + (index % 26));
    final keyLetter = (rawKey != null &&
            rawKey.trim().isNotEmpty &&
            rawKey.trim().length == 1 &&
            RegExp(r'[A-Za-z]').hasMatch(rawKey.trim()))
        ? rawKey.trim().toUpperCase()
        : letter;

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

  /// Determines if an option is the correct answer dynamically
  static bool isOptionCorrect({
    required int index,
    required String optionKey,
    required String rawOptionText,
    required String correctOption,
    Map<String, String>? allOptions,
  }) {
    final cleanCorrect = correctOption.trim();
    if (cleanCorrect.isEmpty) return false;

    final optionLetter = String.fromCharCode(65 + (index % 26));
    final keyUpper = optionKey.trim().toUpperCase();
    final correctUpper = cleanCorrect.toUpperCase();

    // 1. Direct letter match (e.g. "A" vs "A")
    if (keyUpper == correctUpper) return true;
    if (optionLetter == correctUpper) return true;

    // 2. "Option A" vs "Option A" or "Option A" vs "A"
    final label = formatOptionLabel(index, optionKey).toUpperCase();
    if (label == correctUpper) return true;
    if (correctUpper == 'OPTION $keyUpper') return true;
    if (correctUpper == 'OPTION $optionLetter') return true;

    // 3. Numeric index match (e.g. "0" for index 0)
    if (cleanCorrect == '$index') return true;

    // 4. Cleaned option text match (e.g. "mcq" vs "mcq")
    final cleanedText = cleanOptionText(rawOptionText, index, optionKey).trim().toLowerCase();
    final cleanedCorrect = cleanOptionText(cleanCorrect, index, optionKey).trim().toLowerCase();
    if (cleanedText.isNotEmpty && cleanedCorrect.isNotEmpty) {
      if (cleanedText == cleanedCorrect) return true;
      if (rawOptionText.trim().toLowerCase() == cleanCorrect.toLowerCase()) return true;
    }

    // 5. Resolution via allOptions helper if available
    if (allOptions != null && allOptions.isNotEmpty) {
      final res = resolveOptionTextAndKey(cleanCorrect, allOptions);
      if (res.isValid && res.key.isNotEmpty) {
        if (res.key.toUpperCase() == keyUpper || res.key.toUpperCase() == optionLetter) {
          return true;
        }
      }
    }

    return false;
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
  }) async {
    final pdf = pw.Document();
    final pageTheme = await WatermarkedPdfTheme.create(
      customLogo: customWatermarkLogo,
    );

    final title = examTitle.trim().isNotEmpty ? examTitle.trim() : 'Exam Answer Key';
    final examDate = date ?? DateTime.now();
    final dateString =
        '${examDate.day.toString().padLeft(2, '0')}-${examDate.month.toString().padLeft(2, '0')}-${examDate.year}';

    final totalQ = totalQuestions ?? items.length;
    final correctQ = totalCorrect ?? items.where((i) => i.isCorrect).length;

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
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
        build: (context) {
          final List<pw.Widget> widgets = [];

          // Exam Overview Card
          widgets.add(
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              margin: const pw.EdgeInsets.only(bottom: 20),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                border: pw.Border.all(color: PdfColors.grey300, width: 1),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    title,
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey900,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'Total Questions: $totalQ',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey800,
                        ),
                      ),
                      if (totalCorrect != null)
                        pw.Text(
                          'Correct Answers: $correctQ / $totalQ',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.green800,
                          ),
                        ),
                      if (score != null)
                        pw.Text(
                          'Score: ${score.toStringAsFixed(score.truncateToDouble() == score ? 0 : 2)}${totalMarks != null ? ' / ${totalMarks.toStringAsFixed(totalMarks.truncateToDouble() == totalMarks ? 0 : 2)}' : ''}',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blue800,
                          ),
                        ),
                      if (percentage != null)
                        pw.Text(
                          'Score: ${percentage.toStringAsFixed(1)}%',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: percentage >= 50 ? PdfColors.green800 : PdfColors.red800,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );

          // Questions List
          for (int qIdx = 0; qIdx < items.length; qIdx++) {
            final item = items[qIdx];
            final qNum = item.index > 0 ? item.index : (qIdx + 1);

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

                    // Options List
                    ...() {
                      final List<pw.Widget> optWidgets = [];
                      final optEntries = item.options.entries.toList();

                      for (int optIdx = 0; optIdx < optEntries.length; optIdx++) {
                        final entry = optEntries[optIdx];
                        final label = formatOptionLabel(optIdx, entry.key);
                        final cleanText = cleanOptionText(entry.value, optIdx, entry.key);

                        final bool isCorrect = isOptionCorrect(
                          index: optIdx,
                          optionKey: entry.key,
                          rawOptionText: entry.value,
                          correctOption: item.correctOption,
                          allOptions: item.options,
                        );

                        optWidgets.add(
                          pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                            child: pw.Row(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                // [ Option A ] bracket label
                                pw.Text(
                                  '[ $label ] ',
                                  style: pw.TextStyle(
                                    fontSize: 10,
                                    fontWeight: pw.FontWeight.bold,
                                    color: isCorrect ? PdfColors.green900 : PdfColors.grey800,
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
                                            fontWeight: isCorrect ? pw.FontWeight.bold : pw.FontWeight.normal,
                                            color: isCorrect ? PdfColors.green900 : PdfColors.grey900,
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
                    if (item.explanation != null && item.explanation!.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 6),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: const pw.BoxDecoration(
                          color: PdfColors.grey100,
                          borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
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
