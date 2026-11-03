import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/core/utils/document_type_helper.dart';
import 'package:student_frontend/core/utils/download_helper.dart';
import 'package:student_frontend/models/docx_document_model.dart';
import 'package:student_frontend/pages/courses/widgets/pdf_viewer_modal.dart';
import 'package:student_frontend/pages/courses/widgets/word_viewer_modal.dart';
import 'package:student_frontend/services/docx_parser_service.dart';

/// Helper to generate a genuine in-memory DOCX ZIP archive for testing.
Uint8List createSampleDocxBytes({
  bool includeHeadings = true,
  bool includeTable = true,
  bool includeImage = true,
  bool includePageBreak = true,
}) {
  final archive = Archive();

  // 1. [Content_Types].xml
  const contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Default Extension="png" ContentType="image/png"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';
  archive.addFile(ArchiveFile(
    '[Content_Types].xml',
    contentTypesXml.length,
    utf8.encode(contentTypesXml),
  ));

  // 2. _rels/.rels
  const rootRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';
  archive.addFile(ArchiveFile(
    '_rels/.rels',
    rootRelsXml.length,
    utf8.encode(rootRelsXml),
  ));

  // 3. word/_rels/document.xml.rels
  const docRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rIdImage1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image1.png"/>
</Relationships>''';
  archive.addFile(ArchiveFile(
    'word/_rels/document.xml.rels',
    docRelsXml.length,
    utf8.encode(docRelsXml),
  ));

  // 4. word/media/image1.png (valid 1x1 transparent PNG)
  final pngBytes = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);
  if (includeImage) {
    archive.addFile(ArchiveFile(
      'word/media/image1.png',
      pngBytes.length,
      pngBytes,
    ));
  }

  // 5. word/document.xml
  final docBuffer = StringBuffer();
  docBuffer.write('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
            xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
            xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
            xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <w:body>
''');

  if (includeHeadings) {
    docBuffer.write('''
    <!-- Title -->
    <w:p>
      <w:pPr><w:pStyle w:val="Title"/><w:jc w:val="center"/></w:pPr>
      <w:r><w:t>White Coat Academy Medical Study Guide</w:t></w:r>
    </w:p>

    <!-- Heading 1 -->
    <w:p>
      <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
      <w:r><w:t>Chapter 1: Respiratory Physiology</w:t></w:r>
    </w:p>

    <!-- Heading 2 -->
    <w:p>
      <w:pPr><w:pStyle w:val="Heading2"/></w:pPr>
      <w:r><w:t>1.1 Pulmonary Mechanics and Gas Exchange</w:t></w:r>
    </w:p>
''');
  }

  // Paragraphs with formatted runs (bold, italic, color, highlight, font size)
  docBuffer.write('''
    <w:p>
      <w:pPr><w:spacing w:before="120" w:after="240"/><w:jc w:val="both"/></w:pPr>
      <w:r>
        <w:rPr><w:b/></w:rPr>
        <w:t>Pulmonary ventilation</w:t>
      </w:r>
      <w:r>
        <w:t> is the movement of air into and out of the lungs. </w:t>
      </w:r>
      <w:r>
        <w:rPr><w:i/></w:rPr>
        <w:t>Inspiration is an active process,</w:t>
      </w:r>
      <w:r>
        <w:t> whereas normal expiration is passive. </w:t>
      </w:r>
      <w:r>
        <w:rPr><w:u w:val="single"/><w:color w:val="1E3A8A"/></w:rPr>
        <w:t>Diaphragm contraction increases thoracic volume.</w:t>
      </w:r>
      <w:r>
        <w:rPr><w:highlight w:val="yellow"/><w:sz w:val="28"/></w:rPr>
        <w:t> Key takeaway: Surfactant reduces alveolar surface tension.</w:t>
      </w:r>
    </w:p>

    <!-- Bullet list item -->
    <w:p>
      <w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr>
      <w:r><w:t>Tidal Volume (VT): approx 500 mL in healthy adults.</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr>
      <w:r><w:t>Vital Capacity (VC): maximum volume exhaled after maximum inhalation.</w:t></w:r>
    </w:p>
''');

  if (includeImage) {
    docBuffer.write('''
    <!-- Image block -->
    <w:p>
      <w:r>
        <w:drawing>
          <wp:inline>
            <wp:extent cx="3810000" cy="2540000"/>
            <a:graphic>
              <a:graphicData>
                <a:blip r:embed="rIdImage1"/>
              </a:graphicData>
            </a:graphic>
          </wp:inline>
        </w:drawing>
      </w:r>
    </w:p>
''');
  }

  if (includeTable) {
    docBuffer.write('''
    <!-- Table -->
    <w:tbl>
      <w:tblPr>
        <w:tblBorders>
          <w:top w:val="single" w:sz="4" w:space="0" w:color="CBD5E1"/>
          <w:bottom w:val="single" w:sz="4" w:space="0" w:color="CBD5E1"/>
        </w:tblBorders>
      </w:tblPr>
      <!-- Header row -->
      <w:tr>
        <w:trPr><w:tblHeader/></w:trPr>
        <w:tc>
          <w:tcPr><w:shd w:fill="F1F5F9"/></w:tcPr>
          <w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Lung Volume</w:t></w:r></w:p>
        </w:tc>
        <w:tc>
          <w:tcPr><w:shd w:fill="F1F5F9"/></w:tcPr>
          <w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Typical Value (mL)</w:t></w:r></w:p>
        </w:tc>
        <w:tc>
          <w:tcPr><w:shd w:fill="F1F5F9"/></w:tcPr>
          <w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Clinical Significance</w:t></w:r></w:p>
        </w:tc>
      </w:tr>
      <!-- Data row 1 -->
      <w:tr>
        <w:tc><w:p><w:r><w:t>Tidal Volume</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>500</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>Normal resting breath</w:t></w:r></w:p></w:tc>
      </w:tr>
      <!-- Data row 2 -->
      <w:tr>
        <w:tc><w:p><w:r><w:t>Inspiratory Reserve</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>3000</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>Extra volume inhaled forcibly</w:t></w:r></w:p></w:tc>
      </w:tr>
    </w:tbl>
''');
  }

  if (includePageBreak) {
    docBuffer.write('''
    <!-- Explicit Page Break -->
    <w:p>
      <w:r>
        <w:br w:type="page"/>
      </w:r>
    </w:p>

    <!-- Page 2 content -->
    <w:p>
      <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
      <w:r><w:t>Chapter 2: Pathophysiology and Clinical Correlations</w:t></w:r>
    </w:p>
    <w:p>
      <w:r><w:t>Obstructive vs Restrictive lung diseases.</w:t></w:r>
    </w:p>
''');
  }

  docBuffer.write('''
  </w:body>
</w:document>
''');

  final docXmlStr = docBuffer.toString();
  archive.addFile(ArchiveFile(
    'word/document.xml',
    docXmlStr.length,
    utf8.encode(docXmlStr),
  ));

  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded);
}

