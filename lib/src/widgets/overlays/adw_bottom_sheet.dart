import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_spring.dart';
import '../../core/adw_insets.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import 'adw_dialog.dart';

/// Inherited scope provided by [AdwBottomSheet] to its [AdwBottomSheet.sheet]
/// subtree so descendant [AdwHeaderBar]s suppress their title when a drag
/// handle is shown and display a close button wired to the sheet.
class AdwBottomSheetScope extends InheritedWidget {
  final bool hideTitle;
  final bool canClose;
  final VoidCallback close;

  const AdwBottomSheetScope({
    super.key,
    required this.hideTitle,
    required this.canClose,
    required this.close,
    required super.child,
  });

  static AdwBottomSheetScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwBottomSheetScope>();
  }

  @override
  bool updateShouldNotify(covariant AdwBottomSheetScope oldWidget) {
    return hideTitle != oldWidget.hideTitle ||
        canClose != oldWidget.canClose ||
        close != oldWidget.close;
  }
}

/// Persistent or modal bottom sheet with an optional bottom bar, matching
/// GNOME Libadwaita's `AdwBottomSheet`.
///
/// Displays [content] persistently, [bottomBar] along the bottom edge when
/// closed, and [sheet] above [content] when opened via tap, vertical drag
/// (mouse click-and-drag or touch), or [open].
///
/// ```dart
/// AdwBottomSheet(
///   open: isSheetOpen,
///   onOpenChanged: (open) {},
///   content: const AdwStatusPage(title: Text('Main View')),
///   sheet: const AdwStatusPage(title: Text('Sheet Content')),
/// )
/// ```
///
/// See also:
///
/// * [AdwDialog], which automatically switches to bottom-sheet presentation on
///   narrow viewports.
///
/// {@category Overlays}
class AdwBottomSheet extends StatefulWidget {
  /// Persistent background content.
  final Widget content;

  /// Content displayed inside the expanded bottom sheet.
  final Widget sheet;

  /// Optional bar displayed along the bottom edge when the sheet is closed.
  final Widget? bottomBar;

  /// Controlled open state. When `null`, [AdwBottomSheet] manages its own
  /// open/closed state starting from [initialOpen].
  final bool? open;

  /// Initial open state when [open] is `null`.
  final bool initialOpen;

  /// Called when the sheet is opened or closed by user interaction.
  final ValueChanged<bool>? onOpenChanged;

  /// Horizontal alignment along the bottom edge when [fullWidth] is `false`.
  final double align;

  /// Maximum width of the sheet when [fullWidth] is `false`.
  final double? maxWidth;

  /// Whether the sheet spans the full available width.
  final bool fullWidth;

  /// Whether to show the overlaid drag-handle pill at the top of the sheet.
  final bool showDragHandle;

  /// Whether opening the sheet dims [content] and blocks pointer events to it.
  final bool modal;

  /// Whether user interactions can open the sheet.
  final bool canOpen;

  /// Whether user interactions can close the sheet.
  final bool canClose;

  /// Whether [bottomBar] is revealed when the sheet is closed.
  final bool revealBottomBar;

  /// Preferred height of [bottomBar] when revealed (defaults to `46.0` px,
  /// matching GNOME Libadwaita's standard `.toolbar` bottom bar).
  final double bottomBarHeight;

  /// Optional preferred height of [sheet] when expanded. When `null`, expands
  /// up to the available height minus adaptive top padding.
  final double? sheetHeight;

  /// Whether [content] is inset from the bottom by [bottomBarHeight] when
  /// [bottomBar] is present and revealed. Defaults to `true`.
  final bool padContentForBottomBar;

  /// Optional horizontal/directional insets applied around the drag handle pill
  /// when [showDragHandle] is `true` (e.g. to center it within the remaining
  /// header space when a side panel is open).
  final EdgeInsetsGeometry dragHandleInsets;

