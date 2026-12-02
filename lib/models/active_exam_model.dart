import 'package:student_frontend/utils/document_viewer_utils.dart';

/// Helper function to parse and canonicalize options map/list/flat fields to standard uppercase keys ('A', 'B', 'C', 'D').
Map<String, String> parseCanonicalOptions(
    dynamic rawOptions, Map<String, dynamic> json) {
  final Map<String, String> temp = {};
  const standardKeys = ['A', 'B', 'C', 'D'];

  String normalizeKey(dynamic k, int index) {
    if (k == null) {
      return index < standardKeys.length ? standardKeys[index] : 'A';
    }
    final str = k.toString().trim().toUpperCase();

    if (str == 'A' ||
        str == 'OPTIONA' ||
        str == 'OPTION_A' ||
        str == 'OPTA' ||
        str == 'OPT_A') {
      return 'A';
    }
    if (str == 'B' ||
        str == 'OPTIONB' ||
        str == 'OPTION_B' ||
        str == 'OPTB' ||
        str == 'OPT_B') {
      return 'B';
    }
    if (str == 'C' ||
        str == 'OPTIONC' ||
        str == 'OPTION_C' ||
        str == 'OPTC' ||
        str == 'OPT_C') {
      return 'C';
    }
    if (str == 'D' ||
        str == 'OPTIOND' ||
        str == 'OPTION_D' ||
        str == 'OPTD' ||
        str == 'OPT_D') {
      return 'D';
    }

    final numVal = int.tryParse(str);
    if (numVal != null) {
      if (numVal == 0) return 'A';
      if (numVal == 1) return 'B';
      if (numVal == 2) return 'C';
      if (numVal == 3) return 'D';
      if (numVal == 4) return 'D';
    }

    if (index >= 0 && index < standardKeys.length) {
      return standardKeys[index];
    }
    return str;
  }

  String extractOptionText(dynamic val) {
    if (val == null) return '';
    if (val is Map) {
      final textVal = val['text'] ??
          val['optionText'] ??
          val['value'] ??
          val['title'] ??
          val['label'] ??
          val['option'] ??
          val['name'];
      if (textVal != null) return textVal.toString().trim();
    }
    return val.toString().trim();
  }

  if (rawOptions is Map) {
    int idx = 0;
    rawOptions.forEach((k, v) {
      if (v != null) {
        final keyName = normalizeKey(k, idx);
        final text = extractOptionText(v);
        if (text.isNotEmpty) {
          temp[keyName] = text;
        }
        idx++;
      }
    });
  } else if (rawOptions is List) {
    for (int i = 0; i < rawOptions.length; i++) {
      final item = rawOptions[i];
      if (item != null) {
        String key = i < standardKeys.length ? standardKeys[i] : 'OPT_${i + 1}';
        if (item is Map) {
          final explicitKey = item['key'] ??
              item['letter'] ??
              item['optionKey'] ??
              item['id'] ??
              item['_id'];
          if (explicitKey != null &&
              explicitKey.toString().trim().length == 1) {
            key = normalizeKey(explicitKey, i);
          }
        }
        final text = extractOptionText(item);
        if (text.isNotEmpty) {
          temp[key] = text;
        }
      }
    }
  }

  // Fallback to flat optionA, optionB, optionC, optionD fields
  if (temp.isEmpty) {
    final optA = json['optionA'] ?? json['option_a'];
    final optB = json['optionB'] ?? json['option_b'];
    final optC = json['optionC'] ?? json['option_c'];
    final optD = json['optionD'] ?? json['option_d'];
    if (optA != null && optA.toString().trim().isNotEmpty) {
      temp['A'] = optA.toString().trim();
    }
    if (optB != null && optB.toString().trim().isNotEmpty) {
      temp['B'] = optB.toString().trim();
    }
    if (optC != null && optC.toString().trim().isNotEmpty) {
      temp['C'] = optC.toString().trim();
    }
    if (optD != null && optD.toString().trim().isNotEmpty) {
      temp['D'] = optD.toString().trim();
    }
  }

  // Preserve canonical keys and any existing custom keys
  final Map<String, String> canonicalMap = {};
  for (final key in standardKeys) {
    if (temp.containsKey(key)) {
      canonicalMap[key] = temp[key]!;
    }
  }

  temp.forEach((k, v) {
    if (!canonicalMap.containsKey(k)) {
      canonicalMap[k] = v;
    }
  });

  return canonicalMap;
}

