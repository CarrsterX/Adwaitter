import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'adw_desktop_settings.dart';

/// Official animation curves and durations specified by GNOME Libadwaita.
///
/// Use [resolve] or [resolveGlobal] so animations automatically respect the
/// user's reduced-motion and desktop speed preferences.
///
/// {@category Theming & Localization}
abstract final class AdwCurves {
  /// Standard easing curve for UI transitions in Libadwaita.
  static const Curve standard = Curves.easeOutCubic;

  /// Smooth easing curve for symmetric state transitions (fades, crossfades).
  static const Curve smooth = Curves.easeInOutCubic;

  /// Spring-like overshoot curve used for modal dialog appearances.
  static const Curve spring = Curves.easeOutBack;

  /// GTK4 `$ease-out-quad` curve used for overlay scrollbar transitions (`cubic-bezier(0.25, 0.46, 0.45, 0.94)`).
  static const Curve easeOutQuad = Cubic(0.25, 0.46, 0.45, 0.94);

  /// Exact switch toggle transition duration specified in GTK4 `gtkswitch.c`: 100ms.
  static const Duration switchDuration = Duration(milliseconds: 100);

  /// Short duration for micro-interactions (hover, pointer press): 150ms.
  static const Duration shortDuration = Duration(milliseconds: 150);

  /// Standard duration for control state changes (switches, buttons) from Libadwaita CSS: 200ms.
  static const Duration normalDuration = Duration(milliseconds: 200);

  /// Medium duration for expander rows and dialog appearances: 250ms.
  static const Duration mediumDuration = Duration(milliseconds: 250);

  /// Duration for top-level view transitions, modal dialog appearances, and banners: 300ms.
  static const Duration windowDuration = Duration(milliseconds: 300);

  /// Universal overlay scrollbar fade and expansion duration specified in GTK4 `_scrolling.scss`: 300ms.
  static const Duration scrollbarDuration = Duration(milliseconds: 300);

  /// Slow duration for complex enter/exit and page transformations: 400ms.
  static const Duration slowDuration = Duration(milliseconds: 400);

  /// Resolves [baseDuration] against desktop animation settings (GNOME, Qt/KDE, XFCE)
  /// and platform accessibility (`MediaQuery.disableAnimations`).
  /// - Returns [Duration.zero] if animations are disabled globally by the user.
  /// - Scales duration according to desktop speed factor (e.g. KDE AnimationDurationFactor).
  static Duration resolve(BuildContext context, Duration baseDuration) {
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      return Duration.zero;
    }
    final scope = AdwAnimationScope.maybeOf(context);
    if (scope != null) {
      return scope.settings.resolve(baseDuration);
    }
    return AdwDesktopSettings.animationSettings.value.resolve(baseDuration);
  }

  /// Resolves [baseDuration] without a [BuildContext] (e.g. in `PageRoute`
  /// getters or `State.initState` `AnimationController` setup).
  static Duration resolveGlobal(Duration baseDuration) {
    return AdwDesktopSettings.animationSettings.value.resolve(baseDuration);
  }
}

/// All 35 easing functions from Libadwaita's `AdwEasing` (`adw-easing.h`).
///
/// {@category Theming & Localization}
enum AdwEasing {
  linear('Linear'),
  easeInQuad('Ease-in (Quadratic)'),
  easeOutQuad('Ease-out (Quadratic)'),
  easeInOutQuad('Ease-in-out (Quadratic)'),
  easeInCubic('Ease-in (Cubic)'),
  easeOutCubic('Ease-out (Cubic)'),
  easeInOutCubic('Ease-in-out (Cubic)'),
  easeInQuart('Ease-in (Quartic)'),
  easeOutQuart('Ease-out (Quartic)'),
  easeInOutQuart('Ease-in-out (Quartic)'),
  easeInQuint('Ease-in (Quintic)'),
  easeOutQuint('Ease-out (Quintic)'),
  easeInOutQuint('Ease-in-out (Quintic)'),
  easeInSine('Ease-in (Sine)'),
  easeOutSine('Ease-out (Sine)'),
  easeInOutSine('Ease-in-out (Sine)'),
  easeInExpo('Ease-in (Exponential)'),
  easeOutExpo('Ease-out (Exponential)'),
  easeInOutExpo('Ease-in-out (Exponential)'),
  easeInCirc('Ease-in (Circular)'),
  easeOutCirc('Ease-out (Circular)'),
  easeInOutCirc('Ease-in-out (Circular)'),
  easeInElastic('Ease-in (Elastic)'),
  easeOutElastic('Ease-out (Elastic)'),
  easeInOutElastic('Ease-in-out (Elastic)'),
  easeInBack('Ease-in (Back)'),
  easeOutBack('Ease-out (Back)'),
  easeInOutBack('Ease-in-out (Back)'),
  easeInBounce('Ease-in (Bounce)'),
  easeOutBounce('Ease-out (Bounce)'),
  easeInOutBounce('Ease-in-out (Bounce)'),
  ease('Ease'),
  easeIn('Ease-in'),
  easeOut('Ease-out'),
  easeInOut('Ease-in-out');

