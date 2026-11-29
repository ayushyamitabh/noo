import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../../providers/files_controller.dart';
import '../../providers/photos_controller.dart';
import '../../providers/settings_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../noo/core/noo_segmented_control.dart';
import '../noo/core/noo_slider.dart';
import '../noo/core/noo_toggle.dart';
import '../noo/lists/noo_settings_row.dart';
import '../noo/nav/noo_top_bar.dart';
import '../noo/noo_layout.dart';
import '../noo/overlays/noo_dialog.dart';
import '../noo/overlays/noo_sheet.dart';
import '../glass_backdrop.dart' show GlassShader;
import '../seek_bar_painter.dart';
import 'settings_action_bar.dart';
import 'settings_bar_preview.dart';
import 'settings_nav_presets.dart';
import 'settings_dialogs.dart';
import 'settings_section.dart';
import '../noo/overlays/noo_messenger.dart';

String _seekBarStyleLabel(MediaProgressBarStyle style) {
  switch (style) {
    case MediaProgressBarStyle.classic:
      return 'Default';
    case MediaProgressBarStyle.wavy:
      return 'Wavy';
    case MediaProgressBarStyle.slim:
      return 'Slim';
    case MediaProgressBarStyle.squiggly:
      return 'Squiggly';
  }
}

/// Settings section 6: appearance. Only the theme mode (System/Light/Dark)
/// is in the design system's own recipe - the accent-color picker, dynamic
/// color, AMOLED and the video seek-bar style predate the design system, so
/// they're demoted into a separate "Advanced appearance" group beneath the
/// main card rather than folded into it. The accent picker itself picks a
/// [NooColors] variant (see [NooColors.fromSeed]/[NooColors.fromDynamicScheme]):
/// "Default" is the fixed Noo Blue palette, the named swatches retint just
/// the accent roles, and "Match wallpaper" (the `wallpaper`-icon swatch)
/// follows Material You dynamic color instead.
class SettingsAppearanceSection extends StatelessWidget {
  const SettingsAppearanceSection({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final tablet = NooLayout.isDesktop(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsSection(
          title: 'Appearance',
          children: [
            _ThemeRow(settings: settings),
            // Phones get the frosted-glass options under "Navigation &
            // bottom bar" with everything else about the bar; a tablet has no
            // bar, so they stay here.
            if (tablet) ..._frostedRows(settings, tablet: true),
          ],
        ),
        if (!tablet) ...[
          const SizedBox(height: NooSpace.xl),
          SettingsSection(
            title: 'Layout',
            notice:
                'A preset sets the bottom bar, menu and search together. '
                'Fine-tune each one under Navigation & bottom bar.',
            children: [
              const SettingsNavPresets(),
              NooSettingsRow(
                icon: LucideIcons.slidersHorizontal,
                label: const Text('Navigation & bottom bar'),
                subtitle: Text(_navigationSummary(settings)),
                trailing: Icon(
                  LucideIcons.chevronRight,
                  size: 18,
                  color: context.nooColors.fg3,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SettingsNavigationScreen(),
                  ),
                ),
              ),
            ],
          ),
        ],
        if (!tablet) const SizedBox(height: NooSpace.xl),
        if (!tablet)
          SettingsSection(
            title: 'Upload button',
            notice:
                'Auto shows the label on Files and Photos and shrinks to an icon on other tabs. Mini and Expanded stay the same on every tab.',
            children: [_FabStyleRow(settings: settings)],
          ),
        const SizedBox(height: NooSpace.xl),
        const SettingsActionBarSection(),
        const SizedBox(height: NooSpace.xl),
        SettingsSection(
          title: 'Advanced appearance',
          children: [
            NooSettingsRow(
              icon: LucideIcons.palette,
              label: const Text('Accent color'),
              subtitle: Text(
                settings.useDynamicColor &&
                        Theme.of(context).platform != TargetPlatform.iOS
                    ? 'Matching your wallpaper'
                    : settings.seedColor == AppTheme.defaultAccent
                    ? 'Default'
                    : 'Custom color',
              ),
              trailing: _AccentSwatchDot(
                color:
                    settings.useDynamicColor &&
                        Theme.of(context).platform != TargetPlatform.iOS
                    ? null
                    : settings.seedColor,
              ),
              onTap: () => _openAccentPicker(context, settings),
            ),
            NooSettingsRow(
              icon: LucideIcons.sparkles,
              label: const Text('AMOLED black'),
              subtitle: const Text('Use pure black backgrounds in dark mode'),
              trailing: NooToggle(
                checked: settings.amoledDark,
                onChanged: settings.setAmoledDark,
              ),
            ),
            if (Theme.of(context).platform != TargetPlatform.iOS)
              NooSettingsRow(
                icon: LucideIcons.waves,
                label: const Text('Seek bar style'),
                subtitle: const Text(
                  'The progress bar style used when playing videos',
                ),
                value: _seekBarStyleLabel(settings.mediaProgressBarStyle),
                onTap: () => _openSeekBarPicker(context, settings),
              ),
          ],
        ),
        const SizedBox(height: NooSpace.xl),
        SettingsSection(
          title: 'Reset',
          children: [
            NooSettingsRow(
              icon: LucideIcons.rotateCcw,
              danger: true,
              label: const Text('Reset UI defaults'),
              subtitle: const Text(
                'Appearance, tabs, action bar, swipe actions and list '
                'filters. Accounts, locks and sync are not affected',
              ),
              onTap: () => _resetUiDefaults(context),
            ),
          ],
        ),
      ],
    );
  }
}

