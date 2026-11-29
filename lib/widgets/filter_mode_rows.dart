import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../providers/files_controller.dart';
import '../theme/design_tokens.dart';
import 'noo/core/noo_segmented_control.dart';

/// "Hidden files" row of the Files/Photos filter sheets: hide them (the
/// default), show only them, or show them alongside everything else. Same
/// icon-always/label-when-selected pill as the type filter above it in
/// both sheets.
class HiddenFilesFilterRow extends StatelessWidget {
  final HiddenFilesFilter value;
  final ValueChanged<HiddenFilesFilter> onChanged;

  const HiddenFilesFilterRow({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return _FilterModeRow<HiddenFilesFilter>(
      icon: LucideIcons.eye,
      title: 'Hidden files',
      value: value,
      onChanged: onChanged,
      options: const [
        NooSegmentOption(
          value: HiddenFilesFilter.hide,
          icon: LucideIcons.eyeOff,
          label: 'Hide',
        ),
        NooSegmentOption(
          value: HiddenFilesFilter.only,
          icon: LucideIcons.eye,
          label: 'Only hidden',
        ),
        NooSegmentOption(
          value: HiddenFilesFilter.include,
          icon: LucideIcons.layers,
          label: 'All',
        ),
      ],
    );
  }
}

/// "External storage" row of the Files/Photos filter sheets: both (the
/// default, listed first), cloud only, or only external storage. Files shows
/// the external items in a collapsible section for [StorageScope.all].
class StorageScopeRow extends StatelessWidget {
  final StorageScope value;
  final ValueChanged<StorageScope> onChanged;

  const StorageScopeRow({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return _FilterModeRow<StorageScope>(
      icon: LucideIcons.hardDrive,
      title: 'External storage',
      value: value,
      onChanged: onChanged,
      options: const [
        NooSegmentOption(
          value: StorageScope.all,
          icon: LucideIcons.layers,
          label: 'All',
        ),
        NooSegmentOption(
          value: StorageScope.cloud,
          icon: LucideIcons.cloud,
          label: 'Cloud only',
        ),
        NooSegmentOption(
          value: StorageScope.external,
          icon: LucideIcons.hardDrive,
          label: 'Only external',
        ),
      ],
    );
  }
}

/// "Ownership" row of the Files/Photos filter sheets: everything (the
/// default), only your own items, or only what other people shared with you.
/// Files lists shared items in their own collapsible section for
/// [OwnershipFilter.all].
class OwnershipFilterRow extends StatelessWidget {
  final OwnershipFilter value;
  final ValueChanged<OwnershipFilter> onChanged;

  const OwnershipFilterRow({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return _FilterModeRow<OwnershipFilter>(
      icon: LucideIcons.users,
      title: 'Shared items',
      value: value,
      onChanged: onChanged,
      options: const [
        NooSegmentOption(
          value: OwnershipFilter.all,
          icon: LucideIcons.layers,
          label: 'All',
        ),
        NooSegmentOption(
          value: OwnershipFilter.mine,
          icon: LucideIcons.user,
          label: 'Mine',
        ),
        NooSegmentOption(
          value: OwnershipFilter.shared,
          icon: LucideIcons.users,
          label: 'Shared',
        ),
      ],
    );
  }
}

/// An icon + title line above [child] - the shape every row of the Files/
/// Photos filter sheets shares, including their type (All/Files/Folders)
/// control, which lives in its own file.
class FilterSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;

  const FilterSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: colors.fg2),
            const SizedBox(width: 10),
            Text(title, style: NooText.bodyL.copyWith(color: colors.fg1)),
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

class _FilterModeRow<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final T value;
  final ValueChanged<T> onChanged;
  final List<NooSegmentOption<T>> options;

  const _FilterModeRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    required this.options,
  });

  @override
  Widget build(BuildContext context) {
    return FilterSection(
      icon: icon,
      title: title,
      child: NooSegmentedControl<T>(
        fill: true,
        onSurface: true,
        labelOnlySelected: true,
        value: value,
        onChanged: onChanged,
        options: options,
      ),
    );
  }
}
