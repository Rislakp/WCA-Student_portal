import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:xml/xml.dart';
import '../models/docx_document_model.dart';

/// High-performance parser that extracts structured paragraphs, headings, tables,
/// rich text formatting, and embedded images from Microsoft Word DOCX archives.
class DocxParserService {
  /// Parses raw DOCX binary bytes into a structured [DocxDocument].
  static Future<DocxDocument> parseDocx(
    List<int> bytes, {
    String title = 'Document',
  }) async {
    final archive = ZipDecoder().decodeBytes(bytes);

    // 1. Parse relationships (rId -> target file)
    final relationships = _parseRelationships(archive);

    // 2. Extract embedded images from archive
    final images = _extractImages(archive, relationships);

    // 3. Parse main document body
    final docXmlFile = archive.findFile('word/document.xml');
    if (docXmlFile == null) {
      throw Exception('Invalid Word document: missing word/document.xml');
    }

    final content = utf8.decode(docXmlFile.content as List<int>, allowMalformed: true);
    final document = XmlDocument.parse(content);

    final bodyElement = document.findAllElements('w:body').firstOrNull;
    if (bodyElement == null) {
      return DocxDocument(title: title);
    }

    final blocks = <DocxBlock>[];
    int detectedPageBreaks = 0;

    for (final child in bodyElement.children.whereType<XmlElement>()) {
      final name = child.name.qualified;
      if (name == 'w:p') {
        final paragraph = _parseParagraph(child, relationships, images);
        // Check if paragraph contains an explicit page break
        if (paragraph.runs.any((r) => r.isPageBreak)) {
          detectedPageBreaks++;
          blocks.add(DocxPageBreak(pageIndex: detectedPageBreaks));
        }
        if (!paragraph.isEmpty || paragraph.isHeading) {
          blocks.add(paragraph);
        }
      } else if (name == 'w:tbl') {
        final table = _parseTable(child, relationships, images);
        if (table.rows.isNotEmpty) {
          blocks.add(table);
        }
      }
    }

    final totalPages = detectedPageBreaks + 1;

    return DocxDocument(
      title: title,
      blocks: blocks,
      images: images,
      relationships: relationships,
      pageCount: totalPages,
    );
  }

  /// Extracts relationship mappings from `word/_rels/document.xml.rels`.
  static Map<String, String> _parseRelationships(Archive archive) {
    final relsMap = <String, String>{};
    final relsFile = archive.findFile('word/_rels/document.xml.rels');
    if (relsFile == null) return relsMap;

    try {
      final content = utf8.decode(relsFile.content as List<int>, allowMalformed: true);
      final relsDoc = XmlDocument.parse(content);
      for (final rel in relsDoc.findAllElements('Relationship')) {
        final id = rel.getAttribute('Id');
        final target = rel.getAttribute('Target');
        if (id != null && target != null) {
          relsMap[id] = target;
        }
      }
    } catch (_) {}
    return relsMap;
  }

  /// Extracts embedded image files (PNG, JPEG, GIF, BMP, etc.) from `word/media/`.
  static Map<String, Uint8List> _extractImages(
    Archive archive,
    Map<String, String> relationships,
  ) {
    final images = <String, Uint8List>{};

    // Index all archive files under word/media/
    for (final file in archive.files) {
      if (file.isFile && file.name.startsWith('word/media/')) {
        final bytes = Uint8List.fromList(file.content as List<int>);
        final normalizedName = file.name.replaceFirst('word/', '');
        images[file.name] = bytes;
        images[normalizedName] = bytes;
        final basename = file.name.split('/').last;
        images[basename] = bytes;
      }
    }

    // Map relationships (e.g. rId4 -> image bytes)
    relationships.forEach((rId, target) {
      final cleanTarget = target.startsWith('/') ? target.substring(1) : target;
      final fullPath = cleanTarget.startsWith('word/') ? cleanTarget : 'word/$cleanTarget';

      Uint8List? matchedBytes = images[fullPath] ?? images[cleanTarget];
      if (matchedBytes == null) {
        final basename = cleanTarget.split('/').last;
        matchedBytes = images[basename];
      }
      if (matchedBytes != null) {
        images[rId] = matchedBytes;
      }
    });

    return images;
  }

