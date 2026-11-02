import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_frontend/services/s3_document_fetcher.dart';

void main() {
  group('S3DocumentFetcher (Student Portal) Unit Tests', () {
    test('isS3Url correctly detects S3 domains and buckets', () {
      expect(
        S3DocumentFetcher.isS3Url(
          'https://whitecoat-media-prod.s3.us-east-1.amazonaws.com/assignments/doc.docx',
        ),
        isTrue,
      );
      expect(
        S3DocumentFetcher.isS3Url(
          'https://s3.amazonaws.com/whitecoat-media-prod/assignments/doc.docx',
        ),
        isTrue,
      );
      expect(
        S3DocumentFetcher.isS3Url(
          'https://api.whitecoat.academy/uploads/doc.docx',
        ),
        isFalse,
      );
      expect(S3DocumentFetcher.isS3Url(''), isFalse);
    });

    test('hasZipHeader detects DOCX ZIP header (PK\\x03\\x04)', () {
      final validZip = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0x14, 0x00]);
      expect(S3DocumentFetcher.hasZipHeader(validZip), isTrue);

      final notZip = Uint8List.fromList([0x25, 0x50, 0x44, 0x46]); // %PDF
      expect(S3DocumentFetcher.hasZipHeader(notZip), isFalse);

      expect(S3DocumentFetcher.hasZipHeader(Uint8List(0)), isFalse);
    });

    test('hasLegacyDocHeader detects OLE2 Compound File Binary Format header', () {
      final ole2 = Uint8List.fromList([
        0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0x00, 0x00,
      ]);
      expect(S3DocumentFetcher.hasLegacyDocHeader(ole2), isTrue);

      final notOle2 = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04]);
      expect(S3DocumentFetcher.hasLegacyDocHeader(notOle2), isFalse);
    });

    test('inspectXmlError detects S3 RequestHasExpired error XML', () {
      final expiredXml = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<Error>
  <Code>RequestHasExpired</Code>
  <Message>Request has expired</Message>
  <Expires>2026-11-02T07:00:00Z</Expires>
  <ServerTime>2026-11-02T08:00:00Z</ServerTime>
</Error>''');

      final result = S3DocumentFetcher.inspectXmlError(Uint8List.fromList(expiredXml));
      expect(result, isNotNull);
      expect(result!.isExpired, isTrue);
      expect(result.isAccessDenied, isFalse);
      expect(result.message, contains('expired'));
    });

    test('inspectXmlError detects S3 AccessDenied error XML', () {
      final deniedXml = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<Error>
  <Code>AccessDenied</Code>
  <Message>Access Denied</Message>
</Error>''');

      final result = S3DocumentFetcher.inspectXmlError(Uint8List.fromList(deniedXml));
      expect(result, isNotNull);
      expect(result!.isAccessDenied, isTrue);
      expect(result.isExpired, isFalse);
      expect(result.message, contains('Access Denied'));
    });

    test('inspectXmlError returns null for binary DOCX content', () {
      final docxBytes = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0x00, 0x01]);
      final result = S3DocumentFetcher.inspectXmlError(docxBytes);
      expect(result, isNull);
    });
  });
}

