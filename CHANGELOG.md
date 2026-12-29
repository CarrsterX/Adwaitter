## 1.0.0-alpha.31

- **Architecture**: Decoupled remaining platform bridges to keep `adwaitter` 100% pure UI, centralized colors/localization strings, and enabled stricter lints.
- **Tab Overview & Carousel**: Replaced stale raster snapshots with live vector `thumbnailBuilder` rendering, fixed rotation/padding transitions and close pre-paint flicker, relaxed card aspect ratios for mobile landscape/portrait, restored touch scrolling inside nested scrollables, added same-axis edge handoff (`allowLongSwipes`), and kept `AdwCarousel` state intact when toggling navigation buttons.
- **Navigation & Overlays**: Added mouse back/forward navigation, popover side arrows, and `AdwDrilldownMenu` predictive back; fixed rapid consecutive predictive back gestures leaving departing routes stuck; fixed `AdwNavigationView` allowing parent dialog dismissal when stack length `<= 1`; added `AdwButtonDefaults` and aligned `AdwAlertDialog` button sizing and window dragging.
- **UI & Formatting**: Restored `AdwHeaderBar` back chevron size, delegated top `SafeArea` in split views for raised headers, and formatted the codebase with `dart format`.

## 1.0.0-alpha.30

- **Breaking (alpha)**: Defaulted `AdwSubWindowManager.nativeWindowingEnabled` to `false` (prioritizing runtime stability and avoiding global `isWindowingEnabled = true`); added optional `AdwApplication.enableNativeWindowing` opt-in parameter.
- **Breaking (alpha)**: Encapsulated internal Flutter windowing types (`WindowController`, `PopupWindowController`, `BaseWindowController`, `AdwPopupWindowEntry`) behind `AdwSubWindowHandle.isNativeWindow` and package-internal helpers via `show` exports.
- **Breaking (alpha)**: Unified `AdwSplitButton.label` from `Widget?` to `String?` (matching `AdwButtonContent`, `AdwSplitButtonMenuItem`, and `AdwPopoverMenuItem`).
- **Architecture & FDD cleanup**: Promoted `AdwDrilldownMenu`, `AdwPageHeader`, `AdwKeycap`, `AdwSearchEntry`, and `AdwSearchResultsView` to public atoms; fixed layer inversions (`core/` → `widgets/`, `controls/` → `navigation/`); extracted shared glyph painters (`adw_glyphs.dart`); replaced `_AdwMiniSpinner` with `AdwSpinner`; added platform-aware `adwPrimaryModifierLabel` and `adwFormatShortcut` helpers; split oversized widgets (`adw_tab_view`, `adw_text_selection`, `adw_item_view`, `adw_terminal_view`) into `part` files.
- **Localization**: Migrated `AdwLocalizations` to standard `.arb` files (`adw_en.arb`, `adw_es.arb`) with `flutter gen-l10n` and excluded generated files in `analysis_options.yaml`.
- **IME / IBus (Linux)**: Enabled desktop `TextInput` composing/preedit and cursor popup positioning in `AdwTerminalView` (avoiding duplicate `event.character` commits), and ignored `Tab` during active IME composition in `AdwSourceView`.
- **Fixes & polish**: Added `hasWarning`/`hasError` styling on `AdwEntryRow`, nested `DefaultTextEditingShortcuts` inside `defaultShortcuts` in `AdwPopover`, prevented item shift on selection and marquee autoscroll issues, reset disabled button hover, tokenized colors/curves, and made `AdwSearchBar.placeholder` and `AdwTabButton.onPressed` nullable.

## 1.0.0-alpha.29

- Fixed Web two-finger trackpad swipe-back hierarchy across `AdwNavigationPageRoute`, `AdwCarousel`, and `AdwZoomView`: ignored hidden background/offstage carousels, prevented momentum-tail pops, respected zoom pan/pinch and `Ctrl+scroll`, avoided touch gesture conflicts, and tuned sensitivity/release timing (`140ms`).
- Dismissed active `AdwPopover` overlays automatically when their parent window loses focus.
- Added global `AdwWindowControlButton.iconResolver` hook for optional host OS window-control glyphs.
- Aligned split-view sizing (`AdwNavigationSplitView`, `AdwOverlaySplitView`), popover menu border radius, and `AdwDialog` spring settle behavior.