  /// Parses a paragraph `<w:p>` element and its runs.
  static DocxParagraph _parseParagraph(
    XmlElement pElement,
    Map<String, String> relationships,
    Map<String, Uint8List> images,
  ) {
    DocxHeadingLevel headingLevel = DocxHeadingLevel.none;
    String? styleId;
    TextAlign alignment = TextAlign.left;
    bool isListItem = false;
    int listLevel = 0;
    double spaceBefore = 4.0;
    double spaceAfter = 6.0;

    final pPr = pElement.findElements('w:pPr').firstOrNull;
    if (pPr != null) {
      // Style
      final pStyle = pPr.findElements('w:pStyle').firstOrNull;
      if (pStyle != null) {
        styleId = pStyle.getAttribute('w:val') ?? '';
        headingLevel = _resolveHeadingLevel(styleId);
      }

      // Alignment
      final jc = pPr.findElements('w:jc').firstOrNull;
      if (jc != null) {
        final jcVal = (jc.getAttribute('w:val') ?? '').toLowerCase();
        if (jcVal == 'center') {
          alignment = TextAlign.center;
        } else if (jcVal == 'right') {
          alignment = TextAlign.right;
        } else if (jcVal == 'both' || jcVal == 'distribute') {
          alignment = TextAlign.justify;
        }
      }

      // Numbering / List
      final numPr = pPr.findElements('w:numPr').firstOrNull;
      if (numPr != null) {
        isListItem = true;
        final ilvl = numPr.findElements('w:ilvl').firstOrNull;
        if (ilvl != null) {
          listLevel = int.tryParse(ilvl.getAttribute('w:val') ?? '0') ?? 0;
        }
      }

      // Spacing
      final spacing = pPr.findElements('w:spacing').firstOrNull;
      if (spacing != null) {
        final beforeVal = int.tryParse(spacing.getAttribute('w:before') ?? '');
        if (beforeVal != null) {
          // Convert twips (1/20 pt) to logical points
          spaceBefore = (beforeVal / 20.0).clamp(0.0, 36.0);
        }
        final afterVal = int.tryParse(spacing.getAttribute('w:after') ?? '');
        if (afterVal != null) {
          spaceAfter = (afterVal / 20.0).clamp(0.0, 36.0);
        }
      }
    }

    final runs = <DocxRun>[];
    for (final child in pElement.children.whereType<XmlElement>()) {
      if (child.name.qualified == 'w:r') {
        final run = _parseRun(child, relationships, images);
        if (!run.isEmpty || run.isPageBreak || run.hasImage) {
          runs.add(run);
        }
      }
    }

    return DocxParagraph(
      styleId: styleId,
      headingLevel: headingLevel,
      alignment: alignment,
      isListItem: isListItem,
      listLevel: listLevel,
      runs: runs,
      spaceBefore: spaceBefore,
      spaceAfter: spaceAfter,
    );
  }

