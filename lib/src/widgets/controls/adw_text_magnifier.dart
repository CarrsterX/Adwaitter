part of 'adw_text_selection.dart';

/// Libadwaita `popover.magnifier` lens for touch text selection.
/// Displays a crisp `2.0×` vector-rendered text lens (matching GTK4's
/// `GtkMagnifier` at `100×60` @ `2.0×`, `padding: 8px`, `border-radius: 12px`,
/// `18×9` arrow = `116×85 px` total) when attached to an [EditableText],
/// falling back to [RawMagnifier] for non-editable selectable content.
///
/// Aligns the bottom arrow tip with the top border of the enclosing
/// [AdwInputBounds] whenever there is enough room above (`anchorTop >= 85px`),
/// and automatically flips below (`arrowOnTop: true`, top arrow tip aligned
/// with `inputBounds.bottom`) when the input sits near the top of the window.
class _AdwTextMagnifier extends StatefulWidget {
  final ValueNotifier<MagnifierInfo> magnifierInfo;
  final Rect? Function()? resolveInputBounds;
  final EditableTextState? Function()? resolveEditableText;

  const _AdwTextMagnifier({
    required this.magnifierInfo,
    this.resolveInputBounds,
    this.resolveEditableText,
  });

  // Exact GTK4 `gtk_text_ensure_magnifier` (`100×60` @ `2.0×`) + Libadwaita
  // `popover.magnifier` (`padding: 8px`, `border-radius: 12px`, `18×9` arrow).
  static const double _kLensWidth = 100.0;
  static const double _kLensHeight = 60.0;
  static const double _kPadding = 8.0;
  static const double _kArrowWidth = 18.0;
  static const double _kArrowHeight = 9.0;
  static const double _kOuterRadius = 12.0;
  static const double _kLensRadius = 0.0;
  static const double _kScale = 2.0;
  static const double _kTotalWidth = _kLensWidth + _kPadding * 2;
  static const double _kTotalHeight =
      _kLensHeight + _kPadding * 2 + _kArrowHeight;

  @override
  State<_AdwTextMagnifier> createState() => _AdwTextMagnifierState();
}

class _AdwTextMagnifierState extends State<_AdwTextMagnifier> {
  static bool _nativeLinuxMagnifierUnsupported = false;
  bool _nativeMagnifierActive = false;
  bool _nativeSyncInFlight = false;
  int _nativeSyncEpoch = 0;
  double? _lastGestureX;
  int _preferredSide = 0; // -1 = left of finger, 1 = right of finger, 0 = unset

  bool get _canUseNativeLinuxMagnifier =>
      !_nativeLinuxMagnifierUnsupported &&
      (AdwTextSelectionControls.platformDelegate?.supportsNativeMagnifier ??
          false) &&
      widget.resolveEditableText != null;

  void _hideNativeMagnifier() {
    _nativeSyncEpoch++;
    if (_nativeMagnifierActive || _nativeSyncInFlight) {
      _nativeMagnifierActive = false;
      _nativeSyncInFlight = false;
      AdwTextSelectionControls.platformDelegate
          ?.hideMagnifier()
          .catchError((_) {});
    }
  }

  static int _utf16ToCodePointIndex(String text, int utf16Offset) {
    final clamped = utf16Offset.clamp(0, text.length);
    if (clamped == 0) return 0;
    return text.substring(0, clamped).runes.length;
  }

  static String _resolveNativeFontFamily(String? raw) {
    if (raw == null || raw.isEmpty) return 'Sans';
    String name = raw;
    if (name.startsWith('packages/')) {
      final parts = name.split('/');
      if (parts.length >= 3) {
        name = parts.sublist(2).join('/');
      }
    }
    if (name == 'AdwaitaSans') return 'Adwaita Sans';
    if (name == 'AdwaitaMono') return 'Adwaita Mono';
    return name;
  }

  @override
  void dispose() {
    _hideNativeMagnifier();
    super.dispose();
  }