## 1.0.0-alpha.28

- Deferred `setState` in `AdwScrollbar` during frame layout/paint callbacks.
- Prevented stale active window state on Windows startup in `AdwWindow` and stacked `AdwAlertDialog` action buttons vertically.

## 1.0.0-alpha.27

- Added public `AdwShortcutScope` atom along with `adwPrimaryActivator`, `addAdwShortcut`, `addAdwZoomShortcuts`, and `adwDefaultShortcut` for pure-Flutter cross-platform keyboard shortcuts and focus retention.
- Restored parent focus automatically when closing `showAdwDialog`, `showAdwPopover`, and `AdwTabOverview`.
- Added `Escape` key handling inside `AdwTabOverview` (closes search first when active, otherwise closes the tab grid) with dedicated overview focus management.
- Wired `AdwToggleItem.tooltip` to `AdwTooltip` and `Semantics.label` inside `AdwToggleGroup`.
- Changed `AdwLocalizationsDelegate.load` to return `SynchronousFuture` so `AdwApplication` renders on the first frame without a blank startup frame.
- Fixed `AdwItemView` stationary touch press-and-hold not opening `itemContextMenuBuilder` when `onItemDragStart` is `null`.
- Fixed `AdwCarousel` allowing `PageView`'s internal `Scrollable` to consume ignored `PointerScrollEvent` inertia and cancel `animateToPage` transitions (and reset external scroll cooldown on `jumpToPage`).
- Documented the `AdwShortcutScope` architecture in Dartdoc and `README.md`.

## 1.0.0-alpha.26

- Localized empty-search strings (`noResultsTitle`, `noResultsDescription`) in `AdwLocalizations`, `AdwShortcutsDialog`, and `AdwPreferencesDialog`.
- Dismissed active Android IME focus on app pause/hidden in `AdwWindow` so virtual keyboard space is never left reserved when switching apps.

## 1.0.0-alpha.25

- Wrapped `AdwNavigationView` and `AdwTabOverview` with `PopScope` so the Android system back button respects view/grid hierarchy before closing routes.
- Clamped `AdwPopover` overlay positioning and sizing within `MediaQuery.viewPaddingOf(context)` safe bounds on Android (portrait and landscape).
- Compensated Linux GTK3 CSD `FlView` origin offset in `AdwPopover` arrow alignment via `AdwNativeWindowController.getViewOrigin`.
- Moved `AdwSwitch` Android haptics to pure Dart `HapticFeedback.lightImpact()` and upgraded `AdwItemView` touch hold-to-drag haptic to `mediumImpact()`.
- Added optional `highContrast` override on `AdwApplication`, high-contrast track styling on `AdwProgressBar`, `.osd` `loading`/`progress` slot on `AdwToolbarView`, and `enabled`/`checked` on `AdwPopoverMenuItem`.

## 1.0.0-alpha.24

- Fixed Android release navigation freeze caused by duplicate `GlobalKey` in `AdwNavigationSplitView`.
- Fixed landscape `SafeArea` margin between docked sidebar and content in `AdwOverlaySplitView`.
- Added `AdwSearchBar` reusable results mode (`showResults`, `results`, `emptyQueryText`) and `AdwSubWindowManager.openWindow` `delegateSafeAreaToChild = true` default.

## 1.0.0-alpha.23