  /// Parses a single text run `<w:r>`.
  static DocxRun _parseRun(
    XmlElement rElement,
    Map<String, String> relationships,
    Map<String, Uint8List> images,
  ) {
    bool bold = false;
    bool italic = false;
    bool underline = false;
    bool strike = false;
    Color? color;
    Color? highlight;
    double? fontSize;
    bool isPageBreak = false;
    bool isTab = false;
    String? imageId;
    double? imageWidth;
    double? imageHeight;

    final rPr = rElement.findElements('w:rPr').firstOrNull;
    if (rPr != null) {
      bold = _hasFlag(rPr, 'w:b');
      italic = _hasFlag(rPr, 'w:i');
      underline = _hasFlag(rPr, 'w:u');
      strike = _hasFlag(rPr, 'w:strike');

      final colorEl = rPr.findElements('w:color').firstOrNull;
      if (colorEl != null) {
        color = _parseColor(colorEl.getAttribute('w:val'));
      }

      final highlightEl = rPr.findElements('w:highlight').firstOrNull;
      if (highlightEl != null) {
        highlight = _parseHighlightColor(highlightEl.getAttribute('w:val'));
      }

      final szEl = rPr.findElements('w:sz').firstOrNull;
      if (szEl != null) {
        final szVal = double.tryParse(szEl.getAttribute('w:val') ?? '');
        if (szVal != null && szVal > 0) {
          fontSize = szVal / 2.0; // half-points to pt
        }
      }
    }

    // Check for page break
    final brEl = rElement.findElements('w:br').firstOrNull;
    if (brEl != null && (brEl.getAttribute('w:type') ?? '') == 'page') {
      isPageBreak = true;
    }
    if (rElement.findElements('w:lastRenderedPageBreak').isNotEmpty) {
      isPageBreak = true;
    }

    // Check for tab
    if (rElement.findElements('w:tab').isNotEmpty) {
      isTab = true;
    }

    // Check for drawing / images
    final drawingEl = rElement.findElements('w:drawing').firstOrNull;
    if (drawingEl != null) {
      final blipEl = drawingEl.findAllElements('a:blip').firstOrNull;
      if (blipEl != null) {
        final rEmbed = blipEl.getAttribute('r:embed') ?? blipEl.getAttribute('r:link');
        if (rEmbed != null && images.containsKey(rEmbed)) {
          imageId = rEmbed;
          final extentEl = drawingEl.findAllElements('wp:extent').firstOrNull;
          if (extentEl != null) {
            final cx = double.tryParse(extentEl.getAttribute('cx') ?? '');
            final cy = double.tryParse(extentEl.getAttribute('cy') ?? '');
            if (cx != null && cy != null && cx > 0 && cy > 0) {
              imageWidth = (cx / 12700.0).clamp(20.0, 700.0);
              imageHeight = (cy / 12700.0).clamp(20.0, 800.0);
            }
          }
        }
      }
    }

    // Check legacy VML pictures (<w:pict>)
    final pictEl = rElement.findElements('w:pict').firstOrNull;
    if (pictEl != null) {
      final imgData = pictEl.findAllElements('v:imagedata').firstOrNull;
      if (imgData != null) {
        final rId = imgData.getAttribute('r:id');
        if (rId != null && images.containsKey(rId)) {
          imageId = rId;
        }
      }
    }

    // Text content
    final textBuffer = StringBuffer();
    for (final t in rElement.findElements('w:t')) {
      textBuffer.write(t.innerText);
    }
    if (isTab && textBuffer.isEmpty) {
      textBuffer.write('    ');
    }

    return DocxRun(
      text: textBuffer.toString(),
      bold: bold,
      italic: italic,
      underline: underline,
      strike: strike,
      color: color,
      highlight: highlight,
      fontSize: fontSize,
      isPageBreak: isPageBreak,
      isTab: isTab,
      imageId: imageId,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
    );
  }

  /// Parses a table `<w:tbl>`.
  static DocxTable _parseTable(
    XmlElement tblElement,
    Map<String, String> relationships,
    Map<String, Uint8List> images,
  ) {
    final rows = <DocxTableRow>[];

    for (final trElement in tblElement.findElements('w:tr')) {
      final isHeader = trElement.findElements('w:trPr').any(
            (pr) => pr.findElements('w:tblHeader').isNotEmpty,
          );

      final cells = <DocxTableCell>[];
      for (final tcElement in trElement.findElements('w:tc')) {
        Color? bgColor;
        int colSpan = 1;
        double? width;

        final tcPr = tcElement.findElements('w:tcPr').firstOrNull;
        if (tcPr != null) {
          final shd = tcPr.findElements('w:shd').firstOrNull;
          if (shd != null) {
            bgColor = _parseColor(shd.getAttribute('w:fill'));
          }

          final gridSpan = tcPr.findElements('w:gridSpan').firstOrNull;
          if (gridSpan != null) {
            colSpan = int.tryParse(gridSpan.getAttribute('w:val') ?? '1') ?? 1;
          }

          final tcW = tcPr.findElements('w:tcW').firstOrNull;
          if (tcW != null) {
            final wVal = double.tryParse(tcW.getAttribute('w:w') ?? '');
            if (wVal != null && wVal > 0) {
              width = (wVal / 20.0).clamp(30.0, 600.0);
            }
          }
        }

        final paragraphs = <DocxParagraph>[];
        for (final p in tcElement.findElements('w:p')) {
          final parsedP = _parseParagraph(p, relationships, images);
          paragraphs.add(parsedP);
        }

        cells.add(
          DocxTableCell(
            paragraphs: paragraphs,
            backgroundColor: bgColor,
            colSpan: colSpan,
            width: width,
          ),
        );
      }

      if (cells.isNotEmpty) {
        rows.add(DocxTableRow(cells: cells, isHeader: isHeader));
      }
    }

    return DocxTable(rows: rows);
  }

