# Styling

**Migration in progress:** the target look is
[`design-system/DESIGN_SYSTEM.md`](design-system/DESIGN_SYSTEM.md) — warm
neutrals, one Noo Blue accent, pill controls, Schibsted Grotesk/Instrument
Sans, no gradients/shadows — built from the `widgets/noo/` component kit
(see "Noo design-system components" below). Rebuilt so far: the app shell
(top/bottom bars, drawer, sidebar, toolbar), Files/Offline, Photos,
Favorites, Recent, Activity, Trash, Shares, Settings, the lock screen,
login, `ShareUploadView`, `MoveCopyDestinationPicker`,
`MoveCopyConflictSheet`, the shared `Breadcrumbs` widget, and the file
details/share bottom sheets/dialogs (`DetailsSheet`/`ShareSheet`). **Still on
the pre-rework Material 3 theme** documented in "Theme" and "Reusable
chrome" below: `FileViewerScreen` (the media viewer), `SearchView`, and
`LoginWebviewView`. Update this file to describe each area as it gets
reworked, rather than leaving stale Material 3 guidance next to a design
system that's already superseded it.

## Theme

All theming goes through [`AppTheme`](../../lib/theme/app_theme.dart)
(`AppTheme.light`/`AppTheme.dark`) — don't set colors/fonts ad hoc in
widgets. Key points:

- **Material 3**, seed-color based. `AppTheme.seedColors` is the picker list
  users choose from; `defaultNextcloudBlue` (`#0082C9`) is the fallback.
- **Dynamic color** (Android 12+ Material You) is
  supported via `package:dynamic_color`'s `DynamicColorBuilder` wrapping the
  whole app in `main.dart`. When available and `useDynamicColor` is on, the
  OS-provided `ColorScheme` wins over the seed color — always thread both
  `dynamicScheme` and `useDynamicColor` through when adding a theme knob.
  `NooColors.fromDynamicScheme` puts light-mode `bg` on `surfaceContainer`
  (a full step below the white cards - OS `surface` is nearly white, which
  made cards look flat on it; dark mode keeps `bg` on OS `surface`) and picks
  `surface` (cards, selection bar, rows) from the container roles so it
  stays lighter than `bg`: `surfaceContainerLowest` (white) in light,
  `surfaceContainer` in dark. The dynamic_color package seeds the container
  roles from the primary color rather than the OS palette, and in light mode
  `surfaceContainerLow` is slightly *darker* than the OS `surface`, which
  made cards blend into the page ("the selection bar has no background").
- **Font**: Inter via `google_fonts`, applied through
  `GoogleFonts.interTextTheme(...)`. Font files ship in
  `assets/google_fonts/` (Instrument Sans, Schibsted Grotesk) and
  `main()` sets `GoogleFonts.config.allowRuntimeFetching = false`, so the
  app never contacts Google (the privacy policy on the website relies on
  this — keep it true; add new weights as bundled files). Tests set the
  same flag in `setUpAll` (see `standards.md`).
- **Cards**: flat (`elevation: 0`), 20px rounded corners,
  `surfaceContainerLow`.
- **App bars**: flat, not centered, `surface` background.
- Two Flutter defaults are deliberately overridden app-wide rather than
  per-widget, each with a comment explaining why in `app_theme.dart`:
  Android predictive-back page transitions, and the non-2023 `SliderTheme`.
  Follow that pattern (a themed default + a comment) instead of overriding
  per-instance if you need the same behavior elsewhere.
- Dark theme supports an `amoled` flag that flattens every surface tone to
  pure black — extend `colorScheme.copyWith(...)` there if a new surface
  role needs the same treatment, don't hardcode `Colors.black` at call sites.
- **Scrollbars are deliberately not shown** — every scrollable list in the
  app is a plain `ListView`/`CustomScrollView` with no `Scrollbar` wrapper
  and no `scrollbarTheme` override (tried once, explicitly reverted). Don't
  reintroduce one without being asked.

## Noo design-system components

The rebuilt UI is assembled from `lib/widgets/noo/`, which implements
`DESIGN_SYSTEM.md` §2–3. Build new screens from these rather than from raw
Material widgets or the pre-rework chrome below.

- **Tokens** live in [`design_tokens.dart`](../../lib/theme/design_tokens.dart):
  colors via `context.nooColors` (a `NooColors` `ThemeExtension`), plus
  `NooText`, `NooSpace`, `NooRadii`, `NooSizes`, `NooMotion` and
  `nooDialogShadow`. `NooText` styles set no color; callers add it with
  `copyWith(color: ...)`. Flutter's `TextStyle.height` is a multiple of font
  size, so the spec's CSS line-height maps to it directly (for example,
  0.9 → `height: 0.9`).
- **Icons are Lucide** (`lucide_icons_flutter`, `LucideIcons.*`) inside
  `noo/`, never Material `Icons.*`.
- **Components are data-agnostic.** They take strings, icons, colors and
  callbacks, not `NextcloudItem`/`AppTab`, so the screen layer maps models
  onto them.
- **Platform differences** are chosen with a flag rather than by reading the
  platform inside the widget: `NooNavStyle` (`ios`/`android`, with
  `NooNavStyle.fromPlatform`) for nav chrome, and `iosStyle` on rows and
  cards for the ellipsis vs. vertical-ellipsis overflow icon.

Catalog:

| Folder | Components |
|---|---|
| `core/` | `NooButton`, `NooFab`, `NooChip`, `NooSegmentedControl`, `NooToggle`, `NooSlider`, `NooSearchField`, `NooAvatar`, `NooBadge`, `NooProgressBar` |
| `lists/` | `NooGroupedList`, `NooSettingsRow`, `NooTabOrderRow`, `NooBanner`, `NooInfoNote` (tinted info callout; `SettingsSection(notice:)`), `NooSummaryCard`, `NooSelectionBar` |
| `files/` | `NooFileKind` (spec §1.2 tiles; `NooFileKind.from(name:, mimeType:, isDirectory:)`), `NooFileTile`, `NooStatusIcon`/`NooSyncStatus`, `NooFileRow` (mobile 64px), `NooFileTableHeader`/`NooFileTableRow` (wide tablet), `NooSwipeAction` |
| `media/` | `NooGridCard`, `NooPhotoTile` (video badge, selection), `NooPhotoGroupHeader`/`NooPhotoGrid` (sliver, or `.box`), `NooActivityItem`, `NooStatCard` |
| `nav/` | `NooBottomBar`, `NooTopBar` (a `PreferredSizeWidget`) with `NooTopBarButton`/`NooTopBarBack`, `NooDrawer` with its `Account`/`Storage`/`Item`/`Link` parts, `NooSidebar` with `NooSidebarItem`/`Divider`/`Account`/`Storage`, `NooToolbar` (floating rounded card with margin; `NooToolbar.outerHeight` for `appBar` sizing) |
| `overlays/` | `showNooSheet`, `showNooDialog`/`NooDialog`, `NooOverlayHeader`, `NooTextField`, and the share parts `NooShareSection`, `NooPersonAccessRow`, `NooPermissionPill` |

