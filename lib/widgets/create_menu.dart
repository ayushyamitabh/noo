import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/new_file_kind.dart';
import '../models/nextcloud_item.dart';
import '../providers/files_controller.dart';
import '../services/blank_files.dart';
import '../services/nextcloud_service.dart';
import '../theme/design_tokens.dart';
import '../services/share_intent_service.dart';
import '../views/file_viewer_screen.dart';
import '../views/share_upload_view.dart';
import 'noo/core/noo_button.dart';
import 'noo/lists/noo_grouped_list.dart';
import 'noo/lists/noo_info_note.dart';
import 'noo/lists/noo_settings_row.dart';
import 'noo/overlays/noo_dialog.dart';
import 'noo/overlays/noo_sheet.dart';
import 'noo/overlays/noo_text_field.dart';
import 'noo/overlays/noo_messenger.dart';

/// The Files tab's "+"/FAB action: upload a file, create a new file, or
/// create a folder in the current folder. Shared by `FilesView`'s own create button and
/// `MainShellView`'s FAB (the Noo Design System project's FAB component),
/// since both need to trigger the exact same flow.
void showCreateMenu(BuildContext context) {
  showNooSheet(
    context,
    children: [
      NooGroupedList(
        children: [
          NooSettingsRow(
            icon: LucideIcons.upload,
            label: const Text('Upload file'),
            onTap: () {
              Navigator.pop(context);
              _pickAndUploadFile(context);
            },
          ),
          NooSettingsRow(
            icon: LucideIcons.filePlus,
            label: const Text('New file'),
            onTap: () {
              Navigator.pop(context);
              _showNewFilePicker(context);
            },
          ),
          NooSettingsRow(
            icon: LucideIcons.folder,
            label: const Text('New folder'),
            onTap: () {
              Navigator.pop(context);
              _showCreateFolderDialog(context);
            },
          ),
        ],
      ),
    ],
  );
}

/// "New file", step one: "Custom file" for any name and extension, or pick a
/// preset type (the extension is fixed, the user only names it).
void _showNewFilePicker(BuildContext context) {
  NooSettingsRow kindRow(NewFileKind kind) => NooSettingsRow(
    icon: kind.icon,
    label: Text(kind.label),
    value: '.${kind.extension}',
    onTap: () {
      Navigator.pop(context);
      _showCreateFileDialog(context, kind: kind);
    },
  );

  // "Custom file" leads: with nine presets below it the sheet is taller than a
  // phone screen, and the one option that takes any name and extension
  // shouldn't be the one hidden below the fold.
  showNooSheet(
    context,
    children: [
      NooGroupedList(
        children: [
          NooSettingsRow(
            icon: LucideIcons.filePlus,
            label: const Text('Custom file'),
            subtitle: const Text('Any name and extension'),
            onTap: () {
              Navigator.pop(context);
              _showCreateFileDialog(context);
            },
          ),
        ],
      ),
      const SizedBox(height: 18),
      NooGroupedList(
        label: 'Microsoft Office',
        children: [for (final kind in NewFileKind.office) kindRow(kind)],
      ),
      const SizedBox(height: 18),
      NooGroupedList(
        label: 'Text',
        children: [for (final kind in NewFileKind.text) kindRow(kind)],
      ),
      const SizedBox(height: 18),
      NooGroupedList(
        label: 'OpenDocument',
        children: [for (final kind in NewFileKind.openDocument) kindRow(kind)],
      ),
    ],
  );
}

