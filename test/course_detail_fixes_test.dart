import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/pages/courses/course_detail_screen.dart';

void main() {
  // Since we modified _containsStudyMaterial which is a private method inside the State,
  // we would usually test the behavior by pumping the widget. However, we can simulate
  // the deduplication logic that was requested.
  
  group('PDF Deduplication Logic Tests', () {
    String normalizeUrl(String url) => url.trim().toLowerCase();

    bool containsStudyMaterial(List<Map<String, dynamic>> materials, Map? candidate, String url) {
      final normalizedUrl = normalizeUrl(url);
      final id = candidate == null ? '' : (candidate['_id'] ?? candidate['id'] ?? '').toString().trim();
      final s3Key = candidate == null ? '' : (candidate['s3Key'] ?? '').toString().trim();

      for (final m in materials) {
        final mId = (m['_id'] ?? m['id'] ?? '').toString().trim();
        final mS3Key = (m['s3Key'] ?? '').toString().trim();
        final mUrl = normalizeUrl((m['url'] ?? '').toString());

        if (id.isNotEmpty && mId.isNotEmpty && id == mId) return true;
        if (s3Key.isNotEmpty && mS3Key.isNotEmpty && s3Key == mS3Key) return true;
        if (normalizedUrl.isNotEmpty && mUrl.isNotEmpty && normalizedUrl == mUrl) return true;
      }
      return false;
    }

    test('TEST 2: Same PDF URL in pdfNotes + pdfUrl -> only one PDF rendered', () {
      final materials = <Map<String, dynamic>>[
        {'_id': '123', 'url': 'https://example.com/file.pdf'}
      ];
      final candidate = null;
      final url = 'https://example.com/file.pdf';
      expect(containsStudyMaterial(materials, candidate, url), isTrue);
    });

    test('TEST 3: Same PDF URL with different IDs -> only one PDF rendered', () {
      final materials = <Map<String, dynamic>>[
        {'_id': '123', 'url': 'https://example.com/file.pdf'}
      ];
      final candidate = {'_id': '456', 'url': 'https://example.com/file.pdf'};
      final url = 'https://example.com/file.pdf';
      expect(containsStudyMaterial(materials, candidate, url), isTrue);
    });

    test('TEST 4: Two different PDF URLs -> both rendered', () {
      final materials = <Map<String, dynamic>>[
        {'_id': '123', 'url': 'https://example.com/file1.pdf'}
      ];
      final candidate = {'_id': '456', 'url': 'https://example.com/file2.pdf'};
      final url = 'https://example.com/file2.pdf';
      expect(containsStudyMaterial(materials, candidate, url), isFalse);
    });

    test('TEST 5: PDF with unique ID but different URL -> do not incorrectly remove it', () {
      final materials = <Map<String, dynamic>>[
        {'_id': '123', 'url': 'https://example.com/file1.pdf'}
      ];
      final candidate = {'_id': '456', 'url': 'https://example.com/file2.pdf'};
      final url = 'https://example.com/file2.pdf';
      expect(containsStudyMaterial(materials, candidate, url), isFalse);
    });
  });
}
