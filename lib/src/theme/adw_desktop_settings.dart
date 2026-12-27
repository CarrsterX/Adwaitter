import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/widgets.dart';

import 'adw_web_settings_stub.dart'
    if (dart.library.js_interop) 'adw_web_settings_web.dart';

/// Configuration descriptor for desktop animation characteristics and speed factors.
///
/// {@category Theming & Localization}
class AdwAnimationSettings {
  /// Whether animations are enabled globally by the host desktop environment.
  final bool enableAnimations;

  /// Global duration multiplier derived from the desktop environment (e.g. KDE AnimationDurationFactor).
  final double durationFactor;

  /// Name of the active desktop environment detected by the host runner (e.g. GNOME, KDE, XFCE).
  final String desktop;

  const AdwAnimationSettings({
    this.enableAnimations = true,
    this.durationFactor = 1.0,
    this.desktop = 'GNOME',
  }) : assert(durationFactor >= 0.0, 'durationFactor must be non-negative');

  /// Resolves a requested baseline animation [duration] against desktop preferences:
  /// - Returns [Duration.zero] immediately if animations are disabled (Reduced Motion).
  /// - Applies [durationFactor] scaling when custom animation speed is configured.
  Duration resolve(Duration duration) {
    if (!enableAnimations ||
        !durationFactor.isFinite ||
        durationFactor <= 0.0) {
      return Duration.zero;
    }
    if (durationFactor == 1.0 || duration == Duration.zero) return duration;
    final int scaledMs = (duration.inMilliseconds * durationFactor).round();
    return Duration(milliseconds: scaledMs < 0 ? 0 : scaledMs);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdwAnimationSettings &&
          runtimeType == other.runtimeType &&
          enableAnimations == other.enableAnimations &&
          durationFactor == other.durationFactor &&
          desktop == other.desktop;

  @override
  int get hashCode => Object.hash(enableAnimations, durationFactor, desktop);
}

/// Inherited scope propagating [AdwAnimationSettings] down the widget tree.
class AdwAnimationScope extends InheritedWidget {
  final AdwAnimationSettings settings;

  const AdwAnimationScope({
    super.key,
    required this.settings,
    required super.child,
  });

  static AdwAnimationScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwAnimationScope>();
  }

  static AdwAnimationScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(
      scope != null,
      'No AdwAnimationScope found in context. Ensure your app is wrapped with AdwApplication.',
    );
    return scope!;
  }

  @override
  bool updateShouldNotify(covariant AdwAnimationScope oldWidget) {
    return settings != oldWidget.settings;
  }
}

/// Parsed representation of the desktop shell's window decoration button layout
/// (`org.gnome.desktop.wm.preferences` `button-layout`, e.g. `:minimize,maximize,close` or `:close`).
class AdwWindowButtonLayout {
  final List<String> startButtons;
  final List<String> endButtons;

  const AdwWindowButtonLayout({
    this.startButtons = const <String>[],
    this.endButtons = const <String>['minimize', 'maximize', 'close'],
  });

  static const Set<String> _supportedTokens = {'minimize', 'maximize', 'close'};

  factory AdwWindowButtonLayout.parse(String raw) {
    final parts = raw.split(':');
    final leftRaw = parts.isNotEmpty ? parts[0] : '';
    final rightRaw = parts.length > 1 ? parts[1] : '';

    List<String> parseSide(String side) {
      return side
          .split(',')
          .map((t) => t.trim())
          .where((t) => _supportedTokens.contains(t))
          .toList(growable: false);
    }

    return AdwWindowButtonLayout(
      startButtons: parseSide(leftRaw),
      endButtons: parseSide(rightRaw),
    );
  }

