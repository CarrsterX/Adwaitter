import 'package:flutter/widgets.dart';

import 'adw_colors.dart';

/// System color scheme preference mirroring Libadwaita's `AdwColorScheme`.
///
/// {@category Theming & Localization}
enum AdwSystemColorScheme {
  /// Follow the system default (typically light, unless `prefer-dark` is set).
  defaultScheme,

  /// Prefer dark appearance (`prefer-dark`).
  preferDark,

  /// Prefer light appearance (`prefer-light`).
  preferLight,
}

/// Immutable snapshot of host desktop appearance settings.
class AdwSystemAppearance {
  final AdwSystemColorScheme colorScheme;
  final AdwAccentColor accentColor;
  final bool highContrast;

  const AdwSystemAppearance({
    this.colorScheme = AdwSystemColorScheme.defaultScheme,
    this.accentColor = AdwAccentColor.blue,
    this.highContrast = false,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdwSystemAppearance &&
          runtimeType == other.runtimeType &&
          colorScheme == other.colorScheme &&
          accentColor == other.accentColor &&
          highContrast == other.highContrast;

  @override
  int get hashCode => Object.hash(colorScheme, accentColor, highContrast);
}

/// Optional platform bridge delegate supplying live OS appearance, accent
/// color, emoji font, and window surface integration to [AdwStyleManager],
/// `AdwApplication`, and `AdwWindow`.
///
/// Implemented and registered automatically by `libadwaitter`. When `null`,
/// `adwaitter` falls back to Flutter's `platformBrightness` and standard
/// Adwaita tokens.
///
/// {@category Theming & Localization}
abstract class AdwStyleDelegate {
  /// Starts platform appearance synchronization (event listeners, initial
  /// fetch, and optional system emoji font loading).
  void initialize(AdwStyleManager manager);

  /// Re-queries system appearance or dynamic accent (for example on resume).
  Future<void> refreshSystemAppearance(AdwStyleManager manager);

  /// Keeps the native host window background synchronized with [color]
  /// (used on Android to prevent flashes during surface resize).
  Future<void> setWindowBackground(Color color) async {}

  /// Returns whether the host window is currently in Android multi-window or
  /// desktop window mode (where top status-bar safe area should be suppressed).
  Future<bool?> isInMultiWindowMode() async => null;

  /// Releases platform listeners and channel handlers.
  void dispose() {}
}

/// Central appearance coordinator mirroring GNOME Libadwaita's `AdwStyleManager`.
///
/// Acts as the single source of truth for light/dark theme transitions and
/// system accent color changes. Native OS synchronization is supplied through
/// [delegate] (registered automatically by `libadwaitter`), while standalone
/// `adwaitter` apps gracefully follow Flutter's `platformBrightness` and allow
/// programmatic overrides.
class AdwStyleManager extends ChangeNotifier {
  AdwStyleManager._();

  /// The global default [AdwStyleManager] instance (analogous to `adw_style_manager_get_default()`).
  static final AdwStyleManager instance = AdwStyleManager._();

  static AdwStyleDelegate? _delegate;
  static bool _initialized = false;

  /// Active platform style bridge delegate, or `null` in pure-UI mode.
  static AdwStyleDelegate? get delegate => _delegate;

  /// Registers or replaces the platform style bridge delegate.
  static set delegate(AdwStyleDelegate? value) {
    if (identical(_delegate, value)) return;
    if (_initialized) {
      _delegate?.dispose();
    }
    _delegate = value;
    if (_initialized && value != null) {
      value.initialize(instance);
    }
  }

  AdwSystemAppearance _systemAppearance = const AdwSystemAppearance();
  AdwSystemColorScheme? _colorSchemeOverride;
  AdwAccentColor? _accentColorOverride;
  Color? _customAccentColorOverride;
  Color? _systemDynamicAccentLight;
  Color? _systemDynamicAccentDark;
  bool _hasPlatformBridge = false;

  /// Current appearance reported by the host desktop environment.
  AdwSystemAppearance get systemAppearance => _systemAppearance;

  /// Active color scheme (override if set, otherwise host system preference).
  AdwSystemColorScheme get colorScheme =>
      _colorSchemeOverride ?? _systemAppearance.colorScheme;

  /// Active accent color (override if set, otherwise host system accent color).
  AdwAccentColor get accentColor =>
      _accentColorOverride ?? _systemAppearance.accentColor;

  /// Optional custom accent [Color] override (e.g. Android 12+ wallpaper
  /// dynamic color or a custom app accent). Returns `null` when an explicit
  /// [AdwAccentColor] enum override is active or no dynamic color is present.
  Color? get resolvedCustomAccentColor {
    if (_customAccentColorOverride != null) return _customAccentColorOverride;
    if (_accentColorOverride != null) return null;
    if (_systemDynamicAccentLight == null && _systemDynamicAccentDark == null) {
      return null;
    }
    return isDark
        ? (_systemDynamicAccentDark ?? _systemDynamicAccentLight)
        : (_systemDynamicAccentLight ?? _systemDynamicAccentDark);
  }

  /// Effective resolved accent [Color], combining custom/dynamic colors and
  /// standard [AdwAccentColor] tokens.
  Color get effectiveAccentColor =>
      resolvedCustomAccentColor ?? accentColor.color;

  /// Whether high-contrast mode is enabled on the host desktop.
  bool get highContrast => _systemAppearance.highContrast;

  /// Whether the resolved appearance is dark.
  bool get isDark {
    switch (colorScheme) {
      case AdwSystemColorScheme.preferDark:
        return true;
      case AdwSystemColorScheme.preferLight:
        return false;
      case AdwSystemColorScheme.defaultScheme:
        // In Libadwaita/GNOME, 'default' resolves to light unless dark is explicitly preferred.
        if (_hasPlatformBridge) {
          return false;
        }
        return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;
    }
  }

  /// Centrally overrides the application's color scheme (pass `null` to follow system).
  set colorScheme(AdwSystemColorScheme? value) {
    if (_colorSchemeOverride == value) return;
    _colorSchemeOverride = value;
    notifyListeners();
  }

  /// Centrally overrides the application's accent color (pass `null` to follow system).
  set accentColor(AdwAccentColor? value) {
    if (_accentColorOverride == value && _customAccentColorOverride == null) {
      return;
    }
    _customAccentColorOverride = null;
    _accentColorOverride = value;
    notifyListeners();
  }

  /// Centrally overrides the application's accent with a custom [Color]
  /// (pass `null` to fall back to system/dynamic or [accentColor]).
  set customAccentColor(Color? value) {
    if (_customAccentColorOverride == value) return;
    _customAccentColorOverride = value;
    notifyListeners();
  }

  /// Initializes the registered platform style [delegate], if any.
  static void initialize() {
    if (_initialized) return;
    _initialized = true;
    _delegate?.initialize(instance);
  }

  /// Resets internal state for unit and widget tests.
  @visibleForTesting
  static void resetForTesting({bool clearDelegate = false}) {
    _initialized = false;
    _delegate?.dispose();
    if (clearDelegate) {
      _delegate = null;
    }
    instance._systemAppearance = const AdwSystemAppearance();
    instance._colorSchemeOverride = null;
    instance._accentColorOverride = null;
    instance._customAccentColorOverride = null;
    instance._systemDynamicAccentLight = null;
    instance._systemDynamicAccentDark = null;
    instance._hasPlatformBridge = false;
  }

  /// Refreshes system appearance / dynamic accent from the registered
  /// [delegate].
  void refreshSystemAppearance() {
    _delegate?.refreshSystemAppearance(this);
  }

  /// Keeps the native host window background in sync with [color] via
  /// [delegate].
  static Future<void> syncNativeWindowBackground(Color color) {
    final activeDelegate = _delegate;
    if (activeDelegate == null) return Future<void>.value();
    return activeDelegate.setWindowBackground(color);
  }

  /// Queries whether the host window is in Android multi-window / desktop mode
  /// via [delegate].
  static Future<bool?> queryInMultiWindowMode() {
    final activeDelegate = _delegate;
    if (activeDelegate == null) return Future<bool?>.value(null);
    return activeDelegate.isInMultiWindowMode();
  }

  /// Called by [AdwApplication] when platform brightness changes at the engine level.
  void handlePlatformBrightnessChanged() {
    if (_colorSchemeOverride == null) {
      notifyListeners();
    }
  }

  /// Applies a full system appearance snapshot pushed by a platform [delegate].
  void applyPlatformAppearance({
    required AdwSystemAppearance appearance,
    bool hasDynamicAccent = false,
    Color? dynamicAccentLight,
    Color? dynamicAccentDark,
  }) {
    final Color? nextDynamicLight =
        hasDynamicAccent ? dynamicAccentLight : _systemDynamicAccentLight;
    final Color? nextDynamicDark =
        hasDynamicAccent ? dynamicAccentDark : _systemDynamicAccentDark;

    final bool firstBridgeSync = !_hasPlatformBridge;
    final bool dynamicChanged = nextDynamicLight != _systemDynamicAccentLight ||
        nextDynamicDark != _systemDynamicAccentDark;
    _hasPlatformBridge = true;

    if (appearance != _systemAppearance || dynamicChanged || firstBridgeSync) {
      _systemAppearance = appearance;
      _systemDynamicAccentLight = nextDynamicLight;
      _systemDynamicAccentDark = nextDynamicDark;
      notifyListeners();
    }
  }

  /// Applies updated platform dynamic accent colors (such as Android 12+
  /// wallpaper accents) pushed by a platform [delegate].
  void applyPlatformDynamicAccent({
    Color? light,
    Color? dark,
  }) {
    if (light != _systemDynamicAccentLight ||
        dark != _systemDynamicAccentDark) {
      _systemDynamicAccentLight = light;
      _systemDynamicAccentDark = dark;
      notifyListeners();
    }
  }

  /// Notifies listeners after a platform [delegate] dynamically loads a system
  /// font (such as the Linux color emoji font).
  void notifySystemFontLoaded() {
    notifyListeners();
  }
}