  const AdwBottomSheet({
    super.key,
    required this.content,
    required this.sheet,
    this.bottomBar,
    this.open,
    this.initialOpen = false,
    this.onOpenChanged,
    this.align = 0.5,
    this.maxWidth,
    this.fullWidth = true,
    this.showDragHandle = true,
    this.modal = true,
    this.canOpen = true,
    this.canClose = true,
    this.revealBottomBar = true,
    this.bottomBarHeight = 46.0,
    this.sheetHeight,
    this.padContentForBottomBar = true,
    this.dragHandleInsets = EdgeInsets.zero,
  });

  @override
  State<AdwBottomSheet> createState() => _AdwBottomSheetState();
}

class _AdwBottomSheetState extends State<AdwBottomSheet>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _topPaddingMinHeight = 720.0;
  static const double _topPaddingMinValue = 30.0;
  static const double _topPaddingTargetHeight = 1440.0;
  static const double _topPaddingTargetValue = 120.0;
  static const double _childSwitchThreshold = 0.15;

  late final AnimationController _controller;
  final GlobalKey _popScopeKey = GlobalKey();
  late bool _isOpen;
  bool _isDragging = false;
  bool _isOverscrollDragging = false;
  bool _isSystemPredictiveBack = false;
  int _animationEpoch = 0;
  bool _isBottomBarHovered = false;
  bool _isBottomBarPressed = false;
  bool _isBottomBarFocused = false;
  double _lastTravelDistance = 400.0;
  double _rawDragProgress = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isOpen = widget.open ?? widget.initialOpen;
    _controller = AnimationController(
      lowerBound: -0.2,
      upperBound: 1.5,
      value: _isOpen ? 1.0 : 0.0,
      vsync: this,
    );
  }

  @override
  void didUpdateWidget(covariant AdwBottomSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.canOpen && oldWidget.canOpen) {
      _isBottomBarHovered = false;
      _isBottomBarPressed = false;
      _isBottomBarFocused = false;
    }
    if (widget.open != null && widget.open != _isOpen) {
      _setOpen(widget.open!, notify: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  // --- System Predictive Back (Android 14+ / platform back gestures) ---

  bool _hasBlockingDescendantOverlay() {
    if (!mounted) return false;
    bool found = false;
    void visit(Element element) {
      if (found) return;
      if (element is StatefulElement && element.state is NavigatorState) {
        final navState = element.state as NavigatorState;
        if (navState.canPop()) {
          found = true;
          return;
        }
      }
      final w = element.widget;
      if (w is PopScope && w.key != _popScopeKey && !w.canPop) {
        found = true;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (kIsWeb || !mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return false;
    }
    if (!_isOpen || !widget.canClose || _isSystemPredictiveBack) {
      return false;
    }
    if (_hasBlockingDescendantOverlay()) {
      return false;
    }
    _animationEpoch++;
    _isDragging = false;
    _isOverscrollDragging = false;
    _controller.stop();
    _isSystemPredictiveBack = true;
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_isSystemPredictiveBack) return;
    _controller.value = (1.0 - backEvent.progress).clamp(0.0, 1.0);
  }

  @override
  void handleCommitBackGesture() {
    if (!_isSystemPredictiveBack) return;
    _isSystemPredictiveBack = false;
    _setOpen(false, velocity: -2.0);
  }

  @override
  void handleCancelBackGesture() {
    if (!_isSystemPredictiveBack) return;
    _isSystemPredictiveBack = false;
    _setOpen(true, velocity: 1.5);
  }

  void _setOpen(bool nextOpen, {double velocity = 0.0, bool notify = true}) {
    final target = nextOpen ? 1.0 : 0.0;
    if (_isOpen == nextOpen &&
        !_isDragging &&
        (_controller.value - target).abs() < 0.0001 &&
        !_controller.isAnimating) {
      return;
    }
    if (mounted) {
      setState(() => _isOpen = nextOpen);
    } else {
      _isOpen = nextOpen;
    }
    if (notify) {
      widget.onOpenChanged?.call(nextOpen);
    }
    if (!mounted) return;

    final reduceMotion =
        AdwCurves.resolve(context, AdwCurves.shortDuration) == Duration.zero;

    if (reduceMotion) {
      _controller.value = target;
      return;
    }

    final int epoch = ++_animationEpoch;
    final sim = AdwSpringParams.bottomSheet.createSimulation(
      start: _controller.value,
      end: target,
      velocity: velocity,
      context: context,
    );
    _controller.animateWith(sim).whenComplete(() {
      if (mounted &&
          _animationEpoch == epoch &&
          !_isDragging &&
          !_isSystemPredictiveBack) {
        _controller.value = target;
      }
    });
  }

  double _adjustForOvershoot(double amount) {
    final d = math.max(1.0, _lastTravelDistance * 0.1);
    return (1.0 - 1.0 / (1.0 + amount * d)) / d;
  }

  void _handleDragStart(DragStartDetails details) {
    if (_isSystemPredictiveBack) return;
    if (_isOpen && !widget.canClose) return;
    if (!_isOpen && !(widget.canOpen && widget.bottomBar != null)) return;
    _animationEpoch++;
    _controller.stop();
    setState(() {
      _isDragging = true;
      _isBottomBarPressed = false;
      _rawDragProgress = _controller.value;
    });
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || _isSystemPredictiveBack) return;
    final travel = math.max(1.0, _lastTravelDistance);
    final delta = -details.delta.dy / travel;
    _rawDragProgress += delta;

    double effectiveProgress = _rawDragProgress;
    if (effectiveProgress < 0.0) {
      if (widget.bottomBar != null) {
        effectiveProgress = -_adjustForOvershoot(-effectiveProgress);
      } else {
        effectiveProgress = _rawDragProgress = 0.0;
      }
    } else if (effectiveProgress > 1.0) {
      effectiveProgress = 1.0 + _adjustForOvershoot(effectiveProgress - 1.0);
    }

    _controller.value = effectiveProgress.clamp(-0.2, 1.5);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_isDragging || _isSystemPredictiveBack) return;
    setState(() => _isDragging = false);
    final travel = math.max(1.0, _lastTravelDistance);
    double velocity = -details.velocity.pixelsPerSecond.dy / travel;

    if (_rawDragProgress < 0.0 && widget.bottomBar != null) {
      final overshoot = -_rawDragProgress;
      if (overshoot > 0.0) {
        velocity *= _adjustForOvershoot(overshoot) / overshoot;
      }
    } else if (_rawDragProgress > 1.0) {
      final overshoot = _rawDragProgress - 1.0;
      if (overshoot > 0.0) {
        velocity *= _adjustForOvershoot(overshoot) / overshoot;
      }
    }

    final bool targetOpen;
    if (velocity > 0.8) {
      targetOpen = widget.canOpen;
    } else if (velocity < -0.8) {
      targetOpen = !widget.canClose;
    } else {
      targetOpen = _controller.value >= 0.5;
    }
    _setOpen(targetOpen, velocity: velocity);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final bool isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final double navBottomInset =
        isMobile ? adwBottomSystemInset(context) : 0.0;
    final hasBottomBar = widget.bottomBar != null && widget.revealBottomBar;
    final effectiveBottomBarHeight =
        hasBottomBar ? (widget.bottomBarHeight + navBottomInset) : 0.0;

    return PopScope(
      key: _popScopeKey,
      canPop: !(_isOpen && widget.canClose),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop &&
            _isOpen &&
            widget.canClose &&
            !_hasBlockingDescendantOverlay()) {
          _setOpen(false);
        }
      },
      child: CallbackShortcuts(
        bindings: {
          if (_isOpen && widget.canClose)
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (!_hasBlockingDescendantOverlay()) {
                _setOpen(false);
              }
            },
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;

            final topPadding = _topPaddingMinValue +
                (_topPaddingTargetValue - _topPaddingMinValue) *
                    ((height - _topPaddingMinHeight) /
                            (_topPaddingTargetHeight - _topPaddingMinHeight))
                        .clamp(0.0, 1.0);

            final maxSheetHeight = math.max(120.0, height - topPadding);
            final sheetHeight = widget.sheetHeight != null
                ? widget.sheetHeight!.clamp(120.0, maxSheetHeight).toDouble()
                : maxSheetHeight;
            final sheetWidth = widget.fullWidth
                ? width
                : math.min(width, widget.maxWidth ?? width);
            final isRtl = Directionality.of(context) == TextDirection.rtl;
            final effectiveAlign = isRtl ? (1.0 - widget.align) : widget.align;
            final sheetX = ((width - sheetWidth) * effectiveAlign)
                .clamp(0.0, math.max(0.0, width - sheetWidth))
                .toDouble();
            final flushLeft = sheetX <= 0.5;
            final flushRight = (sheetX + sheetWidth) >= width - 0.5;

            _lastTravelDistance =
                math.max(1.0, sheetHeight - effectiveBottomBarHeight);

            final sheetChild = AdwDialogScope(
              close: () {
                if (widget.canClose) _setOpen(false);
              },
              isBottomSheet: true,
              canClose: widget.canClose,
              child: AdwBottomSheetScope(
                hideTitle: widget.showDragHandle,
                canClose: widget.canClose,
                close: () {
                  if (widget.canClose) _setOpen(false);
                },
                child: Stack(
                  children: [
                    Positioned.fill(child: widget.sheet),
                    if (widget.showDragHandle)
                      Positioned(
                        top: 15.0,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: AnimatedPadding(
                            duration: AdwCurves.resolve(
                              context,
                              AdwCurves.normalDuration,
                            ),
                            curve: AdwCurves.standard,
                            padding: widget.dragHandleInsets,
                            child: Center(
                              child: Container(
                                width: 54.0,
                                height: 6.0,
                                decoration: BoxDecoration(
                                  color: theme.colors.foreground
                                      .withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(99.0),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );

            final bottomBarChild = widget.bottomBar == null
                ? const SizedBox.shrink()
                : Semantics(
                    button: widget.canOpen,
                    enabled: widget.canOpen,
                    onTap: widget.canOpen ? () => _setOpen(true) : null,
                    child: FocusableActionDetector(
                      enabled: widget.canOpen,
                      mouseCursor: widget.canOpen
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.basic,
                      onShowHoverHighlight: (hovered) {
                        if (!hovered) {
                          if (_isBottomBarHovered || _isBottomBarPressed) {
                            setState(() {
                              _isBottomBarHovered = false;
                              _isBottomBarPressed = false;
                            });
                          }
                        } else if (widget.canOpen && !_isBottomBarHovered) {
                          setState(() => _isBottomBarHovered = true);
                        }
                      },
                      onShowFocusHighlight: (focused) {
                        if (_isBottomBarFocused != focused) {
                          setState(() => _isBottomBarFocused = focused);
                        }
                      },
                      actions: widget.canOpen
                          ? <Type, Action<Intent>>{
                              ActivateIntent: CallbackAction<ActivateIntent>(
                                onInvoke: (_) {
                                  _setOpen(true);
                                  return null;
                                },
                              ),
                            }
                          : const <Type, Action<Intent>>{},
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: widget.canOpen
                            ? (_) => setState(() => _isBottomBarPressed = true)
                            : null,
                        onTapUp: widget.canOpen
                            ? (_) => setState(() => _isBottomBarPressed = false)
                            : null,
                        onTapCancel: () {
                          if (_isBottomBarPressed) {
                            setState(() => _isBottomBarPressed = false);
                          }
                        },
                        onTap: widget.canOpen ? () => _setOpen(true) : null,
                        child: AnimatedContainer(
                          duration: AdwCurves.resolve(
                              context, AdwCurves.shortDuration),
                          height: effectiveBottomBarHeight,
                          decoration: BoxDecoration(
                            color: widget.canOpen
                                ? (_isBottomBarPressed
                                    ? theme.colors.foreground
                                        .withValues(alpha: 0.16)
                                    : (_isBottomBarHovered ||
                                            _isBottomBarFocused)
                                        ? theme.colors.foreground
                                            .withValues(alpha: 0.07)
                                        : const Color(0x00000000))
                                : const Color(0x00000000),
                            border: (widget.canOpen && _isBottomBarFocused)
                                ? Border.all(
                                    color: theme.colors.focusBorderColor,
                                    width: 2.0,
                                  )
                                : null,
                          ),
                          child: widget.bottomBar,
                        ),
                      ),
                    ),
                  );

            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  bottom: widget.padContentForBottomBar
                      ? effectiveBottomBarHeight
                      : 0.0,
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      final blockContent =
                          widget.modal && (_isOpen || _controller.value > 0.01);
                      return ExcludeFocus(
                        excluding: blockContent,
                        child: ExcludeSemantics(
                          excluding: blockContent,
                          child: child!,
                        ),
                      );
                    },
                    child: widget.padContentForBottomBar &&
                            effectiveBottomBarHeight > 0.0
                        ? AdwBottomInsetConsumer(child: widget.content)
                        : widget.content,
                  ),
                ),
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final progress = _controller.value;
                    final dimmingAlpha = widget.modal
                        ? theme.colors.dimmingAlpha * progress.clamp(0.0, 1.0)
                        : 0.0;
                    final blockContent =
                        widget.modal && (_isOpen || progress > 0.01);

                    return Positioned.fill(
                      child: IgnorePointer(
                        ignoring: !blockContent,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.canClose ? () => _setOpen(false) : null,
                          child: ColoredBox(
                            color: theme.colors.dimmingBaseColor
                                .withValues(alpha: dimmingAlpha),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final progress = _controller.value;
                    final visibleHeight = lerpDouble(
                      effectiveBottomBarHeight,
                      sheetHeight,
                      progress,
                    )!
                        .clamp(0.0, height)
                        .toDouble();

                    if (visibleHeight <= 0.5) {
                      return const SizedBox.shrink();
                    }

                    final showSheet = progress >= _childSwitchThreshold;
                    final sheetRadius = BorderRadius.only(
                      topLeft: (!showSheet && flushLeft)
                          ? Radius.zero
                          : const Radius.circular(AdwMetrics.windowRadius),
                      topRight: (!showSheet && flushRight)
                          ? Radius.zero
                          : const Radius.circular(AdwMetrics.windowRadius),
                    );

                    final bool canDrag =
                        (widget.showDragHandle || hasBottomBar) &&
                            ((_isOpen && widget.canClose) ||
                                (!_isOpen && widget.canOpen));

                    final topShadeColor = theme.colors.bottomSheetTopShadeColor;
                    final topBorderColor =
                        theme.colors.bottomSheetTopBorderColor;

                    final double topGradientHeight = showSheet ? 22.0 : 14.0;
                    final Color topGradientStart = showSheet
                        ? theme.colors.bottomSheetOpenGradientColor
                        : theme.colors.bottomSheetClosedGradientColor;

                    return Positioned(
                      left: sheetX,
                      bottom: 0,
                      width: sheetWidth,
                      height: visibleHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (flushLeft && flushRight)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: -topGradientHeight,
                              height: topGradientHeight,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        topGradientStart,
                                        topGradientStart.withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Positioned.fill(
                            child: RawGestureDetector(
                              behavior: HitTestBehavior.opaque,
                              gestures: canDrag
                                  ? <Type, GestureRecognizerFactory>{
                                      VerticalDragGestureRecognizer:
                                          GestureRecognizerFactoryWithHandlers<
                                              VerticalDragGestureRecognizer>(
                                        () => VerticalDragGestureRecognizer(
                                          supportedDevices: const <PointerDeviceKind>{
                                            PointerDeviceKind.mouse,
                                            PointerDeviceKind.touch,
                                            PointerDeviceKind.stylus,
                                          },
                                        ),
                                        (VerticalDragGestureRecognizer
                                            instance) {
                                          instance.onStart = _handleDragStart;
                                          instance.onUpdate = _handleDragUpdate;
                                          instance.onEnd = _handleDragEnd;
                                          instance.onCancel = () {
                                            if (_isDragging) {
                                              _handleDragEnd(DragEndDetails());
                                            }
                                          };
                                        },
                                      ),
                                    }
                                  : const <Type, GestureRecognizerFactory>{},
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme.colors.windowBackground,
                                  borderRadius: sheetRadius,
                                  boxShadow: (flushLeft && flushRight)
                                      ? [
                                          BoxShadow(
                                            color: topShadeColor,
                                            blurRadius: 0.0,
                                            spreadRadius: 0.0,
                                            offset: const Offset(0, -1),
                                          ),
                                        ]
                                      : (showSheet
                                          ? [
                                              BoxShadow(
                                                color: topShadeColor,
                                                blurRadius: 0.0,
                                                spreadRadius: 0.0,
                                                offset: const Offset(0, -1),
                                              ),
                                              ...theme.colors
                                                  .bottomSheetOpenShadows,
                                            ]
                                          : [
                                              BoxShadow(
                                                color: topShadeColor,
                                                blurRadius: 0.0,
                                                spreadRadius: 0.0,
                                                offset: const Offset(0, -1),
                                              ),
                                              ...theme
                                                  .colors.bottomSheetBarShadows,
                                            ]),
                                ),
                                child: ClipRRect(
                                  borderRadius: sheetRadius,
                                  child: Stack(
                                    children: [
                                      Positioned(
                                        top: 0,
                                        left: 0,
                                        right: 0,
                                        height: showSheet
                                            ? math.max(
                                                sheetHeight, visibleHeight)
                                            : effectiveBottomBarHeight,
                                        child: AnimatedSwitcher(
                                          duration:
                                              const Duration(milliseconds: 100),
                                          child: showSheet
                                              ? KeyedSubtree(
                                                  key: const ValueKey('sheet'),
                                                  child: NotificationListener<
                                                      ScrollNotification>(
                                                    onNotification:
                                                        (notification) {
                                                      if (!_isOpen ||
                                                          !widget.canClose ||
                                                          notification.metrics
                                                                  .axis !=
                                                              Axis.vertical) {
                                                        return false;
                                                      }
                                                      if (notification
                                                              is OverscrollNotification &&
                                                          notification
                                                                  .overscroll <
                                                              0 &&
                                                          notification
                                                                  .dragDetails !=
                                                              null &&
                                                          !_hasBlockingDescendantOverlay()) {
                                                        if (!_isOverscrollDragging) {
                                                          _isOverscrollDragging =
                                                              true;
                                                          _handleDragStart(
                                                            DragStartDetails(
                                                              globalPosition:
                                                                  notification
                                                                      .dragDetails!
                                                                      .globalPosition,
                                                              localPosition:
                                                                  notification
                                                                      .dragDetails!
                                                                      .localPosition,
                                                            ),
                                                          );
                                                        }
                                                        _handleDragUpdate(
                                                          notification
                                                              .dragDetails!,
                                                        );
                                                        return true;
                                                      }
                                                      if (_isOverscrollDragging &&
                                                          notification
                                                              is ScrollUpdateNotification &&
                                                          notification
                                                                  .dragDetails !=
                                                              null) {
                                                        _handleDragUpdate(
                                                          notification
                                                              .dragDetails!,
                                                        );
                                                        return true;
                                                      }
                                                      if (_isOverscrollDragging &&
                                                          notification
                                                              is ScrollEndNotification) {
                                                        _isOverscrollDragging =
                                                            false;
                                                        _handleDragEnd(
                                                          notification
                                                                  .dragDetails ??
                                                              DragEndDetails(),
                                                        );
                                                        return true;
                                                      }
                                                      return false;
                                                    },
                                                    child: sheetChild,
                                                  ),
                                                )
                                              : KeyedSubtree(
                                                  key: const ValueKey(
                                                      'bottomBar'),
                                                  child: Padding(
                                                    padding: EdgeInsets.only(
                                                      bottom: navBottomInset,
                                                    ),
                                                    child:
                                                        AdwBottomInsetConsumer(
                                                      child: bottomBarChild,
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                      if (theme.colors.isDark)
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                borderRadius: sheetRadius,
                                                border: Border(
                                                  top: BorderSide(
                                                    color: topBorderColor,
                                                    width: 1.0,
                                                  ),
                                                  left: flushLeft
                                                      ? BorderSide.none
                                                      : BorderSide(
                                                          color: theme.colors
                                                              .windowOutline,
                                                          width: 1.0,
                                                        ),
                                                  right: flushRight
                                                      ? BorderSide.none
                                                      : BorderSide(
                                                          color: theme.colors
                                                              .windowOutline,
                                                          width: 1.0,
                                                        ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
