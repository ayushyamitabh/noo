import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_tab.dart';
import '../models/selection_action.dart';
import '../theme/app_theme.dart';
import '../widgets/noo/nav/noo_nav_style.dart';

/// What swiping a Files list-view item left/right does, user-configurable
/// in Settings.
enum SwipeAction {
  none(null),
  favorite(SelectionActionKind.favorite),
  delete(SelectionActionKind.delete),
  share(SelectionActionKind.share),
  download(SelectionActionKind.download),
  copy(SelectionActionKind.copy),
  move(SelectionActionKind.move),
  rename(SelectionActionKind.rename),
  sync(SelectionActionKind.sync),
  details(SelectionActionKind.details);

  const SwipeAction(this.selectionKind);

  final SelectionActionKind? selectionKind;

  String get label => selectionKind?.label ?? 'None';
}

/// How the mobile Upload button is sized: [auto] expands on Files/Photos and
/// shrinks to an icon elsewhere, [mini] is always icon-only, [expanded]
/// always shows the label.
enum FabStyle { auto, mini, expanded }

/// Where bulk selection actions float within the content pane.
enum SelectionBarPosition { top, bottom }

enum AvatarPosition { top, bottom }

/// Thumb/track presets for the video player's seek bar, matching the four
/// combinations offered by other Material You media players: a Material 3
/// slider-style thumb ([classic]), an animated travelling wave with a round
/// thumb ([wavy]), a thin flat bar with no distinct thumb ([slim]), and an
/// animated wave with a tick-mark thumb ([squiggly]).
enum MediaProgressBarStyle { classic, wavy, slim, squiggly }

/// The frosted-glass bottom bar's blur sigma and surface opacity, in three
/// ready-made strengths (Settings, Appearance). Moving either slider off all
/// three leaves no preset selected (a custom mix).
enum FrostedGlassPreset {
  less(blur: 10, opacity: 0.88, label: 'Less'),
  standard(blur: 20, opacity: 0.72, label: 'Default'),
  more(blur: 32, opacity: 0.55, label: 'More');

  final double blur;
  final double opacity;
  final String label;

  const FrostedGlassPreset({
    required this.blur,
    required this.opacity,
    required this.label,
  });
}

/// How "Frosted glass" surfaces are rendered: a Gaussian blur under a
/// translucent fill, or the GPU glass shader (`shaders/glass.frag`) with a
/// refractive edge. True glass falls back to blur where the engine can't run
/// shader backdrop filters (see `GlassShader`).
enum GlassStyle {
  blur('Blur + opacity'),
  glass('True glass');

  final String label;
  const GlassStyle(this.label);
}

/// True-glass tuning ranges (Settings -> Appearance, shown for
/// [GlassStyle.glass]): backdrop blur radius in px, the surface tint's
/// opacity, and how far the glass bends the background at its edges in px.
const double minGlassBlur = 0;
const double maxGlassBlur = 40;
const double defaultGlassBlur = 24;
const double minGlassTint = 0;
const double maxGlassTint = 0.8;
const double defaultGlassTint = 0.34;
const double minGlassRefraction = 0;
const double maxGlassRefraction = 30;
const double defaultGlassRefraction = 18;

const double minFrostedBlur = 0;
const double maxFrostedBlur = 40;
const double minFrostedOpacity = 0.3;
const double maxFrostedOpacity = 1.0;

