part of 'adw_tab_view.dart';

class _AdwTabThumbnailCard extends StatefulWidget {
  final GlobalKey? thumbnailKey;
  final AdwTabPage page;
  final double virtualWidth;
  final double virtualHeight;
  final BoxFit previewFit;
  final bool isSelected;
  final bool showIcon;
  final Widget Function(BuildContext context, AdwTabPage page)?
      thumbnailBuilder;
  final VoidCallback onSelect;
  final VoidCallback onCloseOrUnpin;
  final VoidCallback? onIndicatorTap;
  final void Function(Offset globalPosition)? onContextMenu;

  const _AdwTabThumbnailCard({
    this.thumbnailKey,
    required this.page,
    this.virtualWidth = 680.0,
    this.virtualHeight = 462.0,
    this.previewFit = BoxFit.cover,
    required this.isSelected,
    this.showIcon = true,
    this.thumbnailBuilder,
    required this.onSelect,
    required this.onCloseOrUnpin,
    this.onIndicatorTap,
    this.onContextMenu,
  });

  @override
  State<_AdwTabThumbnailCard> createState() => _AdwTabThumbnailCardState();
}

class _AdwTabThumbnailCardState extends State<_AdwTabThumbnailCard> {
  ui.Image? _sourceSnapshot;
  ui.Image? _snapshotClone;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _syncSnapshot();
  }

  @override
  void didUpdateWidget(covariant _AdwTabThumbnailCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSnapshot();
  }

  void _syncSnapshot() {
    final current = widget.page.thumbnailSnapshot;
    if (identical(current, _sourceSnapshot)) return;
    _snapshotClone?.dispose();
    _sourceSnapshot = current;
    _snapshotClone = current?.clone();
  }

  @override
  void dispose() {
    _snapshotClone?.dispose();
    _snapshotClone = null;
    _sourceSnapshot = null;
    super.dispose();
  }

  Widget _buildPreviewBody(BuildContext context, AdwThemeData theme) {
    final pageBuilder = widget.page.thumbnailBuilder;
    if (pageBuilder != null) {
      return RepaintBoundary(
        child: FittedBox(
          fit: widget.previewFit,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: widget.virtualWidth,
            height: widget.virtualHeight,
            child: pageBuilder(context),
          ),
        ),
      );
    }

    final overviewBuilder = widget.thumbnailBuilder;
    if (overviewBuilder != null) {
      return RepaintBoundary(
        child: FittedBox(
          fit: widget.previewFit,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: widget.virtualWidth,
            height: widget.virtualHeight,
            child: overviewBuilder(context, widget.page),
          ),
        ),
      );
    }

    if (_snapshotClone != null) {
      final img = _snapshotClone!;
      return LayoutBuilder(
        builder: (context, constraints) {
          final double imgAspect = img.width > 0 ? img.height / img.width : 1.0;
          final bool hasBoxSize = constraints.maxWidth.isFinite &&
              constraints.maxWidth > 0 &&
              constraints.maxHeight.isFinite &&
              constraints.maxHeight > 0;
          final double boxAspect = hasBoxSize
              ? constraints.maxHeight / constraints.maxWidth
              : imgAspect;
          final double aspectDelta = math.max(
            imgAspect / boxAspect,
            boxAspect / imgAspect,
          );
          final bool orientationMismatch = aspectDelta > 1.35;
          return RawImage(
            image: img,
            fit: orientationMismatch ? BoxFit.contain : widget.previewFit,
            alignment:
                orientationMismatch ? Alignment.topCenter : Alignment.topLeft,
            width: double.infinity,
            height: double.infinity,
            filterQuality: FilterQuality.medium,
          );
        },
      );
    }

    // Fallback surface for background tabs that have not yet been painted.
    return Center(
      child: widget.showIcon && widget.page.icon != null
          ? Opacity(
              opacity: 0.35,
              child: IconTheme(
                data: IconThemeData(
                  size: 32,
                  color: theme.colors.windowForeground,
                ),
                child: widget.page.icon!,
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final fg = theme.colors.windowForeground;

    return ListenableBuilder(
      listenable: widget.page,
      builder: (context, _) {
        _syncSnapshot();
        final previewColor =
            widget.page.thumbnailColor ?? theme.colors.windowBackground;
        final closeBg = theme.colors.tabOverviewCloseBackground;

        return Semantics(
          button: true,
          selected: widget.isSelected,
          label: widget.page.title,
          onTap: widget.onSelect,
          child: FocusableActionDetector(
            mouseCursor: SystemMouseCursors.click,
            onShowFocusHighlight: (focused) {
              if (_isFocused != focused) {
                setState(() => _isFocused = focused);
              }
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onSelect();
                  return null;
                },
              ),
            },
            child: Listener(
              onPointerDown: (event) {
                if (event.buttons == kMiddleMouseButton &&
                    !widget.page.pinned) {
                  widget.onCloseOrUnpin();
                } else if (event.buttons == kSecondaryMouseButton) {
                  widget.onContextMenu?.call(event.position);
                }
              },
              child: GestureDetector(
                onTap: widget.onSelect,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              key: widget.thumbnailKey,
                              decoration: BoxDecoration(
                                color: previewColor,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _isFocused
                                      ? theme.colors.focusBorderColor
                                      : fg.withValues(alpha: 0.08),
                                  width: _isFocused ? 2 : 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: IgnorePointer(
                                  child: ExcludeFocus(
                                    child: ExcludeSemantics(
                                      child: _buildPreviewBody(context, theme),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (widget.page.indicatorIcon != null)
                              PositionedDirectional(
                                start: 8,
                                top: 8,
                                child: _TabCircleIconButton(
                                  size: 28,
                                  backgroundColor: closeBg,
                                  onTap: widget.page.indicatorActivates
                                      ? widget.onIndicatorTap
                                      : null,
                                  child: IconTheme(
                                    data: const IconThemeData(
                                      size: 14,
                                      color: AdwColors.light1,
                                    ),
                                    child: widget.page.indicatorIcon!,
                                  ),
                                ),
                              ),
                            PositionedDirectional(
                              end: 8,
                              top: 8,
                              child: _TabCircleIconButton(
                                size: 28,
                                backgroundColor: closeBg,
                                onTap: widget.onCloseOrUnpin,
                                child: CustomPaint(
                                  size: const Size(12, 12),
                                  painter: widget.page.pinned
                                      ? const _TabUnpinPainter(
                                          color: AdwColors.light1,
                                        )
                                      : const AdwCloseGlyphPainter(
                                          color: AdwColors.light1,
                                          strokeWidth: 2.0,
                                        ),
                                ),
                              ),
                            ),
                            if (widget.page.needsAttention)
                              PositionedDirectional(
                                end: -4,
                                top: -4,
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: theme.colors.accentColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.page.loading) ...[
                            AdwSpinner(size: 14, color: fg),
                            const SizedBox(width: 6),
                          ] else if (widget.showIcon &&
                              widget.page.icon != null) ...[
                            IconTheme(
                              data: IconThemeData(size: 16, color: fg),
                              child: widget.page.icon!,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              widget.page.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.typography.body.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w400,
                                color: fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabUnpinPainter extends CustomPainter {
  final Color color;

  const _TabUnpinPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.36),
      size.width * 0.20,
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.5, size.height * 0.56),
      Offset(size.width * 0.5, size.height * 0.86),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _TabUnpinPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _TabCounterFramePainter extends CustomPainter {
  final Color color;

  const _TabCounterFramePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 16.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(1.0 * u, 1.0 * u, 15.0 * u, 15.0 * u),
        Radius.circular(2.94 * u),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _TabCounterFramePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _OverviewSearchIconPainter extends CustomPainter {
  final Color color;

  const _OverviewSearchIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 16.0;
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(
          Rect.fromCircle(center: Offset(6.5 * u, 6.5 * u), radius: 6.5 * u))
      ..addOval(
          Rect.fromCircle(center: Offset(6.5 * u, 6.5 * u), radius: 4.5 * u));
    canvas.drawPath(ring, fillPaint);

    final handlePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * u
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(10.3 * u, 10.3 * u),
      Offset(14.0 * u, 14.0 * u),
      handlePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _OverviewSearchIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _OverviewTabNewIconPainter extends CustomPainter {
  final Color color;

  const _OverviewTabNewIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 16.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, 16 * u, 16 * u),
        Radius.circular(3 * u),
      ))
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(2 * u, 2 * u, 12 * u, 12 * u),
        Radius.circular(1 * u),
      ));
    canvas.drawPath(frame, paint);

    canvas.drawRect(Rect.fromLTWH(7 * u, 4 * u, 2 * u, 8 * u), paint);
    canvas.drawRect(Rect.fromLTWH(4 * u, 7 * u, 8 * u, 2 * u), paint);
  }

  @override
  bool shouldRepaint(covariant _OverviewTabNewIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
