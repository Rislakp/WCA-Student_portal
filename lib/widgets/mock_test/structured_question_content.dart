import 'package:flutter/material.dart';
import 'package:student_frontend/models/active_exam_model.dart';

/// Displays backend-defined structured question content without interpreting
/// unknown table shapes or exposing answer data.
class StructuredQuestionContent extends StatelessWidget {
  final Map<String, dynamic> question;

  const StructuredQuestionContent({super.key, required this.question});

  @override
  Widget build(BuildContext context) {
    final data = question['questionData'] is Map
        ? Map<String, dynamic>.from(question['questionData'] as Map)
        : const <String, dynamic>{};
    final children = <Widget>[];
    void addText(String? label, dynamic value, {bool asCard = false}) {
      if (value == null || value.toString().trim().isEmpty) return;
      final textStr = value.toString().trim();
      if (asCard && label != null && label.trim().isNotEmpty) {
        final colorScheme = Theme.of(context).colorScheme;
        children.add(Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                textStr,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      height: 1.4,
                    ),
              ),
            ],
          ),
        ));
        return;
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(label == null ? textStr : '$label: $textStr',
            style: Theme.of(context).textTheme.bodyMedium),
      ));
    }

    addText('Passage', question['passage']?.toString());
    final type = normalizeQuestionType(
      question['questionType']?.toString() ?? question['type']?.toString(),
    );
    if (type == 'two_statement') {
      String readStmt(List<String> keys, int listIdx) {
        for (final k in keys) {
          final v = data[k]?.toString().trim() ?? '';
          if (v.isNotEmpty) return v;
          final top = question[k]?.toString().trim() ?? '';
          if (top.isNotEmpty) return top;
        }
        final stmts = data['statements'];
        if (stmts is List && stmts.length > listIdx) {
          final entry = stmts[listIdx];
          final txt = entry is Map
              ? entry['text']?.toString().trim() ?? ''
              : entry?.toString().trim() ?? '';
          if (txt.isNotEmpty) return txt;
        }
        return '';
      }

      var s1 = readStmt(const ['statement1', 'statementI', 'statement_1', 's1'], 0);
      var s2 = readStmt(const ['statement2', 'statementII', 'statement_2', 's2'], 1);
      if (s1.isEmpty || s2.isEmpty) {
        final fallback = extractTwoStatementFromText(
          question['questionText']?.toString() ?? '',
        );
        if (s1.isEmpty && fallback['s1'] != null) s1 = fallback['s1']!;
        if (s2.isEmpty && fallback['s2'] != null) s2 = fallback['s2']!;
      }
      addText(
        data['statement1Label']?.toString() ?? 'Statement I',
        s1.isNotEmpty ? s1 : 'Statement not provided in source question.',
        asCard: true,
      );
      addText(
        data['statement2Label']?.toString() ?? 'Statement II',
        s2.isNotEmpty ? s2 : 'Statement not provided in source question.',
        asCard: true,
      );
    } else if (type == 'assertion_reason') {
      var assertionVal = data['assertion']?.toString().trim() ?? '';
      var reasonVal = data['reason']?.toString().trim() ?? '';
      if (assertionVal.isEmpty || reasonVal.isEmpty) {
        final fallback = extractAssertionReasonFromText(
          question['questionText']?.toString() ?? '',
        );
        if (assertionVal.isEmpty && fallback['assertion'] != null) {
          assertionVal = fallback['assertion']!;
        }
        if (reasonVal.isEmpty && fallback['reason'] != null) {
          reasonVal = fallback['reason']!;
        }
      }
      addText(
        data['assertionLabel']?.toString() ?? 'Assertion (A)',
        assertionVal.isNotEmpty
            ? assertionVal
            : 'Statement not provided in source question.',
        asCard: true,
      );
      addText(
        data['reasonLabel']?.toString() ?? 'Reason (R)',
        reasonVal.isNotEmpty
            ? reasonVal
            : 'Statement not provided in source question.',
        asCard: true,
      );
    } else if (type == 'multiple_statement') {
      _addLabeledList(children, data['statements'], context);
    } else if (type == 'statement_assumption' || type == 'statement_conclusion' || type == 'statement_argument') {
      var mainStmt = data['mainStatement']?.toString().trim() ?? '';
      var subStmts = data['subStatements'];
      if (mainStmt.isEmpty || subStmts is! List || subStmts.isEmpty) {
        final fallback = extractSubStatementFromText(
          question['questionText']?.toString() ?? '',
        );
        if (mainStmt.isEmpty && fallback['mainStatement'] != null) {
          mainStmt = fallback['mainStatement'].toString();
        }
        if ((subStmts is! List || subStmts.isEmpty) &&
            fallback['subStatements'] is List &&
            (fallback['subStatements'] as List).isNotEmpty) {
          subStmts = fallback['subStatements'];
        }
      }
      addText('Statement', mainStmt, asCard: true);
      final kindLabel = type == 'statement_assumption'
          ? 'Assumptions'
          : (type == 'statement_conclusion' ? 'Conclusions' : 'Arguments');
      if (subStmts is List && subStmts.isNotEmpty) {
        addText(kindLabel, '');
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            '$kindLabel:',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ));
        _addLabeledList(children, subStmts, context);
      }
    } else if (type == 'clinical_case') {
      addText('Clinical Case', data['caseDescription']?.toString(), asCard: true);
      if (data['patientMeta'] is Map) {
        for (final e in (data['patientMeta'] as Map).entries) {
          addText(e.key.toString(), e.value);
        }
      }
    }

    final caption = question['imageCaption'] ?? data['imageCaption'];
    final primaryImage = question['imageUrl']?.toString();
    if (primaryImage != null && primaryImage.trim().isNotEmpty) {
      children.add(_image(context, primaryImage, caption?.toString()));
    } else if (caption != null) {
      addText('Caption', caption.toString());
    }

    final attachments = data['attachments'];
    if (attachments is List) {
      for (final attachment in attachments) {
        final url = attachment is Map
            ? (attachment['url'] ?? attachment['imageUrl'] ?? attachment['image_url'])?.toString()
            : attachment?.toString();
        final attachmentCaption = attachment is Map ? attachment['caption']?.toString() : null;
        if (url != null && url.trim().isNotEmpty) children.add(_image(context, url, attachmentCaption));
      }
    }

    final table = question['tableData'];
    if (table != null) children.add(_table(context, table));
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  void _addLabeledList(List<Widget> out, dynamic raw, BuildContext context) {
    if (raw is! List) return;
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      final label = item is Map ? item['label']?.toString() : '${i + 1}';
      final text = item is Map ? item['text']?.toString() : item?.toString();
      if (text != null && text.trim().isNotEmpty) {
        out.add(ListTile(dense: true, contentPadding: EdgeInsets.zero,
            title: Text('${label ?? '${i + 1}'}. $text')));
      }
    }
  }

  Widget _image(BuildContext context, String url, String? caption) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280, maxWidth: 700),
            child: Image.network(url, fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const SizedBox(height: 100, child: Center(child: CircularProgressIndicator())),
              errorBuilder: (context, error, stack) => const Row(children: [
                Icon(Icons.broken_image_outlined), SizedBox(width: 8), Text('Unable to load image'),
              ])),
          ),
          if (caption != null && caption.trim().isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 4), child: Text(caption),
          ),
        ]),
      );

  Widget _table(BuildContext context, dynamic raw) {
    List<String> headers = [];
    List<List<String>> rows = [];
    if (raw is Map) {
      final h = raw['headers'] ?? raw['columns'];
      final r = raw['rows'] ?? raw['data'];
      if (h is List) headers = h.map((e) => e?.toString() ?? '').toList();
      if (r is List) {
        final isMatchList = r.any((row) => row is Map && (row.containsKey('left') || row.containsKey('right')));
        if (isMatchList && headers.isEmpty) headers = ['List I', 'List II'];
        rows = r.map((row) {
          if (row is List) return row.map((e) => e?.toString() ?? '').toList();
          if (row is Map && (row.containsKey('left') || row.containsKey('right'))) {
            final leftLabel = row['label']?.toString() ?? '';
            final rightLabel = row['rightLabel']?.toString() ?? '';
            final left = row['left']?.toString() ?? '';
            final right = row['right']?.toString() ?? '';
            return [leftLabel.isEmpty ? left : '$leftLabel. $left', rightLabel.isEmpty ? right : '$rightLabel. $right'];
          }
          if (row is Map && headers.isNotEmpty) return headers.map((key) => row[key]?.toString() ?? '').toList();
          return [row.toString()];
        }).toList();
      }
      if (rows.isEmpty) {
        final entries = raw.entries.where((e) => e.key != 'headers' && e.key != 'columns').toList();
        if (entries.isNotEmpty) {
          headers = ['Key', 'Value'];
          rows = entries.map((e) => [e.key.toString(), e.value?.toString() ?? '']).toList();
        }
      }
    } else if (raw is List) {
      if (raw.every((e) => e is Map)) {
        if (raw.any((e) => (e as Map).containsKey('left') || e.containsKey('right'))) {
          headers = ['List I', 'List II'];
          rows = raw.map((e) {
            final leftLabel = e['label']?.toString() ?? '';
            final rightLabel = e['rightLabel']?.toString() ?? '';
            final left = e['left']?.toString() ?? '';
            final right = e['right']?.toString() ?? '';
            return [leftLabel.isEmpty ? left : '$leftLabel. $left', rightLabel.isEmpty ? right : '$rightLabel. $right'];
          }).toList();
        } else {
        headers = raw.expand((e) => (e as Map).keys).map((e) => e.toString()).toSet().toList();
        rows = raw.map((e) => headers.map((h) => e[h]?.toString() ?? '').toList()).toList();
        }
      } else if (raw.any((e) => e is List)) {
        rows = raw.map((e) => e is List ? e.map((v) => v?.toString() ?? '').toList() : [e?.toString() ?? '']).toList();
      } else {
        rows = raw.map((e) => [e?.toString() ?? '']).toList();
      }
    }
    if (rows.isEmpty) return SelectableText(raw.toString());
    final width = rows.fold<int>(headers.length, (n, row) => row.length > n ? row.length : n);
    if (headers.isEmpty) headers = List.generate(width, (i) => 'Column ${i + 1}');
    while (headers.length < width) {
      headers.add('Column ${headers.length + 1}');
    }
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
      columns: headers.map((h) => DataColumn(label: Text(h))).toList(),
      rows: rows.map((row) => DataRow(cells: List.generate(width, (i) => DataCell(Text(i < row.length ? row[i] : ''))))).toList(),
    ));
  }
}

class OptionQuestionImage extends StatelessWidget {
  final dynamic image;
  const OptionQuestionImage({super.key, required this.image});
  @override
  Widget build(BuildContext context) {
    final url = image is String ? image as String : image is Map ? (image['url'] ?? image['imageUrl'] ?? image['image_url'] ?? image['src'])?.toString() : null;
    if (url == null || url.trim().isEmpty) return const SizedBox.shrink();
    final caption = image is Map ? (image['caption'] ?? image['imageCaption'])?.toString() : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ConstrainedBox(constraints: const BoxConstraints(maxHeight: 110, maxWidth: 180), child: Image.network(url, fit: BoxFit.contain,
        loadingBuilder: (c, child, p) => p == null ? child : const SizedBox(height: 65, child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
        errorBuilder: (c, e, s) => const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.broken_image_outlined, size: 18), Text(' Image unavailable')]))),
      if (caption != null && caption.trim().isNotEmpty) Text(caption, style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}
