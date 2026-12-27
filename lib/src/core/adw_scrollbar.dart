import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/adw_curves.dart';
import '../theme/adw_desktop_settings.dart';
import '../theme/adw_theme.dart';

/// Libadwaita / GTK4 overlay scrollbar indicator (`AdwScrollbar`).
///
/// Mirrors GTK4 `scrollbar.overlay-indicator`, reserving zero layout space,
/// appearing as a `3px` pill on hover/scroll, and expanding smoothly to `7px`
/// when hovered or dragged directly.
///
/// ```dart
/// AdwScrollbar(
///   axisDirection: AxisDirection.down,
///   child: ListView(children: const []),
/// )
/// ```
///
/// {@category Core}
class AdwScrollbar extends StatefulWidget {
  /// Scroll direction of the wrapped scrollable widget.
  final AxisDirection axisDirection;

  /// Optional [ScrollController] attached to the wrapped scrollable.
  final ScrollController? controller;

  /// Scrollable subtree overlaid with the Adwaita scrollbar indicator.
  final Widget child;

  /// Creates a Libadwaita overlay scrollbar.
  const AdwScrollbar({
    super.key,
    required this.axisDirection,
    this.controller,
    required this.child,
  });

  @override
  State<AdwScrollbar> createState() => _AdwScrollbarState();
}

class _AdwScrollbarState extends State<AdwScrollbar> {
  bool _hasMetrics = false;
  double _pixels = 0.0;
  double _minScrollExtent = 0.0;
  double _maxScrollExtent = 0.0;
  double _viewportDimension = 0.0;

  bool _isViewHovered = false;
  bool _isThumbHovered = false;
  bool _isScrolling = false;
  bool _isDragging = false;
  bool _isTouchDevice = false;

  Timer? _fadeTimer;
  Timer? _hoverFadeTimer;
  bool _rebuildScheduled = false;
  double _dragStartOffset = 0.0;
  double _dragStartPixels = 0.0;

  @override
  void initState() {
    super.initState();
    AdwDesktopSettings.overlayScrolling.addListener(_onOverlayScrollingChanged);
  }