/// Global (not per-account) UI settings: theme, bottom-nav appearance, tab
/// configuration, swipe actions. Independent of login state - these mean
/// the same thing whether any account is signed in or not, unlike
/// [FilesController]'s/etc. per-account display prefs. Split out of the
/// former single `ServerProvider` god object.
class SettingsController extends ChangeNotifier {
  static const _prefThemeMode = 'ui_theme_mode';
  static const _prefUseDynamicColor = 'ui_use_dynamic_color';
  static const _prefSeedColor = 'ui_seed_color';
  static const _prefTabOrder = 'ui_tab_order';
  static const _prefSelectionBarPosition = 'ui_selection_bar_position';
  static const _prefKeepFiltersSelecting = 'ui_keep_filters_selecting';
  static const _prefSelectionActionOrder = 'ui_selection_action_order';
  static const _prefHiddenTabs = 'ui_hidden_tabs';
  static const _prefDefaultTab = 'ui_default_tab';
  static const _prefSwipeLeftAction = 'ui_swipe_left_action';
  static const _prefSwipeRightAction = 'ui_swipe_right_action';
  static const _prefFabStyle = 'ui_fab_style';
  static const _prefBottomBarStyle = 'ui_bottom_bar_style';
  static const _prefBottomBarIconOnly = 'ui_bottom_bar_icon_only';
  static const _prefBottomBarInlineLabel = 'ui_bottom_bar_inline_label';
  static const _prefIconOnlyFullWidth = 'ui_bottom_bar_icon_only_full_width';
  static const _prefBottomBarFrosted = 'ui_bottom_bar_frosted';
  static const _prefGlassStyle = 'ui_glass_style';
  static const _prefGlassBlur = 'ui_glass_blur';
  static const _prefGlassTint = 'ui_glass_tint';
  static const _prefGlassRefraction = 'ui_glass_refraction';
  static const _prefFrostedBlur = 'ui_bottom_bar_frosted_blur';
  static const _prefFrostedOpacity = 'ui_bottom_bar_frosted_opacity';
  static const _prefAvatarPosition = 'ui_avatar_position';
  static const _prefNavMenuStyle = 'ui_nav_menu_style';
  static const _prefSearchInBottomBar = 'ui_search_in_bottom_bar';
  static const _prefAmoledDark = 'ui_amoled_dark';
  static const _prefMediaProgressBarStyle = 'ui_media_progress_bar_style';
  static const _prefTapTabToScrollTop = 'ui_tap_tab_to_scroll_top';

  final Future<SharedPreferences> _prefsFuture =
      SharedPreferences.getInstance();

  Color _seedColor = AppTheme.defaultAccent;
  ThemeMode _themeMode = ThemeMode.system;
  NooBottomBarStyle _bottomBarStyle = NooBottomBarStyle.attached;
  bool _bottomBarIconOnly = false;
  bool _bottomBarInlineLabel = false;
  bool _iconOnlyFullWidth = false;
  NooNavMenuStyle _navMenuStyle = NooNavMenuStyle.drawer;
  AvatarPosition _avatarPosition = AvatarPosition.top;
  bool _bottomBarFrosted = false;
  GlassStyle _glassStyle = GlassStyle.blur;
  double _glassBlur = defaultGlassBlur;
  double _glassTint = defaultGlassTint;
  double _glassRefraction = defaultGlassRefraction;
  double _frostedBlur = FrostedGlassPreset.standard.blur;
  double _frostedOpacity = FrostedGlassPreset.standard.opacity;
  bool _searchInBottomBar = false;
  bool _useDynamicColor = true;
  bool _amoledDark = false;
  MediaProgressBarStyle _mediaProgressBarStyle = MediaProgressBarStyle.wavy;

  bool _tapTabToScrollTop = true;
  SelectionBarPosition _selectionBarPosition = SelectionBarPosition.top;
  bool _keepFiltersWhileSelecting = true;

  List<AppTab> _tabOrder = AppTab.values.toList();
  Set<AppTab> _hiddenTabs = {};
  AppTab _defaultTab = AppTab.files;

  List<SelectionActionKind> _selectionActionOrder = SelectionActionKind.values
      .toList();

  SwipeAction _swipeLeftAction = SwipeAction.delete;
  SwipeAction _swipeRightAction = SwipeAction.favorite;
  FabStyle _fabStyle = FabStyle.auto;

  // A one-shot request for the shell to switch its active bottom-nav tab
  // (e.g. a search result landing on Files) - consumed and cleared by
  // MainShellView the next time it builds, not a persisted preference.
  AppTab? _requestedTab;
  AppTab? get requestedTab => _requestedTab;

  /// Asks the shell to switch its active bottom-nav tab to [tab] - e.g. so
  /// tapping a search result lands the user on the Files tab even if they
  /// opened search from somewhere else.
  void requestTab(AppTab tab) {
    _requestedTab = tab;
    notifyListeners();
  }

  /// Called by the shell once it's consumed [requestedTab].
  void consumeRequestedTab() {
    _requestedTab = null;
  }

  SettingsController() {
    _load();
  }

