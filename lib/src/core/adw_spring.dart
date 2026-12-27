import 'dart:math' as math;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../theme/adw_desktop_settings.dart';

/// Spring physics parameters mirroring Libadwaita's `AdwSpringParams`.
///
/// Used to drive fluid, velocity-preserving transitions for predictive
/// navigation gestures, carousels, and sheets without synthetic cubic curves.
///
/// ```dart
/// final sim = AdwSpringParams.navigation.createSimulation(
///   start: 0.0,
///   end: 1.0,
///   velocity: 0.0,
/// );
/// ```
///
/// {@category Core}
class AdwSpringParams {
  /// Damping ratio (`>= 0.0`). `1.0` is critically damped (no oscillation).
  final double dampingRatio;

  /// Mass of the simulated object (`> 0.0`).
  final double mass;

  /// Spring stiffness (`> 0.0`). Higher values produce snappier transitions.
  final double stiffness;

  /// Creates spring physics parameters matching `adw_spring_params_new`.
  const AdwSpringParams({
    required this.dampingRatio,
    required this.mass,
    required this.stiffness,
  })  : assert(dampingRatio >= 0.0),
        assert(mass > 0.0),
        assert(stiffness > 0.0);

  /// Standard critically-damped spring used by Libadwaita `AdwNavigationView`
  /// for page push/pop and predictive swipe-back completion/cancellation.
  static const AdwSpringParams navigation = AdwSpringParams(
    dampingRatio: 1.0,
    mass: 1.0,
    stiffness: 280.0,
  );

  /// Slightly softer spring suitable for sheets and carousels.
  static const AdwSpringParams gentle = AdwSpringParams(
    dampingRatio: 0.92,
    mass: 1.0,
    stiffness: 300.0,
  );

  /// Critically-damped spring matching upstream `AdwOverlaySplitView`
  /// (`adw_spring_params_new(1, 0.5, 500)`).
  static const AdwSpringParams splitView = AdwSpringParams(
    dampingRatio: 1.0,
    mass: 0.5,
    stiffness: 500.0,
  );

  /// Underdamped spring matching upstream `AdwBottomSheet`
  /// (`SPRING_DAMPING = 0.8`, `mass = 1.0`, `SPRING_STIFFNESS = 400`).
  static const AdwSpringParams bottomSheet = AdwSpringParams(
    dampingRatio: 0.8,
    mass: 1.0,
    stiffness: 400.0,
  );

  /// Underdamped spring matching upstream `AdwFloatingSheet`
  /// (`SPRING_DAMPING = 0.62`, `mass = 1.0`, `SPRING_STIFFNESS = 500`).
  static const AdwSpringParams floatingSheet = AdwSpringParams(
    dampingRatio: 0.62,
    mass: 1.0,
    stiffness: 500.0,
  );

  /// Converts these parameters into a Flutter [SpringDescription].
  SpringDescription toSpringDescription() {
    final damping = 2.0 * dampingRatio * math.sqrt(mass * stiffness);
    return SpringDescription(
      mass: mass,
      stiffness: stiffness,
      damping: damping,
    );
  }

  /// Creates a [Simulation] from [start] to [end] with initial [velocity],
  /// automatically scaled by the active desktop/Android animation duration
  /// factor (`AdwDesktopSettings.animationSettings`) and, when [context] is
  /// provided, `MediaQuery.disableAnimations` and [AdwAnimationScope].
  Simulation createSimulation({
    required double start,
    required double end,
    double velocity = 0.0,
    BuildContext? context,
  }) {
    final bool reducedMotion =
        context != null && MediaQuery.maybeDisableAnimationsOf(context) == true;
    final settings = context != null
        ? (AdwAnimationScope.maybeOf(context)?.settings ??
            AdwDesktopSettings.animationSettings.value)
        : AdwDesktopSettings.animationSettings.value;
    final double factor = (reducedMotion || !settings.enableAnimations)
        ? 0.0
        : (settings.durationFactor.isFinite && settings.durationFactor > 0.0
            ? settings.durationFactor
            : 0.0);
    final base = SpringSimulation(
      toSpringDescription(),
      start,
      end,
      velocity,
    );
    if (factor == 1.0) {
      return base;
    }
    return _ScaledSpringSimulation(
      base: base,
      end: end,
      durationFactor: factor,
    );
  }

  /// Evaluates the damped spring displacement at [timeMs] in milliseconds.
  double evaluate(
    double timeMs, {
    double start = 0.0,
    double end = 1.0,
    double initialVelocity = 0.0,
    double epsilon = 0.001,
    bool clamp = false,
  }) {
    final est = estimateDurationMs(
      start: start,
      end: end,
      initialVelocity: initialVelocity,
      epsilon: epsilon,
      clamp: clamp,
    );
    if (est.isFinite && timeMs >= est) return end;
    final val = _oscillate(
      timeMs,
      start: start,
      end: end,
      initialVelocity: initialVelocity,
    );
    if (!clamp) return val;
    final lo = math.min(start, end);
    final hi = math.max(start, end);
    return val.clamp(lo, hi);
  }

