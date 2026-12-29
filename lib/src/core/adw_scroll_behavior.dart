import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../theme/adw_curves.dart';
import '../theme/adw_theme.dart';
import 'adw_scrollbar.dart';

/// Transversal scroll behavior for Libadwaitter applications (`AdwScrollBehavior`).
///
/// Mirrors GTK4 `GtkScrolledWindow` across the entire widget tree when injected
/// via [ScrollConfiguration] at the root of [AdwApplication]:
/// * Applies [ClampingScrollPhysics] (non-bouncing Linux/desktop bounds).
/// * Renders [AdwOverscrollIndicator] (GTK4 `overshoot` radial edge glow)
///   when a user drags, flings, or scrolls past content boundaries.
/// * Enables drag scrolling for touch, trackpad, and stylus devices (while
///   mouse uses wheel and scrollbar so click-drag selection never scrolls).
///
/// {@category Core}
class AdwScrollBehavior extends ScrollBehavior {
  /// Whether to render the GTK4-style radial overshoot glow at scroll bounds.
  final bool showOverscrollGlow;

  /// Creates an Adwaita scroll behavior configuration.
  const AdwScrollBehavior({
    this.showOverscrollGlow = true,
  });

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return AdwScrollbar(
      axisDirection: details.direction,
      controller: details.controller,
      child: child,
    );
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (!showOverscrollGlow) {
      return child;
    }

    return AdwOverscrollIndicator(
      axisDirection: details.direction,
      child: child,
    );
  }

  @override
  bool shouldNotify(covariant AdwScrollBehavior oldDelegate) {
    return showOverscrollGlow != oldDelegate.showOverscrollGlow;
  }
}

/// GTK4 `overshoot` radial edge-glow indicator (`AdwOverscrollIndicator`).
///
/// Replicates the `scrolledwindow overshoot.{top,bottom,left,right}` CSS node
/// from GNOME Libadwaita (`_scrolling.scss`), painting a soft elliptical radial
/// light gradient anchored to the leading or trailing edge when scrolling hits
/// a boundary via touch, drag, fling, mouse wheel, or trackpad.
///
/// {@category Core}
class AdwOverscrollIndicator extends StatefulWidget {
  final AxisDirection axisDirection;
  final Widget child;
  final Color? color;

  const AdwOverscrollIndicator({
    super.key,
    required this.axisDirection,
    required this.child,
    this.color,
  });

  @override
  State<AdwOverscrollIndicator> createState() => _AdwOverscrollIndicatorState();
}