/// One line describing the current bar/menu/search setup, shown under
/// "Navigation & bottom bar" so the row says what's inside it.
String _navigationSummary(SettingsController settings) {
  final bar = switch ((
    settings.bottomBarStyle,
    settings.bottomBarIconOnly,
    settings.bottomBarIconOnlyFullWidth,
  )) {
    (NooBottomBarStyle.attached, _, _) => 'Attached bar',
    (_, true, false) => 'Compact bar',
    (_, true, true) => 'Icon-only bar',
    _ => 'Floating bar',
  };
  final frosted = settings.bottomBarFrosted
      ? (settings.glassStyle == GlassStyle.glass
            ? ' · true glass'
            : ' · frosted')
      : '';
  final menu = settings.navMenuStyle == NooNavMenuStyle.drawer
      ? 'side menu'
      : (settings.avatarPosition == AvatarPosition.bottom
            ? 'avatar at bottom'
            : 'avatar at top');
  final search = settings.searchInBottomBar ? 'search in bar' : 'search up top';
  return '$bar$frosted · $menu · $search';
}

/// The frosted-glass toggle and its style/strength rows.
List<Widget> _frostedRows(SettingsController settings, {required bool tablet}) {
  return [
    NooSettingsRow(
      icon: LucideIcons.glassWater,
      label: const Text('Frosted glass'),
      subtitle: Text(
        tablet
            ? 'Blurred media viewer panels'
            : 'Blurred bottom navigation, avatar menus and media viewer panels',
      ),
      trailing: NooToggle(
        checked: settings.bottomBarFrosted,
        onChanged: settings.setBottomBarFrosted,
      ),
    ),
    if (settings.bottomBarFrosted) _GlassStyleRow(settings: settings),
    if (settings.bottomBarFrosted && settings.glassStyle == GlassStyle.blur)
      _FrostedGlassRow(settings: settings),
    if (settings.bottomBarFrosted && settings.glassStyle == GlassStyle.glass)
      _TrueGlassRow(settings: settings),
  ];
}

/// "Navigation & bottom bar": every individual bar/menu/search option - the
/// things the Layout presets set in bulk - on a page of their own, under a
/// live preview of the bar. Phones only (a tablet has a sidebar, not a bar).
class SettingsNavigationScreen extends StatelessWidget {
  const SettingsNavigationScreen({super.key});