  /// Human-readable display name for this easing curve.
  final String label;

  const AdwEasing(this.label);

  /// Flutter [Curve] adapter backed by [transform].
  Curve get curve => _AdwEasingCurve(this);

  /// Evaluates this easing function at [value] in `[0, 1]`, matching `adw_easing_ease`.
  double transform(double value) {
    switch (this) {
      case AdwEasing.linear:
        return value;
      case AdwEasing.easeInQuad:
        return value * value;
      case AdwEasing.easeOutQuad:
        return -1.0 * value * (value - 2.0);
      case AdwEasing.easeInOutQuad:
        var p = value * 2.0;
        if (p < 1.0) return 0.5 * p * p;
        p -= 1.0;
        return -0.5 * (p * (p - 2.0) - 1.0);
      case AdwEasing.easeInCubic:
        return value * value * value;
      case AdwEasing.easeOutCubic:
        final p = value - 1.0;
        return p * p * p + 1.0;
      case AdwEasing.easeInOutCubic:
        var p = value * 2.0;
        if (p < 1.0) return 0.5 * p * p * p;
        p -= 2.0;
        return 0.5 * (p * p * p + 2.0);
      case AdwEasing.easeInQuart:
        return value * value * value * value;
      case AdwEasing.easeOutQuart:
        final p = value - 1.0;
        return -1.0 * (p * p * p * p - 1.0);
      case AdwEasing.easeInOutQuart:
        var p = value * 2.0;
        if (p < 1.0) return 0.5 * p * p * p * p;
        p -= 2.0;
        return -0.5 * (p * p * p * p - 2.0);
      case AdwEasing.easeInQuint:
        return value * value * value * value * value;
      case AdwEasing.easeOutQuint:
        final p = value - 1.0;
        return p * p * p * p * p + 1.0;
      case AdwEasing.easeInOutQuint:
        var p = value * 2.0;
        if (p < 1.0) return 0.5 * p * p * p * p * p;
        p -= 2.0;
        return 0.5 * (p * p * p * p * p + 2.0);
      case AdwEasing.easeInSine:
        return -1.0 * math.cos(value * (math.pi / 2.0)) + 1.0;
      case AdwEasing.easeOutSine:
        return math.sin(value * (math.pi / 2.0));
      case AdwEasing.easeInOutSine:
        return -0.5 * (math.cos(math.pi * value) - 1.0);
      case AdwEasing.easeInExpo:
        return value <= 1e-12
            ? 0.0
            : math.pow(2.0, 10.0 * (value - 1.0)).toDouble();
      case AdwEasing.easeOutExpo:
        return (1.0 - value).abs() <= 1e-12
            ? 1.0
            : -math.pow(2.0, -10.0 * value).toDouble() + 1.0;
      case AdwEasing.easeInOutExpo:
        if (value <= 1e-12) return 0.0;
        if ((1.0 - value).abs() <= 1e-12) return 1.0;
        var p = value * 2.0;
        if (p < 1.0) return 0.5 * math.pow(2.0, 10.0 * (p - 1.0)).toDouble();
        p -= 1.0;
        return 0.5 * (-math.pow(2.0, -10.0 * p).toDouble() + 2.0);
      case AdwEasing.easeInCirc:
        return -1.0 * (math.sqrt(math.max(0.0, 1.0 - value * value)) - 1.0);
      case AdwEasing.easeOutCirc:
        final p = value - 1.0;
        return math.sqrt(math.max(0.0, 1.0 - p * p));
      case AdwEasing.easeInOutCirc:
        var p = value * 2.0;
        if (p < 1.0) {
          return -0.5 * (math.sqrt(math.max(0.0, 1.0 - p * p)) - 1.0);
        }
        p -= 2.0;
        return 0.5 * (math.sqrt(math.max(0.0, 1.0 - p * p)) + 1.0);
      case AdwEasing.easeInElastic:
        const p = 0.3;
        const s = p / 4.0;
        var q = value;
        if (q <= 1e-12) return 0.0;
        if ((q - 1.0).abs() <= 1e-12) return 1.0;
        q -= 1.0;
        return -(math.pow(2.0, 10.0 * q) *
                math.sin((q - s) * (2.0 * math.pi) / p))
            .toDouble();
      case AdwEasing.easeOutElastic:
        const p = 0.3;
        const s = p / 4.0;
        final q = value;
        if (q <= 1e-12) return 0.0;
        if ((q - 1.0).abs() <= 1e-12) return 1.0;
        return (math.pow(2.0, -10.0 * q) *
                    math.sin((q - s) * (2.0 * math.pi) / p) +
                1.0)
            .toDouble();
      case AdwEasing.easeInOutElastic:
        const p = 0.3 * 1.5;
        const s = p / 4.0;
        if (value <= 1e-12) return 0.0;
        var q = value * 2.0;
        if ((q - 2.0).abs() <= 1e-12) return 1.0;
        if (q < 1.0) {
          q -= 1.0;
          return -0.5 *
              (math.pow(2.0, 10.0 * q) *
                      math.sin((q - s) * (2.0 * math.pi) / p))
                  .toDouble();
        }
        q -= 1.0;
        return (math.pow(2.0, -10.0 * q) *
                    math.sin((q - s) * (2.0 * math.pi) / p) *
                    0.5 +
                1.0)
            .toDouble();
      case AdwEasing.easeInBack:
        return value * value * ((1.70158 + 1.0) * value - 1.70158);
      case AdwEasing.easeOutBack:
        final p = value - 1.0;
        return p * p * ((1.70158 + 1.0) * p + 1.70158) + 1.0;
      case AdwEasing.easeInOutBack:
        var p = value * 2.0;
        const s = 1.70158 * 1.525;
        if (p < 1.0) {
          return 0.5 * (p * p * ((s + 1.0) * p - s));
        }
        p -= 2.0;
        return 0.5 * (p * p * ((s + 1.0) * p + s) + 2.0);
      case AdwEasing.easeInBounce:
        return _easeInBounce(value);
      case AdwEasing.easeOutBounce:
        return _easeOutBounce(value);
      case AdwEasing.easeInOutBounce:
        if (value < 0.5) {
          return _easeInBounce(value * 2.0) * 0.5;
        }
        return _easeOutBounce(value * 2.0 - 1.0) * 0.5 + 0.5;
      case AdwEasing.ease:
        return _cubicBezier(value, 0.25, 0.1, 0.25, 1.0);
      case AdwEasing.easeIn:
        return _cubicBezier(value, 0.42, 0.0, 1.0, 1.0);
      case AdwEasing.easeOut:
        return _cubicBezier(value, 0.0, 0.0, 0.58, 1.0);
      case AdwEasing.easeInOut:
        return _cubicBezier(value, 0.42, 0.0, 0.58, 1.0);
    }
  }