  bool get hasMinimize =>
      startButtons.contains('minimize') || endButtons.contains('minimize');
  bool get hasMaximize =>
      startButtons.contains('maximize') || endButtons.contains('maximize');
  bool get hasClose =>
      startButtons.contains('close') || endButtons.contains('close');

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AdwWindowButtonLayout) return false;
    if (startButtons.length != other.startButtons.length ||
        endButtons.length != other.endButtons.length) {
      return false;
    }
    for (int i = 0; i < startButtons.length; i++) {
      if (startButtons[i] != other.startButtons[i]) return false;
    }
    for (int i = 0; i < endButtons.length; i++) {
      if (endButtons[i] != other.endButtons[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(startButtons), Object.hashAll(endButtons));
}

/// Optional platform bridge delegate supplying host desktop/OS settings
/// to [AdwDesktopSettings].
///
/// Implemented and registered automatically by `libadwaitter`. When `null`,
/// [AdwDesktopSettings] uses cross-platform defaults (plus CSS Media Queries
/// on Web).
///
/// {@category Theming & Localization}
abstract class AdwDesktopSettingsDelegate {
  /// Starts listening for host settings changes and fetches initial values.
  void initialize();

  /// Re-queries host animation and contrast settings (for example on Android
  /// app resume).
  Future<void> refreshAnimationSettings();

  /// Releases platform listeners and observers.
  void dispose() {}
}

/// Reactive desktop and accessibility settings service (`AdwDesktopSettings`).
///
/// Pure-UI state holder in `adwaitter`. Native platform integration (Linux,
/// Windows, Android) is provided via [delegate], registered automatically by
/// `libadwaitter`.
///
/// {@category Theming & Localization}
class AdwDesktopSettings {
  static final ValueNotifier<AdwAnimationSettings> animationSettings =
      ValueNotifier(const AdwAnimationSettings());
  static final ValueNotifier<AdwWindowButtonLayout> windowButtonLayout =
      ValueNotifier(const AdwWindowButtonLayout());
  static final ValueNotifier<double> textScalingFactor =
      ValueNotifier<double>(1.0);
  static final ValueNotifier<bool> overlayScrolling = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> showStatusShapes =
      ValueNotifier<bool>(false);

  /// Android 14+ contrast level (`0.0` = standard, `0.5` = medium, `1.0` = high).
  /// Remains `0.0` on Linux (which uses `AdwStyleManager.highContrast`).
  static final ValueNotifier<double> contrastLevel = ValueNotifier<double>(0.0);

  /// Android accessibility "High contrast text" toggle.
  /// Remains `false` on Linux.
  static final ValueNotifier<bool> highTextContrast =
      ValueNotifier<bool>(false);

  static AdwDesktopSettingsDelegate? _delegate;
  static bool _initialized = false;

  /// Active platform settings bridge delegate, or `null` in pure-UI mode.
  static AdwDesktopSettingsDelegate? get delegate => _delegate;

  /// Registers or replaces the platform settings bridge delegate.
  static set delegate(AdwDesktopSettingsDelegate? value) {
    if (identical(_delegate, value)) return;
    if (_initialized) {
      _delegate?.dispose();
    }
    _delegate = value;
    if (_initialized && value != null) {
      value.initialize();
    }
  }

  /// Initializes platform settings bindings via [delegate], or browser CSS
  /// Media Queries (`prefers-reduced-motion`, `prefers-contrast`) on Web.
  static void initialize() {
    if (_initialized) return;
    _initialized = true;

    final activeDelegate = _delegate;
    if (activeDelegate != null) {
      activeDelegate.initialize();
      return;
    }

    if (kIsWeb) {
      initializeWebAccessibilitySettings(
        onReducedMotionChanged: (reduced) {
          animationSettings.value = AdwAnimationSettings(
            enableAnimations: !reduced,
            durationFactor: reduced ? 0.0 : 1.0,
            desktop: 'Web',
          );
        },
        onHighContrastChanged: (highContrast) {
          contrastLevel.value = highContrast ? 1.0 : 0.0;
        },
      );
    }
  }

  /// Re-queries the host animation and contrast settings via [delegate].
  static Future<void> refreshAnimationSettings() async {
    await _delegate?.refreshAnimationSettings();
  }

  /// Applies updated animation settings pushed by a platform delegate.
  static void updateAnimationSettings(AdwAnimationSettings settings) {
    animationSettings.value = settings;
  }

  /// Applies an updated window decoration button layout pushed by a platform
  /// delegate.
  static void updateWindowButtonLayout(AdwWindowButtonLayout layout) {
    windowButtonLayout.value = layout;
  }

  /// Applies updated desktop accessibility settings pushed by a platform
  /// delegate.
  static void updateAccessibilitySettings({
    double? textScalingFactor,
    bool? overlayScrolling,
    bool? showStatusShapes,
  }) {
    if (textScalingFactor != null) {
      AdwDesktopSettings.textScalingFactor.value =
          textScalingFactor.clamp(0.5, 3.0);
    }
    if (overlayScrolling != null) {
      AdwDesktopSettings.overlayScrolling.value = overlayScrolling;
    }
    if (showStatusShapes != null) {
      AdwDesktopSettings.showStatusShapes.value = showStatusShapes;
    }
  }

  /// Applies updated contrast settings pushed by a platform delegate.
  static void updateContrastSettings({
    double? contrastLevel,
    bool? highTextContrast,
  }) {
    if (contrastLevel != null) {
      AdwDesktopSettings.contrastLevel.value = contrastLevel.clamp(0.0, 1.0);
    }
    if (highTextContrast != null) {
      AdwDesktopSettings.highTextContrast.value = highTextContrast;
    }
  }

  /// Resets internal state for unit and widget tests.
  @visibleForTesting
  static void resetForTesting({bool clearDelegate = false}) {
    _initialized = false;
    _delegate?.dispose();
    if (clearDelegate) {
      _delegate = null;
    }
    animationSettings.value = const AdwAnimationSettings();
    windowButtonLayout.value = const AdwWindowButtonLayout();
    textScalingFactor.value = 1.0;
    overlayScrolling.value = true;
    showStatusShapes.value = false;
    contrastLevel.value = 0.0;
    highTextContrast.value = false;
  }
}
