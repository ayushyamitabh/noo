import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:noo/services/blank_files.dart';

void main() {
  group('BlankFiles.contentFor', () {
    test('Office and OpenDocument types start as a real zip package', () {
      for (final ext in ['docx', 'xlsx', 'pptx', 'odt', 'ods', 'odp']) {
        final bytes = BlankFiles.contentFor('New.$ext');
        expect(bytes.length, greaterThan(100), reason: ext);
        // "PK" zip local-file-header signature.
        expect(bytes.sublist(0, 4), [0x50, 0x4b, 0x03, 0x04], reason: ext);
      }
    });

    test('is case-insensitive and uses only the last extension', () {
      expect(BlankFiles.contentFor('REPORT.DOCX'), isNotEmpty);
      expect(BlankFiles.contentFor('backup.docx.txt'), isEmpty);
      expect(BlankFiles.contentFor('archive.tar.xlsx'), isNotEmpty);
    });

    test('everything else is an empty file', () {
      for (final name in ['notes.txt', 'README.md', 'data.csv', 'Makefile']) {
        expect(BlankFiles.contentFor(name), isEmpty, reason: name);
      }
    });

    test('a leading dot or a trailing dot is not an extension', () {
      expect(BlankFiles.contentFor('.docx'), isEmpty);
      expect(BlankFiles.contentFor('weird.'), isEmpty);
    });

    test('OpenDocument packages put an uncompressed mimetype entry first', () {
      // The ODF spec requires it so tools can sniff the type from the bytes.
      for (final (ext, mime) in [
        ('odt', 'application/vnd.oasis.opendocument.text'),
        ('ods', 'application/vnd.oasis.opendocument.spreadsheet'),
        ('odp', 'application/vnd.oasis.opendocument.presentation'),
      ]) {
        final bytes = BlankFiles.contentFor('x.$ext');
        final nameLength = bytes[26] | (bytes[27] << 8);
        final extraLength = bytes[28] | (bytes[29] << 8);
        final name = utf8.decode(bytes.sublist(30, 30 + nameLength));
        expect(name, 'mimetype', reason: ext);
        final start = 30 + nameLength + extraLength;
        expect(
          utf8.decode(bytes.sublist(start, start + mime.length)),
          mime,
          reason: ext,
        );
      }
    });
  });

  test('mimeTypeFor knows the template types only', () {
    expect(
      BlankFiles.mimeTypeFor('a.docx'),
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    );
    expect(BlankFiles.mimeTypeFor('a.ODS'), contains('spreadsheet'));
    expect(BlankFiles.mimeTypeFor('a.txt'), isNull);
    expect(BlankFiles.mimeTypeFor('noextension'), isNull);
  });

  group('BlankFiles.validateName', () {
    test('accepts any extension, or none', () {
      for (final name in [
        'Notes.md',
        'Budget 2026.xlsx',
        'archive.tar.gz',
        'Makefile',
        '.env',
        'résumé.docx',
        'a.b.c.d',
      ]) {
        expect(BlankFiles.validateName(name), isNull, reason: name);
      }
    });

    test('rejects what can never work', () {
      expect(BlankFiles.validateName(''), isNotNull);
      expect(BlankFiles.validateName('   '), isNotNull);
      expect(BlankFiles.validateName('.'), isNotNull);
      expect(BlankFiles.validateName('..'), isNotNull);
      expect(BlankFiles.validateName('a/b.txt'), isNotNull);
      expect(BlankFiles.validateName(r'a\b.txt'), isNotNull);
      expect(BlankFiles.validateName('a\nb.txt'), isNotNull);
      expect(BlankFiles.validateName('${'x' * 256}.txt'), isNotNull);
    });

    test('surrounding spaces are ignored, not rejected', () {
      expect(BlankFiles.validateName('  notes.txt  '), isNull);
    });
  });
}