* **Localization & Neutrality**: Added configurable `AdwAboutDialogLabels` (details, legal, credits, what's new, clipboard toast) and `searchPlaceholder` on `showAdwPreferencesDialog`, keeping English defaults in the library.
* **Touch & Scrollbar**: Updated `AdwScrollbar` to use a 50ms tap-and-hold gesture on touch devices (illuminating without expanding) so Android's edge back gesture is never intercepted, while preserving immediate mouse drag.
* **OSD & Controls**: Added `isCircular` support on `AdwButton.osd` for floating circular OSD controls.

## 1.0.0-alpha.22

* **Web Touchpad & Carousel/ZoomView**: Added 1:1 `PointerScrollEvent` drag tracking on Web (`kIsWeb`) in `AdwCarousel` and `AdwZoomView` so two-finger touchpad swipes follow the gesture smoothly and strictly respect `allowLongSwipes: false`, without affecting desktop `PointerPanZoom` or mobile touch.
* **Touch Swipe-Back**: Rejected leftward drags early in `_AdwSwipeBackGestureRecognizer` so `AdwZoomView` / `AdwCarousel` forward swipes on page `0` are never stolen by swipe-back.

## 1.0.0-alpha.21

* **Mobile Edge-to-Edge & System Bars**: Unified Android/iOS status-bar and navigation-bar coloring across raised `AdwHeaderBar`, `AdwToolbarView`, `AdwWindow`, `AdwBottomSheet`, `AdwDialog` (bottom-sheet mode), and `AdwOverlaySplitView` (including bottom collapsed mode), with `AdwBottomInsetConsumer(enabled: ...)` preserving widget tree depth when toggling the virtual keyboard.
* **Gesture Hierarchy & Predictive Back**: Fixed `AdwCarousel` and `AdwZoomView` boundary swipe-back yielding to `AdwNavigationView` on Android 3-button navigation; added vertical drag-to-hide and modal-scrim absorption to `AdwOverlaySplitView` bottom mode; fixed `AdwBottomSheet` predictive back and overscroll handoff with nested `Scrollable` / `AdwOverlaySplitView` overlays.
* **UI Atomicity & HeaderBar**: Fixed `AdwHeaderBar` wrapping non-`String` interactive `title` widgets in `IgnorePointer`, added `AdwToggleStyle.osd`, `AdwStatusPage.compact` / `AdwPageHeader.compact`, and native `AdwSidebar` section title/divider styling.

## 1.0.0-alpha.20

* **File Manager & Navigation Widgets**: Added `AdwPathBar` (breadcrumbs, location editing, inline search, configurable full-width `maxWidth`), `AdwItemView` & `AdwItemViewController` (virtualized grid/list, zoom, multi-select, marquee, keyboard/touch/trackpad context menus, scroll preservation, and clean grid↔list reset), and `AdwTabBottomBar`.
* **`AdwTabOverview` & `AdwNavigationSplitView`**: Fixed open/close flicker, centered grid with left-aligned lower rows, visible circular close button, smooth reflow animation on tab close, new-tab morph from exact grid slot, top status-bar `SafeArea`, and state preservation across desktop↔mobile transitions.
* **Dialogs, HeaderBar, Toast & Android Back**: Added extensible sections/subpages to `AdwAboutDialog`, compact shrink-wrap sizing for `AdwDialog`, universal window drag/double-click on `AdwHeaderBar`, `AdwColorScheme.subtleIconForeground`, fixed dismissed `AdwToastOverlay` blocking bottom taps, enabled `AdwDesktopSettings` on Windows, and delivered nested `PopScope` callbacks on `AdwNavigationTransition.didPopRoute()`.

## 1.0.0-alpha.19

* Removed Flutter-side corner-wedge `BoxShadow` in `AdwApplication` in favor of the native GTK3 CSD shadow atlas.

## 1.0.0-alpha.18

* Added Windows 11 Snap Layouts support and toggle on `AdwWindowControls` (`AdwWindow`, `AdwSubWindow`, `AdwWindowControls`).

## 1.0.0-alpha.17

* Fixed Linux GTK3 CSD corner shadow wedges in `AdwApplication` and prevented transient layout overflow in `AdwToolbarView`.

## 1.0.0-alpha.16

* Updated `AdwStyleManager`, `AdwSubWindow` (including platform IO/stub), and `AdwWindow` with mobile/desktop window rules and tests.

## 1.0.0-alpha.15

* Aligned version with `libadwaitter` (`1.0.0-alpha.15`).

## 1.0.0-alpha.14

* **Zero Idle CPU & Linux CSD Alignment**: Removed redundant Flutter-side Linux shadow padding in `AdwApplication` (delegating shadow extents to native GTK3 CSD), gated hidden/minimized windows and inactive tabs/search bars/preferences pages with `TickerMode`, and paused text cursors when the window is inactive.
* **Animation, Scrolling & Resize Performance**: Eliminated per-frame widget rebuilds in `AdwSpinner`, `AdwProgressBar`, and `AdwOverscrollIndicator`, stabilized `AdwNavigationSplitViewScope` callbacks to prevent full sidebar rebuilds during window resize, guarded `AdwScrollbar` metrics updates, and added `RepaintBoundary` isolation across panes, cursors, and animated widgets.

## 1.0.0-alpha.13

* **Window-Level Toast Overlay**: `AdwWindow` now automatically provides a window-level `AdwToastOverlay` when no ancestor overlay exists, ensuring toasts persist across page navigation.
* **Android Keyboard & `AdwSpinRow` Fix**: Kept `AdwBottomInsetConsumer` and `AdwToolbarView`'s `_BottomInsetPadding` unconditionally mounted when `inset == 0` so opening the Android virtual keyboard never remounts pages or drops focus; migrated `AdwSpinRow` to `AdwEditableText` + `TextFieldTapRegion` with fixed-width input.
* **Focus Ring Consistency**: Suppressed the blue `:focus-visible` ring on pointer taps in `AdwButton` (ring now appears only on keyboard navigation).

## 1.0.0-alpha.12

* **Mobile Web & Adaptive Dialogs**: Kept `AdwDialog` in centered floating mode on wide mobile landscape viewports (`width >= 540`) instead of covering the sidebar as a bottom sheet.
* **Web Swipe-Back Safe Zone**: Disabled system predictive-back listeners on Web and added a `72px` edge safe-zone on both screen edges in `AdwNavigationView` to avoid collisions with mobile browser Back/Forward gestures, plus duplicate-pop protection.
* **Carousel Long Swipes**: Fixed `AdwCarousel` `allowLongSwipes` toggle so disabling it strictly clamps touch/mouse swipes to ±1 page.
* Documented mobile Web edge-gesture browser limitations in `README.md` and `doc/navigation.md`.

## 1.0.0-alpha.11

* **Full Paginated `dartdoc` Documentation**: Added `dartdoc_options.yaml` with 8 topic categories (`Layout`, `Navigation`, `Containers`, `Controls`, `Overlays`, `Display`, `Theming & Localization`, `Core`), 8 topic guides under `doc/`, and 100% public API documentation across all 74 exported files (0 warnings, 0 errors on `dart doc --validate-links`).
* **Libadwaita 1.6+ OKLab Color Engine & Centralization**: Implemented pure-Dart `AdwColors.colorMix`, `AdwColors.colorMixTransparent`, `AdwColors.standaloneOklab`, and `AdwColors.standaloneOklabOver` matching GTK4's extended-sRGB compositor; fixed stale accent base colors (`accentYellow`, `accentOrange`, `accentRed`, `accentSlate`) and centralized all widget colors and shadow stacks into `AdwColorScheme` / `AdwColors` (0 hardcoded colors in widgets).
* **Focus Ring & Cleanup**: Suppressed blue `:focus-visible` ring on mouse clicks in `AdwSidebarItem` (ring now appears only on `Tab` / arrow-key navigation, matching GTK4), removed 30 dead legacy widget shim files, and aligned `flutter_lints: ^3.0.0`.

## 1.0.0-alpha.10

* Fixed `README.md` screenshot and GIF URLs to use absolute `raw.githubusercontent.com` links so they render reliably on `pub.dev`.

## 1.0.0-alpha.9

* **Pure Dart/Flutter Architecture**: Removed the native Android plugin from `adwaitter` (now hosted in `libadwaitter`), making `adwaitter` a 100% pure Dart/Flutter UI library with zero native code and zero external dependencies across all 6 platforms.
* **Accessibility, Reduced Motion & Keyboard Navigation**: Added 1:1 GNOME HIG keyboard navigation (`Tab`/`Shift+Tab`/`Enter`/`Space`/arrows, roving tabindex in `AdwSidebarFocusGroup`, global auto-scroll on focus, 2px focus rings), `Semantics` across all interactive widgets, `AdwSpinRow` numeric `EditableText`, Reduced Motion parity, and Web CSS Media Queries (`prefers-reduced-motion`, `prefers-contrast`, `forced-colors`).
* **Mobile System Bar Contrast**: Added automatic `AnnotatedRegion<SystemUiOverlayStyle>` in `AdwApplication` to sync status bar and navigation bar icon brightness with Light/Dark themes.
* **Widget Test Suite & Showcase**: Expanded widget test suite to 60 passing tests and added desktop/mobile screenshots and animation GIFs to `README.md`.

## 1.0.0-alpha.8

* Full Web and WebAssembly (WASM) compatibility: isolated `dart:io` and `dart:ffi` behind conditional imports and replaced direct `Platform` checks with `kIsWeb` / `defaultTargetPlatform`.
* Updated `AdwWindow` and `AdwHeaderBar` to treat Web as a full-viewport surface (square corners, no CSD shadows, no window control buttons).
* Added minimal package example (`example/lib/main.dart`) and `flutter_web_plugins` support for Web plugin registration.

## 1.0.0-alpha.7

* Full Web and WebAssembly (WASM) compatibility: isolated `dart:io` and `dart:ffi` behind conditional imports (`adw_style_platform_*`, `adw_sub_window_platform_*`) and replaced direct `Platform` checks with `kIsWeb` / `defaultTargetPlatform`.
* Updated `AdwWindow` and `AdwHeaderBar` to treat Web as a full-viewport surface (square corners, no CSD shadows, no window control buttons).
* Added `flutter_web_plugins` dependency and updated `AdwaitterDartPlugin.registerWith([Object? registrar])` for Web plugin registration.

## 1.0.0-alpha.2

* Added 1:1 Libadwaita touch and desktop text selection (`AdwTextSelectionControls`, `AdwEditableText`, `AdwInputBounds`): teardrop `cursor-handle`s, horizontal 5-item OSD `popover.touch-selection` bar with non-interactive scroll indicator, vertical `GtkPopoverMenu` on mouse right-click, and crisp `2.0×` vector text magnifier.
* Added Android native bridges in `AdwaitterPlugin.kt` for `ACTION_PROCESS_TEXT` actions with auto-trimmed monochrome/app icons, `Share`, `MediaSession` media notification controls, and interactive system notifications.
* Added native Linux emoji font loading and `AdwSearchBar` / `AdwEntryRow` / `AdwEntry` selection polish.

## 1.0.0-alpha

* Initial pre-alpha release of **Adwaitter**, a pure Flutter GNOME Libadwaita 1.10+ UI widget library and design system (zero Material dependency).
* Complete adaptive Light & Dark themes (`AdwThemeData`, `AdwColorScheme`, `AdwTypography`, `AdwStyleManager`) with GNOME/Android Material You dynamic accent colors and variable-weight `AdwaitaSans` / `AdwaitaMono` fonts.
* Full GNOME Libadwaita widget suite: `AdwApplication`, `AdwWindow`, `AdwHeaderBar`, `AdwToolbarView`, `AdwNavigationView`, `AdwNavigationSplitView`, `AdwOverlaySplitView`, `AdwSidebar`, `AdwTabView`, `AdwViewSwitcher`, `AdwCarousel`, `AdwBottomSheet`, `AdwDialog`, `AdwAlertDialog`, `AdwAboutDialog`, `AdwPreferencesDialog`, `AdwShortcutsDialog`, `AdwPopover`, `AdwContextMenu`, `AdwToastOverlay`, `AdwBanner`, `AdwTooltip`, `AdwSearchBar`, `AdwClamp`, `AdwClampScrollable`, `AdwBreakpointBin`, `AdwWrapBox`, `AdwMultiLayoutView`, `AdwCard`, `AdwOsdSurface`, `AdwLinkedBox`, `AdwActionRow`, `AdwExpanderRow`, `AdwEntryRow`, `AdwComboRow`, `AdwSpinRow`, `AdwButtonRow`, `AdwButton`, `AdwSplitButton`, `AdwToggleGroup`, `AdwDropdown`, `AdwEntry`, `AdwSwitch`, `AdwCheckbox`, `AdwSlider`, `AdwProgressBar`, `AdwLevelBar`, `AdwSpinner`, `AdwAvatar`, `AdwStatusPage`.
* Zero-config Android plugin (`AdwaitterPlugin.kt`): edge-to-edge layout, predictive back gesture support, multi-window detection, Material You accent colors, haptic feedback, and `openUri` / file picker portal handlers.
* Added CLI starter generator (`dart run adwaitter:setup`).