  Color get seedColor => _seedColor;
  ThemeMode get themeMode => _themeMode;

  /// The bar style actually drawn: the compact icon-only bar is a floating
  /// pill whichever style is chosen (an edge-to-edge bar can't shrink to its
  /// content). Settings' own picker uses [bottomBarStyleSetting].
  NooBottomBarStyle get bottomBarStyle =>
      bottomBarCompact ? NooBottomBarStyle.floating : _bottomBarStyle;

  /// The user's stored Attached/Floating choice, whether or not icon-only
  /// currently overrides it.
  NooBottomBarStyle get bottomBarStyleSetting => _bottomBarStyle;
  bool get bottomBarIconOnly => _bottomBarIconOnly;

  /// Floating bar only: the active tab's label sits to the right of its
  /// icon (inside a wider pill) instead of below it - see `NooBottomBar`'s
  /// `inlineLabel`. No effect while attached or icon-only.
  bool get bottomBarInlineLabel => _bottomBarInlineLabel;
  bool get bottomBarIconOnlyFullWidth => _iconOnlyFullWidth;

  /// Icon-only and not full width: the bar shrinks to a pill around its icons
  /// (merging Search and a bottom avatar into it).
  bool get bottomBarCompact => _bottomBarIconOnly && !_iconOnlyFullWidth;
  bool get bottomBarFrosted => _bottomBarFrosted;
  GlassStyle get glassStyle => _glassStyle;
  double get glassBlur => _glassBlur;
  double get glassTint => _glassTint;
  double get glassRefraction => _glassRefraction;
  double get bottomBarFrostedBlur => _frostedBlur;
  double get bottomBarFrostedOpacity => _frostedOpacity;

  /// The preset the current blur/opacity match exactly, or null when the
  /// sliders have been moved to something custom.
  FrostedGlassPreset? get frostedPreset => FrostedGlassPreset.values
      .where((p) => p.blur == _frostedBlur && p.opacity == _frostedOpacity)
      .firstOrNull;
  AvatarPosition get avatarPosition => _avatarPosition;
  NooNavMenuStyle get navMenuStyle => _navMenuStyle;
  bool get searchInBottomBar => _searchInBottomBar;
  bool get useDynamicColor => _useDynamicColor;
  bool get amoledDark => _amoledDark;
  MediaProgressBarStyle get mediaProgressBarStyle => _mediaProgressBarStyle;
  bool get tapTabToScrollTop => _tapTabToScrollTop;
  SelectionBarPosition get selectionBarPosition => _selectionBarPosition;

  /// Whether the filter row stays on screen while items are selected (the
  /// action bar then appears beside it instead of replacing it).
  bool get keepFiltersWhileSelecting => _keepFiltersWhileSelecting;

  /// The cap a screen should actually enforce for the *regular*, user-
  /// reorderable tabs - one below [defaultMaxVisibleTabs] while
  /// [searchInBottomBar] is on, since Search then takes that freed-up slot
  /// itself (the row's last tab when attached, its own satellite circle
  /// when floating - see `NooBottomBar`) rather than counting against it.
  int get maxVisibleTabs =>
      defaultMaxVisibleTabs - (_searchInBottomBar ? 1 : 0);

  /// Every tab in the user's configured order, including hidden ones — used
  /// by the reorder/visibility settings UI.
  List<AppTab> get tabOrder => _tabOrder;
  Set<AppTab> get hiddenTabs => _hiddenTabs;
  AppTab get defaultTab => _defaultTab;

  /// The priority order bulk actions (favorite, share, download, ...) show
  /// in on the multi-select action bar - see [orderSelectionActions]. Every
  /// [SelectionActionKind] is always present here (nothing is hidden, only
  /// reordered), so [NooSelectionBar]'s fixed inline slots are always full.
  List<SelectionActionKind> get selectionActionOrder => _selectionActionOrder;

  /// The tabs the bottom nav bar should actually show, in order.
  List<AppTab> get visibleTabs =>
      _tabOrder.where((t) => !_hiddenTabs.contains(t)).toList();

  SwipeAction get swipeLeftAction => _swipeLeftAction;
  SwipeAction get swipeRightAction => _swipeRightAction;
  FabStyle get fabStyle => _fabStyle;