  /// Resolves the heading level from the style identifier or name.
  static DocxHeadingLevel _resolveHeadingLevel(String? style) {
    if (style == null) return DocxHeadingLevel.none;
    final s = style.toLowerCase().trim().replaceAll(' ', '').replaceAll('_', '');
    if (s.contains('title') && !s.contains('subtitle')) return DocxHeadingLevel.title;
    if (s.contains('subtitle')) return DocxHeadingLevel.subtitle;
    if (s == 'heading1' || s == 'h1') return DocxHeadingLevel.h1;
    if (s == 'heading2' || s == 'h2') return DocxHeadingLevel.h2;
    if (s == 'heading3' || s == 'h3') return DocxHeadingLevel.h3;
    if (s == 'heading4' || s == 'h4') return DocxHeadingLevel.h4;
    if (s == 'heading5' || s == 'h5') return DocxHeadingLevel.h5;
    if (s == 'heading6' || s == 'h6') return DocxHeadingLevel.h6;
    return DocxHeadingLevel.none;
  }

  /// Checks if an element exists and has an enabled boolean flag.
  static bool _hasFlag(XmlElement parent, String elementName) {
    final el = parent.findElements(elementName).firstOrNull;
    if (el == null) return false;
    final val = (el.getAttribute('w:val') ?? 'true').toLowerCase();
    return val != 'false' && val != '0' && val != 'none';
  }

  /// Parses a hex color string like `FF0000`, `2E74B5` or returns null for `auto`.
  static Color? _parseColor(String? hex) {
    if (hex == null) return null;
    final clean = hex.trim().replaceFirst('#', '').toUpperCase();
    if (clean == 'AUTO' || clean.isEmpty) return null;
    if (clean.length == 6) {
      final value = int.tryParse('FF$clean', radix: 16);
      if (value != null) return Color(value);
    } else if (clean.length == 8) {
      final value = int.tryParse(clean, radix: 16);
      if (value != null) return Color(value);
    }
    return null;
  }

  /// Parses Word highlight color names (e.g. `yellow`, `cyan`, `green`, `red`).
  static Color? _parseHighlightColor(String? name) {
    if (name == null) return null;
    switch (name.toLowerCase().trim()) {
      case 'yellow':
        return Colors.yellow.withValues(alpha: 0.4);
      case 'green':
        return Colors.green.withValues(alpha: 0.35);
      case 'cyan':
        return Colors.cyan.withValues(alpha: 0.35);
      case 'magenta':
      case 'pink':
        return Colors.pink.withValues(alpha: 0.35);
      case 'blue':
        return Colors.lightBlue.withValues(alpha: 0.35);
      case 'red':
        return Colors.red.withValues(alpha: 0.3);
      case 'darkblue':
        return Colors.indigo.withValues(alpha: 0.3);
      case 'darkcyan':
        return Colors.teal.withValues(alpha: 0.3);
      case 'darkgreen':
        return Colors.green.shade800.withValues(alpha: 0.3);
      case 'darkmagenta':
        return Colors.purple.withValues(alpha: 0.3);
      case 'darkred':
        return Colors.red.shade900.withValues(alpha: 0.3);
      case 'darkyellow':
        return Colors.amber.withValues(alpha: 0.4);
      case 'darkgray':
        return Colors.grey.shade700.withValues(alpha: 0.3);
      case 'lightgray':
        return Colors.grey.shade300;
      default:
        return _parseColor(name);
    }
  }
}

