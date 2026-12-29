import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Length unit for [AdwClamp] and [AdwBreakpoint] (`AdwLengthUnit`).
///
/// {@category Layout}
enum AdwLengthUnit {
  /// Pixels (`px`), unaffected by text scale factor.
  px,

  /// Points (`pt`), scaled by `96 / 72` and the text scale factor.
  pt,

  /// Scale-independent pixels (`sp`), scaled by the text scale factor.
  sp,
}

/// Converts [value] from [unit] to logical pixels using [textScale].
///
/// {@category Layout}
double adwLengthUnitToPx(
  AdwLengthUnit unit,
  double value, {
  double textScale = 1.0,
}) {
  return switch (unit) {
    AdwLengthUnit.px => value,
    AdwLengthUnit.pt => value * (96.0 / 72.0) * textScale,
    AdwLengthUnit.sp => value * textScale,
  };
}

/// Adaptive width-constraining container (`AdwClamp`).
///
/// Constrains the maximum width of [child] according to GNOME HIG guidelines,
/// easing out growth between [tighteningThreshold] and [maximumSize] while
/// keeping it centered horizontally with a guaranteed [minimumMargin].
///
/// ```dart
/// const AdwClamp(
///   maximumSize: 600,
///   child: AdwPreferencesGroup(children: []),
/// )
/// ```
///
/// See also:
///
/// * [AdwClampScrollable], for clamped scrollable views with outer scrollbars.
///
/// {@category Layout}
class AdwClamp extends StatelessWidget {
  /// Maximum width of [child] in [unit]. Defaults to `600.0`.
  final double maximumSize;

  /// Width in [unit] above which growth eases smoothly toward [maximumSize].
  /// Defaults to `400.0`.
  final double tighteningThreshold;

  /// Minimum width of [child] in [unit]. Defaults to `0.0`.
  final double minimumSize;

  /// Length unit for [maximumSize], [tighteningThreshold], and [minimumSize].
  /// Defaults to [AdwLengthUnit.sp].
  final AdwLengthUnit unit;

  /// Guaranteed horizontal margin on each side in logical pixels. Defaults to `12.0`.
  final double minimumMargin;

  /// Optional upper cap on horizontal margin in logical pixels.
  final double? maximumMargin;

  /// Content widget centered and width-constrained by this clamp.
  final Widget child;

  /// Creates an adaptive Libadwaita width clamp.
  const AdwClamp({
    super.key,
    this.maximumSize = 600.0,
    this.tighteningThreshold = 400.0,
    this.minimumSize = 0.0,
    this.unit = AdwLengthUnit.sp,
    this.minimumMargin = 12.0,
    this.maximumMargin,
    required this.child,
  });

  static const double _easeOutTanCubic = 3.0;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.maybeTextScalerOf(context)?.scale(1.0) ?? 1.0;
    final effectiveMax = adwLengthUnitToPx(
      unit,
      maximumSize,
      textScale: textScale,
    );
    final effectiveThreshold = adwLengthUnitToPx(
      unit,
      tighteningThreshold,
      textScale: textScale,
    );
    final effectiveMin = adwLengthUnitToPx(
      unit,
      minimumSize,
      textScale: textScale,
    );
    final safeMinMargin =
        minimumMargin.isFinite && minimumMargin > 0.0 ? minimumMargin : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) {
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: safeMinMargin),
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1.0,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: effectiveMin.isFinite && effectiveMin > 0.0
                      ? effectiveMin
                      : 0.0,
                  maxWidth: effectiveMax.isFinite && effectiveMax >= 0.0
                      ? effectiveMax
                      : double.infinity,
                ),
                child: child,
              ),
            ),
          );
        }

        final availableWidth = constraints.maxWidth;
        final usableWidth = math.max(0.0, availableWidth - safeMinMargin * 2);

        final double contentMaxWidth;
        if (!effectiveMax.isFinite) {
          contentMaxWidth = usableWidth;
        } else {
          final safeMax = math.max(0.0, effectiveMax);
          final safeThreshold = effectiveThreshold.isFinite
              ? math.max(0.0, effectiveThreshold)
              : safeMax;
          final lower = math.min(safeThreshold, safeMax);
          final maxVal = math.max(lower, safeMax);
          final upper = lower + _easeOutTanCubic * (maxVal - lower);

          if (usableWidth <= lower || upper <= lower) {
            contentMaxWidth = math.min(usableWidth, maxVal);
          } else if (usableWidth >= upper) {
            contentMaxWidth = maxVal;
          } else {
            final progress = (usableWidth - lower) / (upper - lower);
            final ease = 1.0 - math.pow(1.0 - progress, 3.0);
            contentMaxWidth = lower + (maxVal - lower) * ease;
          }
        }

        final safeMin = effectiveMin.isFinite && effectiveMin > 0.0
            ? math.min(usableWidth, effectiveMin)
            : 0.0;
        double clampedMaxWidth = math.max(safeMin, contentMaxWidth);
        if (maximumMargin != null &&
            maximumMargin!.isFinite &&
            maximumMargin! >= 0.0) {
          final minWidthForMaxMargin =
              math.max(0.0, availableWidth - maximumMargin! * 2.0);
          clampedMaxWidth = math.max(
            clampedMaxWidth,
            math.min(usableWidth, minWidthForMaxMargin),
          );
        }

        return Padding(
          padding: EdgeInsets.symmetric(horizontal: safeMinMargin),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: clampedMaxWidth),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
