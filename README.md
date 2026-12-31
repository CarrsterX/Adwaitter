# Adwaitter

[![License: BSD-3-Clause](https://img.shields.io/badge/License-BSD_3--Clause-blue.svg)](https://github.com/CarrsterX/Adwaitter/blob/alpha/LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Linux%20%7C%20Windows%20%7C%20Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Web-blue)](https://flutter.dev)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20the%20project-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/carrster)

Cross-platform **GNOME Adwaita UI** widget library and design system for Flutter (`package:flutter/widgets.dart`), built with **zero external dependencies**, zero dependency on Material or Cupertino, and **100% pure Dart/Flutter** — compatible with Linux, Android, iOS, macOS, Windows, and Web/WASM.

> **Requirements:** Flutter `>= 3.50.0`. Native desktop multi-window in `libadwaitter` uses Flutter's public multi-view APIs directly (no `flutter config --enable-windowing` flag required).
>
> **Known Issue (KDE Plasma / KWin Wayland):** Some Flutter `3.50.x` builds fail to initialize the OpenGL context on secondary windows under KDE/KWin Wayland (`Failed to setup compositor shaders, unable to make OpenGL context current`), causing child windows to render transparent. **Flutter `3.50.1`** works reliably on both GNOME and KDE Plasma.
>
> **Support for Apple Devices:** Help fund a MacBook Pro on [Ko-fi](https://ko-fi.com/carrster) to build, test, and maintain native macOS & iOS support for the Libadwaitter ecosystem.

## Related Packages & Example App
- **[Libadwaitter](https://github.com/CarrsterX/Libadwaitter)**: Full GNOME, Windows, Android & Web integration suite (`Adwaitter` + native platform bridges + 6 pre-built universal GNOME views).
- **[Adwaitter_Icons](https://github.com/CarrsterX/Adwaitter_Icons)**: Official GNOME Adwaita symbolic and full-color icons packaged for Flutter.
- **Example App (`Adwaitter Demo`)**: The interactive demo app showcasing all `adwaitter` widgets and pre-built views is hosted in the [`libadwaitter` repository (`example/`)](https://github.com/CarrsterX/Libadwaitter/tree/alpha/example).

---

## Showcase

### Adaptive Desktop & Mobile (Dark & Light)

| Desktop (Dark) | Desktop (Light) |
| :---: | :---: |
| ![Adwaitter Desktop Dark](https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_desktop_home.png) | ![Adwaitter Desktop Light](https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_desktop_home_light.png) |

| Mobile (Dark) | Mobile (Light) |
| :---: | :---: |
| <img src="https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_mobile_home.png" alt="Adwaitter Mobile Dark" width="280" /> | <img src="https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_mobile_home_light.png" alt="Adwaitter Mobile Light" width="280" /> |

### Android Predictive Back Gestures

Smooth spring-physics predictive back gestures across both nested views (`AdwNavigationSplitView` / `AdwNavigationView`) and modals (`AdwBottomSheet` / `AdwDialog`):

| Views & Navigation | Modals & Bottom Sheets |
| :---: | :---: |
| <img src="https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_android_predictive_back_views.gif" alt="Android Predictive Back Views" width="280" /> | <img src="https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_android_predictive_back_modals.gif" alt="Android Predictive Back Modals" width="280" /> |

### Native Adwaita Animations & Haptic Feedback

Built-in spring simulations (`AdwSpringParams`), Libadwaita easing curves, and native **haptic feedback** on switches, sliders, and gestures on supported platforms (Android/iOS):

**Tab View (`AdwTabView` & `AdwTabBar`)**

![Adwaitter Tab View Animations](https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_animation_tabview.gif)

**Navigation View & Modals (`AdwNavigationView` & `AdwDialog`)**

![Adwaitter Navigation and Modals](https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_animation_navigation_modals.gif)

**Carousel & Switches (`AdwCarousel` & `AdwSwitch`)**

![Adwaitter Carousel and Switches](https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_animation_carousel_switches.gif)

### Integrated Menus & Text Selection

Pure-Flutter GNOME-styled popovers, context menus, and touch text selection toolbars with OSD magnifier:

| Desktop Popovers & Menus | Mobile Text Selection & Menus |
| :---: | :---: |
| ![Adwaitter Desktop Menus](https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_desktop_system_menus.png) | <img src="https://raw.githubusercontent.com/CarrsterX/Adwaitter/alpha/doc/screenshots/adwaitter_mobile_system_menu.png" alt="Adwaitter Mobile Menus" width="280" /> |

---

## Quick Start (UI Counter Generator)

Replace Flutter's default Material counter app (`lib/main.dart`) with a pure Adwaita counter starter in one command:

```bash
dart run adwaitter:setup
```

Options:
- `--title <name>`: Custom window and header bar title (defaults to `pubspec.yaml` `name`).
- `--dry-run`: Preview changes without writing files.
- `--no-backup`: Skip creating `lib/main.dart.bak`.

## Component Highlights

- **Layout & Windows**: `AdwApplication`, `AdwWindow`, `AdwHeaderBar`, `AdwWindowTitle`, `AdwToolbarView`, `AdwWindowControls`, `AdwClamp`, `AdwClampScrollable`, `AdwWrapBox`, `AdwBreakpointBin`, `AdwMultiLayoutView`.
- **Navigation**: `AdwNavigationView`, `AdwNavigationSplitView`, `AdwOverlaySplitView`, `AdwSidebar` / `AdwSidebarItem`, `AdwTabView` / `AdwTabBar` / `AdwTabOverview`, `AdwViewSwitcher`, `AdwPathBar`, `AdwCarousel`.
- **Controls & Containers**: `AdwButton`, `AdwButtonContent`, `AdwSplitButton`, `AdwToggleGroup`, `AdwEntry`, `AdwSearchBar`, `AdwDropdown`, `AdwSlider`, `AdwSwitch`, `AdwCheckbox`, `AdwRadio`, `AdwCard`, `AdwLinkedBox`, `AdwOsdSurface`, `AdwPreferencesPage`, `AdwPreferencesGroup`, `AdwActionRow`, `AdwExpanderRow`, `AdwEntryRow` / `AdwPasswordEntryRow`, `AdwComboRow`, `AdwSpinRow`, `AdwSwitchRow`, `AdwButtonRow`, `AdwStatusPage`.
- **Display & Specialized Atoms**: `AdwAvatar`, `AdwEmblem`, `AdwSpinner`, `AdwProgressBar`, `AdwLevelBar`, `AdwItemView`, `AdwTerminalView`, `AdwSourceView`, `AdwMarkdownView`, `AdwWaveform`, `AdwZoomView`.
- **Overlays & Dialogs**: `AdwDialog`, `AdwAlertDialog`, `AdwAboutDialog`, `AdwPreferencesDialog`, `AdwShortcutsDialog`, `AdwBottomSheet`, `AdwBanner`, `AdwToastOverlay`, `AdwPopoverSurface`, `AdwContextMenu`, `AdwTooltip`.
- **Core & Shortcuts**: `AdwShortcutScope`, `adwPrimaryActivator`, `addAdwShortcut`, `addAdwZoomShortcuts`, `adwDefaultShortcut`.

## Keyboard Shortcuts & Focus

When building an app from scratch with `adwaitter`, wrap each top-level view or screen in a **single `AdwShortcutScope`** rather than attaching separate `Focus` widgets to individual actions:

```dart
AdwWindow(
  headerBar: const AdwHeaderBar(
    titleWidget: AdwWindowTitle(title: 'My App'),
  ),
  child: AdwShortcutScope(
    debugLabel: 'MainView',
    bindings: {
      adwPrimaryActivator(LogicalKeyboardKey.keyN): _createNew,
      adwPrimaryActivator(LogicalKeyboardKey.keyF): _openSearch,
    },
    extraShortcuts: customShortcuts,
    child: const MyContent(),
  ),
)
```

- **Pure Flutter, all platforms:** Uses only Flutter's shortcut and focus APIs (no native channels required).
- **Platform-aware modifiers:** `adwPrimaryActivator(...)` maps to `Cmd` on macOS and `Ctrl` on Linux, Windows, Android, and Web.
- **International zoom support:** `addAdwZoomShortcuts(...)` handles standard, shifted `+`, and numpad variants.
- **Automatic focus recovery:** Closing `AdwDialog` or `AdwPopover` restores focus back to the active `AdwShortcutScope`, without stealing focus from `EditableText` inputs.
- **Documenting shortcuts:** Pair your scope with `AdwShortcutsDialog` to display a GNOME-style keyboard shortcuts overlay.

## Pure-Flutter Platform Behavior

`Adwaitter` requires **no native plugins** and works out of the box on all 6 Flutter platforms using Flutter's built-in APIs:
- Automatic light/dark theme detection, status bar and navigation bar icon contrast (`SystemUiOverlayStyle`), edge-to-edge safe areas, and haptic feedback.
- Built-in accessibility support (`Semantics`, keyboard navigation, focus rings, reduced motion, and Web CSS Media Queries).
- Need native OS bridges (Linux GTK3 CSD, Windows Win11 Snap Layouts & DWM, multi-window, XDG/Win32/SAF Portals, Drag & Drop, System Tray, MPRIS2/SMTC, Polkit/UAC, PTY, Storage, or 6 pre-built universal GNOME views)? Use **[libadwaitter](https://github.com/CarrsterX/Libadwaitter)**, which re-exports `adwaitter` and provides native Linux, Windows, Android, and Web/WASM integrations automatically.

## Known Limitations

- **Mobile Web — Browser Edge Back/Forward Gestures (Browser Sandbox Limitation):** On mobile web browsers (Chromium/Brave/Chrome on Android 14+, Safari on iOS), swiping from the physical left/right screen edges is owned by the browser/OS for Back/Forward history navigation (including Chromium's cached page-snapshot transitions). Web platforms do not allow Flutter Web / JS / CSS to disable or intercept these edge gestures or access native predictive-back progress events.
  - To prevent conflicts or double-pop behavior, `AdwNavigationView` excludes a `72px` safe zone on both screen edges on Web; users can swipe back smoothly from the center area of the view or use the `AdwHeaderBar` back button. Native Android builds are unaffected and support Android 14+ Predictive Back natively.

## ❤️ Support the Project

Adwaitter is built out of passion for Linux, GNOME, and helping the Flutter community create native-feeling cross-platform apps. While this project is free and open source, any support goes a long way toward keeping development active, maintaining all platforms, and bringing native macOS & iOS support to life.

[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20the%20project-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/carrster)

## License

* **Library Code**: Licensed under the **BSD 3-Clause License (`BSD-3-Clause`)**. See [`LICENSE`](https://github.com/CarrsterX/Adwaitter/blob/alpha/LICENSE).
* **Typefaces (`assets/fonts/`)**: `Adwaita Sans` and `Adwaita Mono` are licensed under the **SIL Open Font License 1.1 (`OFL-1.1`)**. See [`assets/fonts/OFL.txt`](https://github.com/CarrsterX/Adwaitter/blob/alpha/assets/fonts/OFL.txt) and [`THIRD_PARTY_NOTICES.md`](https://github.com/CarrsterX/Adwaitter/blob/alpha/THIRD_PARTY_NOTICES.md).
