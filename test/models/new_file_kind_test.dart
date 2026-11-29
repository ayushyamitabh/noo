import 'package:flutter/widgets.dart' show IconData;
import 'package:flutter_test/flutter_test.dart';
import 'package:noo/models/new_file_kind.dart';
import 'package:noo/services/blank_files.dart';

void main() {
  const xlsx = NewFileKind('Excel spreadsheet', 'xlsx', IconData(0));

  group('fileNameFor', () {
    test('adds the extension', () {
      expect(xlsx.fileNameFor('Budget'), 'Budget.xlsx');
      expect(xlsx.fileNameFor('  Q3 plan  '), 'Q3 plan.xlsx');
    });

    test('keeps an extension that was already typed, in any case', () {
      expect(xlsx.fileNameFor('Budget.xlsx'), 'Budget.xlsx');
      expect(xlsx.fileNameFor('Budget.XLSX'), 'Budget.XLSX');
    });

    test('another extension is just part of the name', () {
      expect(xlsx.fileNameFor('report.v2'), 'report.v2.xlsx');
      expect(xlsx.fileNameFor('data.csv'), 'data.csv.xlsx');
    });

    test('nothing to build on without a base name', () {
      expect(xlsx.fileNameFor(''), isNull);
      expect(xlsx.fileNameFor('   '), isNull);
      expect(xlsx.fileNameFor('.xlsx'), isNull);
    });
  });

  test('every preset has a unique extension', () {
    final all = [
      ...NewFileKind.office,
      ...NewFileKind.text,
      ...NewFileKind.openDocument,
    ];
    expect(all.map((k) => k.extension).toSet().length, all.length);
  });

  test('the Office and OpenDocument presets start blank, the rest empty', () {
    for (final kind in [...NewFileKind.office, ...NewFileKind.openDocument]) {
      expect(
        BlankFiles.contentFor('x.${kind.extension}'),
        isNotEmpty,
        reason: kind.extension,
      );
    }
    for (final kind in NewFileKind.text) {
      expect(
        BlankFiles.contentFor('x.${kind.extension}'),
        isEmpty,
        reason: kind.extension,
      );
    }
  });
}
