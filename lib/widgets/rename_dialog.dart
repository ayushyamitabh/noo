import 'package:material_ui/material_ui.dart';
import '../models/nextcloud_item.dart';
import 'noo/noo_layout.dart';

/// Where the part of [name] that's edited by default ends: the whole name for
/// a folder or a name without an extension, otherwise just before the last
/// dot, so "Budget.xlsx" starts with "Budget" selected and typing replaces
/// only that. A leading dot (".env") isn't an extension separator, and the
/// last dot is the one used ("archive.tar.gz" keeps ".gz" - the part after
/// the final dot is what an OS calls the extension).
int renameSelectionEnd(String name, {required bool isFolder}) {
  if (isFolder) return name.length;
  final dot = name.lastIndexOf('.');
  return dot > 0 ? dot : name.length;
}

/// The rename dialog shared by the Files tab and the media viewer. Opens with
/// only the file's *name* selected, leaving its extension alone unless the
/// user deliberately moves the cursor into it. Resolves to the trimmed new
/// name, or null if cancelled (an unchanged or empty name is the caller's to
/// ignore).
Future<String?> showRenameDialog(BuildContext context, NextcloudItem item) {
  final controller = TextEditingController(text: item.name)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: renameSelectionEnd(item.name, isFolder: item.isFolder),
    );
  // Not disposed: `showDialog`'s Future resolves as soon as the pop is
  // initiated, while the dialog (and this controller's TextField) is still
  // mounted and mid-exit-transition - disposing immediately crashes with a
  // "still has listeners" assertion. It's a plain, short-lived controller
  // with no ticker/stream to leak, so letting it get garbage-collected once
  // the transition finishes is the safe call.
  return showDialog<String>(
    context: context,
    anchorPoint: NooLayout.popupAnchor(context),
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      );
    },
  );
}