  void _onOverlayScrollingChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AdwDesktopSettings.overlayScrolling
        .removeListener(_onOverlayScrollingChanged);
    _fadeTimer?.cancel();
    _hoverFadeTimer?.cancel();
    super.dispose();
  }

  bool _updateMetrics(ScrollMetrics metrics) {
    final changed = !_hasMetrics ||
        _pixels != metrics.pixels ||
        _minScrollExtent != metrics.minScrollExtent ||
        _maxScrollExtent != metrics.maxScrollExtent ||
        _viewportDimension != metrics.viewportDimension;

    if (changed) {
      _hasMetrics = true;
      _pixels = metrics.pixels;
      _minScrollExtent = metrics.minScrollExtent;
      _maxScrollExtent = metrics.maxScrollExtent;
      _viewportDimension = metrics.viewportDimension;
    }
    return changed;
  }

  void _scheduleHide() {
    _fadeTimer?.cancel();
    _fadeTimer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted) {
        setState(() => _isScrolling = false);
      }
    });
  }

  void _scheduleHoverHide() {
    _hoverFadeTimer?.cancel();
    _hoverFadeTimer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted) {
        setState(() => _isViewHovered = false);
      }
    });
  }

  void _safeSetState() {
    if (!mounted) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      setState(() {});
    } else if (!_rebuildScheduled) {
      _rebuildScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _rebuildScheduled = false;
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  bool _handleScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.depth == 0 && _updateMetrics(notification.metrics)) {
      _safeSetState();
    }
    return false;
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;

    final metricsChanged = _updateMetrics(notification.metrics);
    bool scrollingChanged = false;
    if (notification is ScrollStartNotification ||
        notification is ScrollUpdateNotification) {
      if (!_isScrolling) {
        _isScrolling = true;
        scrollingChanged = true;
      }
      _scheduleHide();
    } else if (notification is ScrollEndNotification) {
      _scheduleHide();
    }
    if (metricsChanged || scrollingChanged) {
      _safeSetState();
    }
    return false;
  }

  ScrollPosition? _resolveScrollPosition() {
    final controller = widget.controller;
    if (controller == null || controller.positions.length != 1) return null;
    return controller.positions.first;
  }

  void _onDragStart(DragStartDetails details) {
    final position = _resolveScrollPosition();
    if (position == null) return;
    final axis = axisDirectionToAxis(widget.axisDirection);
    setState(() {
      _isDragging = true;
      _dragStartOffset = axis == Axis.vertical
          ? details.localPosition.dy
          : details.localPosition.dx;
      _dragStartPixels = position.pixels;
    });
  }

  void _onDragUpdate(
      DragUpdateDetails details, double trackLength, double thumbLength) {
    final position = _resolveScrollPosition();
    if (position == null) return;
    final maxTrackTravel = trackLength - thumbLength;
    final maxScrollTravel = _maxScrollExtent - _minScrollExtent;
    if (!maxTrackTravel.isFinite ||
        maxTrackTravel <= 0 ||
        !maxScrollTravel.isFinite ||
        maxScrollTravel <= 0) {
      return;
    }

    final axis = axisDirectionToAxis(widget.axisDirection);
    final currentOffset = axis == Axis.vertical
        ? details.localPosition.dy
        : details.localPosition.dx;
    final deltaPx = currentOffset - _dragStartOffset;
    final isReversed = widget.axisDirection == AxisDirection.up ||
        widget.axisDirection == AxisDirection.left;
    final scrollDelta = (deltaPx / maxTrackTravel) * maxScrollTravel;
    if (!scrollDelta.isFinite) return;
    final double target =
        (_dragStartPixels + (isReversed ? -scrollDelta : scrollDelta))
            .clamp(_minScrollExtent, _maxScrollExtent)
            .toDouble();
    if (!target.isFinite) return;

    position.jumpTo(target);
  }

  void _onDragEnd(DragEndDetails details) {
    if (_isDragging) {
      setState(() => _isDragging = false);
      _scheduleHide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final isDark = theme.colors.isDark;
    final animDuration =
        AdwCurves.resolve(context, AdwCurves.scrollbarDuration);

    final isScrollable = _hasMetrics &&
        _minScrollExtent.isFinite &&
        _maxScrollExtent.isFinite &&
        _viewportDimension.isFinite &&
        (_maxScrollExtent > _minScrollExtent) &&
        _viewportDimension > 0;
    final alwaysShow = !AdwDesktopSettings.overlayScrolling.value;
    final isVisible = isScrollable &&
        (alwaysShow ||
            _isViewHovered ||
            _isThumbHovered ||
            _isScrolling ||
            _isDragging);
    final isExpanded =
        alwaysShow || _isThumbHovered || (_isDragging && !_isTouchDevice);

    // GTK4 `scrollbar slider`: slim idle pill, 7px hovered (9px with border).
    final thickness = isExpanded ? (isDark ? 9.0 : 7.0) : (isDark ? 4.0 : 2.5);
    final troughThickness = isExpanded ? 8.0 : 0.0;
    final troughColor = isExpanded
        ? theme.colors.scrollbarTroughColor
        : const Color(0x00000000);
    final thumbColor = _isDragging
        ? theme.colors.scrollbarThumbActiveColor
        : isExpanded
            ? theme.colors.scrollbarThumbHoverColor
            : theme.colors.scrollbarThumbColor;
    final darkBorder = isDark
        ? Border.all(
            color: isExpanded
                ? theme.colors.scrollbarDarkBorderHoverColor
                : theme.colors.scrollbarDarkBorderColor,
            width: 1.0,
          )
        : null;

    final axis = axisDirectionToAxis(widget.axisDirection);
    final isReversed = widget.axisDirection == AxisDirection.up ||
        widget.axisDirection == AxisDirection.left;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final bool verticalOnLeft = axis == Axis.vertical && isRtl;

    return MouseRegion(
      onEnter: (_) {
        _hoverFadeTimer?.cancel();
        if (!_isViewHovered) {
          setState(() => _isViewHovered = true);
        }
      },
      onExit: (_) => _scheduleHoverHide(),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _handleScrollMetrics,
        child: NotificationListener<ScrollNotification>(
          onNotification: _handleScrollNotification,
          child: Stack(
            children: [
              widget.child,
              if (isScrollable)
                Positioned(
                  top: axis == Axis.vertical ? 6.0 : null,
                  bottom: axis == Axis.vertical ? 6.0 : 2.0,
                  left: axis == Axis.horizontal
                      ? 6.0
                      : (verticalOnLeft ? 2.0 : null),
                  right: axis == Axis.horizontal
                      ? 6.0
                      : (verticalOnLeft ? null : 2.0),
                  child: IgnorePointer(
                    ignoring: !isVisible && !_isDragging,
                    child: RepaintBoundary(
                      child: AnimatedOpacity(
                        opacity: isVisible ? 1.0 : 0.0,
                        duration: isVisible
                            ? animDuration
                            : AdwCurves.resolve(
                                context,
                                const Duration(milliseconds: 1000),
                              ),
                        curve: AdwCurves.easeOutQuad,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final trackLength = axis == Axis.vertical
                                ? constraints.maxHeight
                                : constraints.maxWidth;
                            if (!trackLength.isFinite || trackLength < 2.0) {
                              return const SizedBox.shrink();
                            }

                            final contentExtent =
                                (_maxScrollExtent - _minScrollExtent) +
                                    _viewportDimension;
                            if (!contentExtent.isFinite || contentExtent <= 0) {
                              return const SizedBox.shrink();
                            }
                            final rawThumbLength =
                                (_viewportDimension / contentExtent) *
                                    trackLength;
                            final double thumbLength = rawThumbLength
                                .clamp(math.min(32.0, trackLength), trackLength)
                                .toDouble();
                            final double maxTrackTravel =
                                math.max(0.0, trackLength - thumbLength);
                            final double scrollFraction =
                                (_maxScrollExtent - _minScrollExtent) > 0
                                    ? ((_pixels - _minScrollExtent) /
                                            (_maxScrollExtent -
                                                _minScrollExtent))
                                        .clamp(0.0, 1.0)
                                        .toDouble()
                                    : 0.0;
                            final thumbOffset = (isReversed
                                    ? (1.0 - scrollFraction)
                                    : scrollFraction) *
                                maxTrackTravel;
                            final double troughLength =
                                math.max(0.0, trackLength - 2.0);
                            final double expandedCrossInset =
                                isExpanded ? (isDark ? 7.0 : 6.0) : 0.0;

                            return Listener(
                              onPointerDown: (event) {
                                final isTouch =
                                    event.kind == PointerDeviceKind.touch;
                                if (isTouch != _isTouchDevice) {
                                  setState(() => _isTouchDevice = isTouch);
                                }
                              },
                              child: MouseRegion(
                                onEnter: (_) =>
                                    setState(() => _isThumbHovered = true),
                                onExit: (_) =>
                                    setState(() => _isThumbHovered = false),
                                child: RawGestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  gestures: <Type, GestureRecognizerFactory>{
                                    if (!_isTouchDevice &&
                                        axis == Axis.vertical)
                                      VerticalDragGestureRecognizer:
                                          GestureRecognizerFactoryWithHandlers<
                                              VerticalDragGestureRecognizer>(
                                        VerticalDragGestureRecognizer.new,
                                        (instance) {
                                          instance
                                            ..onStart = _onDragStart
                                            ..onUpdate = (d) {
                                              _onDragUpdate(
                                                d,
                                                trackLength,
                                                thumbLength,
                                              );
                                            }
                                            ..onEnd = _onDragEnd;
                                        },
                                      ),
                                    if (!_isTouchDevice &&
                                        axis == Axis.horizontal)
                                      HorizontalDragGestureRecognizer:
                                          GestureRecognizerFactoryWithHandlers<
                                              HorizontalDragGestureRecognizer>(
                                        HorizontalDragGestureRecognizer.new,
                                        (instance) {
                                          instance
                                            ..onStart = _onDragStart
                                            ..onUpdate = (d) {
                                              _onDragUpdate(
                                                d,
                                                trackLength,
                                                thumbLength,
                                              );
                                            }
                                            ..onEnd = _onDragEnd;
                                        },
                                      ),
                                    if (_isTouchDevice &&
                                        isVisible &&
                                        widget.controller != null)
                                      LongPressGestureRecognizer:
                                          GestureRecognizerFactoryWithHandlers<
                                              LongPressGestureRecognizer>(
                                        () => LongPressGestureRecognizer(
                                          duration:
                                              const Duration(milliseconds: 150),
                                        ),
                                        (instance) {
                                          instance
                                            ..onLongPressStart = (d) {
                                              _onDragStart(
                                                DragStartDetails(
                                                  globalPosition:
                                                      d.globalPosition,
                                                  localPosition:
                                                      d.localPosition,
                                                ),
                                              );
                                            }
                                            ..onLongPressMoveUpdate = (d) {
                                              _onDragUpdate(
                                                DragUpdateDetails(
                                                  globalPosition:
                                                      d.globalPosition,
                                                  localPosition:
                                                      d.localPosition,
                                                ),
                                                trackLength,
                                                thumbLength,
                                              );
                                            }
                                            ..onLongPressEnd = (_) {
                                              _onDragEnd(DragEndDetails());
                                            };
                                        },
                                      ),
                                  },
                                  child: SizedBox(
                                    width: axis == Axis.vertical
                                        ? 18.0
                                        : trackLength,
                                    height: axis == Axis.vertical
                                        ? trackLength
                                        : 18.0,
                                    child: Stack(
                                      children: [
                                        // Trough (track) revealed on scrollbar hover to show full scroll range
                                        AnimatedPositioned(
                                          duration: animDuration,
                                          curve: AdwCurves.easeOutQuad,
                                          top: axis == Axis.vertical
                                              ? 1.0
                                              : null,
                                          bottom: axis == Axis.vertical
                                              ? 1.0
                                              : (isExpanded ? 6.0 : 0.0),
                                          left: axis == Axis.horizontal
                                              ? 1.0
                                              : (verticalOnLeft
                                                  ? expandedCrossInset
                                                  : null),
                                          right: axis == Axis.horizontal
                                              ? 1.0
                                              : (verticalOnLeft
                                                  ? null
                                                  : expandedCrossInset),
                                          child: AnimatedContainer(
                                            duration: animDuration,
                                            curve: AdwCurves.easeOutQuad,
                                            width: axis == Axis.vertical
                                                ? troughThickness
                                                : troughLength,
                                            height: axis == Axis.vertical
                                                ? troughLength
                                                : troughThickness,
                                            decoration: BoxDecoration(
                                              color: troughColor,
                                              borderRadius:
                                                  BorderRadius.circular(999.0),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          top: axis == Axis.vertical
                                              ? thumbOffset
                                              : null,
                                          bottom: axis == Axis.horizontal
                                              ? 0.0
                                              : null,
                                          left: axis == Axis.horizontal
                                              ? thumbOffset
                                              : (verticalOnLeft ? 0.0 : null),
                                          right: axis == Axis.vertical &&
                                                  !verticalOnLeft
                                              ? 0.0
                                              : null,
                                          child: AnimatedPadding(
                                            duration: animDuration,
                                            curve: AdwCurves.easeOutQuad,
                                            padding: EdgeInsets.only(
                                              left: verticalOnLeft
                                                  ? (isExpanded ? 6.0 : 0.0)
                                                  : 0.0,
                                              right: axis == Axis.vertical &&
                                                      !verticalOnLeft
                                                  ? (isExpanded ? 6.0 : 0.0)
                                                  : 0.0,
                                              bottom: axis == Axis.horizontal
                                                  ? (isExpanded ? 6.0 : 0.0)
                                                  : 0.0,
                                            ),
                                            child: AnimatedContainer(
                                              duration: animDuration,
                                              curve: AdwCurves.easeOutQuad,
                                              width: axis == Axis.vertical
                                                  ? thickness
                                                  : thumbLength,
                                              height: axis == Axis.vertical
                                                  ? thumbLength
                                                  : thickness,
                                              decoration: BoxDecoration(
                                                color: thumbColor,
                                                border: darkBorder,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        999.0),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