/// Robustly extracts canonical question/exam ID from a dynamic value (String, BSON buffer map, or ObjectId map).
String extractCanonicalId(dynamic raw) {
  if (raw == null) return '';
  if (raw is String) {
    final s = raw.trim();
    if (s.isEmpty || s == 'null' || s == 'undefined') return '';
    // If someone stringified a buffer map like "{buffer: {0: 106, 1: 197, ...}}"
    if (s.startsWith('{') && s.contains('buffer')) {
      final hex = parseDartBufferString(s);
      if (hex != null && hex.isNotEmpty) return hex;
    }
    return s;
  }
  if (raw is num) return raw.toString();

  if (raw is Map) {
    // 1. Check for standard MongoDB extended JSON $oid
    if (raw.containsKey(r'$oid') && raw[r'$oid'] != null) {
      return raw[r'$oid'].toString().trim();
    }
    // 2. Check for BSON buffer object: { buffer: { 0: 106, 1: 197, ... } } or { buffer: [106, 197, ...] }
    if (raw.containsKey('buffer')) {
      final buf = raw['buffer'];
      final bytes = <int>[];
      if (buf is Map) {
        final sortedKeys = buf.keys.toList()
          ..sort((a, b) {
            final aInt = int.tryParse(a.toString()) ?? 0;
            final bInt = int.tryParse(b.toString()) ?? 0;
            return aInt.compareTo(bInt);
          });
        for (final k in sortedKeys) {
          final val = buf[k];
          if (val is int) {
            bytes.add(val);
          } else if (val is num) {
            bytes.add(val.toInt());
          }
        }
      } else if (buf is List) {
        for (final val in buf) {
          if (val is int) {
            bytes.add(val);
          } else if (val is num) {
            bytes.add(val.toInt());
          }
        }
      }
      if (bytes.length == 12) {
        return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      }
    }
    // 3. Check for nested _id or id as String or nested Map
    if (raw.containsKey('_id') && raw['_id'] != null) {
      final nested = extractCanonicalId(raw['_id']);
      if (nested.isNotEmpty) return nested;
    }
    if (raw.containsKey('id') && raw['id'] != null) {
      final nested = extractCanonicalId(raw['id']);
      if (nested.isNotEmpty) return nested;
    }
    // DO NOT use raw.toString() on an unparseable Map!
    return '';
  }

  return '';
}

/// Parses a stringified Dart map representation of a BSON buffer into a canonical hex string.
String? parseDartBufferString(String str) {
  final regExp = RegExp(r'\{buffer:\s*\{([^}]+)\}\}');
  final match = regExp.firstMatch(str);
  if (match == null) return null;
  final entries = match.group(1)!.split(',');
  final Map<int, int> byteMap = {};
  for (final entry in entries) {
    final parts = entry.split(':').map((s) => s.trim()).toList();
    if (parts.length == 2) {
      final k = int.tryParse(parts[0]);
      final v = int.tryParse(parts[1]);
      if (k != null && v != null && v >= 0 && v <= 255) {
        byteMap[k] = v;
      }
    }
  }
  final keys = byteMap.keys.toList()..sort();
  if (keys.length == 12) {
    bool sequential = true;
    for (int i = 0; i < 12; i++) {
      if (keys[i] != i) {
        sequential = false;
        break;
      }
    }
    if (sequential) {
      final bytes = keys.map((k) => byteMap[k]!).toList();
      return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    }
  }
  return null;
}

