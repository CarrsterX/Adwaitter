part of 'adw_terminal_view.dart';

class _AdwTerminalPainter extends CustomPainter {
  final AdwTerminalController controller;
  final TextStyle baseStyle;
  final double cellWidth;
  final double cellHeight;
  final EdgeInsets padding;
  final double viewportHeight;
  final double Function() getScrollOffset;
  final Color foreground;
  final Color background;
  final Color cursorColor;
  final Color selectionColor;
  final Color selectionForeground;
  final List<Color> ansiPalette;
  final bool Function() isCursorVisible;

  _AdwTerminalPainter({
    required Listenable repaint,
    required this.controller,
    required this.baseStyle,
    required this.cellWidth,
    required this.cellHeight,
    required this.padding,
    required this.viewportHeight,
    required this.getScrollOffset,
    required this.foreground,
    required this.background,
    required this.cursorColor,
    required this.selectionColor,
    required this.selectionForeground,
    required this.ansiPalette,
    required this.isCursorVisible,
  }) : super(repaint: repaint);

  Color _resolveColor(int? index, Color? rgb, Color fallback) {
    if (rgb != null) return rgb;
    if (index != null && index >= 0 && index < ansiPalette.length) {
      return ansiPalette[index];
    }
    return fallback;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final total = controller.totalLines;
    if (total == 0) return;

    final double scrollY = getScrollOffset();
    final int firstRow =
        ((scrollY - padding.top) / cellHeight).floor().clamp(0, total - 1);
    final int lastRow = ((scrollY + viewportHeight - padding.top) / cellHeight)
        .ceil()
        .clamp(firstRow, total - 1);

    final selStart = controller.selectionStart;
    final selEnd = controller.selectionEnd;
    AdwTerminalPosition? normStart;
    AdwTerminalPosition? normEnd;
    if (selStart != null && selEnd != null && selStart != selEnd) {
      if (selStart <= selEnd) {
        normStart = selStart;
        normEnd = selEnd;
      } else {
        normStart = selEnd;
        normEnd = selStart;
      }
    }

    final bgPaint = Paint();
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    try {
      for (int r = firstRow; r <= lastRow; r++) {
        final double y = padding.top + r * cellHeight;
        final line = controller.lineAt(r);
        final List<TextSpan> spans = <TextSpan>[];
        final StringBuffer runBuf = StringBuffer();
        Color? runFg;
        bool runBold = false;
        bool runItalic = false;
        bool runUnderline = false;

        void flushRun() {
          if (runBuf.isEmpty) return;
          spans.add(
            TextSpan(
              text: runBuf.toString(),
              style: baseStyle.copyWith(
                color: runFg,
                fontWeight: runBold ? FontWeight.w700 : null,
                fontStyle: runItalic ? FontStyle.italic : null,
                decoration: runUnderline ? TextDecoration.underline : null,
              ),
            ),
          );
          runBuf.clear();
        }

        Color? bgRunColor;
        int bgRunStart = 0;

        void flushBgRun(int endCol) {
          if (bgRunColor != null && endCol > bgRunStart) {
            bgPaint.color = bgRunColor!;
            canvas.drawRect(
              Rect.fromLTWH(
                padding.left + bgRunStart * cellWidth,
                y,
                (endCol - bgRunStart) * cellWidth,
                cellHeight,
              ),
              bgPaint,
            );
          }
          bgRunColor = null;
        }

        for (int c = 0; c < line.length; c++) {
          final cell = line[c];
          final pos = AdwTerminalPosition(r, c);
          final bool isSelected = normStart != null &&
              normEnd != null &&
              pos >= normStart &&
              pos < normEnd;

          Color fg = _resolveColor(cell.fgIndex, cell.fgColor, foreground);
          Color? bg = cell.bgIndex != null || cell.bgColor != null
              ? _resolveColor(cell.bgIndex, cell.bgColor, background)
              : null;
          if (cell.inverse) {
            final tmp = fg;
            fg = bg ?? background;
            bg = tmp;
          }
          if (cell.dim) {
            fg = fg.withValues(alpha: 0.6);
          }
          if (isSelected) {
            fg = selectionForeground;
          }

          if (bg != bgRunColor) {
            flushBgRun(c);
            bgRunColor = bg;
            bgRunStart = c;
          }

          final bool sameStyle = runBuf.isNotEmpty &&
              runFg == fg &&
              runBold == cell.bold &&
              runItalic == cell.italic &&
              runUnderline == cell.underline;
          if (!sameStyle) {
            flushRun();
            runFg = fg;
            runBold = cell.bold;
            runItalic = cell.italic;
            runUnderline = cell.underline;
          }
          runBuf.write(cell.char);
        }
        flushBgRun(line.length);
        flushRun();

        if (normStart != null &&
            normEnd != null &&
            r >= normStart.row &&
            r <= normEnd.row) {
          final int selStartCol =
              (r == normStart.row ? normStart.col : 0).clamp(0, line.length);
          final int selEndCol = (r == normEnd.row ? normEnd.col : line.length)
              .clamp(0, line.length);
          if (selEndCol > selStartCol) {
            bgPaint.color = selectionColor;
            canvas.drawRect(
              Rect.fromLTWH(
                padding.left + selStartCol * cellWidth,
                y,
                (selEndCol - selStartCol) * cellWidth,
                cellHeight,
              ),
              bgPaint,
            );
          }
        }

        if (spans.isNotEmpty) {
          textPainter.text = TextSpan(children: spans);
          textPainter.layout();
          textPainter.paint(canvas, Offset(padding.left, y));
        }
      }
    } finally {
      textPainter.dispose();
    }

    if (isCursorVisible()) {
      final double cx = padding.left + controller.cursorCol * cellWidth;
      final double cy = padding.top + controller.absoluteCursorRow * cellHeight;
      bgPaint.color = cursorColor.withValues(alpha: 0.75);
      canvas.drawRect(Rect.fromLTWH(cx, cy, 2.0, cellHeight), bgPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AdwTerminalPainter oldDelegate) =>
      oldDelegate.controller != controller ||
      oldDelegate.baseStyle != baseStyle ||
      oldDelegate.cellWidth != cellWidth ||
      oldDelegate.cellHeight != cellHeight ||
      oldDelegate.padding != padding ||
      oldDelegate.viewportHeight != viewportHeight ||
      oldDelegate.foreground != foreground ||
      oldDelegate.background != background ||
      oldDelegate.cursorColor != cursorColor ||
      oldDelegate.selectionColor != selectionColor ||
      oldDelegate.selectionForeground != selectionForeground ||
      !listEquals(oldDelegate.ansiPalette, ansiPalette);
}