  static const title = 'Navigation & bottom bar';

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    final settings = context.watch<SettingsController>();
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: NooTopBar(
        style: NooLayout.navStyle(context),
        title: title,
        leading: const NooTopBarBack(),
      ),
      body: SafeArea(
        top: false,
        child: SettingsCategoryHeading(
          title: title,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              NooSpace.sm,
              NooSpace.sm,
              NooSpace.sm,
              NooSpace.xxl,
            ),
            physics: const BouncingScrollPhysics(),
            children: [
              SettingsSection(
                title: 'Bottom bar',
                children: [
                  const SettingsBottomBarPreview(),
                  _BottomBarStyleRow(settings: settings),
                  NooSettingsRow(
                    icon: LucideIcons.layoutGrid,
                    label: const Text('Icon-only bottom bar'),
                    subtitle: const Text(
                      'Hide tab labels and shrink the bar to fit its icons',
                    ),
                    trailing: NooToggle(
                      checked: settings.bottomBarIconOnly,
                      onChanged: settings.setBottomBarIconOnly,
                    ),
                  ),
                  if (!settings.bottomBarIconOnly &&
                      settings.bottomBarStyle == NooBottomBarStyle.floating)
                    NooSettingsRow(
                      icon: LucideIcons.panelBottomOpen,
                      label: const Text('Label beside active icon'),
                      subtitle: const Text(
                        'Shows the active tab\'s label to the right of its '
                        'icon instead of below it',
                      ),
                      trailing: NooToggle(
                        checked: settings.bottomBarInlineLabel,
                        onChanged: settings.setBottomBarInlineLabel,
                      ),
                    ),
                  if (settings.bottomBarIconOnly)
                    NooSettingsRow(
                      icon: LucideIcons.arrowLeftRight,
                      label: const Text('Full-width icon-only bar'),
                      subtitle: const Text(
                        'Stretch the bar across the screen instead of fitting '
                        'its icons',
                      ),
                      trailing: NooToggle(
                        checked: settings.bottomBarIconOnlyFullWidth,
                        onChanged: settings.setBottomBarIconOnlyFullWidth,
                      ),
                    ),
                  NooSettingsRow(
                    icon: LucideIcons.search,
                    label: const Text('Search in bottom bar'),
                    subtitle: const Text(
                      'Adds Search to the bottom bar and removes it from the '
                      'top bar - leaves room for one fewer regular tab',
                    ),
                    trailing: NooToggle(
                      checked: settings.searchInBottomBar,
                      onChanged: settings.setSearchInBottomBar,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NooSpace.xl),
              SettingsSection(
                title: 'Frosting',
                children: _frostedRows(settings, tablet: false),
              ),
              const SizedBox(height: NooSpace.xl),
              SettingsSection(
                title: 'Navigation menu',
                children: [
                  _NavMenuStyleRow(settings: settings),
                  if (settings.navMenuStyle == NooNavMenuStyle.avatarMenu)
                    NooSettingsRow(
                      icon: LucideIcons.userRound,
                      label: const Text('Avatar position'),
                      trailing: NooSegmentedControl<AvatarPosition>(
                        onSurface: true,
                        value: settings.avatarPosition,
                        onChanged: settings.setAvatarPosition,
                        options: const [
                          NooSegmentOption(
                            value: AvatarPosition.top,
                            label: 'Top',
                          ),
                          NooSegmentOption(
                            value: AvatarPosition.bottom,
                            label: 'Bottom',
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Confirms, then puts every UI preference back to its default: the global
/// ones on [SettingsController] plus the active account's list prefs on
/// `FilesController`/`PhotosController`.
Future<void> _resetUiDefaults(BuildContext context) async {
  final settings = context.read<SettingsController>();
  final files = context.read<FilesController>();
  final photos = context.read<PhotosController>();
  final messenger = NooMessenger.of(context);
  final confirmed = await confirmSettingsAction(
    context,
    title: 'Reset UI defaults',
    message:
        'This puts the theme, tabs, action bar, swipe actions, filters, sort '
        'and view choices back to their defaults. Your accounts, locks and '
        'sync settings stay as they are.',
    confirmLabel: 'Reset',
    danger: true,
  );
  if (!confirmed) return;
  await settings.resetToDefaults();
  await files.resetDisplayPrefs();
  await photos.resetDisplayPrefs();
  messenger.showSnackBar(
    const SnackBar(
      content: Text('UI settings reset to defaults'),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// The "Theme" row: label on its own line, then the System/Light/Dark
/// segmented control full-width on the line below - not the usual
/// label-plus-trailing-control `NooSettingsRow` layout, since three
/// icon+label segments crammed into a trailing slot next to the row's own
/// label left every segment too cramped to read comfortably. Matches the
/// same "label, then a full-width segmented control below it" shape
/// `_showSortSheet` (Ascending/Descending) and Photos' own filter sheet
/// (All/Photos/Videos) already use.
class _ThemeRow extends StatelessWidget {
  final SettingsController settings;

  const _ThemeRow({required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NooSpace.md,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.sunMoon, size: 20, color: colors.fg2),
                const SizedBox(width: 14),
                Text('Theme', style: NooText.bodyL.copyWith(color: colors.fg1)),
              ],
            ),
            const SizedBox(height: 12),
            NooSegmentedControl<ThemeMode>(
              fill: true,
              onSurface: true,
              value: settings.themeMode,
              onChanged: settings.setThemeMode,
              options: const [
                NooSegmentOption(
                  value: ThemeMode.system,
                  icon: LucideIcons.monitor,
                  label: 'System',
                ),
                NooSegmentOption(
                  value: ThemeMode.light,
                  icon: LucideIcons.sun,
                  label: 'Light',
                ),
                NooSegmentOption(
                  value: ThemeMode.dark,
                  icon: LucideIcons.moon,
                  label: 'Dark',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The "Bottom bar" row: same "label, then a full-width segmented control
/// below it" shape as [_ThemeRow] right above it. Attached is the original
/// edge-to-edge bar; floating insets it from both side/bottom edges with
/// rounded corners - see [NooBottomBarStyle]'s own doc comment for the
/// full visual rationale.
class _BottomBarStyleRow extends StatelessWidget {
  final SettingsController settings;

  const _BottomBarStyleRow({required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NooSpace.md,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.panelBottom, size: 20, color: colors.fg2),
                const SizedBox(width: 14),
                Text(
                  'Bottom bar',
                  style: NooText.bodyL.copyWith(color: colors.fg1),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NooSegmentedControl<NooBottomBarStyle>(
              fill: true,
              onSurface: true,
              value: settings.bottomBarStyleSetting,
              onChanged: settings.setBottomBarStyle,
              options: const [
                NooSegmentOption(
                  value: NooBottomBarStyle.attached,
                  icon: LucideIcons.panelBottom,
                  label: 'Attached',
                ),
                NooSegmentOption(
                  value: NooBottomBarStyle.floating,
                  icon: LucideIcons.panelBottomOpen,
                  label: 'Floating',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// How strong the frosted-glass bottom bar looks: three presets for a quick
/// pick, and the blur / opacity sliders they set, for anything in between.
/// Only shown while frosted glass is on.
/// Blur + opacity (Gaussian blur under a translucent fill) vs. true glass
/// (GPU shader with a refractive edge). True glass quietly falls back to blur
/// where the engine can't run shader backdrop filters, so the row says so.
class _GlassStyleRow extends StatelessWidget {
  final SettingsController settings;

  const _GlassStyleRow({required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NooSpace.md,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.gem, size: 20, color: colors.fg2),
                const SizedBox(width: 14),
                Text(
                  'Glass style',
                  style: NooText.bodyL.copyWith(color: colors.fg1),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NooSegmentedControl<GlassStyle>(
              fill: true,
              onSurface: true,
              value: settings.glassStyle,
              onChanged: settings.setGlassStyle,
              options: [
                for (final style in GlassStyle.values)
                  NooSegmentOption(value: style, label: style.label),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              settings.glassStyle == GlassStyle.glass
                  ? (GlassShader.available
                        ? 'Rendered on the GPU with a refractive edge, '
                              'light dispersion and a specular rim'
                        : 'Not supported by this device\'s renderer - '
                              'using blur + opacity instead')
                  : 'A blurred backdrop under a translucent fill',
              style: NooText.meta.copyWith(color: colors.fg3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tuning for [GlassStyle.glass]: Blur (how soft the backdrop is), Tint (how
/// opaque the surface colour layered over it is) and Refraction (how far the
/// edges bend the background).
class _TrueGlassRow extends StatelessWidget {
  final SettingsController settings;

  const _TrueGlassRow({required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NooSpace.md,
          vertical: 12,
        ),
        child: Column(
          children: [
            _SliderLine(
              label: 'Blur',
              readout: '${settings.glassBlur.round()}',
              slider: NooSlider(
                value: settings.glassBlur,
                min: minGlassBlur,
                max: maxGlassBlur,
                semanticLabel: 'Glass blur',
                onChanged: settings.setGlassBlur,
              ),
            ),
            _SliderLine(
              label: 'Tint',
              readout: '${(settings.glassTint * 100).round()}%',
              slider: NooSlider(
                value: settings.glassTint,
                min: minGlassTint,
                max: maxGlassTint,
                semanticLabel: 'Glass tint',
                onChanged: settings.setGlassTint,
              ),
            ),
            _SliderLine(
              label: 'Refraction',
              readout: '${settings.glassRefraction.round()}',
              slider: NooSlider(
                value: settings.glassRefraction,
                min: minGlassRefraction,
                max: maxGlassRefraction,
                semanticLabel: 'Glass refraction',
                onChanged: settings.setGlassRefraction,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FrostedGlassRow extends StatelessWidget {
  final SettingsController settings;

  const _FrostedGlassRow({required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NooSpace.md,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.sparkles, size: 20, color: colors.fg2),
                const SizedBox(width: 14),
                Text(
                  'Frost strength',
                  style: NooText.bodyL.copyWith(color: colors.fg1),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NooSegmentedControl<FrostedGlassPreset?>(
              fill: true,
              onSurface: true,
              // No segment selected once the sliders no longer match a preset.
              value: settings.frostedPreset,
              onChanged: (preset) {
                if (preset != null) settings.setFrostedPreset(preset);
              },
              options: [
                for (final preset in FrostedGlassPreset.values)
                  NooSegmentOption<FrostedGlassPreset?>(
                    value: preset,
                    label: preset.label,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _SliderLine(
              label: 'Blur',
              readout: settings.bottomBarFrostedBlur.round().toString(),
              slider: NooSlider(
                value: settings.bottomBarFrostedBlur,
                min: minFrostedBlur,
                max: maxFrostedBlur,
                semanticLabel: 'Blur',
                onChanged: settings.setFrostedBlur,
              ),
            ),
            _SliderLine(
              label: 'Opacity',
              readout: '${(settings.bottomBarFrostedOpacity * 100).round()}%',
              slider: NooSlider(
                value: settings.bottomBarFrostedOpacity,
                min: minFrostedOpacity,
                max: maxFrostedOpacity,
                semanticLabel: 'Opacity',
                onChanged: settings.setFrostedOpacity,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderLine extends StatelessWidget {
  final String label;
  final String readout;
  final Widget slider;

  const _SliderLine({
    required this.label,
    required this.readout,
    required this.slider,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Row(
      children: [
        SizedBox(
          width: 84,
          child: Text(label, style: NooText.body.copyWith(color: colors.fg2)),
        ),
        Expanded(child: slider),
        SizedBox(
          width: 44,
          child: Text(
            readout,
            textAlign: TextAlign.end,
            style: NooText.body.copyWith(color: colors.fg3),
          ),
        ),
      ],
    );
  }
}

/// "Navigation menu" (Settings → Appearance): which widget opens hidden
/// tabs + Settings - the original `menu` icon that opens a left `Drawer`,
/// or the avatar button instead (opens `showAvatarMenu`, a dropdown
/// anchored under it) - see [NooNavMenuStyle]'s own doc comment for the
/// full reachability rationale (dropping the hamburger removes one of the
/// two top-corner targets the shell asks a thumb to reach, rather than
/// adding a third kind of chrome like a side rail would).
class _NavMenuStyleRow extends StatelessWidget {
  final SettingsController settings;

  const _NavMenuStyleRow({required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NooSpace.md,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.panelLeft, size: 20, color: colors.fg2),
                const SizedBox(width: 14),
                Text(
                  'Navigation menu',
                  style: NooText.bodyL.copyWith(color: colors.fg1),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NooSegmentedControl<NooNavMenuStyle>(
              fill: true,
              onSurface: true,
              value: settings.navMenuStyle,
              onChanged: settings.setNavMenuStyle,
              options: const [
                NooSegmentOption(
                  value: NooNavMenuStyle.drawer,
                  icon: LucideIcons.menu,
                  label: 'Hamburger',
                ),
                NooSegmentOption(
                  value: NooNavMenuStyle.avatarMenu,
                  icon: LucideIcons.userRound,
                  label: 'Avatar',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FabStyleRow extends StatelessWidget {
  final SettingsController settings;

  const _FabStyleRow({required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NooSpace.md,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.circlePlus, size: 20, color: colors.fg2),
                const SizedBox(width: 14),
                Text(
                  'Upload button size',
                  style: NooText.bodyL.copyWith(color: colors.fg1),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NooSegmentedControl<FabStyle>(
              fill: true,
              onSurface: true,
              value: settings.fabStyle,
              onChanged: settings.setFabStyle,
              options: const [
                NooSegmentOption(
                  value: FabStyle.auto,
                  icon: LucideIcons.wandSparkles,
                  label: 'Auto',
                ),
                NooSegmentOption(
                  value: FabStyle.mini,
                  icon: LucideIcons.minimize2,
                  label: 'Mini',
                ),
                NooSegmentOption(
                  value: FabStyle.expanded,
                  icon: LucideIcons.maximize2,
                  label: 'Expanded',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The current accent-color choice, shown as a small filled circle in the
/// "Accent color" row - a wallpaper icon when following the OS's dynamic
/// color instead of a fixed swatch.
class _AccentSwatchDot extends StatelessWidget {
  final Color? color;
  const _AccentSwatchDot({this.color});

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color ?? colors.surface3,
        shape: BoxShape.circle,
      ),
      child: color == null
          ? Icon(LucideIcons.wallpaper, size: 12, color: colors.fg2)
          : null,
    );
  }
}

void _openAccentPicker(BuildContext context, SettingsController settings) {
  final useDynamicColor =
      settings.useDynamicColor &&
      Theme.of(context).platform != TargetPlatform.iOS;
  Widget grid(NooColors colors) => Wrap(
    spacing: 14,
    runSpacing: 14,
    children: [
      if (Theme.of(context).platform != TargetPlatform.iOS)
        _AccentSwatch(
          isSelected: settings.useDynamicColor,
          onTap: () {
            settings.setUseDynamicColor(true);
            Navigator.pop(context);
          },
          background: colors.surface3,
          child: Icon(LucideIcons.wallpaper, color: colors.fg2, size: 20),
        ),
      for (final color in AppTheme.seedColors)
        _AccentSwatch(
          isSelected: !useDynamicColor && settings.seedColor == color,
          onTap: () {
            settings.setSeedColor(color);
            Navigator.pop(context);
          },
          background: color,
        ),
    ],
  );

  final colors = context.nooColors;
  if (NooLayout.isDesktop(context)) {
    showNooDialog(context, title: 'Accent color', children: [grid(colors)]);
  } else {
    showNooSheet(context, children: [grid(colors)]);
  }
}

class _AccentSwatch extends StatelessWidget {
  final bool isSelected;
  final VoidCallback onTap;
  final Color background;
  final Widget? child;

  const _AccentSwatch({
    required this.isSelected,
    required this.onTap,
    required this.background,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          shape: BoxShape.circle,
          border: isSelected ? Border.all(color: colors.fg1, width: 3) : null,
        ),
        child: isSelected && child == null
            ? const Icon(LucideIcons.check, color: Colors.white, size: 20)
            : child,
      ),
    );
  }
}

void _openSeekBarPicker(BuildContext context, SettingsController settings) {
  Widget grid() => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 12,
    crossAxisSpacing: 12,
    childAspectRatio: 1.35,
    children: [
      for (final style in MediaProgressBarStyle.values)
        _SeekBarStyleOption(
          style: style,
          isSelected: style == settings.mediaProgressBarStyle,
          onTap: () {
            settings.setMediaProgressBarStyle(style);
            Navigator.pop(context);
          },
        ),
    ],
  );

  if (NooLayout.isDesktop(context)) {
    showNooDialog(context, title: 'Seek bar style', children: [grid()]);
  } else {
    showNooSheet(context, children: [grid()]);
  }
}

class _SeekBarStyleOption extends StatelessWidget {
  final MediaProgressBarStyle style;
  final bool isSelected;
  final VoidCallback onTap;

  const _SeekBarStyleOption({
    required this.style,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.nooColors;
    return Material(
      color: isSelected ? colors.accentSoft : colors.surface2,
      borderRadius: BorderRadius.circular(NooRadii.input),
      child: InkWell(
        borderRadius: BorderRadius.circular(NooRadii.input),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: Center(
                  child: SizedBox(
                    width: 100,
                    height: 28,
                    child: SeekBarPreview(
                      style: style,
                      playedColor: isSelected ? colors.accentText : colors.fg2,
                      trackColor: colors.surface3,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _seekBarStyleLabel(style),
                style: NooText.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? colors.accentText : colors.fg1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