/// Model representing a single sanitized question (without sensitive answer key data)
/// provided to students during an active exam session.
class SanitizedQuestionModel {
  final String id;
  final String questionType;
  final String questionText;
  final Map<String, dynamic>? questionData;
  final String? passage;
  final String? imageUrl;
  final String? imageCaption;
  final Map<String, dynamic>? optionImages;
  final dynamic tableData;
  final Map<String, String> options;
  final Map<String, String>? optionLabels;
  final String? optionLabelStyle;
  final int? questionNumber;
  final Map<String, dynamic> additionalFields;

  const SanitizedQuestionModel({
    required this.id,
    this.questionType = 'standard_mcq',
    required this.questionText,
    this.questionData,
    this.passage,
    this.imageUrl,
    this.imageCaption,
    this.optionImages,
    this.tableData,
    required this.options,
    this.optionLabels,
    this.optionLabelStyle,
    this.questionNumber,
    this.additionalFields = const {},
  });

  /// Returns the original display label for a canonical option key ('A'-'D').
  String displayLabelFor(String key) {
    final label = optionLabels?[key];
    if (label != null && label.trim().isNotEmpty) return label.trim();
    return key;
  }

  /// Factory constructor to parse a [SanitizedQuestionModel] from JSON.
  factory SanitizedQuestionModel.fromJson(Map<String, dynamic> json) {
    final Map<String, String> parsedOptions =
        parseCanonicalOptions(json['options'], json);
    final safeQuestionData = json['questionData'] is Map
        ? _stripAnswerFields(json['questionData'])
        : null;
    final safeExtras = _stripAnswerFields(json);
    const knownFields = {
      '_id',
      'id',
      'questionId',
      'questionType',
      'type',
      'questionText',
      'question',
      'questionData',
      'passage',
      'passageText',
      'passage_text',
      'imageUrl',
      'image_url',
      'image',
      'questionImage',
      'imagePath',
      'diagramUrl',
      'imageCaption',
      'optionImages',
      'tableData',
      'table_data',
      'options',
      'optionLabels',
      'optionLabelStyle',
      'questionNumber'
    };

    final String parsedId = extractCanonicalId(json['_id']).isNotEmpty
        ? extractCanonicalId(json['_id'])
        : (extractCanonicalId(json['id']).isNotEmpty
            ? extractCanonicalId(json['id'])
            : extractCanonicalId(json['questionId']));

    final dynamic rawImage = json['imageUrl'] ??
        json['image_url'] ??
        json['image'] ??
        json['questionImage'] ??
        json['imagePath'] ??
        json['diagramUrl'];
    String? parsedImageUrl;
    if (rawImage != null) {
      if (rawImage is String && rawImage.trim().isNotEmpty) {
        parsedImageUrl = rawImage.trim();
      } else if (rawImage is Map) {
        final urlVal =
            rawImage['url'] ?? rawImage['secure_url'] ?? rawImage['secureUrl'];
        if (urlVal != null && urlVal.toString().trim().isNotEmpty) {
          parsedImageUrl = urlVal.toString().trim();
        }
      }
    }
    if (parsedImageUrl != null && parsedImageUrl.isNotEmpty) {
      parsedImageUrl = DocumentViewerUtils.resolveUrl(parsedImageUrl);
    }
    final String? imageUrl = parsedImageUrl;

    final rawPassage =
        json['passage'] ?? json['passageText'] ?? json['passage_text'];
    final String? passage =
        (rawPassage != null && rawPassage.toString().trim().isNotEmpty)
            ? rawPassage.toString().trim()
            : null;

    final dynamic tableData =
        _sanitizeNested(json['tableData'] ?? json['table_data']);

    final rawOptionImages = json['optionImages'];
    final optionImages = rawOptionImages is Map
        ? _sanitizeOptionImages(Map<String, dynamic>.from(rawOptionImages))
        : null;
    final rawNumber = json['questionNumber'];

    return SanitizedQuestionModel(
      id: parsedId,
      questionType: json['questionType']?.toString().trim().isNotEmpty == true
          ? json['questionType'].toString().trim()
          : 'standard_mcq',
      questionText: json['questionText']?.toString() ??
          json['question']?.toString() ??
          '',
      questionData: safeQuestionData,
      passage: passage,
      imageUrl: imageUrl,
      imageCaption: json['imageCaption']?.toString(),
      optionImages: optionImages,
      tableData: tableData,
      options: parsedOptions,
      optionLabels: json['optionLabels'] is Map
          ? (json['optionLabels'] as Map).map(
              (k, v) => MapEntry(k.toString(), v?.toString() ?? k.toString()),
            )
          : null,
      optionLabelStyle: json['optionLabelStyle']?.toString(),
      questionNumber: rawNumber is num
          ? rawNumber.toInt()
          : int.tryParse(rawNumber?.toString() ?? ''),
      additionalFields: Map<String, dynamic>.fromEntries(
        safeExtras.entries.where((entry) => !knownFields.contains(entry.key)),
      ),
    );
  }