class _AdwOverscrollIndicatorState extends State<AdwOverscrollIndicator>
    with TickerProviderStateMixin {
  static final Expando<Set<Axis>> _claimedScrollAxes =
      Expando<Set<Axis>>('adwOverscrollClaimedAxes');

  late final AnimationController _leadingController;
  late final AnimationController _trailingController;
  late final Listenable _repaintListenable;

  double _leadingIntensity = 0.0;
  double _trailingIntensity = 0.0;

  bool _hasMetrics = false;
  double _pixels = 0.0;
  double _minScrollExtent = 0.0;
  double _maxScrollExtent = 0.0;

  @override
  void initState() {
    super.initState();
    _leadingController = AnimationController(
      vsync: this,
      duration: AdwCurves.normalDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed) {
          _leadingIntensity = 0.0;
        }
      });

    _trailingController = AnimationController(
      vsync: this,
      duration: AdwCurves.normalDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed) {
          _trailingIntensity = 0.0;
        }
      });

    _repaintListenable =
        Listenable.merge([_leadingController, _trailingController]);
  }

  @override
  void dispose() {
    _leadingController.dispose();
    _trailingController.dispose();
    super.dispose();
  }

  void _updateMetrics(ScrollMetrics metrics) {
    _hasMetrics = true;
    _pixels = metrics.pixels;
    _minScrollExtent = metrics.minScrollExtent;
    _maxScrollExtent = metrics.maxScrollExtent;
  }

  void _triggerGlow({required bool isLeading, required double delta}) {
    if (delta == 0.0) return;

    const baseDuration = Duration(milliseconds: 420);
    final animDuration = AdwCurves.resolve(context, baseDuration);
    _leadingController.duration = animDuration;
    _trailingController.duration = animDuration;

    // Keep wheel/trackpad impulses subtle, matching native GTK4 overshoot.
    final impulse = (delta.abs() / 64.0).clamp(0.35, 1.0);

    if (isLeading) {
      _leadingIntensity = math.max(_leadingIntensity, impulse);
      if (animDuration == Duration.zero) {
        _leadingController.value = 0.0;
        _leadingIntensity = 0.0;
      } else {
        _leadingController.value = 1.0;
        _leadingController.reverse();
      }
    } else {
      _trailingIntensity = math.max(_trailingIntensity, impulse);
      if (animDuration == Duration.zero) {
        _trailingController.value = 0.0;
        _trailingIntensity = 0.0;
      } else {
        _trailingController.value = 1.0;
        _trailingController.reverse();
      }
    }
  }

  bool _handleScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.depth == 0) {
      _updateMetrics(notification.metrics);
    }
    return false;
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) {
      return false;
    }

    _updateMetrics(notification.metrics);

    if (notification is OverscrollNotification) {
      final delta = notification.overscroll;
      if (delta == 0.0) return false;

      final isReversed = widget.axisDirection == AxisDirection.up ||
          widget.axisDirection == AxisDirection.left;
      final isLeading = isReversed ? delta > 0 : delta < 0;
      _triggerGlow(isLeading: isLeading, delta: delta);
    }

    return false;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_hasMetrics) return;
    // Do not show overshoot on non-scrollable views whose content fits completely.
    if (_maxScrollExtent <= _minScrollExtent) return;

    final axis = axisDirectionToAxis(widget.axisDirection);
    final delta =
        axis == Axis.vertical ? event.scrollDelta.dy : event.scrollDelta.dx;
    if (delta == 0.0) return;

    // Prevent nested scrollables on the same axis from triggering false glows
    // on ancestor scroll views while the inner scrollable handles the wheel.
    final claimed = _claimedScrollAxes[event] ??= <Axis>{};
    if (claimed.contains(axis)) return;
    claimed.add(axis);

    final isReversed = widget.axisDirection == AxisDirection.up ||
        widget.axisDirection == AxisDirection.left;
    final effectiveDelta = isReversed ? -delta : delta;

    // Check if scrolling past the leading or trailing boundary.
    // For reversed axes (up/left), minScrollExtent sits at the trailing physical
    // edge and maxScrollExtent sits at the leading physical edge.
    if (effectiveDelta < 0 && _pixels + effectiveDelta < _minScrollExtent) {
      final overscroll = (_pixels + effectiveDelta) - _minScrollExtent;
      _triggerGlow(isLeading: !isReversed, delta: overscroll);
    } else if (effectiveDelta > 0 &&
        _pixels + effectiveDelta > _maxScrollExtent) {
      final overscroll = (_pixels + effectiveDelta) - _maxScrollExtent;
      _triggerGlow(isLeading: isReversed, delta: overscroll);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final effectiveColor = widget.color ?? theme.colors.overscrollGlowColor;
    // Subtle GTK4 Libadwaita overshoot edge highlight.
    final maxOpacity = theme.colors.isDark ? 0.13 : 0.09;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: _handlePointerSignal,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _handleScrollMetrics,
        child: NotificationListener<ScrollNotification>(
          onNotification: _handleScrollNotification,
          child: CustomPaint(
            foregroundPainter: _AdwOverscrollPainter(
              repaint: _repaintListenable,
              axis: axisDirectionToAxis(widget.axisDirection),
              color: effectiveColor,
              maxOpacity: maxOpacity,
              leadingController: _leadingController,
              trailingController: _trailingController,
              leadingIntensity: () => _leadingIntensity,
              trailingIntensity: () => _trailingIntensity,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _AdwOverscrollPainter extends CustomPainter {
  final Axis axis;
  final Color color;
  final double maxOpacity;
  final Animation<double> leadingController;
  final Animation<double> trailingController;
  final double Function() leadingIntensity;
  final double Function() trailingIntensity;

  _AdwOverscrollPainter({
    required Listenable repaint,
    required this.axis,
    required this.color,
    required this.maxOpacity,
    required this.leadingController,
    required this.trailingController,
    required this.leadingIntensity,
    required this.trailingIntensity,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final leadingProgress =
        Curves.easeOutCubic.transform(leadingController.value) *
            leadingIntensity();
    final trailingProgress =
        Curves.easeOutCubic.transform(trailingController.value) *
            trailingIntensity();

    if (leadingProgress > 0.001) {
      _paintEdgeGlow(canvas, size, isLeading: true, progress: leadingProgress);
    }
    if (trailingProgress > 0.001) {
      _paintEdgeGlow(canvas, size,
          isLeading: false, progress: trailingProgress);
    }
  }

  void _paintEdgeGlow(
    Canvas canvas,
    Size size, {
    required bool isLeading,
    required double progress,
  }) {
    final peakOpacity = (maxOpacity * progress).clamp(0.0, 1.0);
    // Compact curved GTK4 Libadwaita overshoot glow:
    // brightest at the center of the boundary edge, fading smoothly toward
    // the left/right edges and into the scrollable area.
    final outerColors = [
      color.withValues(alpha: peakOpacity * 0.40),
      color.withValues(alpha: peakOpacity * 0.22),
      color.withValues(alpha: peakOpacity * 0.08),
      color.withValues(alpha: peakOpacity * 0.02),
      color.withValues(alpha: 0.0),
    ];
    final innerColors = [
      color.withValues(alpha: (peakOpacity * 1.65).clamp(0.0, 1.0)),
      color.withValues(alpha: (peakOpacity * 0.90).clamp(0.0, 1.0)),
      color.withValues(alpha: (peakOpacity * 0.30).clamp(0.0, 1.0)),
      color.withValues(alpha: 0.0),
    ];
    const outerStops = [0.0, 0.22, 0.48, 0.75, 1.0];
    const innerStops = [0.0, 0.28, 0.62, 1.0];

    // Unit circle shader scaled into an ellipse matching GTK4 `radial-gradient`.
    const unitRect = Rect.fromLTWH(-1.0, -1.0, 2.0, 2.0);
    final outerPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 1.0,
        colors: outerColors,
        stops: outerStops,
      ).createShader(unitRect);
    final innerPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 1.0,
        colors: innerColors,
        stops: innerStops,
      ).createShader(unitRect);

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final extentScale = 0.65 + 0.35 * progress;
    if (axis == Axis.vertical) {
      final outerHeight = 38.0 * extentScale;
      final innerHeight = 2.5 * extentScale;
      final outerRadiusX = math.max(size.width * 0.56, 1.0);
      final innerRadiusX = math.max(size.width * 0.45, 1.0);
      // Inset trailing edge by 2px so AdwWindow's 1px inner border does not cover the rim.
      final edgeY = isLeading ? 0.0 : math.max(0.0, size.height - 2.0);

      canvas.save();
      canvas.translate(size.width / 2, edgeY);
      canvas.scale(outerRadiusX, outerHeight);
      canvas.drawCircle(Offset.zero, 1.0, outerPaint);
      canvas.restore();

      canvas.translate(size.width / 2, edgeY);
      canvas.scale(innerRadiusX, innerHeight);
      canvas.drawCircle(Offset.zero, 1.0, innerPaint);
    } else {
      final outerWidth = 38.0 * extentScale;
      final innerWidth = 2.5 * extentScale;
      final outerRadiusY = math.max(size.height * 0.56, 1.0);
      final innerRadiusY = math.max(size.height * 0.45, 1.0);
      final edgeX = isLeading ? 0.0 : math.max(0.0, size.width - 2.0);

      canvas.save();
      canvas.translate(edgeX, size.height / 2);
      canvas.scale(outerWidth, outerRadiusY);
      canvas.drawCircle(Offset.zero, 1.0, outerPaint);
      canvas.restore();

      canvas.translate(edgeX, size.height / 2);
      canvas.scale(innerWidth, innerRadiusY);
      canvas.drawCircle(Offset.zero, 1.0, innerPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AdwOverscrollPainter oldDelegate) {
    return axis != oldDelegate.axis ||
        color != oldDelegate.color ||
        maxOpacity != oldDelegate.maxOpacity ||
        leadingController != oldDelegate.leadingController ||
        trailingController != oldDelegate.trailingController;
  }
}
