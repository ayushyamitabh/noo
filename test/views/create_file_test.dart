import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noo/services/nextcloud_service.dart';
import 'package:noo/views/file_viewer_screen.dart';
import 'package:noo/widgets/create_menu.dart';
import 'package:noo/widgets/noo/overlays/noo_text_field.dart';

import 'files_test_harness.dart';

/// The "+" menu's "New file": a name dialog, then a snackbar whose "Open"
/// action opens what was created.
void main() {
  setUpFilesHarness();

  Future<AppHarness> pumpMenu(WidgetTester tester) => pumpWithApp(
    tester,
    const [],
    (scroll) => Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showCreateMenu(context),
            child: const Text('plus'),
          ),
        ),
      ),
    ),
  );

  // Step one: "+" -> "New file" opens the type picker.
  Future<void> openPicker(WidgetTester tester) async {
    await tester.tap(find.text('plus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New file'));
    await tester.pumpAndSettle();
  }

  // Step two for Custom: the free-form name dialog.
  Future<void> openDialog(WidgetTester tester) async {
    await openPicker(tester);
    await tester.tap(find.text('Custom file'));
    await tester.pumpAndSettle();
  }

  // Step two for a preset: the name dialog with the extension fixed.
  Future<void> openPreset(WidgetTester tester, String label) async {
    await openPicker(tester);
    // Nine presets make the sheet taller than the screen; scroll to it.
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(NooTextField), name);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
  }

  testWidgets('offers New file between Upload and New folder', (tester) async {
    final harness = await pumpMenu(tester);
    await tester.tap(find.text('plus'));
    await tester.pumpAndSettle();
    expect(find.text('Upload file'), findsOneWidget);
    expect(find.text('New file'), findsOneWidget);
    expect(find.text('New folder'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('New file')).dy,
      allOf(
        greaterThan(tester.getTopLeft(find.text('Upload file')).dy),
        lessThan(tester.getTopLeft(find.text('New folder')).dy),
      ),
    );
    await harness.finish(tester);
  });

  testWidgets('the picker lists the presets and a custom option', (
    tester,
  ) async {
    final harness = await pumpMenu(tester);
    await openPicker(tester);
    for (final label in [
      'Word document',
      'Excel spreadsheet',
      'PowerPoint presentation',
      'Text file',
      'Markdown',
      'CSV',
      'OpenDocument text',
      'OpenDocument spreadsheet',
      'OpenDocument presentation',
      'Custom file',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    for (final ext in ['.docx', '.xlsx', '.pptx', '.txt', '.md', '.csv']) {
      expect(find.text(ext), findsOneWidget, reason: ext);
    }
    await harness.finish(tester);
  });

  testWidgets('a preset adds its extension to what you type', (tester) async {
    final harness = await pumpMenu(tester);
    await openPreset(tester, 'Excel spreadsheet');
    expect(find.text('New Excel spreadsheet'), findsOneWidget);
    await submit(tester, 'Budget');

    expect(harness.files.createRequests, ['Budget.xlsx']);
    expect(find.text('Created Budget.xlsx'), findsOneWidget);
    await harness.finish(tester);
  });

  testWidgets('a preset does not double an extension you typed', (
    tester,
  ) async {
    final harness = await pumpMenu(tester);
    await openPreset(tester, 'Markdown');
    await submit(tester, 'Notes.MD');

    expect(harness.files.createRequests, ['Notes.MD']);
    await harness.finish(tester);
  });

  testWidgets('a preset needs a name before it creates anything', (
    tester,
  ) async {
    final harness = await pumpMenu(tester);
    await openPreset(tester, 'CSV');
    await submit(tester, '   ');
    expect(harness.files.createRequests, isEmpty);
    expect(find.text('Enter a file name'), findsOneWidget);

    // The extension alone is not a name either.
    await submit(tester, '.csv');
    expect(harness.files.createRequests, isEmpty);
    expect(find.text('Enter a file name'), findsOneWidget);
    await harness.finish(tester);
  });

  testWidgets('creates the file and offers to open it', (tester) async {
    final harness = await pumpMenu(tester);
    await openDialog(tester);
    await submit(tester, '  Budget.xlsx  ');

    expect(harness.files.createRequests, ['Budget.xlsx']);
    expect(find.text('Created Budget.xlsx'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);

    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(find.byType(FileViewerScreen), findsOneWidget);
    await harness.finish(tester);
  });

  testWidgets('a bad name keeps the dialog open and asks nothing', (
    tester,
  ) async {
    final harness = await pumpMenu(tester);
    await openDialog(tester);
    await submit(tester, 'a/b.txt');

    expect(harness.files.createRequests, isEmpty);
    expect(find.text("A file name can't contain / or \\"), findsOneWidget);
    expect(find.byType(NooTextField), findsOneWidget);

    // Typing again clears the complaint.
    await tester.enterText(find.byType(NooTextField), 'ab.txt');
    await tester.pump();
    expect(find.text("A file name can't contain / or \\"), findsNothing);
    await harness.finish(tester);
  });

  testWidgets('an existing name says so and offers no Open', (tester) async {
    final harness = await pumpMenu(tester);
    harness.files.createFileResult = CreateFileResult.exists;
    await openDialog(tester);
    await submit(tester, 'Notes.md');

    expect(find.text('"Notes.md" already exists here'), findsOneWidget);
    expect(find.text('Open'), findsNothing);
    await harness.finish(tester);
  });

  testWidgets('a failure is reported', (tester) async {
    final harness = await pumpMenu(tester);
    harness.files.createFileResult = CreateFileResult.failed;
    await openDialog(tester);
    await submit(tester, 'Notes.md');

    expect(find.text('Failed to create file'), findsOneWidget);
    await harness.finish(tester);
  });
}