  /// Converts the model instance into a JSON map.
  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      '_id': id,
      'questionType': questionType,
      'questionText': questionText,
      if (questionData != null) 'questionData': questionData,
      if (passage != null) 'passage': passage,
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (imageCaption != null) 'imageCaption': imageCaption,
      if (optionImages != null) 'optionImages': optionImages,
      if (tableData != null) 'tableData': tableData,
      'options': options,
      if (questionNumber != null) 'questionNumber': questionNumber,
      ...additionalFields,
    };
    return _stripAnswerFields(json);
  }

  @override
  String toString() {
    return 'SanitizedQuestionModel(id: $id, questionText: $questionText, imageUrl: $imageUrl, optionsCount: ${options.length})';
  }
}

Map<String, dynamic> _stripAnswerFields(dynamic raw) {
  const denied = {
    'correctoption',
    'correctanswer',
    'correctoptiontext',
    'correctanswertext',
    'correct',
    'isanswer',
    'isright',
    'explanation',
    'rationale',
    'solution',
    'answer',
    'answerkey',
    'iscorrect',
    'selectedanswer',
    'selectedoption',
    'selectedoptiontext',
    'selectedanswertext',
    'answerdata',
    'answertext',
    'answerid',
    'answerindex',
    'correctindex',
    'correctoptionindex',
    'extractionconfidence',
    'extractionsessionid',
    'extractedquestionid',
    'needsreview',
    'reviewreasons',
    'uncertainfields',
    'reviewedby',
    'reviewedat',
    'solutions',
    'rightanswer',
    'rightoption',
    'expectedanswer',
    'expectedoption',
  };
  if (raw is Map) {
    return Map<String, dynamic>.fromEntries(raw.entries.where((e) {
      final key = e.key
          .toString()
          .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
          .toLowerCase();
      final isAnswerField = denied.contains(key) ||
          (key.startsWith('correct') &&
              (key.contains('answer') ||
                  key.contains('option') ||
                  key.contains('index'))) ||
              key.startsWith('answer') ||
          (key.startsWith('selected') &&
              (key.contains('answer') || key.contains('option'))) ||
          (key.startsWith('is') &&
              (key.contains('correct') ||
                  key.contains('answer') ||
                  key.contains('right'))) ||
          key.startsWith('explanation');
      return !isAnswerField;
    }).map((e) => MapEntry(e.key.toString(), _sanitizeNested(e.value))));
  }
  return {};
}

dynamic _sanitizeNested(dynamic value) {
  if (value is Map) return _stripAnswerFields(value);
  if (value is List) return value.map(_sanitizeNested).toList();
  return value;
}