  static int _activeCaretOffset(
    EditableTextState editableState,
    double targetX,
    double targetY,
    int maxLength,
  ) {
    final sel = editableState.textEditingValue.selection;
    if (!sel.isValid) return maxLength;
    final base = sel.baseOffset.clamp(0, maxLength);
    final extent = sel.extentOffset.clamp(0, maxLength);
    if (base == extent) return extent;
    try {
      final render = editableState.renderEditable;
      final baseGlobal = render.localToGlobal(
        render.getLocalRectForCaret(TextPosition(offset: base)).center,
      );
      final extentGlobal = render.localToGlobal(
        render.getLocalRectForCaret(TextPosition(offset: extent)).center,
      );
      final target = Offset(targetX, targetY);
      return (target - baseGlobal).distanceSquared <
              (target - extentGlobal).distanceSquared
          ? base
          : extent;
    } catch (_) {
      return extent;
    }
  }

  static ({
    String lineText,
    int activeInLine,
    int selStartInLine,
    int selEndInLine,
    bool hasSelectionInLine,
  }) _sliceActiveLine(
    String displayText,
    int activeOffset,
    TextSelection sel,
  ) {
    final clampedActive = activeOffset.clamp(0, displayText.length);
    final lineStart = clampedActive == 0
        ? 0
        : displayText.lastIndexOf('\n', clampedActive - 1) + 1;
    final nextNl = displayText.indexOf('\n', clampedActive);
    final lineEnd = nextNl == -1 ? displayText.length : nextNl;
    final lineText = displayText.substring(lineStart, lineEnd);
    final activeInLine = (clampedActive - lineStart).clamp(0, lineText.length);

    final hasSel = sel.isValid &&
        !sel.isCollapsed &&
        sel.end > lineStart &&
        sel.start < lineEnd;
    final selStartInLine =
        hasSel ? (sel.start.clamp(lineStart, lineEnd) - lineStart) : 0;
    final selEndInLine =
        hasSel ? (sel.end.clamp(lineStart, lineEnd) - lineStart) : 0;
    return (
      lineText: lineText,
      activeInLine: activeInLine,
      selStartInLine: selStartInLine,
      selEndInLine: selEndInLine,
      hasSelectionInLine: hasSel,
    );
  }