void main() {
  group('DocumentTypeHelper Detection Tests', () {
    // 1. Genuine .pdf file
    test('1. Genuine .pdf file detected accurately by extension, MIME, and %PDF magic bytes', () {
      expect(
        DocumentTypeHelper.detectFormat(url: 'https://cdn.whitecoat.academy/anatomy.pdf'),
        DocumentFormat.pdf,
      );
      expect(
        DocumentTypeHelper.detectFormat(mimeType: 'application/pdf'),
        DocumentFormat.pdf,
      );
      expect(
        DocumentTypeHelper.detectFormat(
          headerBytes: [0x25, 0x50, 0x44, 0x46], // %PDF
        ),
        DocumentFormat.pdf,
      );
      expect(
        DocumentTypeHelper.isWordDocument(url: 'https://cdn.whitecoat.academy/anatomy.pdf'),
        isFalse,
      );
    });

    // 2. Genuine .docx file
    test('2. Genuine .docx file detected accurately by extension, MIME, and PK zip magic bytes', () {
      expect(
        DocumentTypeHelper.detectFormat(url: 'https://cdn.whitecoat.academy/notes.docx'),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.detectFormat(title: 'Chapter 1 Worksheet.docx'),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.detectFormat(
          mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.detectFormat(
          headerBytes: [0x50, 0x4B, 0x03, 0x04], // PK\x03\x04
        ),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.isWordDocument(title: 'Chapter 1 Worksheet.docx'),
        isTrue,
      );
      expect(
        DocumentTypeHelper.isDocx(title: 'Chapter 1 Worksheet.docx'),
        isTrue,
      );
    });

    // 3. Genuine .doc file
    test('3. Genuine .doc file detected accurately by extension, MIME, and OLE2 magic bytes', () {
      expect(
        DocumentTypeHelper.detectFormat(url: 'https://cdn.whitecoat.academy/legacy_file.doc'),
        DocumentFormat.doc,
      );
      expect(
        DocumentTypeHelper.detectFormat(mimeType: 'application/msword'),
        DocumentFormat.doc,
      );
      expect(
        DocumentTypeHelper.detectFormat(
          headerBytes: [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1],
        ),
        DocumentFormat.doc,
      );
      expect(
        DocumentTypeHelper.isWordDocument(url: 'legacy_notes.doc'),
        isTrue,
      );
      expect(
        DocumentTypeHelper.isLegacyDoc(url: 'legacy_notes.doc'),
        isTrue,
      );
    });

    // 4. PHARMACY NOTES 5.docx (1).pdf with actual DOCX bytes
    test('4. PHARMACY NOTES 5.docx (1).pdf with actual DOCX bytes detects as DOCX', () {
      // Magic bytes Priority 1: Even with .pdf extension and application/pdf MIME,
      // actual DOCX bytes PK\x03\x04 MUST return DocumentFormat.docx
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          fileName: 'PHARMACY NOTES 5.docx (1).pdf',
          originalFileName: 'PHARMACY-NOTES-5.docx-1-.pdf',
          s3Key: 'pdfs/1793073134147-f4ce023f-d55f-43b5-bf50-c76a4e2916e8-PHARMACY-NOTES-5.docx-1-.pdf',
          mimeType: 'application/pdf',
          headerBytes: [0x50, 0x4B, 0x03, 0x04],
        ),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.isWordDocument(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          headerBytes: [0x50, 0x4B, 0x03, 0x04],
        ),
        isTrue,
      );

      // Without header bytes, .pdf extension and application/pdf MIME return DocumentFormat.pdf
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          fileName: 'PHARMACY NOTES 5.docx (1).pdf',
          originalFileName: 'PHARMACY-NOTES-5.docx-1-.pdf',
          s3Key: 'pdfs/1793073134147-f4ce023f-d55f-43b5-bf50-c76a4e2916e8-PHARMACY-NOTES-5.docx-1-.pdf',
          mimeType: 'application/pdf',
        ),
        DocumentFormat.pdf,
      );
      expect(
        DocumentTypeHelper.isWordDocument(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          s3Key: 'pdfs/1793073134147-f4ce023f-d55f-43b5-bf50-c76a4e2916e8-PHARMACY-NOTES-5.docx-1-.pdf',
        ),
        isFalse,
      );
    });

    // 5. A genuine PDF with a filename containing old Word-related text
    test('5. A genuine PDF with filename containing old Word-related text detects as PDF', () {
      // Magic bytes Priority 1: When %PDF is present, it is ALWAYS a PDF
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          headerBytes: [0x25, 0x50, 0x44, 0x46], // %PDF
        ),
        DocumentFormat.pdf,
      );
      expect(
        DocumentTypeHelper.isWordDocument(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          headerBytes: [0x25, 0x50, 0x44, 0x46],
        ),
        isFalse,
      );

      // Name containing word/docx in text but not as compound Word extension
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'notes_about_docx_lecture.pdf',
          mimeType: 'application/pdf',
        ),
        DocumentFormat.pdf,
      );
      expect(
        DocumentTypeHelper.isWordDocument(
          title: 'notes_about_docx_lecture.pdf',
        ),
        isFalse,
      );
    });

    // 6. MIME type and filename disagreement
    test('6. MIME type and filename disagreement respects priority hierarchy', () {
      // Reliable Word MIME type overrides non-matching extension when no bytes provided
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'uploaded_document.pdf',
          mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ),
        DocumentFormat.docx,
      );

      // Reliable Legacy Word MIME type overrides non-matching extension
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'uploaded_document.pdf',
          mimeType: 'application/msword',
        ),
        DocumentFormat.doc,
      );

      // Reliable PDF MIME type overrides non-matching plain .docx extension when no bytes
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'converted_lecture.docx',
          mimeType: 'application/pdf',
        ),
        DocumentFormat.pdf,
      );

      // BUT magic bytes (Priority 1) ALWAYS overrides conflicting MIME type
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'document.pdf',
          mimeType: 'application/pdf',
          headerBytes: [0x50, 0x4B, 0x03, 0x04], // actual DOCX bytes
        ),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'document.docx',
          mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          headerBytes: [0x25, 0x50, 0x44, 0x46], // actual PDF bytes
        ),
        DocumentFormat.pdf,
      );
    });

    // 7. DOCX attachment with missing MIME type
    test('7. DOCX attachment with missing MIME type detects as DOCX via extension and compound', () {
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'Clinical Case Discussion.docx',
          mimeType: null,
        ),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'Clinical Case Discussion.docx',
          mimeType: '',
        ),
        DocumentFormat.docx,
      );
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'Clinical Case Discussion.docx',
          mimeType: 'application/octet-stream', // Generic fallback
        ),
        DocumentFormat.docx,
      );

      // Document ending in .pdf with missing/empty MIME type detects as PDF
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          mimeType: null,
        ),
        DocumentFormat.pdf,
      );
    });

    // 8. S3 attachment with duplicate filename
    test('8. S3 attachment with duplicate filename handles hyphenated/bracketed duplicates', () {
      // Slugified S3 key for PDF file: -1-.pdf or -2-.pdf detects as PDF
      expect(
        DocumentTypeHelper.detectFormat(
          s3Key: 'pdfs/1793073134147-f4ce023f-d55f-43b5-bf50-c76a4e2916e8-PHARMACY-NOTES-5.docx-1-.pdf',
          originalFileName: 'PHARMACY-NOTES-5.docx-1-.pdf',
          fileName: 'PHARMACY NOTES 5.docx (1).pdf',
        ),
        DocumentFormat.pdf,
      );

      // Standard duplicate Word file (1).docx
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'Pharmacology Notes (1).docx',
          s3Key: 'documents/12345-pharmacology-notes-1-.docx',
        ),
        DocumentFormat.docx,
      );

      // Standard duplicate PDF file (1).pdf
      expect(
        DocumentTypeHelper.detectFormat(
          title: 'Lecture Slides (1).pdf',
          s3Key: 'pdfs/12345-lecture-slides-1-.pdf',
        ),
        DocumentFormat.pdf,
      );
      expect(
        DocumentTypeHelper.isWordDocument(
          title: 'Lecture Slides (1).pdf',
          s3Key: 'pdfs/12345-lecture-slides-1-.pdf',
        ),
        isFalse,
      );
    });

    test('detects Excel spreadsheets and preserves them', () {
      expect(
        DocumentTypeHelper.detectFormat(url: 'grades.xlsx'),
        DocumentFormat.excel,
      );
      expect(
        DocumentTypeHelper.detectFormat(s3Key: 'sheets/data.xls'),
        DocumentFormat.excel,
      );
      expect(
        DocumentTypeHelper.isWordDocument(url: 'grades.xlsx'),
        isFalse,
      );
    });

    test('resolves user-friendly file names cleanly', () {
      expect(
        DocumentTypeHelper.resolveFileName(
          url: 'https://s3.amazonaws.com/docs/anatomy_notes.docx?X-Amz-Expires=300',
        ),
        'anatomy_notes.docx',
      );
      expect(
        DocumentTypeHelper.resolveFileName(
          title: 'Pharmacology Guide',
          url: 'https://s3.amazonaws.com/docs/file.docx',
        ),
        'Pharmacology Guide',
      );
      expect(
        DocumentTypeHelper.resolveFileName(
          title: 'PHARMACY NOTES 5.docx (1).pdf',
          fileName: 'PHARMACY NOTES 5.docx (1).pdf',
        ),
        'PHARMACY NOTES 5.docx (1).pdf',
      );
    });
  });


  group('DocxParserService Real DOCX Parsing Tests', () {
    late Uint8List docxBytes;

    setUp(() {
      docxBytes = createSampleDocxBytes();
    });

    test('successfully decodes and parses genuine DOCX binary bytes', () async {
      final doc = await DocxParserService.parseDocx(docxBytes, title: 'Medical Guide');

      expect(doc.title, 'Medical Guide');
      expect(doc.isEmpty, isFalse);
      expect(doc.blocks.isNotEmpty, isTrue);
    });

    test('parses paragraphs and headings with correct hierarchy', () async {
      final doc = await DocxParserService.parseDocx(docxBytes);

      final paragraphs = doc.blocks.whereType<DocxParagraph>().toList();
      expect(paragraphs.isNotEmpty, isTrue);

      // Check Title
      final titleP = paragraphs.firstWhere((p) => p.headingLevel == DocxHeadingLevel.title);
      expect(titleP.plainText, contains('White Coat Academy Medical Study Guide'));
      expect(titleP.alignment, TextAlign.center);

      // Check Heading 1
      final h1P = paragraphs.firstWhere((p) => p.headingLevel == DocxHeadingLevel.h1);
      expect(h1P.plainText, contains('Chapter 1: Respiratory Physiology'));

      // Check Heading 2
      final h2P = paragraphs.firstWhere((p) => p.headingLevel == DocxHeadingLevel.h2);
      expect(h2P.plainText, contains('1.1 Pulmonary Mechanics'));
    });

    test('parses rich text formatting (bold, italic, underline, color, highlight, font size)', () async {
      final doc = await DocxParserService.parseDocx(docxBytes);

      final formattedP = doc.blocks
          .whereType<DocxParagraph>()
          .firstWhere((p) => p.plainText.contains('Pulmonary ventilation'));

      // Bold run
      final boldRun = formattedP.runs.firstWhere((r) => r.text.contains('Pulmonary ventilation'));
      expect(boldRun.bold, isTrue);

      // Italic run
      final italicRun = formattedP.runs.firstWhere((r) => r.text.contains('Inspiration is an active'));
      expect(italicRun.italic, isTrue);

      // Underline and colored run
      final colorRun = formattedP.runs.firstWhere((r) => r.text.contains('Diaphragm contraction'));
      expect(colorRun.underline, isTrue);
      expect(colorRun.color, const Color(0xFF1E3A8A));

      // Highlighted and sized run
      final highlightRun = formattedP.runs.firstWhere((r) => r.text.contains('Key takeaway'));
      expect(highlightRun.highlight, isNotNull);
      expect(highlightRun.fontSize, 14.0); // 28 half-points / 2 = 14 pt
    });

    test('parses bullet lists and indents correctly', () async {
      final doc = await DocxParserService.parseDocx(docxBytes);

      final listItems = doc.blocks
          .whereType<DocxParagraph>()
          .where((p) => p.isListItem)
          .toList();

      expect(listItems.length, 2);
      expect(listItems[0].plainText, contains('Tidal Volume'));
      expect(listItems[1].plainText, contains('Vital Capacity'));
    });

    test('parses structured tables with headers, borders, rows, and cells', () async {
      final doc = await DocxParserService.parseDocx(docxBytes);

      final tables = doc.blocks.whereType<DocxTable>().toList();
      expect(tables.length, 1);

      final table = tables.first;
      expect(table.rowCount, 3); // 1 header + 2 data rows
      expect(table.columnCount, 3);

      // Header row
      expect(table.rows[0].isHeader, isTrue);
      expect(table.rows[0].cells[0].plainText, contains('Lung Volume'));
      expect(table.rows[0].cells[1].plainText, contains('Typical Value'));
      expect(table.rows[0].cells[2].plainText, contains('Clinical Significance'));

      // Cell shading
      expect(table.rows[0].cells[0].backgroundColor, const Color(0xFFF1F5F9));

      // Data rows
      expect(table.rows[1].isHeader, isFalse);
      expect(table.rows[1].cells[0].plainText, contains('Tidal Volume'));
      expect(table.rows[1].cells[1].plainText, contains('500'));
      expect(table.rows[2].cells[0].plainText, contains('Inspiratory Reserve'));
      expect(table.rows[2].cells[1].plainText, contains('3000'));
    });

    test('extracts embedded images and maps relationship IDs', () async {
      final doc = await DocxParserService.parseDocx(docxBytes);

      expect(doc.imageCount, greaterThan(0));
      expect(doc.images.containsKey('rIdImage1'), isTrue);

      final imageBytes = doc.images['rIdImage1']!;
      expect(imageBytes.length, greaterThan(10));
      // Verify PNG magic bytes
      expect(imageBytes[0], 0x89);
      expect(imageBytes[1], 0x50);
      expect(imageBytes[2], 0x4E);
      expect(imageBytes[3], 0x47);
    });

    test('detects multiple pages and explicit page breaks', () async {
      final doc = await DocxParserService.parseDocx(docxBytes);

      final pageBreaks = doc.blocks.whereType<DocxPageBreak>().toList();
      expect(pageBreaks.length, 1);
      expect(doc.pageCount, 2);

      // Verify content after page break is present
      final afterBreak = doc.blocks
          .whereType<DocxParagraph>()
          .where((p) => p.plainText.contains('Chapter 2: Pathophysiology'));
      expect(afterBreak.isNotEmpty, isTrue);
    });
  });

  group('WordViewerModal In-App Widget Tests', () {
    late Uint8List docxBytes;

    setUp(() {
      docxBytes = createSampleDocxBytes();
    });

    testWidgets('renders WordViewerModal with document content, headers, and badge', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WordViewerModal(
              fileUrl: 'https://cdn.whitecoat.academy/test.docx',
              title: 'Respiratory System Notes.docx',
              initialBytes: docxBytes,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header and Badges
      expect(find.text('Respiratory System Notes.docx'), findsOneWidget);
      expect(find.text('DOCX'), findsOneWidget);

      // Verify Toolbar Controls are present matching PDF preview
      expect(find.byTooltip('Full Screen'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byTooltip('Previous Page'), findsOneWidget);
      expect(find.byTooltip('Next Page'), findsOneWidget);
      expect(find.text('Page '), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(find.text(' of 2'), findsOneWidget);
      expect(find.byTooltip('Zoom In'), findsOneWidget);
      expect(find.byTooltip('Zoom Out'), findsOneWidget);
      expect(find.byTooltip('Fit Width'), findsOneWidget);

      // Verify Parsed Content
      expect(find.text('White Coat Academy Medical Study Guide'), findsOneWidget);
      expect(find.text('Chapter 1: Respiratory Physiology'), findsOneWidget);
      expect(find.text('1.1 Pulmonary Mechanics and Gas Exchange'), findsOneWidget);
      expect(find.textContaining('Pulmonary ventilation'), findsOneWidget);
      expect(find.textContaining('Lung Volume'), findsOneWidget);
      expect(find.textContaining('Tidal Volume'), findsWidgets);
      expect(find.text('Chapter 2: Pathophysiology and Clinical Correlations'), findsOneWidget);
    });

    testWidgets('zoom controls modify zoom percentage and fit width resets scale', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WordViewerModal(
              fileUrl: 'https://cdn.whitecoat.academy/test.docx',
              title: 'Zoom Test.docx',
              initialBytes: docxBytes,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('100%'), findsOneWidget);

      // Tap Zoom In (+)
      final zoomInBtn = find.byTooltip('Zoom In');
      expect(zoomInBtn, findsOneWidget);
      await tester.tap(zoomInBtn);
      await tester.pumpAndSettle();
      expect(find.text('110%'), findsOneWidget);

      // Tap Zoom In (+) again
      await tester.tap(zoomInBtn);
      await tester.pumpAndSettle();
      expect(find.text('120%'), findsOneWidget);

      // Tap Zoom Out (-)
      final zoomOutBtn = find.byTooltip('Zoom Out');
      await tester.tap(zoomOutBtn);
      await tester.pumpAndSettle();
      expect(find.text('110%'), findsOneWidget);

      // Tap Fit Width
      final fitWidthBtn = find.byTooltip('Fit Width');
      await tester.tap(fitWidthBtn);
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('page navigation controls advance and return across rendered pages', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WordViewerModal(
              fileUrl: 'https://cdn.whitecoat.academy/test.docx',
              title: 'Pagination Test.docx',
              initialBytes: docxBytes,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Initially on Page 1 of 2
      expect(find.text(' of 2'), findsOneWidget);
      expect(find.text('1'), findsWidgets);

      // Tap Next Page
      final nextBtn = find.byTooltip('Next Page');
      expect(nextBtn, findsOneWidget);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      // Now on Page 2
      expect(find.text('2'), findsWidgets);

      // Tap Previous Page
      final prevBtn = find.byTooltip('Previous Page');
      expect(prevBtn, findsOneWidget);
      await tester.tap(prevBtn);
      await tester.pumpAndSettle();

      // Back on Page 1
      expect(find.text('1'), findsWidgets);
    });

    testWidgets('download button is completely removed from toolbar and modal', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WordViewerModal(
              fileUrl: 'https://cdn.whitecoat.academy/test.docx',
              title: 'No Download Test.docx',
              initialBytes: docxBytes,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify NO Download button is displayed anywhere
      expect(find.byTooltip('Download File'), findsNothing);
      expect(find.byIcon(Icons.download_rounded), findsNothing);
      expect(find.text('Download File'), findsNothing);
    });

    testWidgets('enforces strict copy restrictions and text selection protections', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WordViewerModal(
              fileUrl: 'https://cdn.whitecoat.academy/test.docx',
              title: 'Copy Restriction Test.docx',
              initialBytes: docxBytes,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify SelectionContainer.disabled is active in the widget hierarchy
      expect(find.byType(SelectionContainer), findsWidgets);

      // Verify SelectableText is not used
      expect(find.byType(SelectableText), findsNothing);

      // Simulate Ctrl+C key press
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      // Verify copy restricted toast is displayed
      expect(find.text('Copying text from this document is restricted.'), findsOneWidget);
    });

    testWidgets('legacy DOC file displays clear limitation notice without download button', (tester) async {
      // Legacy OLE2 header: 0xD0 0xCF 0x11 0xE0
      final legacyBytes = Uint8List.fromList([
        0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WordViewerModal(
              fileUrl: 'https://cdn.whitecoat.academy/old_notes.doc',
              title: 'Old Notes.doc',
              initialBytes: legacyBytes,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Legacy Word Document (.doc)'), findsOneWidget);
      expect(find.textContaining('legacy Microsoft Word 97-2003 binary format'), findsOneWidget);
      expect(find.text('DOC'), findsOneWidget);
      expect(find.byIcon(Icons.download_rounded), findsNothing);
      expect(find.text('Download .doc Document'), findsNothing);
    });
  });

  group('Routing Integration Tests', () {
    // 9. All preview entry points route DOCX to WordViewerModal
    testWidgets('9a. FileDownloadHelper.previewDocument routes standard .docx to WordViewerModal', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  FileDownloadHelper.previewDocument(
                    context,
                    'https://cdn.whitecoat.academy/chapter1.docx',
                    title: 'Chapter 1 Worksheet.docx',
                  );
                },
                child: const Text('Preview Docx'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Preview Docx'));
      await tester.pump();

      expect(find.byType(WordViewerModal), findsOneWidget);
      expect(find.byType(PdfViewerModal), findsNothing);
    });

    testWidgets('9b. PHARMACY NOTES 5.docx (1).pdf routes directly to PdfViewerModal without opening WordViewerModal', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  FileDownloadHelper.previewDocument(
                    context,
                    'https://cdn.whitecoat.academy/PHARMACY-NOTES-5.docx-1-.pdf',
                    title: 'PHARMACY NOTES 5.docx (1).pdf',
                    fileName: 'PHARMACY NOTES 5.docx (1).pdf',
                    originalFileName: 'PHARMACY-NOTES-5.docx-1-.pdf',
                    mimeType: 'application/pdf',
                  );
                },
                child: const Text('Preview Pharmacy Notes'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Preview Pharmacy Notes'));
      await tester.pump();

      // Confirms PdfViewerModal opened directly and WordViewerModal was NEVER opened
      expect(find.byType(PdfViewerModal), findsOneWidget);
      expect(find.byType(WordViewerModal), findsNothing);
    });

    testWidgets('9b2. PHARMACY NOTES 6.docx.pdf routes directly to PdfViewerModal without opening WordViewerModal', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  FileDownloadHelper.previewDocument(
                    context,
                    'https://cdn.whitecoat.academy/PHARMACY-NOTES-6.docx.pdf',
                    title: 'PHARMACY NOTES 6.docx.pdf',
                    fileName: 'PHARMACY NOTES 6.docx.pdf',
                    originalFileName: 'PHARMACY-NOTES-6.docx.pdf',
                    mimeType: 'application/pdf',
                  );
                },
                child: const Text('Preview Pharmacy Notes 6'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Preview Pharmacy Notes 6'));
      await tester.pump();

      expect(find.byType(PdfViewerModal), findsOneWidget);
      expect(find.byType(WordViewerModal), findsNothing);
    });

    testWidgets('9c. previewDocument with actual DOCX bytes routes to WordViewerModal', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  FileDownloadHelper.previewDocument(
                    context,
                    'https://cdn.whitecoat.academy/notes.pdf',
                    title: 'notes.pdf',
                    headerBytes: [0x50, 0x4B, 0x03, 0x04], // DOCX magic bytes
                  );
                },
                child: const Text('Preview With Docx Bytes'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Preview With Docx Bytes'));
      await tester.pump();

      expect(find.byType(WordViewerModal), findsOneWidget);
      expect(find.byType(PdfViewerModal), findsNothing);
    });

    // 10. All genuine PDF files still route to PdfViewerModal
    testWidgets('10a. Standard genuine PDF routes to PdfViewerModal unchanged', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  FileDownloadHelper.previewDocument(
                    context,
                    'https://cdn.whitecoat.academy/lecture.pdf',
                    title: 'Lecture Notes.pdf',
                  );
                },
                child: const Text('Preview PDF'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Preview PDF'));
      await tester.pump();

      expect(find.byType(PdfViewerModal), findsOneWidget);
      expect(find.byType(WordViewerModal), findsNothing);
    });

    testWidgets('10b. Duplicate PDF file (Lecture Notes (1).pdf) routes to PdfViewerModal', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  FileDownloadHelper.previewDocument(
                    context,
                    'https://cdn.whitecoat.academy/lecture_1.pdf',
                    title: 'Lecture Notes (1).pdf',
                    fileName: 'Lecture Notes (1).pdf',
                  );
                },
                child: const Text('Preview Duplicate PDF'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Preview Duplicate PDF'));
      await tester.pump();

      expect(find.byType(PdfViewerModal), findsOneWidget);
      expect(find.byType(WordViewerModal), findsNothing);
    });

    testWidgets('10c. previewDocument with actual PDF bytes routes to PdfViewerModal even with .docx filename', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  FileDownloadHelper.previewDocument(
                    context,
                    'https://cdn.whitecoat.academy/notes.docx',
                    title: 'notes.docx',
                    headerBytes: [0x25, 0x50, 0x44, 0x46], // %PDF magic bytes
                  );
                },
                child: const Text('Preview With Pdf Bytes'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Preview With Pdf Bytes'));
      await tester.pump();

      expect(find.byType(PdfViewerModal), findsOneWidget);
      expect(find.byType(WordViewerModal), findsNothing);
    });

    testWidgets('10d. PdfViewerModal safety guard redirects Word documents to WordViewerModal', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  // Direct call to PdfViewerModal with a .docx
                  PdfViewerModal.show(
                    context,
                    pdfUrl: 'https://cdn.whitecoat.academy/accident.docx',
                    title: 'Accidental Word.docx',
                  );
                },
                child: const Text('Open Pdf Modal With Word'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Pdf Modal With Word'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify it safely redirected to WordViewerModal
      expect(find.byType(WordViewerModal), findsOneWidget);
    });
  });
}