Map<String, dynamic> _sanitizeOptionImages(Map<String, dynamic> images) {
  const answerKeys = {'A', 'B', 'C', 'D'};
  final result = <String, dynamic>{};
  for (final entry in images.entries) {
    final key = entry.key.toUpperCase();
    if (!answerKeys.contains(key)) continue;
    final raw = entry.value;
    if (raw is String) {
      result[key] = {'url': raw};
    } else if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final url =
          map['url'] ?? map['imageUrl'] ?? map['image_url'] ?? map['src'];
      if (url != null) {
        final safeMetadata = _stripAnswerFields(map);
        safeMetadata['url'] = url;
        result[key] = safeMetadata;
      }
    }
  }
  return result;
}

/// Model representing an active exam session containing sanitized metadata and questions.
class ActiveExamModel {
  final String id;
  final String title;
  final String? testType;
  final String? courseId;
  final String? moduleId;
  final String? moduleName;
  final double marksPerQuestion;
  final double negativeMark;
  final int durationMinutes;
  final int totalQuestions;
  final List<SanitizedQuestionModel> questions;

  const ActiveExamModel({
    required this.id,
    required this.title,
    this.testType,
    this.courseId,
    this.moduleId,
    this.moduleName,
    required this.marksPerQuestion,
    this.negativeMark = 0.0,
    required this.durationMinutes,
    required this.totalQuestions,
    required this.questions,
  });

  /// Helper to check if this exam is a course-specific test.
  bool get isCourseTest {
    final type = (testType ?? '').toLowerCase().trim();
    return type == 'course_test' || type == 'course' || type.contains('course');
  }

  /// Helper to check if this exam is a grand mock test.
  bool get isGrandMock => !isCourseTest;

  /// User-friendly display label for the test type.
  String get displayTestType => isCourseTest ? 'Course Test' : 'Grand Mock';

  /// Factory constructor to parse an [ActiveExamModel] from JSON.
  factory ActiveExamModel.fromJson(Map<String, dynamic> json) {
    final List<dynamic> questionList =
        json['questions'] as List<dynamic>? ?? [];

    return ActiveExamModel(
      id: extractCanonicalId(json['_id']).isNotEmpty
          ? extractCanonicalId(json['_id'])
          : extractCanonicalId(json['id']),
      title: json['title']?.toString() ?? '',
      testType: json['testType']?.toString() ?? json['type']?.toString(),
      courseId: (json['courseId'] ?? json['course_id'])?.toString(),
      moduleId: (json['moduleId'] ?? json['module_id'])?.toString(),
      moduleName: (json['moduleName'] ?? json['module_name'])?.toString(),
      marksPerQuestion: (json['marksPerQuestion'] as num?)?.toDouble() ?? 0.0,
      negativeMark: (json['negativeMark'] as num?)?.toDouble() ??
          (json['negativeMarks'] as num?)?.toDouble() ??
          (json['negativeMarksPerQuestion'] as num?)?.toDouble() ??
          0.0,
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 0,
      totalQuestions:
          (json['totalQuestions'] as num?)?.toInt() ?? questionList.length,
      questions: questionList
          .map((item) =>
              SanitizedQuestionModel.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Converts the model instance into a JSON map.
  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'title': title,
      if (testType != null) 'testType': testType,
      if (courseId != null) 'courseId': courseId,
      if (moduleId != null) 'moduleId': moduleId,
      if (moduleName != null) 'moduleName': moduleName,
      'marksPerQuestion': marksPerQuestion,
      'negativeMark': negativeMark,
      'durationMinutes': durationMinutes,
      'totalQuestions': totalQuestions,
      'questions': questions.map((q) => q.toJson()).toList(),
    };
  }

  @override
  String toString() {
    return 'ActiveExamModel(id: $id, title: $title, testType: $testType, durationMinutes: $durationMinutes, negativeMark: $negativeMark, questionsCount: ${questions.length})';
  }
}
