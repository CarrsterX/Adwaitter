import 'package:flutter/widgets.dart';

/// Cardinal direction for [AdwChevronPainter].
///
/// {@category Core}
enum AdwGlyphDirection {
  /// Points left (`<`).
  left,

  /// Points right (`>`).
  right,

  /// Points up (`^`).
  up,

  /// Points down (`v`).
  down,
}

/// Shared vector chevron painter used by Adwaitter controls and views.
///
/// {@category Core}
class AdwChevronPainter extends CustomPainter {
  /// Stroke color of the chevron.
  final Color color;

  /// Direction the chevron points.
  final AdwGlyphDirection direction;

  /// Stroke thickness in logical pixels. Defaults to `1.6`.
  final double strokeWidth;

  /// Creates an [AdwChevronPainter].
  const AdwChevronPainter({
    required this.color,
    required this.direction,
    this.strokeWidth = 1.6,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    switch (direction) {
      case AdwGlyphDirection.left:
        path
          ..moveTo(w * 0.625, h * 0.25)
          ..lineTo(w * 0.375, h * 0.5)
          ..lineTo(w * 0.625, h * 0.75);
      case AdwGlyphDirection.right:
        path
          ..moveTo(w * 0.375, h * 0.25)
          ..lineTo(w * 0.625, h * 0.5)
          ..lineTo(w * 0.375, h * 0.75);
      case AdwGlyphDirection.up:
        path
          ..moveTo(w * 0.25, h * 0.625)
          ..lineTo(w * 0.5, h * 0.375)
          ..lineTo(w * 0.75, h * 0.625);
      case AdwGlyphDirection.down:
        path
          ..moveTo(w * 0.25, h * 0.375)
          ..lineTo(w * 0.5, h * 0.625)
          ..lineTo(w * 0.75, h * 0.375);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant AdwChevronPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.direction != direction ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Shared vector checkmark painter used by check buttons, combos, and dropdowns.
///
/// {@category Core}
class AdwCheckGlyphPainter extends CustomPainter {
  /// Stroke color of the checkmark.
  final Color color;

  /// Stroke thickness in logical pixels. Defaults to `2.0`.
  final double strokeWidth;

  /// Creates an [AdwCheckGlyphPainter].
  const AdwCheckGlyphPainter({
    required this.color,
    this.strokeWidth = 2.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.20, size.height * 0.52)
      ..lineTo(size.width * 0.42, size.height * 0.74)
      ..lineTo(size.width * 0.80, size.height * 0.28);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant AdwCheckGlyphPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Shared vector magnifying-glass search glyph painter.
///
/// {@category Core}
class AdwSearchGlyphPainter extends CustomPainter {
  /// Stroke color of the search icon.
  final Color color;

  /// Stroke thickness in logical pixels. Defaults to `1.6`.
  final double strokeWidth;

  /// Creates an [AdwSearchGlyphPainter].
  const AdwSearchGlyphPainter({
    required this.color,
    this.strokeWidth = 1.6,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final radius = size.width * 0.32;
    final center = Offset(size.width * 0.42, size.height * 0.42);
    canvas.drawCircle(center, radius, paint);

    final handleStart = Offset(
      center.dx + radius * 0.72,
      center.dy + radius * 0.72,
    );
    final handleEnd = Offset(size.width * 0.90, size.height * 0.90);
    canvas.drawLine(handleStart, handleEnd, paint);
  }

  @override
  bool shouldRepaint(covariant AdwSearchGlyphPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Shared vector close/clear cross (`×`) glyph painter.
///
/// {@category Core}
class AdwCloseGlyphPainter extends CustomPainter {
  /// Stroke color of the cross.
  final Color color;

  /// Stroke thickness in logical pixels. Defaults to `1.6`.
  final double strokeWidth;

  /// Fractional inset from each edge. Defaults to `0.22`.
  final double insetFraction;

  /// Creates an [AdwCloseGlyphPainter].
  const AdwCloseGlyphPainter({
    required this.color,
    this.strokeWidth = 1.6,
    this.insetFraction = 0.22,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final dx = size.width * insetFraction;
    final dy = size.height * insetFraction;
    canvas.drawLine(
      Offset(dx, dy),
      Offset(size.width - dx, size.height - dy),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - dx, dy),
      Offset(dx, size.height - dy),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant AdwCloseGlyphPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.insetFraction != insetFraction;
}

/// Shared filled circle with a punched-out cross (`×`) glyph used for search
/// clear buttons in dialogs.
///
/// {@category Core}
class AdwClearCircleGlyphPainter extends CustomPainter {
  /// Fill color of the circular badge.
  final Color color;

  /// Creates an [AdwClearCircleGlyphPainter].
  const AdwClearCircleGlyphPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final center = Offset(size.width / 2, size.height / 2);

    final crossPaint = Paint()
      ..color = const Color(0x00000000)
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawCircle(center, size.width * 0.44, fillPaint);
    final r = size.width * 0.16;
    canvas.drawLine(
      Offset(center.dx - r, center.dy - r),
      Offset(center.dx + r, center.dy + r),
      crossPaint,
    );
    canvas.drawLine(
      Offset(center.dx + r, center.dy - r),
      Offset(center.dx - r, center.dy + r),
      crossPaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant AdwClearCircleGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}