  static double _easeOutBounce(double p) {
    if (p < (1.0 / 2.75)) {
      return 7.5625 * p * p;
    } else if (p < (2.0 / 2.75)) {
      final q = p - (1.5 / 2.75);
      return 7.5625 * q * q + 0.75;
    } else if (p < (2.5 / 2.75)) {
      final q = p - (2.25 / 2.75);
      return 7.5625 * q * q + 0.9375;
    } else {
      final q = p - (2.625 / 2.75);
      return 7.5625 * q * q + 0.984375;
    }
  }

  static double _easeInBounce(double t) {
    return 1.0 - _easeOutBounce(1.0 - t);
  }

  static double _xForT(double t, double x1, double x2) {
    final omt = 1.0 - t;
    return 3.0 * omt * omt * t * x1 + 3.0 * omt * t * t * x2 + t * t * t;
  }

  static double _yForT(double t, double y1, double y2) {
    final omt = 1.0 - t;
    return 3.0 * omt * omt * t * y1 + 3.0 * omt * t * t * y2 + t * t * t;
  }

  static double _cubicBezier(
    double x,
    double x1,
    double y1,
    double x2,
    double y2,
  ) {
    if (x <= 1e-12) return 0.0;
    if ((1.0 - x).abs() <= 1e-12) return 1.0;
    var minT = 0.0;
    var maxT = 1.0;
    for (var i = 0; i < 30; i++) {
      final guessT = (minT + maxT) * 0.5;
      final guessX = _xForT(guessT, x1, x2);
      if (x < guessX) {
        maxT = guessT;
      } else {
        minT = guessT;
      }
    }
    return _yForT((minT + maxT) * 0.5, y1, y2);
  }
}

class _AdwEasingCurve extends Curve {
  final AdwEasing easing;

  const _AdwEasingCurve(this.easing);

  @override
  double transformInternal(double t) => easing.transform(t);
}