  void _syncNativeLinuxMagnifier(
    BuildContext context,
    MagnifierInfo info,
    double targetX,
    double targetY,
    double anchorTop,
    EditableTextState editableState,
    Color lensBg,
  ) {
    final w = editableState.widget;
    final val = editableState.textEditingValue;
    final displayText =
        w.obscureText ? w.obscuringCharacter * val.text.length : val.text;
    final sel = val.selection;
    final activeOffset = _activeCaretOffset(
      editableState,
      targetX,
      targetY,
      displayText.length,
    );
    final slice = _sliceActiveLine(displayText, activeOffset, sel);
    final textColor = (w.style.color ?? AdwColors.light1).toARGB32();
    final selColor =
        (w.selectionColor ?? AdwColors.accentBlue.withValues(alpha: 0.30))
            .toARGB32();
    final cursorColor = w.cursorColor.toARGB32();

    final delegate = AdwTextSelectionControls.platformDelegate;
    if (delegate == null) return;
    final int epoch = ++_nativeSyncEpoch;
    _nativeSyncInFlight = true;
    delegate
        .updateMagnifier(
      AdwNativeMagnifierParams(
        x: targetX,
        y: anchorTop,
        text: slice.lineText,
        fontFamily: _resolveNativeFontFamily(w.style.fontFamily),
        fontSize: w.style.fontSize ?? 14.0,
        caretIndex: _utf16ToCodePointIndex(slice.lineText, slice.activeInLine),
        selectionStart:
            _utf16ToCodePointIndex(slice.lineText, slice.selStartInLine),
        selectionEnd:
            _utf16ToCodePointIndex(slice.lineText, slice.selEndInLine),
        hasSelection: slice.hasSelectionInLine,
        textColor: textColor,
        bgColor: lensBg.toARGB32(),
        selectionColor: selColor,
        cursorColor: cursorColor,
      ),
    )
        .then((ok) {
      if (!mounted || _nativeSyncEpoch != epoch) {
        if (ok) {
          delegate.hideMagnifier().catchError((_) {});
        }
        return;
      }
      _nativeSyncInFlight = false;
      if (ok) {
        if (!_nativeMagnifierActive) {
          setState(() => _nativeMagnifierActive = true);
        }
      } else {
        _nativeLinuxMagnifierUnsupported = true;
        if (_nativeMagnifierActive) {
          setState(() => _nativeMagnifierActive = false);
        }
      }
    }).catchError((_) {
      if (_nativeSyncEpoch == epoch) {
        _nativeSyncInFlight = false;
      }
      _nativeLinuxMagnifierUnsupported = true;
      if (mounted && _nativeMagnifierActive) {
        setState(() => _nativeMagnifierActive = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final bool isAndroidSideMagnifier =
        defaultTargetPlatform == TargetPlatform.android;
    const double arrowH = _AdwTextMagnifier._kArrowHeight;
    final double lensWidth =
        isAndroidSideMagnifier ? 76.0 : _AdwTextMagnifier._kLensWidth;
    final double lensHeight =
        isAndroidSideMagnifier ? 44.0 : _AdwTextMagnifier._kLensHeight;
    final double padding =
        isAndroidSideMagnifier ? 6.0 : _AdwTextMagnifier._kPadding;
    final double totalWidth = isAndroidSideMagnifier
        ? lensWidth + padding * 2 + arrowH
        : _AdwTextMagnifier._kTotalWidth;
    final double totalHeight = isAndroidSideMagnifier
        ? lensHeight + padding * 2
        : _AdwTextMagnifier._kTotalHeight;
    const outerRadius = _AdwTextMagnifier._kOuterRadius;
    const arrowWidth = _AdwTextMagnifier._kArrowWidth;
    const scale = _AdwTextMagnifier._kScale;

    return ValueListenableBuilder<MagnifierInfo>(
      valueListenable: widget.magnifierInfo,
      builder: (context, info, _) {
        if (info == MagnifierInfo.empty) {
          _lastGestureX = null;
          _preferredSide = 0;
          _hideNativeMagnifier();
          return const SizedBox.shrink();
        }
        final bool hasCaretPosition = info.caretRect != Rect.zero;
        final double rawTargetX = hasCaretPosition
            ? info.caretRect.center.dx
            : info.globalGesturePosition.dx;
        final Rect horizontalBounds = !info.currentLineBoundaries.isEmpty
            ? info.currentLineBoundaries
            : info.fieldBounds;
        final targetX = rawTargetX
            .clamp(
              horizontalBounds.isEmpty ? 0.0 : horizontalBounds.left,
              horizontalBounds.isEmpty
                  ? screenSize.width
                  : horizontalBounds.right,
            )
            .toDouble();
        final double rawTargetY = hasCaretPosition
            ? info.caretRect.center.dy
            : (!info.currentLineBoundaries.isEmpty
                ? info.currentLineBoundaries.center.dy
                : info.globalGesturePosition.dy);
        final double targetY = !info.fieldBounds.isEmpty
            ? rawTargetY
                .clamp(info.fieldBounds.top, info.fieldBounds.bottom)
                .toDouble()
            : rawTargetY;

        final EditableTextState? editableState =
            widget.resolveEditableText?.call();

        final double left;
        if (defaultTargetPlatform == TargetPlatform.android) {
          const double edgeMargin = 8.0;
          const double fingerGap = 24.0;
          final double fingerX = info.globalGesturePosition.dx;
          final double dx =
              _lastGestureX != null ? fingerX - _lastGestureX! : 0.0;
          _lastGestureX = fingerX;

          final double leftSpace = fingerX - fingerGap - edgeMargin;
          final double rightSpace =
              (screenSize.width - edgeMargin) - (fingerX + fingerGap);
          final bool hasLeftSpace = leftSpace >= totalWidth;
          final bool hasRightSpace = rightSpace >= totalWidth;

          int desiredSide = 0;
          if (dx > 1.5) {
            desiredSide = -1; // Swiping right -> place magnifier on the left
          } else if (dx < -1.5) {
            desiredSide = 1; // Swiping left -> place magnifier on the right
          }

          if (_preferredSide == 0) {
            if (desiredSide == -1) {
              _preferredSide = hasLeftSpace ? -1 : 1;
            } else if (desiredSide == 1) {
              _preferredSide = hasRightSpace ? 1 : -1;
            } else {
              _preferredSide = leftSpace >= rightSpace ? -1 : 1;
            }
          } else if (desiredSide != 0 && desiredSide != _preferredSide) {
            // Only switch to the opposite side once there is enough room.
            if ((desiredSide == -1 && hasLeftSpace) ||
                (desiredSide == 1 && hasRightSpace)) {
              _preferredSide = desiredSide;
            }
          }

          final double desiredLeft = _preferredSide == -1
              ? fingerX - fingerGap - totalWidth
              : fingerX + fingerGap;
          left = desiredLeft
              .clamp(
                edgeMargin,
                math.max(
                    edgeMargin, screenSize.width - totalWidth - edgeMargin),
              )
              .toDouble();
        } else {
          left = (targetX - totalWidth / 2)
              .clamp(
                8.0,
                math.max(8.0, screenSize.width - totalWidth - 8.0),
              )
              .toDouble();
        }

        final Rect? inputBounds = widget.resolveInputBounds?.call();
        final double anchorTop = inputBounds != null
            ? inputBounds.top
            : (!info.caretRect.isEmpty
                ? info.caretRect.top - 4.0
                : info.globalGesturePosition.dy - 14.0);

        final theme = AdwTheme.maybeOf(context);
        final Color lensBg =
            theme?.colors.windowBackground ?? AdwColors.fallbackDarkWindow;

        if (_canUseNativeLinuxMagnifier &&
            editableState != null &&
            editableState.mounted) {
          _syncNativeLinuxMagnifier(
            context,
            info,
            targetX,
            targetY,
            anchorTop,
            editableState,
            lensBg,
          );
          if (_nativeMagnifierActive) {
            return const SizedBox.shrink(
              key: AdwTextSelectionControls.magnifierKey,
            );
          }
        } else {
          _hideNativeMagnifier();
        }

        final double boxWidth = totalWidth;
        final double boxHeight = totalHeight;
        final double anchorBottom = inputBounds != null
            ? inputBounds.bottom
            : (!info.caretRect.isEmpty
                ? info.caretRect.bottom + 4.0
                : info.globalGesturePosition.dy + 14.0);
        final bool flipBelow = !isAndroidSideMagnifier &&
            anchorTop - boxHeight < 4.0 &&
            anchorBottom + boxHeight <= screenSize.height - 4.0;
        final _MagnifierArrowSide arrowSide = isAndroidSideMagnifier
            ? (_preferredSide == -1
                ? _MagnifierArrowSide.right
                : _MagnifierArrowSide.left)
            : (flipBelow
                ? _MagnifierArrowSide.top
                : _MagnifierArrowSide.bottom);

        final double top = isAndroidSideMagnifier
            ? (targetY - boxHeight / 2)
                .clamp(
                  8.0,
                  math.max(8.0, screenSize.height - boxHeight - 8.0),
                )
                .toDouble()
            : flipBelow
                ? anchorBottom
                    .clamp(
                      0.0,
                      math.max(0.0, screenSize.height - boxHeight - 4.0),
                    )
                    .toDouble()
                : (anchorTop - boxHeight)
                    .clamp(
                      0.0,
                      math.max(0.0, screenSize.height - boxHeight - 4.0),
                    )
                    .toDouble();

        final double arrowOffset = isAndroidSideMagnifier
            ? (targetY - top)
                .clamp(
                  outerRadius + arrowWidth / 2 + 2.0,
                  boxHeight - outerRadius - arrowWidth / 2 - 2.0,
                )
                .toDouble()
            : (targetX - left)
                .clamp(
                  outerRadius + arrowWidth / 2 + 2.0,
                  boxWidth - outerRadius - arrowWidth / 2 - 2.0,
                )
                .toDouble();

        final double lensLeftInWidget =
            arrowSide == _MagnifierArrowSide.left ? padding + arrowH : padding;
        final double lensTopInWidget =
            arrowSide == _MagnifierArrowSide.top ? padding + arrowH : padding;
        final lensCenterGlobal = Offset(
          left + lensLeftInWidget + lensWidth / 2,
          top + lensTopInWidget + lensHeight / 2,
        );
        final focalOffset = Offset(targetX, targetY) - lensCenterGlobal;

        final Widget lensContent =
            editableState != null && editableState.mounted
                ? CustomPaint(
                    size: Size(lensWidth, lensHeight),
                    painter: _AdwVectorTextMagnifierPainter(
                      editableState: editableState,
                      textDirection: Directionality.of(context),
                      backgroundColor: lensBg,
                      scale: scale,
                      activeOffset: _activeCaretOffset(
                        editableState,
                        targetX,
                        targetY,
                        editableState.textEditingValue.text.length,
                      ),
                    ),
                  )
                : RawMagnifier(
                    size: Size(lensWidth, lensHeight),
                    magnificationScale: scale,
                    focalPointOffset: focalOffset,
                    decoration: const MagnifierDecoration(),
                  );

        return Positioned(
          key: AdwTextSelectionControls.magnifierKey,
          left: left,
          top: top,
          child: IgnorePointer(
            child: SizedBox(
              width: boxWidth,
              height: boxHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: lensLeftInWidget,
                    top: lensTopInWidget,
                    child: ClipRect(child: lensContent),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _AdwMagnifierFramePainter(
                        lensRect: Rect.fromLTWH(
                          lensLeftInWidget,
                          lensTopInWidget,
                          lensWidth,
                          lensHeight,
                        ),
                        arrowSide: arrowSide,
                        arrowCenter: arrowOffset,
                        frameColor: theme?.colors.magnifierFrameColor ??
                            AdwColors.osdMagnifierFrameColor,
                        borderColor: theme?.colors.magnifierBorderColor ??
                            AdwColors.osdMagnifierBorderColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AdwVectorTextMagnifierPainter extends CustomPainter {
  final EditableTextState editableState;
  final TextDirection textDirection;
  final Color backgroundColor;
  final double scale;
  final int activeOffset;

  const _AdwVectorTextMagnifierPainter({
    required this.editableState,
    required this.textDirection,
    required this.backgroundColor,
    required this.scale,
    required this.activeOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Fill lens with crisp input background color.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = backgroundColor,
    );

    final widget = editableState.widget;
    final value = editableState.textEditingValue;
    final rawText = value.text;
    final displayText = widget.obscureText
        ? widget.obscuringCharacter * rawText.length
        : rawText;
    final sel = value.selection;
    final slice = _AdwTextMagnifierState._sliceActiveLine(
      displayText,
      activeOffset,
      sel,
    );

    final baseStyle = widget.style;
    final scaledStyle = baseStyle.copyWith(
      fontSize: (baseStyle.fontSize ?? 14.0) * scale,
    );

    final painter = TextPainter(
      text: TextSpan(text: slice.lineText, style: scaledStyle),
      textDirection: textDirection,
      maxLines: 1,
    )..layout();

    final caretOffset = painter.getOffsetForCaret(
      TextPosition(offset: slice.activeInLine),
      Rect.zero,
    );

    final dx = size.width / 2 - caretOffset.dx;
    final dy = (size.height - painter.height) / 2;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(dx, dy);

    // 2. Paint selection highlight boxes at 2.0x vector resolution (matching
    //    GTK4's full vertical selection band inside the 60px lens).
    if (slice.hasSelectionInLine) {
      final selColor = widget.selectionColor;
      if (selColor != null) {
        final boxes = painter.getBoxesForSelection(
          TextSelection(
            baseOffset: slice.selStartInLine,
            extentOffset: slice.selEndInLine,
          ),
        );
        final selPaint = Paint()..color = selColor;
        const double verticalPad = 6.0;
        for (final box in boxes) {
          final rect = box.toRect();
          canvas.drawRect(
            Rect.fromLTRB(
              rect.left,
              rect.top - verticalPad,
              rect.right,
              rect.bottom + verticalPad,
            ),
            selPaint,
          );
        }
      }
    }

    // 3. Paint crisp 2.0x vector text.
    painter.paint(canvas, Offset.zero);

    // 4. Paint crisp 2.0x caret bar ONLY when selection is collapsed
    //    (matching GTK4, which hides the caret line while a range is selected).
    if (!sel.isValid || sel.isCollapsed) {
      final caretHeight = painter.preferredLineHeight;
      final caretWidth = math.max(1.5, widget.cursorWidth * scale);
      canvas.drawRect(
        Rect.fromLTWH(
          caretOffset.dx - caretWidth / 2,
          caretOffset.dy,
          caretWidth,
          caretHeight,
        ),
        Paint()..color = widget.cursorColor,
      );
    }

    canvas.restore();
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant _AdwVectorTextMagnifierPainter oldDelegate) =>
      true;
}

enum _MagnifierArrowSide { top, bottom, left, right }

class _AdwMagnifierFramePainter extends CustomPainter {
  final Rect lensRect;
  final _MagnifierArrowSide arrowSide;
  final double arrowCenter;
  final Color frameColor;
  final Color borderColor;

  const _AdwMagnifierFramePainter({
    required this.lensRect,
    required this.arrowSide,
    required this.arrowCenter,
    required this.frameColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double arrowW = _AdwTextMagnifier._kArrowWidth;
    const double arrowH = _AdwTextMagnifier._kArrowHeight;
    const double outerR = _AdwTextMagnifier._kOuterRadius;
    const double lensR = _AdwTextMagnifier._kLensRadius;

    final double bodyLeft =
        arrowSide == _MagnifierArrowSide.left ? arrowH : 0.0;
    final double bodyRight = arrowSide == _MagnifierArrowSide.right
        ? size.width - arrowH
        : size.width;
    final double bodyTop = arrowSide == _MagnifierArrowSide.top ? arrowH : 0.0;
    final double bodyBottom = arrowSide == _MagnifierArrowSide.bottom
        ? size.height - arrowH
        : size.height;
    final outerRect = Rect.fromLTRB(bodyLeft, bodyTop, bodyRight, bodyBottom);

    Path outerPath = Path()
      ..addRRect(
          RRect.fromRectAndRadius(outerRect, const Radius.circular(outerR)));

    const halfW = arrowW / 2;
    switch (arrowSide) {
      case _MagnifierArrowSide.top:
        final arrow = Path()
          ..moveTo(arrowCenter - halfW, bodyTop + 1)
          ..lineTo(arrowCenter, 0)
          ..lineTo(arrowCenter + halfW, bodyTop + 1)
          ..close();
        outerPath = Path.combine(PathOperation.union, outerPath, arrow);
      case _MagnifierArrowSide.bottom:
        final arrow = Path()
          ..moveTo(arrowCenter - halfW, bodyBottom - 1)
          ..lineTo(arrowCenter, size.height)
          ..lineTo(arrowCenter + halfW, bodyBottom - 1)
          ..close();
        outerPath = Path.combine(PathOperation.union, outerPath, arrow);
      case _MagnifierArrowSide.left:
        final arrow = Path()
          ..moveTo(bodyLeft + 1, arrowCenter - halfW)
          ..lineTo(0, arrowCenter)
          ..lineTo(bodyLeft + 1, arrowCenter + halfW)
          ..close();
        outerPath = Path.combine(PathOperation.union, outerPath, arrow);
      case _MagnifierArrowSide.right:
        final arrow = Path()
          ..moveTo(bodyRight - 1, arrowCenter - halfW)
          ..lineTo(size.width, arrowCenter)
          ..lineTo(bodyRight - 1, arrowCenter + halfW)
          ..close();
        outerPath = Path.combine(PathOperation.union, outerPath, arrow);
    }

    final holePath = Path()
      ..addRRect(
          RRect.fromRectAndRadius(lensRect, const Radius.circular(lensR)));

    // Punched-out OSD frame (outer popover minus lens hole).
    final framePath =
        Path.combine(PathOperation.difference, outerPath, holePath);

    canvas.drawPath(
      framePath,
      Paint()
        ..color = frameColor
        ..style = PaintingStyle.fill,
    );

    // Subtle 1px rim around outer popover only (`box-shadow: 0 0 1px RGB(255 255 255 / 10%)`).
    canvas.drawPath(
      outerPath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _AdwMagnifierFramePainter oldDelegate) =>
      oldDelegate.lensRect != lensRect ||
      oldDelegate.arrowSide != arrowSide ||
      oldDelegate.arrowCenter != arrowCenter ||
      oldDelegate.frameColor != frameColor ||
      oldDelegate.borderColor != borderColor;
}
