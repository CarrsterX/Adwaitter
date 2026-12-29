import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/adw_theme.dart';

/// Interactive audio waveform / spectrum seek bar (`AdwWaveform`), matching
/// GNOME Decibels.
///
/// Accepts real normalized peak [samples] (`0.0..1.0`) or deterministically
/// generates a smooth symmetric waveform from [seed] when [samples] is `null`
/// or empty.
///
/// **Use cases:** Voice memo players, podcast/music scrubbers, audio editors,
/// or as the visual seek bar inside `AdwMediaPlayerSheet` and
/// `AdwNowPlayingView`.
///
/// ```dart
/// AdwWaveform(
///   progress: 0.35,
///   onChanged: (value) => player.seek(value),
/// )
/// ```
///
/// {@category Display}
class AdwWaveform extends StatefulWidget {
  final List<double>? samples;
  final double progress;
  final ValueChanged<double>? onChanged;
  final double height;
  final double barWidth;
  final double barGap;
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? playheadColor;
  final bool showPlayhead;
  final int emulatedSampleCount;
  final int seed;

  const AdwWaveform({
    super.key,
    this.samples,
    this.progress = 0.0,
    this.onChanged,
    this.height = 112.0,
    this.barWidth = 2.5,
    this.barGap = 2.5,
    this.activeColor,
    this.inactiveColor,
    this.playheadColor,
    this.showPlayhead = true,
    this.emulatedSampleCount = 96,
    this.seed = 0,
  });

  static List<double> generateEmulatedSamples({
    int count = 96,
    int seed = 0,
  }) {
    if (count <= 0) return const [];
    final rng = math.Random(seed);
    final phaseA = rng.nextDouble() * math.pi * 2;
    final phaseB = rng.nextDouble() * math.pi * 2;
    return List<double>.generate(count, (i) {
      final t = count == 1 ? 0.5 : i / (count - 1);
      final envelope = math.sin(t * math.pi).clamp(0.12, 1.0);
      final waveA = 0.5 + 0.5 * math.sin(t * 17.0 + phaseA);
      final waveB = 0.5 + 0.5 * math.cos(t * 37.0 + phaseB);
      final jitter = rng.nextDouble() * 0.35;
      final raw = (0.28 + 0.42 * waveA + 0.22 * waveB + jitter) * envelope;
      return raw.clamp(0.08, 1.0);
    }, growable: false);
  }

  @override
  State<AdwWaveform> createState() => _AdwWaveformState();
}

class _AdwWaveformState extends State<AdwWaveform> {
  List<double>? _cachedEmulatedSamples;

  @override
  void initState() {
    super.initState();
    _syncEmulatedSamples();
  }