/// "New file", step two: name it. With a [kind] the extension is fixed and
/// shown after the field; without one (Custom) the user types the whole name,
/// any extension or none. Office/OpenDocument extensions start as a blank
/// document and everything else as an empty file - see [BlankFiles]. On
/// success the snackbar offers "Open", which does what tapping the file in
/// the list does: the in-app viewer for types it can show, its "Open with..."
/// screen (the external editor) for the rest.
void _showCreateFileDialog(BuildContext context, {NewFileKind? kind}) {
  final files = context.read<FilesController>();
  // Grabbed before any await, like every other post-await use of context.
  final messenger = NooMessenger.of(context);
  final navigator = Navigator.of(context);
  final controller = TextEditingController();
  final error = ValueNotifier<String?>(null);

  Future<void> submit(BuildContext ctx) async {
    final name = kind == null
        ? controller.text.trim()
        : kind.fileNameFor(controller.text);
    final problem = name == null
        ? BlankFiles.validateName('')
        : BlankFiles.validateName(name);
    if (problem != null || name == null) {
      error.value = problem;
      return;
    }
    Navigator.pop(ctx);

    final created = await files.createFile(name);
    switch (created.result) {
      case CreateFileResult.created:
        final item = created.item;
        messenger.showSnackBar(
          SnackBar(
            content: Text('Created $name'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 8),
            action: item == null
                ? null
                : SnackBarAction(
                    label: 'Open',
                    onPressed: () => _openCreatedFile(navigator, files, item),
                  ),
          ),
        );
      case CreateFileResult.exists:
        messenger.showSnackBar(
          SnackBar(
            content: Text('"$name" already exists here'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      case CreateFileResult.failed:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Failed to create file'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  showNooDialog<void>(
    context,
    title: kind == null ? 'New file' : 'New ${kind.label}',
    children: [
      NooTextField(
        controller: controller,
        placeholder: kind == null ? 'e.g. Notes.md or Budget.xlsx' : 'Name',
        trailing: kind == null
            ? null
            : Text(
                '.${kind.extension}',
                style: TextStyle(color: context.nooColors.fg2),
              ),
        autofocus: true,
        onSurface: false,
        onChanged: (_) => error.value = null,
        onSubmitted: (_) => submit(context),
      ),
      ValueListenableBuilder<String?>(
        valueListenable: error,
        builder: (context, message, _) => message == null
            ? (kind == null
                  ? const NooInfoNote(
                      message:
                          'Add any extension. Word, Excel, PowerPoint and '
                          'OpenDocument files start blank; other types start '
                          'empty.',
                    )
                  : const SizedBox.shrink())
            : Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: 10,
        children: [
          NooButton(
            variant: NooButtonVariant.secondary,
            onTap: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          NooButton(
            variant: NooButtonVariant.primary,
            onTap: () => submit(context),
            child: const Text('Create'),
          ),
        ],
      ),
    ],
  );
}

// Same call `FilesView._openFile` makes for a tapped file.
void _openCreatedFile(
  NavigatorState navigator,
  FilesController files,
  NextcloudItem item,
) {
  if (!navigator.mounted) return;
  navigator.push(FileViewerScreen.route(item: item, siblings: files.items));
}

void _showCreateFolderDialog(BuildContext context) {
  final files = context.read<FilesController>();
  final controller = TextEditingController();

  Future<void> submit(BuildContext ctx) async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(ctx);
    final success = await files.createFolder(name);
    if (ctx.mounted) {
      NooMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text(
            success ? 'Created folder $name' : 'Failed to create folder',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  showNooDialog<void>(
    context,
    title: 'New folder',
    children: [
      NooTextField(
        controller: controller,
        placeholder: 'e.g. Finance',
        autofocus: true,
        onSurface: false,
        onSubmitted: (_) => submit(context),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: 10,
        children: [
          NooButton(
            variant: NooButtonVariant.secondary,
            onTap: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          NooButton(
            variant: NooButtonVariant.primary,
            onTap: () => submit(context),
            child: const Text('Create'),
          ),
        ],
      ),
    ],
  );
}

// Mirrors `main.dart`'s `_handleSharedFiles` exactly, so picking a file via
// "+"/the FAB lands on the same destination-picker screen and background
// foreground-service upload as receiving one via Android's "Share to..."
// sheet does, rather than a separate in-app-only upload path.
Future<void> _pickAndUploadFile(BuildContext context) async {
  final picked = await FilePicker.pickFiles();
  if (picked.isEmpty) return;
  final files = picked
      .where((f) => f.path != null)
      .map(
        (f) => SharedFileRef(
          uri: Uri.file(f.path!).toString(),
          name: f.name,
          size: f.lengthSync(),
        ),
      )
      .toList();
  if (files.isEmpty || !context.mounted) return;

  Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ShareUploadView(files: files)));
}
