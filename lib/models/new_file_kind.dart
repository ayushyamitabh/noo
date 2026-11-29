import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// A preset in the "New file" picker: a fixed extension the user only has to
/// name. Everything else goes through the picker's free-form "Custom file"
/// option instead, which takes any name and extension.
///
/// Whether a kind starts blank (a template) or empty is decided by
/// `BlankFiles`, from the extension - nothing here needs to know.
class NewFileKind {
  final String label;
  final String extension;
  final IconData icon;

  const NewFileKind(this.label, this.extension, this.icon);

  /// The full file name for what the user typed: [input] with `.extension`
  /// added, unless they already typed it (so "Budget.xlsx" doesn't become
  /// "Budget.xlsx.xlsx"). Null when there's no base name to build on - empty,
  /// or just the extension.
  String? fileNameFor(String input) {
    final trimmed = input.trim();
    final suffix = '.$extension';
    if (trimmed.isEmpty || trimmed.toLowerCase() == suffix) return null;
    return trimmed.toLowerCase().endsWith(suffix) ? trimmed : '$trimmed$suffix';
  }

  static const office = [
    NewFileKind('Word document', 'docx', LucideIcons.fileText),
    NewFileKind('Excel spreadsheet', 'xlsx', LucideIcons.fileSpreadsheet),
    NewFileKind('PowerPoint presentation', 'pptx', LucideIcons.presentation),
  ];

  static const text = [
    NewFileKind('Text file', 'txt', LucideIcons.fileText),
    NewFileKind('Markdown', 'md', LucideIcons.fileCode),
    NewFileKind('CSV', 'csv', LucideIcons.table),
  ];

  static const openDocument = [
    NewFileKind('OpenDocument text', 'odt', LucideIcons.fileText),
    NewFileKind('OpenDocument spreadsheet', 'ods', LucideIcons.fileSpreadsheet),
    NewFileKind('OpenDocument presentation', 'odp', LucideIcons.presentation),
  ];
}
