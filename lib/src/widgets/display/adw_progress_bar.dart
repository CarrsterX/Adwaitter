import 'package:flutter/widgets.dart';

import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';

/// Libadwaita progress bar (`GtkProgressBar` / `.osd`).
///
/// Pass a [value] in `0.0..1.0` for determinate progress, or `null` for an
/// indeterminate pulsing bar. Set [isOsd] to `true` for the slim edge-attached
/// `.osd` overlay progress bar (`2px` height, square corners).
///
/// ```dart
/// const AdwProgressBar(value: 0.6)
/// ```
///
/// See also:
///
/// * [AdwSpinner], for compact indeterminate loading feedback.
/// * [AdwLevelBar], for continuous or segmented level indicators.
///
/// {@category Display}
class AdwProgressBar extends StatefulWidget {
  /// Determinate progress fraction in `0.0..1.0`, or `null` for indeterminate
  /// pulsing animation.
  final double? value;

  /// Whether to use the slim edge-attached `.osd` overlay style.
  /// Defaults to `false`.
  final bool isOsd;

  /// Optional height override in logical pixels.
  /// Defaults to `2.0` when [isOsd] is `true`, or `6.0` otherwise.
  final double? height;

  /// Optional fill color override. Defaults to [AdwColorScheme.accentColor].
  final Color? color;

  /// Optional track background color override.
  final Color? trackColor;

  /// Creates a Libadwaita progress bar.
  const AdwProgressBar({
    super.key,
    this.value,
    this.isOsd = false,
    this.height,
    this.color,
    this.trackColor,
  });

  @override
  State<AdwProgressBar> createState() => _AdwProgressBarState();
}

class _AdwProgressBarState extends State<AdwProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.value == null) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant AdwProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == null && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (widget.value != null && _pulseController.isAnimating) {
      _pulseController.stop();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final defaultHeight = widget.isOsd ? 2.0 : 6.0;
    final rawHeight = widget.height ?? defaultHeight;
    final effectiveHeight =
        rawHeight.isFinite && rawHeight > 0 ? rawHeight : defaultHeight;
    final effectiveRadius =
        widget.isOsd ? BorderRadius.zero : BorderRadius.circular(99.0);
    final effectiveTrack = widget.trackColor ??
        theme.colors.windowForeground.withValues(
          alpha: theme.colors.isHighContrast
              ? (widget.isOsd ? 0.28 : 0.32)
              : (widget.isOsd ? 0.12 : 0.15),
        );
    final effectiveFill = widget.color ?? theme.colors.accentColor;

    if (widget.value != null) {
      final rawValue = widget.value!;
      final double fraction =
          rawValue.isFinite ? rawValue.clamp(0.0, 1.0).toDouble() : 0.0;
      return ClipRRect(
        borderRadius: effectiveRadius,
        child: Container(
          height: effectiveHeight,
          color: effectiveTrack,
          alignment: AlignmentDirectional.centerStart,
          child: AnimatedFractionallySizedBox(
            duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
            curve: AdwCurves.standard,
            widthFactor: fraction,
            child: Container(
              height: effectiveHeight,
              decoration: BoxDecoration(
                color: effectiveFill,
                borderRadius: effectiveRadius,
              ),
            ),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: SizedBox(
        width: double.infinity,
        height: effectiveHeight,
        child: CustomPaint(
          willChange: true,
          painter: _AdwIndeterminateProgressPainter(
            animation: _pulseController,
            trackColor: effectiveTrack,
            fillColor: effectiveFill,
            isOsd: widget.isOsd,
            textDirection: Directionality.of(context),
          ),
        ),
      ),
    );
  }
}

class _AdwIndeterminateProgressPainter extends CustomPainter {
  _AdwIndeterminateProgressPainter({
    required this.animation,
    required this.trackColor,
    required this.fillColor,
    required this.isOsd,
    required this.textDirection,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Color trackColor;
  final Color fillColor;
  final bool isOsd;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    final radius = isOsd ? Radius.zero : Radius.circular(size.height / 2);
    final trackRect = Offset.zero & size;
    final trackPaint = Paint()..color = trackColor;

    if (isOsd) {
      canvas.drawRect(trackRect, trackPaint);
    } else {
      canvas.drawRRect(RRect.fromRectAndRadius(trackRect, radius), trackPaint);
    }

    final barWidth = size.width * 0.30;
    final t = Curves.easeInOut.transform(animation.value);
    final effectiveT = textDirection == TextDirection.rtl ? 1.0 - t : t;
    final left = (size.width - barWidth) * effectiveT;
    final fillRect = Rect.fromLTWH(left, 0, barWidth, size.height);
    final fillPaint = Paint()..color = fillColor;

    if (isOsd) {
      canvas.drawRect(fillRect, fillPaint);
    } else {
      canvas.drawRRect(RRect.fromRectAndRadius(fillRect, radius), fillPaint);
    }
  }

  @override
  bool shouldRepaint(_AdwIndeterminateProgressPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.isOsd != isOsd ||
      oldDelegate.textDirection != textDirection;
}
