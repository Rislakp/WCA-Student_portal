import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Heading levels supported in DOCX documents.
enum DocxHeadingLevel {
  title,
  subtitle,
  h1,
  h2,
  h3,
  h4,
  h5,
  h6,
  none,
}

/// Abstract base class for content blocks inside a DOCX document.
abstract class DocxBlock {
  const DocxBlock();
}

/// A formatted text run within a paragraph.
class DocxRun {
  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final Color? color;
  final Color? highlight;
  final double? fontSize;
  final bool isPageBreak;
  final bool isTab;
  final String? imageId;
  final double? imageWidth;
  final double? imageHeight;

  const DocxRun({
    required this.text,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.color,
    this.highlight,
    this.fontSize,
    this.isPageBreak = false,
    this.isTab = false,
    this.imageId,
    this.imageWidth,
    this.imageHeight,
  });

  bool get hasImage => imageId != null && imageId!.isNotEmpty;
  bool get isEmpty => text.isEmpty && !hasImage && !isPageBreak && !isTab;
}

/// A paragraph block containing one or more formatted runs.
class DocxParagraph extends DocxBlock {
  final String? styleId;
  final DocxHeadingLevel headingLevel;
  final TextAlign alignment;
  final bool isListItem;
  final int listLevel;
  final String? listBullet;
  final List<DocxRun> runs;
  final double spaceBefore;
  final double spaceAfter;
  final double? lineSpacing;

  const DocxParagraph({
    this.styleId,
    this.headingLevel = DocxHeadingLevel.none,
    this.alignment = TextAlign.left,
    this.isListItem = false,
    this.listLevel = 0,
    this.listBullet,
    this.runs = const [],
    this.spaceBefore = 4.0,
    this.spaceAfter = 6.0,
    this.lineSpacing,
  });

  /// Plain text content of the entire paragraph.
  String get plainText => runs.map((r) => r.text).join();

  bool get isEmpty => runs.isEmpty || runs.every((r) => r.isEmpty);

  bool get isHeading => headingLevel != DocxHeadingLevel.none;
}

/// A cell inside a table row.
class DocxTableCell {
  final List<DocxParagraph> paragraphs;
  final Color? backgroundColor;
  final int colSpan;
  final double? width;

  const DocxTableCell({
    this.paragraphs = const [],
    this.backgroundColor,
    this.colSpan = 1,
    this.width,
  });

  String get plainText => paragraphs.map((p) => p.plainText).join('\n');
}

/// A row inside a table.
class DocxTableRow {
  final List<DocxTableCell> cells;
  final bool isHeader;

  const DocxTableRow({
    this.cells = const [],
    this.isHeader = false,
  });
}

/// A table block containing rows and cells.
class DocxTable extends DocxBlock {
  final List<DocxTableRow> rows;
  final bool hasBorders;
  final Color borderColor;

  const DocxTable({
    this.rows = const [],
    this.hasBorders = true,
    this.borderColor = const Color(0xFFCBD5E1),
  });

  int get rowCount => rows.length;
  int get columnCount => rows.isNotEmpty ? rows.first.cells.length : 0;
}

/// An explicit page break block between sections or pages.
class DocxPageBreak extends DocxBlock {
  final int? pageIndex;
  const DocxPageBreak({this.pageIndex});
}

/// Full parsed DOCX document structure.
class DocxDocument {
  final String title;
  final List<DocxBlock> blocks;
  final Map<String, Uint8List> images;
  final Map<String, String> relationships;
  final int pageCount;

  const DocxDocument({
    required this.title,
    this.blocks = const [],
    this.images = const {},
    this.relationships = const {},
    this.pageCount = 1,
  });

  bool get isEmpty => blocks.isEmpty;

  /// Counts total paragraphs in the document.
  int get paragraphCount => blocks.whereType<DocxParagraph>().length;

  /// Counts total tables in the document.
  int get tableCount => blocks.whereType<DocxTable>().length;

  /// Counts total embedded images in the document.
  int get imageCount => images.length;
}