  @override
  void didUpdateWidget(covariant AdwWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emulatedSampleCount != widget.emulatedSampleCount ||
        oldWidget.seed != widget.seed ||
        ((widget.samples == null || widget.samples!.isEmpty) &&
            _cachedEmulatedSamples == null)) {
      _syncEmulatedSamples();
    }
  }

  void _syncEmulatedSamples() {
    if (widget.samples == null || widget.samples!.isEmpty) {
      _cachedEmulatedSamples = AdwWaveform.generateEmulatedSamples(
        count: widget.emulatedSampleCount,
        seed: widget.seed,
      );
    } else {
      _cachedEmulatedSamples = null;
    }
  }

  void _notifyProgress(Offset localPosition, double width) {
    if (widget.onChanged == null || !width.isFinite || width <= 0) return;
    if (!localPosition.dx.isFinite) return;
    final next = (localPosition.dx / width).clamp(0.0, 1.0);
    widget.onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final effectiveActive = widget.activeColor ?? theme.colors.accentColor;
    final effectiveInactive = widget.inactiveColor ??
        theme.colors.windowForeground.withValues(alpha: 0.45);
    final effectivePlayhead = widget.playheadColor ?? theme.colors.accentColor;
    final resolvedSamples =
        (widget.samples != null && widget.samples!.isNotEmpty)
            ? widget.samples!
            : (_cachedEmulatedSamples ?? const <double>[]);
    final double safeHeight =
        widget.height.isFinite && widget.height > 0 ? widget.height : 112.0;
    final double safeProgress = widget.progress.isFinite
        ? widget.progress.clamp(0.0, 1.0).toDouble()
        : 0.0;

    return SizedBox(
      height: safeHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double width =
              constraints.maxWidth.isFinite ? constraints.maxWidth : 240.0;
          return MouseRegion(
            cursor: widget.onChanged != null
                ? SystemMouseCursors.click
                : MouseCursor.defer,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: widget.onChanged != null
                  ? (d) => _notifyProgress(d.localPosition, width)
                  : null,
              onHorizontalDragStart: widget.onChanged != null
                  ? (d) => _notifyProgress(d.localPosition, width)
                  : null,
              onHorizontalDragUpdate: widget.onChanged != null
                  ? (d) => _notifyProgress(d.localPosition, width)
                  : null,
              child: CustomPaint(
                size: Size(width, safeHeight),
                painter: _AdwWaveformPainter(
                  samples: resolvedSamples,
                  progress: safeProgress,
                  barWidth: widget.barWidth,
                  barGap: widget.barGap,
                  activeColor: effectiveActive,
                  inactiveColor: effectiveInactive,
                  playheadColor: effectivePlayhead,
                  showPlayhead: widget.showPlayhead,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AdwWaveformPainter extends CustomPainter {
  final List<double> samples;
  final double progress;
  final double barWidth;
  final double barGap;
  final Color activeColor;
  final Color inactiveColor;
  final Color playheadColor;
  final bool showPlayhead;

  const _AdwWaveformPainter({
    required this.samples,
    required this.progress,
    required this.barWidth,
    required this.barGap,
    required this.activeColor,
    required this.inactiveColor,
    required this.playheadColor,
    required this.showPlayhead,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty ||
        !size.width.isFinite ||
        !size.height.isFinite ||
        samples.isEmpty) {
      return;
    }

    final safeBarWidth = barWidth.isFinite && barWidth > 0 ? barWidth : 0.0;
    final safeBarGap = barGap.isFinite && barGap >= 0 ? barGap : 0.0;
    final step = safeBarWidth + safeBarGap;
    if (!step.isFinite || step <= 0 || safeBarWidth <= 0) return;

    final barCount = math.max(1, (size.width / step).floor());
    final safeProgress = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final playheadX = safeProgress * size.width;
    final centerY = size.height / 2.0;
    final maxBarHalfHeight =
        math.max(0.5, math.min(size.height / 2.0, (size.height - 8.0) / 2.0));
    final minBarHalfHeight = math.min(2.0, maxBarHalfHeight);

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.fill;
    final inactivePaint = Paint()
      ..color = inactiveColor
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final sampleIndex =
          ((i / math.max(1, barCount - 1)) * (samples.length - 1)).round();
      final rawSample = samples[sampleIndex];
      final amp = rawSample.isFinite ? rawSample.clamp(0.05, 1.0) : 0.05;
      final halfH = math.max(minBarHalfHeight, amp * maxBarHalfHeight);
      final x = i * step;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTRB(x, centerY - halfH, x + safeBarWidth, centerY + halfH),
        Radius.circular(safeBarWidth / 2.0),
      );
      canvas.drawRRect(
        rect,
        (x + safeBarWidth / 2.0) <= playheadX ? activePaint : inactivePaint,
      );
    }

    if (showPlayhead && size.height > 1.0) {
      final playheadPaint = Paint()
        ..color = playheadColor
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      final clampedX =
          playheadX.clamp(1.0, math.max(1.0, size.width - 1.0)).toDouble();
      final insetY = math.min(2.0, size.height / 4.0);
      canvas.drawLine(
        Offset(clampedX, insetY),
        Offset(clampedX, size.height - insetY),
        playheadPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AdwWaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.samples != samples ||
        oldDelegate.barWidth != barWidth ||
        oldDelegate.barGap != barGap ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.playheadColor != playheadColor ||
        oldDelegate.showPlayhead != showPlayhead;
  }
}