  /// Estimates the settling duration in milliseconds matching Libadwaita's
  /// `AdwSpringAnimation` solver.
  double estimateDurationMs({
    double start = 0.0,
    double end = 1.0,
    double initialVelocity = 0.0,
    double epsilon = 0.001,
    bool clamp = false,
  }) {
    final safeEpsilon = epsilon.isFinite && epsilon > 0.0 ? epsilon : 0.001;
    final m = mass <= 0.0 ? 0.001 : mass;
    final b = 2.0 * dampingRatio * math.sqrt(m * stiffness);
    final beta = b / (2.0 * m);
    if (beta <= 1e-12) return double.infinity;

    if (clamp) {
      var i = 1;
      var y = _oscillate(
        i.toDouble(),
        start: start,
        end: end,
        initialVelocity: initialVelocity,
      );
      while ((end - y).abs() > safeEpsilon) {
        if (i >= 20000) return 20000.0;
        i++;
        y = _oscillate(
          i.toDouble(),
          start: start,
          end: end,
          initialVelocity: initialVelocity,
        );
      }
      return i.toDouble();
    }

    final omega0 = math.sqrt(stiffness / m);
    var x0 = math.max(0.0, -math.log(safeEpsilon) / beta);

    if ((beta - omega0).abs() <= 1.19209290e-7 || beta < omega0) {
      return math.max(1.0, x0 * 1000.0);
    }

    const delta = 0.001;
    var y0 = _oscillate(
      x0 * 1000.0,
      start: start,
      end: end,
      initialVelocity: initialVelocity,
    );
    var slope = (_oscillate(
              (x0 + delta) * 1000.0,
              start: start,
              end: end,
              initialVelocity: initialVelocity,
            ) -
            y0) /
        delta;
    if (slope.abs() <= 1e-12) return math.max(1.0, x0 * 1000.0);
    var x1 = (end - y0 + slope * x0) / slope;
    if (!x1.isFinite || x1 <= 0.0) return math.max(1.0, x0 * 1000.0);
    var y1 = _oscillate(
      x1 * 1000.0,
      start: start,
      end: end,
      initialVelocity: initialVelocity,
    );

    var i = 0;
    while ((end - y1).abs() > safeEpsilon) {
      if (i > 1000) return math.max(1.0, x0 * 1000.0);
      x0 = x1;
      y0 = y1;
      slope = (_oscillate(
                (x0 + delta) * 1000.0,
                start: start,
                end: end,
                initialVelocity: initialVelocity,
              ) -
              y0) /
          delta;
      if (slope.abs() <= 1e-12) break;
      final nextX1 = (end - y0 + slope * x0) / slope;
      if (!nextX1.isFinite || nextX1 <= 0.0) {
        return math.max(1.0, x0 * 1000.0);
      }
      x1 = nextX1;
      y1 = _oscillate(
        x1 * 1000.0,
        start: start,
        end: end,
        initialVelocity: initialVelocity,
      );
      i++;
    }
    return math.max(1.0, x1 * 1000.0);
  }

  double _oscillate(
    double timeMs, {
    required double start,
    required double end,
    required double initialVelocity,
  }) {
    final m = mass <= 0.0 ? 0.001 : mass;
    final b = 2.0 * dampingRatio * math.sqrt(m * stiffness);
    final t = timeMs / 1000.0;
    final beta = b / (2.0 * m);
    final omega0 = math.sqrt(stiffness / m);
    final x0 = start - end;
    final envelope = math.exp(-beta * t);

    if ((beta - omega0).abs() <= 1.19209290e-7) {
      return end + envelope * (x0 + (beta * x0 + initialVelocity) * t);
    }

    if (beta < omega0) {
      final omega1 = math.sqrt((omega0 * omega0) - (beta * beta));
      return end +
          envelope *
              (x0 * math.cos(omega1 * t) +
                  ((beta * x0 + initialVelocity) / omega1) *
                      math.sin(omega1 * t));
    }

    final omega2 = math.sqrt((beta * beta) - (omega0 * omega0));
    final coshVal = 0.5 * (math.exp(omega2 * t) + math.exp(-omega2 * t));
    final sinhVal = 0.5 * (math.exp(omega2 * t) - math.exp(-omega2 * t));
    return end +
        envelope *
            (x0 * coshVal + ((beta * x0 + initialVelocity) / omega2) * sinhVal);
  }
}

class _ScaledSpringSimulation extends Simulation {
  final SpringSimulation base;
  final double end;
  final double durationFactor;

  _ScaledSpringSimulation({
    required this.base,
    required this.end,
    required this.durationFactor,
  });

  @override
  double x(double time) {
    if (durationFactor <= 0.0) return end;
    return base.x(time / durationFactor);
  }

  @override
  double dx(double time) {
    if (durationFactor <= 0.0) return 0.0;
    return base.dx(time / durationFactor) / durationFactor;
  }

  @override
  bool isDone(double time) {
    if (durationFactor <= 0.0) return true;
    return base.isDone(time / durationFactor);
  }
}
