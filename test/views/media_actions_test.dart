import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noo/models/nextcloud_file_version.dart';
import 'package:noo/models/nextcloud_item.dart';
import 'package:noo/models/nextcloud_share.dart';
import 'package:noo/providers/item_operations.dart';
import 'package:noo/providers/session_controller.dart';
import 'package:noo/providers/settings_controller.dart';
import 'package:noo/providers/sync_status_controller.dart';
import 'package:noo/services/nextcloud_service.dart';
import 'package:noo/views/file_viewer_screen.dart';
import 'package:noo/widgets/noo/lists/noo_settings_row.dart';
import 'package:noo/widgets/rename_dialog.dart';
import 'package:noo/widgets/viewer/media_details_panel.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/noo/noo_test_utils.dart';

class _Session extends ChangeNotifier implements SessionController {
  @override
  final NextcloudService service = NextcloudService(
    serverUrl: '',
    username: '',
    password: '',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Operations implements ItemOperations {
  final renamed = <(String, String)>[];
  bool renameSucceeds = true;

  // The card's details tabs look these up; nothing to show for a test file.
  @override
  Future<List<NextcloudShare>> fetchItemShares(NextcloudItem item) async => [];
  @override
  Future<List<NextcloudShare>> fetchInheritedShares(NextcloudItem item) async =>
      [];
  @override
  Future<List<NextcloudActivity>> fetchFileActivity(NextcloudItem item) async =>
      [];
  @override
  Future<List<NextcloudFileVersion>> fetchFileVersions(
    NextcloudItem item,
  ) async => [];

  @override
  Future<bool> renameItem(NextcloudItem item, String newName) async {
    renamed.add((item.path, newName));
    return renameSucceeds;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements SyncStatusController {
  final synced = <String>{};

  @override
  bool isPathSynced(String path) => synced.contains(path);

  @override
  Future<void> addSyncedPaths(Map<String, bool> entries) async =>
      synced.addAll(entries.keys);

  @override
  Future<void> removeSyncedPaths(
    List<String> paths, {
    bool? deleteFiles = true,
  }) async => synced.removeAll(paths);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The actions the three-dot menu offers a single file in Files.
const _menuLabels = [
  'Favorite',
  'Share',
  'Download',
  'Delete',
  'Copy',
  'Move',
  'Rename',
  'Sync to device',
];

/// Fonts loaded by the first test make the engine send a "fonts changed"
/// message a moment later, in real time; if it lands after the tree is gone
/// the framework reports a leaked frame callback. Let it arrive first (same
/// reason as `AppHarness.finish` in `files_test_harness.dart`).
Future<void> finish(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  setUpNooTests();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('renameSelectionEnd', () {
    test('stops before the last dot of a file', () {
      expect(renameSelectionEnd('Budget.xlsx', isFolder: false), 6);
      expect(renameSelectionEnd('archive.tar.gz', isFolder: false), 11);
    });

    test('selects a whole folder name, even one with a dot', () {
      expect(renameSelectionEnd('v1.2 notes', isFolder: true), 10);
    });

    test('a name without an extension is selected whole', () {
      expect(renameSelectionEnd('Makefile', isFolder: false), 8);
    });

    test('a leading dot is not an extension', () {
      expect(renameSelectionEnd('.env', isFolder: false), 4);
    });

    test('a trailing dot leaves the name before it selected', () {
      expect(renameSelectionEnd('weird.', isFolder: false), 5);
    });
  });

  testWidgets('the rename dialog selects the name, not the extension', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: nooTheme(Brightness.light),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showRenameDialog(
              context,
              NextcloudItem(
                id: '1',
                name: 'Italy Trip.docx',
                path: '/Italy Trip.docx',
                type: NextcloudItemType.document,
                size: 1,
                lastModified: DateTime(2026),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    final controller = tester
        .widget<TextField>(find.byType(TextField))
        .controller!;
    expect(controller.text, 'Italy Trip.docx');
    expect(controller.selection.textInside(controller.text), 'Italy Trip');
    await finish(tester);
  });

  group('media viewer details card', () {
    late _Operations ops;
    late _Sync sync;

    Future<void> mount(
      WidgetTester tester, {
      bool offline = false,
      String name = 'report.docx',
    }) async {
      ops = _Operations();
      sync = _Sync();
      final session = _Session();
      final settings = SettingsController();
      addTearDown(settings.dispose);
      addTearDown(session.dispose);
      // devicePixelRatio 1 so the size is the logical one; setSurfaceSize
      // alone leaves MediaQuery at the test default (800x600, "tablet").
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SessionController>.value(value: session),
            Provider<ItemOperations>.value(value: ops),
            ChangeNotifierProvider<SettingsController>.value(value: settings),
            ChangeNotifierProvider<SyncStatusController>.value(value: sync),
          ],
          child: MaterialApp(
            theme: nooTheme(Brightness.light),
            home: FileViewerScreen(
              item: NextcloudItem(
                id: '1',
                name: name,
                path: '/Docs/$name',
                type: NextcloudItemType.document,
                size: 12,
                lastModified: DateTime(2026),
              ),
              localPathResolver: offline ? (_) async => null : null,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    // An action's row in the card (the details tabs below also show words
    // like "Favorite", so match the row, not the text).
    Finder actionRow(String label) =>
        find.widgetWithText(NooSettingsRow, label);

    Future<void> tapAction(WidgetTester tester, String label) async {
      // The card scrolls; the last rows sit below the fold.
      await tester.ensureVisible(actionRow(label));
      await tester.pumpAndSettle();
      await tester.tap(actionRow(label));
      await tester.pumpAndSettle();
    }

    Future<void> expandCard(WidgetTester tester) async {
      tester
          .state<MediaDetailsPanelState>(find.byType(MediaDetailsPanel))
          .expand();
      await tester.pumpAndSettle();
    }

    testWidgets('lists every action the three-dot menu has', (tester) async {
      await mount(tester);
      await expandCard(tester);
      for (final label in _menuLabels) {
        expect(actionRow(label), findsOneWidget, reason: label);
      }
      await finish(tester);
    });

    testWidgets('offline, only Share is offered', (tester) async {
      await mount(tester, offline: true);
      await expandCard(tester);
      expect(actionRow('Share'), findsOneWidget);
      for (final label in _menuLabels.where((l) => l != 'Share')) {
        expect(actionRow(label), findsNothing, reason: label);
      }
      await finish(tester);
    });

    testWidgets('Rename renames the file and updates the viewer', (
      tester,
    ) async {
      await mount(tester);
      await expandCard(tester);
      await tapAction(tester, 'Rename');

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(
        field.controller!.selection.textInside(field.controller!.text),
        'report',
      );
      await tester.enterText(find.byType(TextField), 'plan.docx');
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await tester.pumpAndSettle();

      expect(ops.renamed, [('/Docs/report.docx', 'plan.docx')]);
      expect(find.text('Renamed to plan.docx'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('a failed rename says so and keeps the name', (tester) async {
      await mount(tester);
      await expandCard(tester);
      await tapAction(tester, 'Rename');
      ops.renameSucceeds = false;
      await tester.enterText(find.byType(TextField), 'plan.docx');
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await tester.pumpAndSettle();

      expect(find.text('Failed to rename report.docx'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Sync to device turns device sync on, then offers to stop', (
      tester,
    ) async {
      await mount(tester);
      await expandCard(tester);
      await tapAction(tester, 'Sync to device');

      expect(sync.synced, {'/Docs/report.docx'});
      expect(find.text('Syncing report.docx to this device'), findsOneWidget);
      expect(actionRow('Stop syncing to device'), findsOneWidget);
      await finish(tester);
    });
  });
}