Gotchas:
- `NooDrawer` can't set its own scrim. The host `Scaffold` needs
  `drawerScrimColor: context.nooColors.scrim`.
- `NooGroupedList` draws dividers by showing `line` through 1px gaps, so each
  child must paint its own surface (`NooSettingsRow` and `NooTabOrderRow`
  do). Its `collapsible`/`initiallyExpanded` params (off by default) make
  `label` a tap target that shows/hides the card - no current caller opts
  in (Settings' mobile sections used to, when every section rendered
  inline in one long column; now each section is its own pushed screen -
  see `account_view.dart`'s doc comment - so there's nothing left to
  collapse). The params stay on the component itself since it's otherwise
  generic.
- `NooSwipeAction` reveals its action on a normal swipe (tap the block to
  trigger it) but also fires it directly if the drag goes far enough (past
  1.8x the block's width) before release - a full swipe-through does delete
  in one gesture, it's not tap-only anymore.
- Swipe settings offer every `SelectionActionKind` plus None. `SwipeAction`
  persists the existing enum names and maps to that shared action catalog;
  `FilesView` uses the single-item action-bar handlers, with the existing
  delete confirmation retained. Labels/icons update for favorited and synced
  items. Swipes remain disabled during selection, picking, and offline browsing.
- Settings → Appearance → Action bar shows the real `NooSelectionBar` above its reorder
  list. It updates immediately and supports the same More sheet; preview
  actions only show feedback, never operate on files. The bar scales down
  inside Settings' narrower column while keeping the mobile/tablet split.
- The Security setting is labelled **App lock** on every platform; its
  subtitle still explains device PIN or biometric authentication.
- Always read colors through `context.nooColors`, never
  `Theme.of(context).colorScheme` - the latter is Flutter's own Material 3
  scheme, reseeded by the user's accent color choice (`AppTheme.light`/
  `.dark`), so anything painted from it carries a faint hue of whatever
  accent is picked instead of the app's neutral palette. `sticky_header_delegate.dart`
  shipped with this bug once already (a pinned controls-row header tinted
  by the accent instead of matching its screen's plain `colors.bg`).
- `NooSegmentedControl` defaults to `onSurface: false` (`colors.surface`
  fill) - right when it's sitting directly on `colors.bg` (List/Grid
  toggle, Shares' scope switcher), but pass `onSurface: true` for one
  placed inside a sheet or dialog (already `colors.surface`), or its pill
  track blends invisibly into the sheet instead of reading as a grouped
  control (Files'/Photos' filter sheets and Settings controls on surface
  rows use the same `surface2` track).
- Any `RefreshIndicator` needs `physics: const AlwaysScrollableScrollPhysics()`
  on its scrollable child, or pull-to-refresh silently can't be triggered
  once the list is short enough to fit the viewport (empty, or one item) -
  every tab's `CustomScrollView` sets this explicitly for exactly that
  reason.

## Reusable chrome

**Rebuilt on the Noo design system** (Files/Offline, Photos, Favorites,
Recent, Activity, Trash, Shares, Settings, the app shell, lock screen,
login, `ShareUploadView`, `MoveCopyDestinationPicker`, `DetailsSheet` and
`ShareSheet`): these no longer use the pieces below. Their own building
blocks are noted where they matter:

- `FilesControlsRow` (`lib/widgets/files_controls_row.dart`) — now built from
  `NooChip`/`NooSegmentedControl`; still the sort/hidden/scope/type-filter/
  view-mode row shared by Files and Offline (`showStorageScope: false` for
  Offline), and reused as-is by Favorites.
- Selection action bars in Files, Photos, and Favorites have a global
  Settings → Appearance → Action bar → Position choice: Top (default) or Bottom,
  persisted as `ui_selection_bar_position`. Top stays pinned in the content
  header; Bottom uses `SelectionBarOverlay` above navigation (or the content
  pane's bottom on desktop), with extra list clearance. The overlay uses
  Scaffold's MediaQuery bottom padding so attached/floating/frosted navigation
  and safe areas are accounted for without counting their height twice.
  The shell hides Android's Upload FAB during selection via view callbacks.
  The header itself is `PinnedSelectionHeader`
  (`lib/widgets/pinned_selection_header.dart`, shared by the three tabs):
  with "Keep filters visible" (`SettingsController.keepFiltersWhileSelecting`,
  `ui_keep_filters_selecting`, **on by default**) the filter row (+ Files'
  breadcrumbs) never leaves - Top slides the action bar in above it by
  animating the pinned header's height (the bar is remembered for the
  slide-out, since its selection is already gone), Bottom doesn't touch the
  header. The header is opaque over its whole height (bar included) -
  the list scrolls under a pinned header, and a transparent bar region once let
  rows show through (`selection_header_test.dart` samples the pixels). Off
  restores the old behavior: the bar replaces the filters in the
  same slot (and Bottom removes the header). `controlsHeight` must match the
  filter row exactly (64, or 106 with Files' breadcrumbs).
  The mobile Action bar settings (a section of Appearance) use one grouped card for Position and
  the reorder list, with no nested rounded corners or repeated page title.
  Their header backdrop is transparent, so content scrolls behind the inset
  `surface` card. The floating bottom bar's solid treatment is
  a drop shadow with no border (`NooFloatingShadow`), so these match it.
- Settings → Appearance ends with a **Reset UI defaults** row (confirmed by
  `confirmSettingsAction`). It calls `SettingsController.resetToDefaults()`
  (every key in its `_allPrefKeys`) plus `FilesController`/
  `PhotosController.resetDisplayPrefs()` (the *active account's* list prefs:
  grid/list, storage, ownership, type, hidden, folder sorts, Photos filters).
  It leaves accounts, the three locks, device sync and the Files cache policy
  alone - several of those use `ui_`-prefixed keys but aren't display prefs,
  so the reset lists keys explicitly rather than clearing by prefix. A new
  preference key must be added to the matching reset list (the reset tests
  compare against a fresh controller to catch a forgotten field).
- Hidden files and external storage are each a three-way segmented row
  (`HiddenFilesFilterRow`/`StorageScopeRow`, `lib/widgets/filter_mode_rows.dart`,
  in both the Files and Photos filter sheets), not toggles:
  `HiddenFilesFilter` hide (default) / only / include, and `StorageScope`
  all (default, listed first) / cloud / external. Files and Photos each persist their own
  hidden filter (`ui_hidden_filter`, `ui_hidden_filter_photos`; the old
  `ui_show_hidden*` bools are still read as a fallback, `true` → include);
  `StorageScope` stays shared. Photos uses the same segmented pill for
  Favorites (All / Favorites only). Leaving `hide` is still behind the
  hidden-files lock gate. With `StorageScope.all`, Files splits the listing:
  regular items first, then a collapsible "External storage" section
  (`_ExternalStorageHeader`, local `_externalExpanded` state, default open)
  holding the external ones; Photos/Favorites just merge them into one list.
- **Shared with me.** A third segmented row, `OwnershipFilterRow` (All /
  Mine / Shared; title "Shared items"), sits under the storage row in both
  filter sheets (and counts toward the Filters chip's active tint, hidden
  with the storage row on Offline). `OwnershipFilter` (`FilesController`,
  `ui_ownership_filter`, per account) is applied by `applyCommonFilters`
  like the storage scope, so Files, Photos and Favorites all honor it. A
  received share is `NextcloudItem.isSharedWithMe` (`nc:mount-type` =
  `shared`, only on the share's mount root). With the filter on All, Files
  at the root pulls those items into their own collapsible "Shared with me"
  section after "External storage" (`_SectionHeader`, `_sharedExpanded`);
  inside a folder (and with Mine / Shared) the list is flat. `NooFileRow`/
  `NooFileTableRow` take `shared:` and draw a `users` icon in accent-text
  beside the favorite star (the grid card has no slot for either). Under
  the pinned controls row, a "Jump to" label and one `_JumpButton` per
  non-empty section ("External storage · N", "Shared with me · N" - a tonal
  accent pill, so it reads as a button, not a tag; on phones "icon · N" with
  the full "Name · N" as tooltip/semantics, and no "Jump to" prefix) is the
  quick jump: it opens a
  collapsed section and scrolls to its header (`_jumpToSection` - a sliver
  list only builds near the viewport, so it scrolls toward the end until
  the header exists, then reveals it under the pinned row).
- `lib/widgets/files/file_breadcrumb_row.dart` — the noo-styled breadcrumb
  trail Files uses in place of the shared
  [`Breadcrumbs`](../../lib/widgets/breadcrumbs.dart) widget. `Breadcrumbs`
  is now also noo-styled (same tokens, private-widget-turned-shared) — it's
  used only by `ShareUploadView`/`MoveCopyDestinationPicker`, which is why
  it was safe to restyle directly instead of forking another
  `FileBreadcrumbRow`-style copy; don't move Files back onto it.
  `lib/widgets/tabs/` (`tab_state_slivers.dart`, `tab_day_groups.dart`,
  `tab_location.dart`) — the loading/error/empty-state slivers and
  day/month grouping helpers shared by Recent/Activity/Trash/Shares.
  `tab_state_slivers.dart` also has `topBarSliver`, which every regular
  tab's view uses to plant its own `AppTopBar` instance as the first sliver
  in its `CustomScrollView` (a thin wrapper around the framework's
  `SliverFloatingHeader`) instead of the shell passing one shared instance
  to `Scaffold.appBar` - see its doc comment and `architecture.md`'s
  "Mobile" bullet for why.
  `lib/widgets/settings/` — Settings' 8 section widgets plus
  `settings_section.dart`'s `SettingsSection`/`showSettingsPicker` and
  `settings_dialogs.dart`'s `confirmRemoveAccount`.
  `settings_search.dart` is Settings' search: a hand-maintained
  `settingsSearchIndex` (label, category, keywords, optional scroll
  `target`, `phoneOnly`/`hiddenOnIos` for options a layout doesn't have),
  `searchSettings` (every word must match; label hits outrank keyword
  hits), `SettingsSearchResults`, and `SettingsReveal`, which finds the
  target row's `Text` by its exact string, scrolls it into view and flashes
  an accent highlight. Phones put a `NooSearchField` above the category
  list (a query swaps the list for results; a result pushes its category
  screen); tablets put it in the sidebar's `search` slot and show results
  in the content pane (a result selects its category in place). **Adding or
  renaming a settings row means updating the index** -
  `settings_search_test.dart` opens every entry and fails if its target
  text isn't on the category screen.
  `lib/widgets/shell/shell_common.dart` — account/storage formatting,
  `openSettings`/`openSearch`, `showAccountSwitcher`, `ShellAvatarButton`,
  `ShellSearchLauncher`, shared by the mobile and wide tablet shell chrome.
- [`getItemIcon`/`getIconColor`/`ItemThumbnail`](../../lib/widgets/item_icon.dart)
  — `getItemIcon`/`getIconColor` are superseded by `NooFileKind` in
  rebuilt screens; `ItemThumbnail` is still reused as-is, fed into
  `NooFileTile`/`NooFileRow`/`NooFileTableRow`/`NooGridCard`'s `thumbnail`
  slot. `ShareUploadView`/`MoveCopyDestinationPicker` don't use any of the
  three any more - both destination pickers now list folders only (see
  below), and a folder never gets a real thumbnail (only image/video do),
  so a plain `NooFileTile(kind: NooFileKind.folder)` covers every row.
- `DetailsSheet`/`ShareSheet` (`lib/widgets/details/details_sheet.dart`,
  `lib/widgets/share_sheet.dart`) are rebuilt: `showNooSheet`/`showNooDialog`
  per `NooLayout.isDesktop`, with the header built from `detailsFileTile`
  (a `NooFileTile` keyed by `NooFileKind.from`) and `detailsMetaLine` -
  shared top-level helpers in `details_sheet.dart` so both sheets open on
  the same header, replacing the old `DetailsHeader` widget. Neither sheet
  uses `showGradualBottomSheet`'s drag-to-resize any more: `DetailsSheet`
  swaps Info/Versions/Activity with a `NooSegmentedControl` (there's no
  tab-strip component in the noo kit) instead of a `TabBar`/`TabBarView`,
  and both sheets' content sits in one `Column` so `showNooSheet`'s/
  `showNooDialog`'s own `SingleChildScrollView` handles overflow - a fixed
  page per tab no longer needs a resizable sheet to see the rest.
  `showGradualBottomSheet` (`lib/widgets/gradual_bottom_sheet.dart`) has no
  remaining callers as a result.
  `ShareSheet`'s "Share with people"/"Share link"/"Send file directly"
  sections follow `DESIGN_SYSTEM.md` §4 via `NooShareSection`/
  `NooPersonAccessRow`/`NooPermissionPill`; the permission pill and the
  link's permission/expiry chips are read-only display (no
  `ItemOperations` call updates a share's permission/expiry/password/
  hide-download yet) - promote those to real controls once that exists.
  Removing a person/group/email share is reachable by tapping their
  permission pill, which opens a small "Remove access" menu.
  [`MoveCopyConflictSheet`](../../lib/widgets/move_copy_conflict_sheet.dart)
  is rebuilt: `showNooDialog`/`showNooSheet` (per `NooLayout.isDesktop`), a
  `NooGroupedList` of file-tile rows with an inline
  `NooSegmentedControl<ConflictChoice>` once "Decide per item" is picked,
  and `NooButton`s for overwrite-all/keep-both/decide-per-item/confirm. Its
  `show(BuildContext, List<MoveCopyConflict>)` API is unchanged.
- [`FrostedGlassContainer`](../../lib/widgets/frosted_glass_container.dart) —
  the blurred/translucent pill background for the media viewer's top/bottom
  bars and video transport controls (its other former user, the floating
  bottom nav bar, is gone - see below). Reuse this for any new floating
  overlay instead of building a new blur/shadow combo.
- [`ViewerCarousel`](../../lib/widgets/viewer/viewer_carousel.dart) — the
  Photos-app thumbnail strip in the media viewer's bottom panel (passed to
  `MediaActionBar.carousel`, only when the viewer is swipeable with >1 item).
  Driven by the viewer's `PageController.page`, so it slides with the swipe;
  tap jumps, dragging scrubs the pager. Uses `previewUrl` thumbnails, tinted
  placeholders offline.
- [`GlassBackdrop`](../../lib/widgets/glass_backdrop.dart) — the one place a
  frosted surface clips + filters its backdrop (bottom bar, search/avatar
  satellites, avatar menu, selection bar, `FrostedGlassContainer`). Don't
  put a raw `BackdropFilter` on a frosted element; use this, plus
  `GlassBackdrop.fillColor(context, surface, opacity)` for the tint. It
  follows `SettingsController.glassStyle` (`GlassStyle.blur` = Gaussian blur
  + the opacity slider; `GlassStyle.glass` = "true glass", pref
  `ui_glass_style`, picked in Settings → Appearance → Glass style, which
  swaps the Blur/Opacity sliders for
  glass-specific Blur (`glassBlur`, px), Tint (`glassTint`, surface-fill
  opacity) and Refraction (`glassRefraction`, px edge bend) sliders; prefs
  `ui_glass_blur`/`_tint`/`_refraction`). True glass runs
  [`shaders/glass.frag`](../../shaders/glass.frag) through
  `ImageFilter.shader` (28-tap disc blur, refractive bevel, dispersion,
  vibrancy, specular rim, user-set tint; no y-flip on GLES - the backdrop
  is already upright there, a flip mirrored it). It needs Impeller, so `GlassShader.available` is false (and
  everything silently uses blur) on Skia/web or if the asset failed to load;
  `main()` awaits `GlassShader.load()`. The shader's corner radius comes
  from the `BorderRadius.topLeft`, so circles pass `size / 2`. The toast in
  `noo_messenger.dart` has its own fixed blur and ignores the setting.
- Upload FAB size: `SettingsController.fabStyle` (`FabStyle.auto/mini/expanded`,
  Settings > Appearance > "Upload button") drives `NooFab.collapsed` in
  `main.dart` - auto collapses off Files/Photos, mini always icon-only,
  expanded always labelled. Phone/Android layout only.
- PDF viewer (`media_pdf_preview.dart`): rendered by `pdfrx` (PDFium). It
  replaced `pdfx`, whose password option works on web only, so an encrypted
  PDF could never open on Android/iOS. Pages fill the screen width
  (`PdfFitMode.fill`) inside the full-screen viewport; `_InsetPagesLayout`
  wraps `SequentialPagesLayout` to add `topInset` (status bar + top bar
  height, 0 when the controls are hidden) and the bottom safe area as empty
  space *inside* the document, so the first page starts below the overlaid
  top bar and the space scrolls away with it - no fixed band. A document that
  fits is centred by the viewer. Passwords: `passwordProvider` shows
  `_PasswordDialog` (wrong ones re-ask, with a message); an owner-password-only
  PDF opens with no prompt; cancelling shows "This PDF is password protected"
  with "Enter password", which reopens under a new `sourceName` (pdfrx caches
  the failed load by it). PDFium is a native library (`pdfium_flutter`): Android
  gets it through Dart native assets at build time, iOS through a CocoaPods
  XCFramework download, so those builds need network and (Android) the NDK. It
  loads under `flutter test` too - see `test/widgets/viewer/media_pdf_preview_test.dart`
  and its fixtures in `test/fixtures/` (`locked.pdf`'s password is `secret`).
- `NooGroupedList.notice`: optional widget (e.g. `NooInfoNote`) rendered
  under the label, above the card; `SettingsSection` uses it for its
  `notice` on phones.
- [`MediaDetailsPanel`](../../lib/widgets/viewer/media_details_panel.dart) —
  the media viewer's bottom bar as a draggable panel (mobile/phone only;
  tablet-class still uses the `DetailsSheet` dialog). Dragging the bar, the
  Details button, or swiping up on swipeable media (raw `Listener` in
  `file_viewer_screen.dart`) grows it upward so the action row rides on top
  of the details; tapping the media collapses it.
- `SettingsController.bottomBarOpacity`/`bottomBarBlur` and
  `lib/widgets/floating_bottom_bar.dart`/`media_grid_tile.dart`/
  `swipeable_item.dart`/`sync_status_badge.dart`/`selectable_thumbnail.dart`
  are gone: the bottom bar is now the flat, non-blurred `NooBottomBar` (no
  opacity/blur knob - flat surfaces per the design system), grid tiles are
  `NooGridCard`, swipe actions are `NooSwipeAction`, and per-item sync
  status is `NooFileRow`/`NooFileTableRow`'s built-in `NooStatusIcon` list
  instead of a corner badge. `NooBottomBar` later gained its own, unrelated
  `NooBottomBarStyle.floating` (Settings → Appearance → "Bottom bar") -
  don't confuse the two: this one is still non-blurred, just inset with no
  border and a soft drop shadow (`NooFloatingShadow` in
  `widgets/noo/nav/noo_floating_shadow.dart` - painted only *outside* the
  shape, so it's also correct under frosted/glass fills; used by the bar,
  its Search satellite and the avatar surface instead of a border) instead
  of edge to edge (no opacity/blur knob either). `floating` ignores `NooNavStyle` and always uses the Android row
  (icon-only idle tabs, sliding pill, 64px), so iOS matches Android there;
  only the attached bar still has a distinct iOS row. A separate, orthogonal
  `SettingsController.bottomBarIconOnly` toggle (Settings → Appearance →
  "Icon-only bottom bar", phones only, pref `ui_bottom_bar_icon_only`) drops
  every tab label - even the selected one's - via `NooBottomBar.iconOnly`
  and makes the row 56px (`NooBottomBar.iconOnlyHeight`); anything sizing
  off the bar must pass `iconOnly:` to `NooBottomBar.rowHeight`. By default
  the icon-only bar is *compact* (`bottomBarCompact` = icon-only and not
  `bottomBarIconOnlyFullWidth`, pref `ui_bottom_bar_icon_only_full_width`):
  a centred floating pill exactly wide enough for its icons
  (`iconOnlyItemWidth` each), which pulls Search and a bottom avatar
  *inside* the pill (`AvatarNavigationSatellite(merged: true)` draws no
  surface of its own) instead of beside it. `SettingsController.bottomBarStyle`
  is the *effective* style (floating while compact);
  `bottomBarStyleSetting` is the stored Attached/Floating choice the picker
  edits. The compact pill is wrapped in a fixed-height `SizedBox` - a bare
  `Center` would fill the whole loose `bottomNavigationBar` slot.
  `SettingsBottomBarPreview` (top of Settings → Appearance, phones) renders
  the real `NooBottomBar` from the current settings over sample tiles so
  every bar/glass control can be judged live. A separate, orthogonal
  `SettingsController.bottomBarFrosted` toggle (Settings → Appearance →
  "Frosted glass bottom bar", off by default, both platforms and both bar
  styles) swaps the bar's solid `surface` for a translucent one over a
  `BackdropFilter` blur and drops
  `nooDialogShadow` (it would show through the glass). Strength is user-set:
  `FrostedGlassPreset` Less (blur 10 / opacity 0.88), Default (20 / 0.72, the
  old fixed values) and More (32 / 0.55), plus Blur (0-40) and Opacity
  (0.3-1.0) sliders (`NooSlider`, `core/`) in Settings -> Appearance, shown
  only while frosted glass is on; both persist
  (`ui_bottom_bar_frosted_blur`/`_opacity`) and reach the bar as
  `NooBottomBar.frostedBlur`/`frostedOpacity`. No preset is highlighted once
  the sliders are moved off all three. A frosted bar only
  reads as glass with content behind it, so the shell uses
  `NooBottomBar.drawsBehindBody(barStyle, frosted)` for `extendBody`, and
  `bottomBarClearance` (and Files' own trailing sliver) reserve the bar's
  footprint for attached+frosted too, not just floating. The host `Scaffold` needs `extendBody: true` while it's active
  (`main.dart` already wires this off `SettingsController.bottomBarStyle`),
  which also means every tab's own scrollable list has to reserve enough
  bottom padding to clear the bar - nothing does that automatically once the
  body draws behind it. Use `bottomBarClearance(context)`
  (`tab_state_slivers.dart`) for that rather than a flat `100`; it already
  accounts for both bar styles.
  Settings' separate "Search in bottom bar" toggle
  (`SettingsController.searchInBottomBar`) adds a never-highlighted Search
  entry to either bar style (`NooBottomBar`'s `searchDestination`/
  `onSearchTap`) and lowers `SettingsController.maxVisibleTabs` by one -
  use that getter, not `defaultMaxVisibleTabs` from `models/app_tab.dart`,
  anywhere that needs the *current* cap on regular tabs.
  "Label beside active icon" (`SettingsController.bottomBarInlineLabel`,
  only offered while floating and not icon-only; `NooBottomBar.inlineLabel`)
  swaps the floating Android row for `_InlineLabelRow`: the active tab is a
  wider accent-soft pill with icon + label side by side, idle tabs are
  icon-only and split the remaining width. The pill width comes from an
  offstage copy of the label `Text` (re-read via `SizeChangedLayoutNotifier`),
  not a `TextPainter` - web-font metrics arrive after first layout. Ignored
  while attached, icon-only, or when Search sits inside the row.
  **Search from the bottom bar**: tapping Search there (`openSearch(...,
  fromBottomBar: true)`) pushes `SearchView(bottomSearch: true)` through a
  fade `PageRouteBuilder`, with the field pinned to the bottom above the
  keyboard plus a round close button. The bar's Search entry (the floating
  satellite, or the row item when attached/compact) and that field share a
  `NooSearchHero` (`noo_search_hero.dart`), so the button morphs into the
  field and back on close. Only the real shell bar sets
  `NooBottomBar.searchHero` (through `BottomNavBar`) - a second bar in the
  same route (Settings' previews) would put two heroes on one tag.
- **Layout presets** (Settings → Appearance → Layout, phones): `NavPreset`
  (`providers/nav_preset.dart`) is a named bundle of the bar/menu/search
  options (Classic, Floating, Within reach, Capsule, Crystal, Frosted dock);
  `SettingsController.applyNavLayout` applies one atomically, and
  `NavPreset.matches` highlights the one the settings currently equal
  (ignoring options irrelevant under it). The grid in
  `settings_nav_presets.dart` draws a miniature of each from the preset's own
  values. All the individual options live one level deeper on
  `SettingsNavigationScreen` ("Navigation & bottom bar", in
  `settings_appearance.dart`), under a live preview of the real bar; the
  settings search index points those entries at that row. Tablets have no
  bar, so they keep the frosted-glass options directly on Appearance.
  The Android Upload FAB is *not* `Scaffold.floatingActionButton` - the
  Scaffold always stacks a floating snackbar above that slot. `main.dart`
  overlays it on the body via `SnackBarAwareFab`
  (`widgets/shell/snack_bar_aware_fab.dart`), which measures the Scaffold's
  snackbar slot each frame and lifts the FAB above it (animated), so
  snackbars render *below* the FAB. Keep it in the body, not the Scaffold
  slot, or the snackbar goes back on top.
  `NooSearchField(android: true)` (used by `ShellSearchLauncher` in the
  Android top bar) is the Drive-style variant: 48px, fully round, no
  leading icon, centered 16px placeholder; iOS keeps its 38px inline field. `SearchView` uses the same variant on non-iOS phones
  with `centerText: false` (left-aligned, since it's typed into).
- `SettingsController.navMenuStyle` chooses hamburger/drawer or avatar popup
  navigation (Settings → Appearance → Navigation menu). Avatar mode exposes
  a persisted Avatar position choice (`ui_avatar_position`, Top by default).
  `AvatarNavigationHost` owns one 420ms open / 380ms close animation using
  `easeInOutCubicEmphasized` (mirrored while closing - `avatarMenuProgress` -
  so the close settles on the curve's long tail instead of snapping through
  its last 40% in the final ~50ms). The card expands from the real avatar anchor;
  its controls fade in after the expansion starts. Top moves the content pane
  down through `AvatarNavigationBody`, keeping bottom navigation stationary.
  Bottom never moves the avatar: its slot in the bar cross-fades (with a
  quarter turn) into a close button in place, the card grows upward from
  just above that slot and overlays the list immediately above navigation,
  and the bar (rail, Search) does not rearrange. Both use the Files gutter.
  The floating rail beside a bottom avatar shows text only on the selected
  tab. Attached iOS also shows text only for the selected tab and keeps the full-width bar,
  with the avatar inside the trailing end. Its popup expands upward with
  full screen width, rounded top corners and no gap above the bar; the
  avatar stays in the bar, and Search keeps its inline position.
  The attached popup has no outer border or shadow, blending into the bar.
  All bottom popups order navigation (including Settings), current account,
  then expanded secondary accounts and Add/Manage Account controls.
  The iOS shell places Upload and the top avatar on the large-title row.
  Upload uses the shared `ui_fab_style` preference: Auto expands on Files
  and Photos and collapses elsewhere; Mini is icon-only; Expanded always
  shows the plus-and-Upload button. Upload uses the folder icon's tonal
  `accentSoft` background and `accentText` foreground. Search stays below.
  Upload uses the compact 32px size to match the visible top avatar.
  On iOS the accent picker hides the unsupported wallpaper color option;
  the accent subtitle, swatch and selection always reflect the seed color.
  Upload's width, padding and label opacity interpolate over `NooMotion.base`.
  A shared shell animation keeps separately mounted tab headers in sync
  during Auto tab changes; reduced motion skips the transition.
  Avatar navigation and its bottom satellite share the bottom bar's frost
  toggle, blur and opacity, including throughout the popup animation.
  The setting is labelled "Frosted glass" and also controls both media
  viewer panels through `FrostedGlassContainer`. Off uses an opaque surface
  without a backdrop filter; On uses the shared blur and tint opacity.
  The multi-select action bar (`NooSelectionBar`) follows it too: the
  screens (Files, Photos, Favorites, and Settings' preview) pass
  `frosted`/`frostedBlur`/`frostedOpacity` from `SettingsController`
  (the `noo/` kit never reads providers), and a frosted bar swaps the solid
  card for a translucent `surface` fill over a `BackdropFilter` blur with no
  drop shadow - the bottom bar's recipe. It's only visible because the
  header slot is transparent while selecting, so rows scroll under it.
  Search stays inside the rail when a bottom avatar occupies the satellite
  (it no longer slides into the satellite slot). The card
  retains hidden tabs, Settings, account switching, Add Account, and Manage
  Accounts. Account controls scroll on short screens. Tap outside, tap the
  close button/avatar, or system Back to close. Reduced motion opens/closes without
  the transition. Drawer gestures are disabled in avatar mode. Standalone
  top bars outside the shell retain `showGeneralDialog` as a fallback.
  `ShellAvatarButton` keeps its vertical-swipe account shortcuts in either
  position. Its onTap override must have a matching tooltip/semantics label.
  Also added
  `NooTopBar.androidTitleTrailing`: Android has no large title to put a
  second search row under the way iOS's `search:` slot does, so an inline
  search bar (`AppTopBar` passes a plain `ShellSearchLauncher()` when
  search isn't in the bottom bar) sits to the title's own right in that
  flexible slot - `Flexible`, not `Expanded`, so the title still shrinks/
  ellipsizes if there's truly no room but doesn't claim more than it needs
  otherwise - instead of the title being replaced by it.
- [`SyncedHeaderScaffold`](../../lib/widgets/synced_header_scaffold.dart) —
  the pull-to-sync `CustomScrollView` header with the persistent sync-status
  chip and pull-to-refresh gesture/spinner. Every screen (including
  `ShareUploadView`/`MoveCopyDestinationPicker`, its last two users) has
  dropped it for a plain `RefreshIndicator` + `CustomScrollView`
  (device-sync status now shows per-row via `NooStatusIcon`/the Offline
  `NooSummaryCard`, not a shared header chip), so the `SyncedHeaderScaffold`
  class itself is now dead code - kept only because the same file's
  top-level `formatBytes` helper is still widely used
  (`files_view.dart`/`favorites_view.dart`/`shell_common.dart`/
  `widgets/details/*`).
- [`SegmentedIconGroup`/`ToggleIconButton`](../../lib/widgets/segmented_icon_toggle.dart)
  and [`SortMenuButton`](../../lib/widgets/sort_menu_button.dart) — the
  Material sort/filter-chip pieces `ShareUploadView`/
  `MoveCopyDestinationPicker` used to mirror Files' old controls row with.
  Both destination pickers dropped that whole row (they only ever browse
  folders, so sort/hidden/scope/type-filter/grid controls don't apply), so
  these two files are now dead code too - `Breadcrumbs` is the only shared
  widget promoted to noo styling instead of removed, since Files' own
  `FileBreadcrumbRow` proved the same trail is still wanted elsewhere.
- [`SeekBarPainter`/`SeekBarPreview`](../../lib/widgets/seek_bar_painter.dart)
  — the four `MediaProgressBarStyle` presets (Default/Wavy/Slim/Squiggly)
  for the non-iOS video player's seek bar, plus a perpetually-animated
  `SeekBarPreview` wrapper used by the Settings style picker so every
  preview always matches the real widget exactly (same painter, just fed
  demo `progress`/`phase` values). Add new seek-bar presets here, not by
  forking the painter.
  iOS uses `IosSeekBar` with `CupertinoSlider` instead and hides the style
  picker. Scrubbing pauses playback temporarily and restores its prior state.
- Chrome inside the media viewer (`file_viewer_screen.dart` — the top bar's
  back button + filename, the bottom action bar, the video transport
  controls) all share one small hand-rolled icon-button pattern
  (`_ActionIconButton`: `InkWell` + `Icon` at a fixed 22px, colored from
  `colorScheme.onSurface` unless overridden) rather than plain `IconButton`s
  — match this instead of adding a bare `IconButton` in that screen, since a
  default-styled one visibly stands out against the rest (this was a real
  bug: an unstyled back button read as "too large" next to everything else).
- A title/label that might overflow a fixed-width chrome bar (e.g. the media
  viewer's filename) should use `_MarqueeTitle`-style logic — measure with
  `TextPainter` first and only switch to a scrolling `Marquee` when the text
  actually doesn't fit, rather than marqueeing unconditionally.
- Icons: prefer `Icons.*_rounded` (matches the rest of the app) or
  `material_symbols_icons` where Material Symbols are already in use; avoid
  mixing in the sharp/outlined default set.

## Conventions

- No hardcoded colors for anything themeable — pull from
  `Theme.of(context).colorScheme`, not `Colors.blue` etc. (per-file-type
  icon tinting in `files_view.dart`'s `_getIconColor` is the one deliberate
  exception, since those colors are content-identity cues, not theme).
- Use `colorScheme.surfaceContainer*`/`onSurfaceVariant` tokens for
  elevation/secondary text rather than manual opacity on black/white.
- **Launch/loading screen** (`_SplashView` in `main.dart`, shown while the
  session restores) is the exception: it shows `NooLogoLoader`
  (`widgets/noo/core/noo_logo_loader.dart`) — the full-color, transparent
  `assets/icon/app_logo.png` with the website's logo animation (balls
  shooting through the logo's "pipes", ported from noo.ayushya.dev's
  `logo-anim.js`) looped as the loading indicator, still under reduced
  motion. It continues straight from the Android launch splash
  (`values-v31` `windowSplashScreenAnimatedIcon` = `drawable-*/splash_icon.png`,
  the same logo at 116dp on `@color/splash_background`, which is
  `NooColors.light/dark.bg`), so keep the loader's size (112 wide) and the
  splash icon's in step. The **sign-in screen** (`LoginView`) loops the same
  widget as its brand mark, with `semanticLabel: null` so screen readers
  don't announce it as loading.
- **Anywhere else the app shows its own icon in-app** (the lock screen)
  uses `assets/icon/app_icon_monochrome.png` — a plain white
  silhouette on transparent, tinted via `ColorFiltered(colorFilter:
  ColorFilter.mode(colorScheme.onSurface, BlendMode.srcIn), ...)` so it
  reads correctly in both light and dark mode. Never the full-color
  `app_icon.png`/adaptive-icon assets for in-app UI — those are for the
  launcher icon only. The launcher icon is maintained by hand from an
  IconKitchen export (`mipmap-*` in `android/app/src/main/res`); there is no
  generator step. `assets/icon/app_icon_monochrome.png` is deliberately a
  tightly-cropped glyph — a white silhouette of the lowercase-n logo source,
  fitted to ~340px on a 432px canvas (unlike the launcher's safe-zone-padded monochrome
  layer), so it renders at a sensible size at 72-80px.

## Text/markdown viewer

`MediaTextPreview` is an editable monospace `TextField` padded clear of the status bar, top bar and action bar; every text file opens read-only (plain text as-is, Markdown rendered) and follows Edit -> Save: an Edit/Preview toggle and, once dirty, a Save button live in the viewer's top bar as round icon-only `NooButton`s (`iconOnly`, 36px; a lone button is primary, with two Edit/Preview is secondary and Save primary; Save becomes a primary circle with a spinner while it saves). Offline copies are read-only with no buttons. The preview owns the text, the editing mode and the save; a `TextPreviewController` (owned by `FileViewerScreen`, passed to `MediaTextPreview`) mirrors that state out so the screen's top bar can draw - and trigger - the buttons, which keeps the preview's widget tree unchanged. `NooPersonAccessRow.trailing` replaces the owner label/permission pill (used by share-search results). Sheets whose close button lives in `showNooSheet` children must pop via a `Builder` context, not the caller's.

`showNooSheet` insets its body by the keyboard (`viewInsets.bottom`) so focused fields stay visible; the body's widget structure must not change when the keyboard opens, or the sheet content is rebuilt and loses focus.

Markdown files (`.md`/`.markdown`) in `MediaTextPreview` open rendered via `flutter_markdown_plus` (`Markdown`, styled from Noo tokens in `_markdownStyle`), with the same Edit/Preview toggle in the viewer's top bar (hidden for read-only offline copies). Other text files go straight to the editor.

`ShareSheet`: focusing the people search field does not scroll; once the user types, `_revealPeopleSection` animates the "Share with people" section (keyed by `_peopleKey` on the `NooShareSection`, not the inner column) to just below the sheet's top edge with a small gap.

## Wide tablet layout notes

- The wide tablet branch in `main.dart` is wrapped in `SafeArea` so tablets keep
  system bars clear of the sidebar; the sidebar has no divider between pinned
  and hidden tabs.
- Tablet Settings keeps categories in a sidebar with a compact account card;
  the selected category renders inline in the right pane. Phone categories
  continue to push a separate screen.
- Settings that don't apply in wide-tablet (Appearance nav options,
  Swipe on a file) show a `NooInfoNote` via `SettingsSection.notice`.
- Mobile-layout grids (Files, Favorites, move/copy picker, share upload,
  Photos) take their column count from `NooLayout.gridColumns` (min tile
  width, never below the phone count), so wider phone-layout windows get
  more columns rather than a few huge tiles.

Tablet sidebar layout uses a 600dp minimum shortest window side, regardless of
orientation. Portrait iPads and Android tablets therefore keep the sidebar;
landscape phones and narrow split-screen windows retain phone navigation.

On a partially open Android foldable the tablet layout's two columns (sidebar | content,
in the shell and in tablet Settings) split at the fold instead: both pass
`NooLayout.foldSplitWidth(context)` (called above their `SafeArea`) as
`NooSidebar.width`. Only a vertical fold/hinge counts, so a Pixel Fold held in
book posture splits 50/50 and rotated (fold horizontal) keeps the normal
sidebar. Fully open (`postureFlat`) and unknown postures use the standard tablet
sidebar and default popup placement. Every dialog and sheet passes `anchorPoint:
NooLayout.popupAnchor(context)` so it opens on the right-hand screen, over the
content - Flutter keeps popups to one side of a fold and otherwise picks the
top-left one. New `showDialog`/`showModalBottomSheet`/`showGeneralDialog`
calls must pass it too (`showNooSheet`/`showNooDialog` already do). Android
reports folds in `MediaQuery.displayFeatures`. iOS 27.1 UIHingeInteraction updates feed IosHingeLayout through a method channel. Partially open Duo tablet windows split 50/50; fully open windows use the normal tablet sidebar. Folded phone-sized windows use phone navigation. Older iOS versions default to the normal responsive layout.

About is the last Settings category. `SettingsAboutSection` reads installed
version, build number and application identifier through `package_info_plus`,
so release build overrides appear correctly without hardcoded version text.

The tablet Search toolbar is wrapped in `SafeArea` when used as a route's
app bar, keeping its field and Close action below the system status bar.

File tile grids share `NooLayout.fileGridDelegate`: columns derive from the
actual content-pane width (220dp maximum tile width), and row heights reserve
the thumbnail plus scaled name/meta text. Tablet file tables collapse the date
column below 600dp and the second metadata column below 420dp of available pane
width, sharing widths between header and
rows. PDF viewer top-bar space stays reserved when controls hide. About links
open the website, GitHub repository and privacy policy in the external browser.

Selection bars use the actual content-pane width: compact panes show only
the icons that fit, with the rest in More; wide panes measure labels before
choosing the inline actions. The selection count truncates rather than overflow.

Tablet shell sidebars group tab rows in a surface card, put Search below the
account card, and pin quota/Settings at the bottom. `TabletAccountMenu` expands
inline with AnimatedSize and a rotating chevron for account switching and
Add/Manage controls. Tablet Settings uses a category sidebar with a compact
account card, showing the selected section in a rounded content pane with a
short fade/slide transition; phones retain pushed category screens. Both
transitions respect reduced-motion settings. Sidebar widths adapt from 200
to 256dp as window width grows.

Tablet content panes use the theme surface2 tone, including pinned filter headers, to preserve rounded top corners and contrast with surface-colored tiles. Panes fill their allocated width; photo grids derive tile counts from their actual sliver width. Settings category headings appear only in the toolbar, while distinct subsection headings remain.

Tablet Settings hides bottom-navigation/menu/avatar-position/search-placement controls, upload-button style, swipe-action category, and bottom-tab tap-to-scroll preference. Frosted glass remains available for media viewer panels. Phone preferences stay saved when their controls are hidden.

Pointer selection: NooPointerSelection tracks Flutter mouse presence and trackpad events across platforms. Selectable file rows, tables, tiles and photos expose separate checkboxes when pointer input is available. Checkbox taps toggle selection without opening content. Offline and single-file picker restrictions are preserved; touch-only long press behavior is unchanged. Trackpads without mouse presence are detected on first use, as Flutter has no universal attached-trackpad enumeration.

For iOS apps running on Apple silicon Mac, SceneDelegate installs a UIKit context-menu interaction (UIKit delivers Mac secondary clicks through this path rather than tap recognizers) and sends logical coordinates through dev.ayushya.noo/secondary_click. MacSecondaryClick converts them to an isolated secondary pointer sequence so existing hit testing and row/card overflow handlers work. The workaround is Mac-only; native Android/iPad events are unchanged (Flutter issue #183094).

The desktop/tablet shell toolbar shows a refresh icon before Upload (and on tabs without upload). Per-tab TabRefreshScope keys invoke the same RefreshIndicator callback as pull-to-refresh, preserving folder context, Offline reload and sync behavior.

DropPreparationOverlay uses themed surface2 and foreground colors, a live-region
preparation label, and an indeterminate spinner while native file providers stage
an incoming drop. Its modal barrier prevents changing destinations mid-preparation.

- **Sheet zoom-out.** While a `showNooSheet` bottom sheet is open on a phone the
  page beneath shrinks to 91% with a 28px corner radius, on black, and grows
  back as the sheet closes (`SheetZoom` in `widgets/noo/overlays/sheet_zoom.dart`).
  `showNooSheet` passes the route a dedicated `AnimationController`
  (`transitionAnimationController`), so the zoom follows the sheet's own
  entrance/exit - including dragging it down to dismiss. The page side is
  `ZoomOutOnSheet`, wrapped around every route by `AppTheme`'s
  `_ZoomAwareTransitions` (a sheet is a route above the page, so scaling
  the navigator would scale the sheet too); `MaterialApp.builder` puts black
  behind the navigator. Skipped on tablet-class layouts and with reduced
  motion. A new sheet should use `showNooSheet` to get it; a bare
  `showModalBottomSheet` won't zoom.

