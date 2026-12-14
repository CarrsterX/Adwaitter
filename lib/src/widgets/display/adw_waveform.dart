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
class AdwWaveform extends StatelessWidget {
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

  void _notifyProgress(Offset localPosition, double width) {
    if (onChanged == null || width <= 0) return;
    final next = (localPosition.dx / width).clamp(0.0, 1.0);
    onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final effectiveActive = activeColor ?? theme.colors.accentColor;
    final effectiveInactive =
        inactiveColor ?? theme.colors.windowForeground.withValues(alpha: 0.45);
    final effectivePlayhead = playheadColor ?? theme.colors.accentColor;
    final resolvedSamples = (samples != null && samples!.isNotEmpty)
        ? samples!
        : generateEmulatedSamples(count: emulatedSampleCount, seed: seed);

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return MouseRegion(
            cursor: onChanged != null
                ? SystemMouseCursors.click
                : MouseCursor.defer,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: onChanged != null
                  ? (d) => _notifyProgress(d.localPosition, width)
                  : null,
              onHorizontalDragStart: onChanged != null
                  ? (d) => _notifyProgress(d.localPosition, width)
                  : null,
              onHorizontalDragUpdate: onChanged != null
                  ? (d) => _notifyProgress(d.localPosition, width)
                  : null,
              child: CustomPaint(
                size: Size(width, height),
                painter: _AdwWaveformPainter(
                  samples: resolvedSamples,
                  progress: progress.clamp(0.0, 1.0),
                  barWidth: barWidth,
                  barGap: barGap,
                  activeColor: effectiveActive,
                  inactiveColor: effectiveInactive,
                  playheadColor: effectivePlayhead,
                  showPlayhead: showPlayhead,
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
    if (size.isEmpty || samples.isEmpty) return;

    final step = barWidth + barGap;
    final barCount = math.max(1, (size.width / step).floor());
    final playheadX = progress * size.width;
    final centerY = size.height / 2.0;
    final maxBarHalfHeight = (size.height - 8.0) / 2.0;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.fill;
    final inactivePaint = Paint()
      ..color = inactiveColor
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final sampleIndex =
          ((i / math.max(1, barCount - 1)) * (samples.length - 1)).round();
      final amp = samples[sampleIndex].clamp(0.05, 1.0);
      final halfH = math.max(2.0, amp * maxBarHalfHeight);
      final x = i * step;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTRB(x, centerY - halfH, x + barWidth, centerY + halfH),
        Radius.circular(barWidth / 2.0),
      );
      canvas.drawRRect(
        rect,
        (x + barWidth / 2.0) <= playheadX ? activePaint : inactivePaint,
      );
    }

    if (showPlayhead) {
      final playheadPaint = Paint()
        ..color = playheadColor
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      final clampedX =
          playheadX.clamp(1.0, math.max(1.0, size.width - 1.0)).toDouble();
      canvas.drawLine(
        Offset(clampedX, 2.0),
        Offset(clampedX, size.height - 2.0),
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