  Future<void> _load() async {
    try {
      final prefs = await _prefsFuture;

      final themeModeName = prefs.getString(_prefThemeMode);
      if (themeModeName != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (m) => m.name == themeModeName,
          orElse: () => ThemeMode.system,
        );
      }
      _selectionBarPosition = SelectionBarPosition.values.firstWhere(
        (position) =>
            position.name == prefs.getString(_prefSelectionBarPosition),
        orElse: () => SelectionBarPosition.top,
      );
      _keepFiltersWhileSelecting =
          prefs.getBool(_prefKeepFiltersSelecting) ??
          _keepFiltersWhileSelecting;
      _bottomBarIconOnly =
          prefs.getBool(_prefBottomBarIconOnly) ?? _bottomBarIconOnly;
      _bottomBarInlineLabel =
          prefs.getBool(_prefBottomBarInlineLabel) ?? _bottomBarInlineLabel;
      _iconOnlyFullWidth =
          prefs.getBool(_prefIconOnlyFullWidth) ?? _iconOnlyFullWidth;
      final bottomBarStyleName = prefs.getString(_prefBottomBarStyle);
      if (bottomBarStyleName != null) {
        _bottomBarStyle = NooBottomBarStyle.values.firstWhere(
          (s) => s.name == bottomBarStyleName,
          orElse: () => _bottomBarStyle,
        );
      }
      _avatarPosition = AvatarPosition.values.firstWhere(
        (position) => position.name == prefs.getString(_prefAvatarPosition),
        orElse: () => AvatarPosition.top,
      );
      final navMenuStyleName = prefs.getString(_prefNavMenuStyle);
      if (navMenuStyleName != null) {
        _navMenuStyle = NooNavMenuStyle.values.firstWhere(
          (s) => s.name == navMenuStyleName,
          orElse: () => _navMenuStyle,
        );
      }
      _bottomBarFrosted =
          prefs.getBool(_prefBottomBarFrosted) ?? _bottomBarFrosted;
      _glassBlur = (prefs.getDouble(_prefGlassBlur) ?? _glassBlur).clamp(
        minGlassBlur,
        maxGlassBlur,
      );
      _glassTint = (prefs.getDouble(_prefGlassTint) ?? _glassTint).clamp(
        minGlassTint,
        maxGlassTint,
      );
      _glassRefraction =
          (prefs.getDouble(_prefGlassRefraction) ?? _glassRefraction).clamp(
            minGlassRefraction,
            maxGlassRefraction,
          );
      final glassStyleName = prefs.getString(_prefGlassStyle);
      _glassStyle = GlassStyle.values.firstWhere(
        (s) => s.name == glassStyleName,
        orElse: () => _glassStyle,
      );
      _frostedBlur = (prefs.getDouble(_prefFrostedBlur) ?? _frostedBlur).clamp(
        minFrostedBlur,
        maxFrostedBlur,
      );
      _frostedOpacity =
          (prefs.getDouble(_prefFrostedOpacity) ?? _frostedOpacity).clamp(
            minFrostedOpacity,
            maxFrostedOpacity,
          );
      _searchInBottomBar =
          prefs.getBool(_prefSearchInBottomBar) ?? _searchInBottomBar;
      _useDynamicColor =
          prefs.getBool(_prefUseDynamicColor) ?? _useDynamicColor;
      _amoledDark = prefs.getBool(_prefAmoledDark) ?? _amoledDark;
      final progressBarStyleName = prefs.getString(_prefMediaProgressBarStyle);
      if (progressBarStyleName != null) {
        _mediaProgressBarStyle = MediaProgressBarStyle.values.firstWhere(
          (s) => s.name == progressBarStyleName,
          orElse: () => _mediaProgressBarStyle,
        );
      }
      final seedColorValue = prefs.getInt(_prefSeedColor);
      if (seedColorValue != null) {
        final saved = Color(seedColorValue);
        _seedColor = saved == AppTheme.legacyDefaultAccent
            ? AppTheme.defaultAccent
            : saved;
      }
      _tapTabToScrollTop =
          prefs.getBool(_prefTapTabToScrollTop) ?? _tapTabToScrollTop;

      final savedOrderNames = prefs.getStringList(_prefTabOrder);
      if (savedOrderNames != null) {
        final order = <AppTab>[];
        for (final name in savedOrderNames) {
          final match = AppTab.values.where((t) => t.name == name).firstOrNull;
          if (match != null) order.add(match);
        }
        // Forward-compat: a tab added in a later app update won't be in an
        // older saved order yet, so append anything missing.
        for (final tab in AppTab.values) {
          if (!order.contains(tab)) order.add(tab);
        }
        _tabOrder = order;
      }

      final savedActionOrderNames = prefs.getStringList(
        _prefSelectionActionOrder,
      );
      if (savedActionOrderNames != null) {
        final order = <SelectionActionKind>[];
        for (final name in savedActionOrderNames) {
          final match = SelectionActionKind.values
              .where((k) => k.name == name)
              .firstOrNull;
          if (match != null) order.add(match);
        }
        // Forward-compat: a kind added in a later app update won't be in an
        // older saved order yet, so append anything missing.
        for (final kind in SelectionActionKind.values) {
          if (!order.contains(kind)) order.add(kind);
        }
        _selectionActionOrder = order;
      }

      final savedHiddenNames = prefs.getStringList(_prefHiddenTabs);
      if (savedHiddenNames != null) {
        _hiddenTabs = savedHiddenNames
            .map(
              (name) => AppTab.values.where((t) => t.name == name).firstOrNull,
            )
            .whereType<AppTab>()
            .toSet();
        // Never let every tab end up hidden.
        if (_hiddenTabs.length >= AppTab.values.length) {
          _hiddenTabs = {};
        }
      }

      final savedDefaultName = prefs.getString(_prefDefaultTab);
      if (savedDefaultName != null) {
        final match = AppTab.values
            .where((t) => t.name == savedDefaultName)
            .firstOrNull;
        if (match != null) _defaultTab = match;
      }
      if (_hiddenTabs.contains(_defaultTab)) {
        _defaultTab = _tabOrder.firstWhere(
          (t) => !_hiddenTabs.contains(t),
          orElse: () => _tabOrder.first,
        );
      }
      _enforceMaxVisibleTabs();

      final swipeLeftName = prefs.getString(_prefSwipeLeftAction);
      if (swipeLeftName != null) {
        _swipeLeftAction = SwipeAction.values.firstWhere(
          (a) => a.name == swipeLeftName,
          orElse: () => _swipeLeftAction,
        );
      }
      final swipeRightName = prefs.getString(_prefSwipeRightAction);
      if (swipeRightName != null) {
        _swipeRightAction = SwipeAction.values.firstWhere(
          (a) => a.name == swipeRightName,
          orElse: () => _swipeRightAction,
        );
      }

      final fabName = prefs.getString(_prefFabStyle);
      if (fabName != null) {
        _fabStyle = FabStyle.values.firstWhere(
          (f) => f.name == fabName,
          orElse: () => _fabStyle,
        );
      }

      notifyListeners();
    } catch (e) {
      debugPrint('[SettingsController] Preference restore failed: $e');
    }
  }

  /// Every preference key this controller persists - what [resetToDefaults]
  /// clears.
  static const _allPrefKeys = [
    _prefThemeMode,
    _prefUseDynamicColor,
    _prefSeedColor,
    _prefTabOrder,
    _prefSelectionBarPosition,
    _prefKeepFiltersSelecting,
    _prefSelectionActionOrder,
    _prefHiddenTabs,
    _prefDefaultTab,
    _prefSwipeLeftAction,
    _prefSwipeRightAction,
    _prefFabStyle,
    _prefBottomBarStyle,
    _prefBottomBarIconOnly,
    _prefBottomBarInlineLabel,
    _prefIconOnlyFullWidth,
    _prefBottomBarFrosted,
    _prefGlassStyle,
    _prefGlassBlur,
    _prefGlassTint,
    _prefGlassRefraction,
    _prefFrostedBlur,
    _prefFrostedOpacity,
    _prefAvatarPosition,
    _prefNavMenuStyle,
    _prefSearchInBottomBar,
    _prefAmoledDark,
    _prefMediaProgressBarStyle,
    _prefTapTabToScrollTop,
  ];

  /// Puts every preference this controller owns - appearance, tabs, action
  /// bar, swipe actions, navigation - back to its default and forgets the
  /// saved values. (Per-account list prefs live on `FilesController`/
  /// `PhotosController`; accounts, locks and device sync aren't UI prefs.)
  Future<void> resetToDefaults() async {
    _seedColor = AppTheme.defaultAccent;
    _themeMode = ThemeMode.system;
    _bottomBarStyle = NooBottomBarStyle.attached;
    _bottomBarIconOnly = false;
    _bottomBarInlineLabel = false;
    _iconOnlyFullWidth = false;
    _navMenuStyle = NooNavMenuStyle.drawer;
    _avatarPosition = AvatarPosition.top;
    _bottomBarFrosted = false;
    _glassStyle = GlassStyle.blur;
    _glassBlur = defaultGlassBlur;
    _glassTint = defaultGlassTint;
    _glassRefraction = defaultGlassRefraction;
    _frostedBlur = FrostedGlassPreset.standard.blur;
    _frostedOpacity = FrostedGlassPreset.standard.opacity;
    _searchInBottomBar = false;
    _useDynamicColor = true;
    _amoledDark = false;
    _mediaProgressBarStyle = MediaProgressBarStyle.wavy;
    _tapTabToScrollTop = true;
    _selectionBarPosition = SelectionBarPosition.top;
    _keepFiltersWhileSelecting = true;
    _tabOrder = AppTab.values.toList();
    _hiddenTabs = {};
    _defaultTab = AppTab.files;
    _selectionActionOrder = SelectionActionKind.values.toList();
    _swipeLeftAction = SwipeAction.delete;
    _swipeRightAction = SwipeAction.favorite;
    _fabStyle = FabStyle.auto;
    // A fresh install trims to the visible-tab cap on first load; do the same.
    _enforceMaxVisibleTabs();
    notifyListeners();
    final prefs = await _prefsFuture;
    for (final key in _allPrefKeys) {
      await prefs.remove(key);
    }
  }

  void setSeedColor(Color color) {
    _seedColor = color;
    _useDynamicColor = false;
    notifyListeners();
    _prefsFuture.then((p) {
      p.setInt(_prefSeedColor, color.toARGB32());
      p.setBool(_prefUseDynamicColor, false);
    });
  }

  void setUseDynamicColor(bool value) {
    _useDynamicColor = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefUseDynamicColor, value));
  }

  void setAmoledDark(bool value) {
    _amoledDark = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefAmoledDark, value));
  }

  void setMediaProgressBarStyle(MediaProgressBarStyle style) {
    _mediaProgressBarStyle = style;
    notifyListeners();
    _prefsFuture.then(
      (p) => p.setString(_prefMediaProgressBarStyle, style.name),
    );
  }

  void setTapTabToScrollTop(bool value) {
    _tapTabToScrollTop = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefTapTabToScrollTop, value));
  }

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefThemeMode, mode.name));
  }

  void setAvatarPosition(AvatarPosition position) {
    if (_avatarPosition == position) return;
    _avatarPosition = position;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefAvatarPosition, position.name));
  }

  void setSelectionBarPosition(SelectionBarPosition position) {
    if (_selectionBarPosition == position) return;
    _selectionBarPosition = position;
    notifyListeners();
    _prefsFuture.then(
      (p) => p.setString(_prefSelectionBarPosition, position.name),
    );
  }

  void setKeepFiltersWhileSelecting(bool value) {
    if (_keepFiltersWhileSelecting == value) return;
    _keepFiltersWhileSelecting = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefKeepFiltersSelecting, value));
  }

  void setBottomBarIconOnlyFullWidth(bool value) {
    if (_iconOnlyFullWidth == value) return;
    _iconOnlyFullWidth = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefIconOnlyFullWidth, value));
  }

  void setBottomBarInlineLabel(bool value) {
    if (_bottomBarInlineLabel == value) return;
    _bottomBarInlineLabel = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefBottomBarInlineLabel, value));
  }

  void setBottomBarIconOnly(bool value) {
    if (_bottomBarIconOnly == value) return;
    _bottomBarIconOnly = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefBottomBarIconOnly, value));
  }

  void setBottomBarStyle(NooBottomBarStyle style) {
    if (_bottomBarStyle == style) return;
    _bottomBarStyle = style;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefBottomBarStyle, style.name));
  }

  void setFrostedBlur(double value) {
    final v = value.clamp(minFrostedBlur, maxFrostedBlur);
    if (_frostedBlur == v) return;
    _frostedBlur = v;
    notifyListeners();
    _prefsFuture.then((p) => p.setDouble(_prefFrostedBlur, v));
  }

  void setFrostedOpacity(double value) {
    final v = value.clamp(minFrostedOpacity, maxFrostedOpacity);
    if (_frostedOpacity == v) return;
    _frostedOpacity = v;
    notifyListeners();
    _prefsFuture.then((p) => p.setDouble(_prefFrostedOpacity, v));
  }

  void setFrostedPreset(FrostedGlassPreset preset) {
    setFrostedBlur(preset.blur);
    setFrostedOpacity(preset.opacity);
  }

  void setGlassBlur(double value) {
    final v = value.clamp(minGlassBlur, maxGlassBlur);
    if (_glassBlur == v) return;
    _glassBlur = v;
    notifyListeners();
    _prefsFuture.then((p) => p.setDouble(_prefGlassBlur, v));
  }

  void setGlassTint(double value) {
    final v = value.clamp(minGlassTint, maxGlassTint);
    if (_glassTint == v) return;
    _glassTint = v;
    notifyListeners();
    _prefsFuture.then((p) => p.setDouble(_prefGlassTint, v));
  }

  void setGlassRefraction(double value) {
    final v = value.clamp(minGlassRefraction, maxGlassRefraction);
    if (_glassRefraction == v) return;
    _glassRefraction = v;
    notifyListeners();
    _prefsFuture.then((p) => p.setDouble(_prefGlassRefraction, v));
  }

  void setGlassStyle(GlassStyle style) {
    if (_glassStyle == style) return;
    _glassStyle = style;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefGlassStyle, style.name));
  }

  void setBottomBarFrosted(bool value) {
    if (_bottomBarFrosted == value) return;
    _bottomBarFrosted = value;
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefBottomBarFrosted, value));
  }

  void setNavMenuStyle(NooNavMenuStyle style) {
    if (_navMenuStyle == style) return;
    _navMenuStyle = style;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefNavMenuStyle, style.name));
  }

  /// Turning this on lowers [maxVisibleTabs] by one, so re-enforces the cap
  /// immediately in case the user already has a full 5 regular tabs pinned
  /// - same cleanup [_enforceMaxVisibleTabs] already does for a fresh
  /// install/an app update adding a new tab.
  void setSearchInBottomBar(bool value) {
    if (_searchInBottomBar == value) return;
    _searchInBottomBar = value;
    if (value) _enforceMaxVisibleTabs();
    notifyListeners();
    _prefsFuture.then((p) => p.setBool(_prefSearchInBottomBar, value));
  }

  /// Applies a whole navigation layout at once (a `NavPreset`): one
  /// notification and one write, instead of a flash of half-applied
  /// settings. [glassStyle] null leaves the current glass style alone.
  void applyNavLayout({
    required NooBottomBarStyle barStyle,
    required bool iconOnly,
    required bool iconOnlyFullWidth,
    required bool inlineLabel,
    required bool frosted,
    GlassStyle? glassStyle,
    required NooNavMenuStyle navMenu,
    required AvatarPosition avatar,
    required bool searchInBar,
  }) {
    _bottomBarStyle = barStyle;
    _bottomBarIconOnly = iconOnly;
    _iconOnlyFullWidth = iconOnlyFullWidth;
    _bottomBarInlineLabel = inlineLabel;
    _bottomBarFrosted = frosted;
    if (glassStyle != null) _glassStyle = glassStyle;
    _navMenuStyle = navMenu;
    _avatarPosition = avatar;
    _searchInBottomBar = searchInBar;
    // Search in the bar costs a tab slot - same cleanup as the toggle.
    if (searchInBar) _enforceMaxVisibleTabs();
    notifyListeners();
    _prefsFuture.then((p) {
      p.setString(_prefBottomBarStyle, barStyle.name);
      p.setBool(_prefBottomBarIconOnly, iconOnly);
      p.setBool(_prefIconOnlyFullWidth, iconOnlyFullWidth);
      p.setBool(_prefBottomBarInlineLabel, inlineLabel);
      p.setBool(_prefBottomBarFrosted, frosted);
      if (glassStyle != null) p.setString(_prefGlassStyle, glassStyle.name);
      p.setString(_prefNavMenuStyle, navMenu.name);
      p.setString(_prefAvatarPosition, avatar.name);
      p.setBool(_prefSearchInBottomBar, searchInBar);
      // `_enforceMaxVisibleTabs` may have hidden a tab.
      p.setStringList(_prefHiddenTabs, _hiddenTabs.map((t) => t.name).toList());
      p.setString(_prefDefaultTab, _defaultTab.name);
    });
  }

  void setTabOrder(List<AppTab> order) {
    _tabOrder = order;
    notifyListeners();
    _prefsFuture.then(
      (p) => p.setStringList(_prefTabOrder, order.map((t) => t.name).toList()),
    );
  }

  void setSelectionActionOrder(List<SelectionActionKind> order) {
    _selectionActionOrder = order;
    notifyListeners();
    _prefsFuture.then(
      (p) => p.setStringList(
        _prefSelectionActionOrder,
        order.map((k) => k.name).toList(),
      ),
    );
  }

  /// Shows or hides a tab in the bottom nav bar. Refuses to hide the last
  /// remaining visible tab. If the tab being hidden is the current default,
  /// the default falls back to the next visible tab.
  /// Returns null on success, or a user-facing reason the change was
  /// refused (hiding the last visible tab, or showing a 6th).
  String? setTabHidden(AppTab tab, bool hidden) {
    if (hidden) {
      final remaining = _tabOrder
          .where((t) => t != tab && !_hiddenTabs.contains(t))
          .length;
      if (remaining == 0) return 'At least one tab must stay visible';
      _hiddenTabs = {..._hiddenTabs, tab};
      if (_defaultTab == tab) {
        _defaultTab = _tabOrder.firstWhere((t) => !_hiddenTabs.contains(t));
        _prefsFuture.then(
          (p) => p.setString(_prefDefaultTab, _defaultTab.name),
        );
      }
    } else {
      final currentlyVisible = _tabOrder
          .where((t) => !_hiddenTabs.contains(t))
          .length;
      if (currentlyVisible >= maxVisibleTabs) {
        return 'You can only show up to $maxVisibleTabs tabs at once';
      }
      _hiddenTabs = {..._hiddenTabs}..remove(tab);
    }
    notifyListeners();
    _prefsFuture.then(
      (p) => p.setStringList(
        _prefHiddenTabs,
        _hiddenTabs.map((t) => t.name).toList(),
      ),
    );
    return null;
  }

  /// If more than [maxVisibleTabs] end up visible (e.g. a fresh install, or
  /// an existing saved config from before a new tab was added to the app),
  /// hide the overflow automatically rather than exceeding the cap.
  void _enforceMaxVisibleTabs() {
    final visible = _tabOrder.where((t) => !_hiddenTabs.contains(t)).toList();
    if (visible.length <= maxVisibleTabs) return;
    _hiddenTabs = {..._hiddenTabs, ...visible.sublist(maxVisibleTabs)};
    if (_hiddenTabs.contains(_defaultTab)) {
      _defaultTab = _tabOrder.firstWhere((t) => !_hiddenTabs.contains(t));
    }
  }

  void setDefaultTab(AppTab tab) {
    if (_hiddenTabs.contains(tab) || _defaultTab == tab) return;
    _defaultTab = tab;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefDefaultTab, tab.name));
  }

  void setSwipeLeftAction(SwipeAction action) {
    if (_swipeLeftAction == action) return;
    _swipeLeftAction = action;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefSwipeLeftAction, action.name));
  }

  void setSwipeRightAction(SwipeAction action) {
    if (_swipeRightAction == action) return;
    _swipeRightAction = action;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefSwipeRightAction, action.name));
  }

  void setFabStyle(FabStyle style) {
    if (_fabStyle == style) return;
    _fabStyle = style;
    notifyListeners();
    _prefsFuture.then((p) => p.setString(_prefFabStyle, style.name));
  }
}
