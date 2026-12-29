import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../core/adw_spring.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';
import '../layout/adw_toolbar_view.dart';
import '../layout/adw_window.dart';
import '../overlays/adw_bottom_sheet.dart';
import '../overlays/adw_dialog.dart';

/// Which side the sidebar is placed on in [AdwOverlaySplitView].
///
/// {@category Navigation}
enum AdwSplitViewPosition {
  /// Places the sidebar on the leading edge (left in LTR).
  start,

  /// Places the sidebar on the trailing edge (right in LTR).
  end,
}

/// How [AdwOverlaySplitView] presents its sidebar when collapsed.
///
/// {@category Navigation}
enum AdwSplitViewCollapsedMode {
  /// Overlays the sidebar from the start/end edge.
  overlay,

  /// Moves the sidebar to the bottom of the view (scrollable pane or sheet).
  bottom,
}

/// Overlay / collapsible split view widget matching GNOME Libadwaita's
/// `AdwOverlaySplitView` with upstream [AdwSpringParams] physics.
///
/// Shows [sidebar] alongside [content] on wide screens and overlays it with a
/// dimming scrim on narrow screens (`width < collapseBreakpoint`).
///
/// ```dart
/// AdwOverlaySplitView(
///   showSidebar: isSidebarOpen,
///   sidebar: const AdwSidebar(sections: []),
///   content: const AdwStatusPage(title: Text('Main Content')),
///   onShowSidebarChanged: (open) {},
/// )
/// ```
///
/// See also:
///
/// * [AdwNavigationSplitView], for two-pane navigation that collapses into a stack.
/// * [AdwSplitViewPosition], controlling start vs end sidebar placement.
///
/// {@category Navigation}
class AdwOverlaySplitView extends StatefulWidget {
  /// Collapsible sidebar widget.
  final Widget sidebar;

  /// Main content widget displayed beside or underneath [sidebar].
  final Widget content;

  /// Whether the sidebar is currently revealed. Defaults to `true`.
  final bool showSidebar;

  /// Optional explicit override forcing overlay (`true`) or side-by-side (`false`).
  final bool? collapsed;

  /// Viewport width threshold below which the sidebar switches to overlay mode.
  /// Defaults to `400.0`.
  final double collapseBreakpoint;

  /// Optional fixed width of the sidebar pane in logical pixels. When `null`
  /// (the default, matching native Libadwaita `AdwOverlaySplitView`), the
  /// width dynamically tracks [sidebarWidthFraction] of the available width,
  /// clamped between [minSidebarWidth] and [maxSidebarWidth].
  final double? sidebarWidth;

  /// Minimum sidebar width in logical pixels (upstream default: `180.0`).
  final double minSidebarWidth;

  /// Maximum sidebar width in logical pixels (upstream default: `280.0`).
  final double maxSidebarWidth;

  /// Fraction of total width allocated to the sidebar (upstream default: `0.25`).
  final double sidebarWidthFraction;

  /// Edge on which the sidebar is anchored. Defaults to [AdwSplitViewPosition.start].
  final AdwSplitViewPosition sidebarPosition;

  /// Called when the user dismisses or toggles the overlay sidebar.
  final ValueChanged<bool>? onShowSidebarChanged;

  /// Whether swiping from the edge reveals the collapsed sidebar. Defaults to `false`.
  final bool enableShowGesture;

  /// Whether swiping the overlay sidebar or scrim dismisses it. Defaults to `false`.
  final bool enableHideGesture;

  /// How the sidebar is presented when collapsed. Defaults to
  /// [AdwSplitViewCollapsedMode.overlay].
  final AdwSplitViewCollapsedMode collapsedMode;

  /// Whether the collapsed sidebar is elevated with shadow/scrim over content.
  /// When `false`, the sidebar sits flush with the body. Defaults to `true`.
  final bool elevatedSidebar;

  /// Whether the sidebar background matches [AdwColorScheme.windowBackground]
  /// instead of [AdwColorScheme.sidebarBackground]. Defaults to `false`.
  final bool matchContentBackground;

  /// Optional explicit background color for the sidebar pane.
  final Color? sidebarBackgroundColor;

  /// Whether transitioning into collapsed mode automatically hides an open
  /// sidebar. Defaults to `true`.
  final bool autoHideOnCollapse;

  /// Height fraction of the viewport used when [collapsedMode] is
  /// [AdwSplitViewCollapsedMode.bottom] and [collapsedBottomHeight] is null.
  final double collapsedBottomHeightFraction;

  /// Optional explicit height when [collapsedMode] is
  /// [AdwSplitViewCollapsedMode.bottom].
  final double? collapsedBottomHeight;

  /// Creates an adaptive overlay split view.
  const AdwOverlaySplitView({
    super.key,
    required this.sidebar,
    required this.content,
    this.showSidebar = true,
    this.collapsed,
    this.collapseBreakpoint = 400.0,
    this.sidebarWidth,
    this.minSidebarWidth = 180.0,
    this.maxSidebarWidth = 280.0,
    this.sidebarWidthFraction = 0.25,
    this.sidebarPosition = AdwSplitViewPosition.start,
    this.onShowSidebarChanged,
    this.enableShowGesture = false,
    this.enableHideGesture = false,
    this.collapsedMode = AdwSplitViewCollapsedMode.overlay,
    this.elevatedSidebar = true,
    this.matchContentBackground = false,
    this.sidebarBackgroundColor,
    this.autoHideOnCollapse = true,
    this.collapsedBottomHeightFraction = 0.45,
    this.collapsedBottomHeight,
  });

  @override
  State<AdwOverlaySplitView> createState() => _AdwOverlaySplitViewState();
}

class _AdwOverlaySplitViewState extends State<AdwOverlaySplitView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool? _lastCollapsed;
  bool _isCollapsed = false;
  bool _isSystemPredictiveBack = false;
  int _animationEpoch = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController.unbounded(
      vsync: this,
      value: widget.showSidebar ? 1.0 : 0.0,
    );
  }

  void _animateTo(bool show, {double velocity = 0.0}) {
    final target = show ? 1.0 : 0.0;
    final int epoch = ++_animationEpoch;
    final resolved = AdwCurves.resolve(context, AdwCurves.normalDuration);
    if (resolved == Duration.zero) {
      _controller.value = target;
    } else {
      final simulation = AdwSpringParams.splitView.createSimulation(
        start: _controller.value,
        end: target,
        velocity: velocity,
        context: context,
      );
      _controller.animateWith(simulation).whenComplete(() {
        if (mounted && _animationEpoch == epoch) {
          _controller.value = target;
        }
      });
    }
  }

  void _handleDragUpdate(
    DragUpdateDetails details, {
    required double effectiveWidth,
    required bool isStart,
  }) {
    if (effectiveWidth <= 0) return;
    _animationEpoch++;
    final delta = isStart ? details.delta.dx : -details.delta.dx;
    _controller.value =
        (_controller.value + delta / effectiveWidth).clamp(0.0, 1.0);
  }

  void _handleDragEnd(
    DragEndDetails details, {
    required double effectiveWidth,
    required bool isStart,
  }) {
    final vx = isStart
        ? details.velocity.pixelsPerSecond.dx
        : -details.velocity.pixelsPerSecond.dx;
    final normVelocity = effectiveWidth > 0 ? vx / effectiveWidth : 0.0;
    final bool shouldShow;
    if (normVelocity.abs() > 0.6) {
      shouldShow = normVelocity > 0;
    } else {
      shouldShow = _controller.value >= 0.5;
    }
    _animateTo(shouldShow, velocity: normVelocity);
    if (shouldShow != widget.showSidebar) {
      widget.onShowSidebarChanged?.call(shouldShow);
    }
  }

  void _handleBottomDragUpdate(
    DragUpdateDetails details, {
    required double effectiveHeight,
  }) {
    if (effectiveHeight <= 0) return;
    _animationEpoch++;
    _controller.value = (_controller.value - details.delta.dy / effectiveHeight)
        .clamp(0.0, 1.0);
  }

  void _handleBottomDragEnd(
    DragEndDetails details, {
    required double effectiveHeight,
  }) {
    final vy = -details.velocity.pixelsPerSecond.dy;
    final normVelocity = effectiveHeight > 0 ? vy / effectiveHeight : 0.0;
    final bool shouldShow;
    if (normVelocity.abs() > 0.6) {
      shouldShow = normVelocity > 0;
    } else {
      shouldShow = _controller.value >= 0.5;
    }
    _animateTo(shouldShow, velocity: normVelocity);
    if (shouldShow != widget.showSidebar) {
      widget.onShowSidebarChanged?.call(shouldShow);
    }
  }

  @override
  void didUpdateWidget(covariant AdwOverlaySplitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showSidebar != widget.showSidebar) {
      _animateTo(widget.showSidebar, velocity: _controller.velocity);
    }
  }

  bool _isCurrentRoute() {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    return route == null || route.isCurrent;
  }

  bool _hasPoppableDescendantNavigator() {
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
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  bool get _canDismissViaBack =>
      _isCollapsed &&
      widget.showSidebar &&
      widget.onShowSidebarChanged != null &&
      _isCurrentRoute() &&
      !_hasPoppableDescendantNavigator();

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (kIsWeb || !_canDismissViaBack || _isSystemPredictiveBack) {
      return false;
    }
    _animationEpoch++;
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
    _animateTo(false, velocity: -2.0);
    widget.onShowSidebarChanged?.call(false);
  }

  @override
  void handleCancelBackGesture() {
    if (!_isSystemPredictiveBack) return;
    _isSystemPredictiveBack = false;
    _animateTo(true, velocity: 1.5);
  }

  @override
  Future<bool> didPopRoute() async {
    if (_isSystemPredictiveBack) return true;
    if (!_canDismissViaBack) return false;
    _animateTo(false);
    widget.onShowSidebarChanged?.call(false);
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final windowScope = AdwWindowScope.maybeOf(context);
    final isWindowActive = windowScope?.isActive ?? true;
    final bool isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final bool applyTop = windowScope?.applyTopSafeArea ?? true;
    final bool inOverlay = AdwDialogScope.maybeOf(context) != null ||
        AdwBottomSheetScope.maybeOf(context) != null;
    final double bottomInset =
        inOverlay ? 0.0 : (windowScope?.bottomSafeInset ?? 0.0);
    final double navBottomInset =
        isMobile ? adwBottomSystemInset(context) : 0.0;
    final bool isRtl = Directionality.of(context) == TextDirection.rtl;
    final effectiveSidebarBg = widget.sidebarBackgroundColor ??
        (widget.matchContentBackground
            ? theme.colors.windowBackground
            : (isWindowActive
                ? theme.colors.sidebarBackground
                : theme.colors.sidebarBackdropBackground));

    Widget wrapPaneSafeArea(
      Widget child, {
      bool left = true,
      bool right = true,
      bool top = true,
    }) {
      if (!isMobile) return child;
      return MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: SafeArea(
            top: applyTop && !inOverlay && top,
            bottom: false,
            left: left,
            right: right,
            child: child,
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCollapsed = widget.collapsed ??
            (constraints.maxWidth < widget.collapseBreakpoint);
        _isCollapsed = isCollapsed;
        if (!isCollapsed && _isSystemPredictiveBack) {
          _isSystemPredictiveBack = false;
          _controller.value = widget.showSidebar ? 1.0 : 0.0;
        }
        if (_lastCollapsed != isCollapsed) {
          final isInitial = _lastCollapsed == null;
          _lastCollapsed = isCollapsed;
          if (widget.autoHideOnCollapse &&
              isCollapsed &&
              widget.showSidebar &&
              widget.onShowSidebarChanged != null) {
            if (isInitial) {
              _controller.value = 0.0;
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && widget.showSidebar) {
                widget.onShowSidebarChanged?.call(false);
              }
            });
          }
        }
        final isStart = widget.sidebarPosition == AdwSplitViewPosition.start;
        final isPhysicalLeft = isRtl ? !isStart : isStart;
        final double minW = widget.minSidebarWidth;
        final double maxW =
            widget.maxSidebarWidth < minW ? minW : widget.maxSidebarWidth;
        final double effectiveWidth;
        if (widget.sidebarWidth != null) {
          effectiveWidth = isCollapsed
              ? widget.sidebarWidth!.clamp(0.0, constraints.maxWidth * 0.85)
              : widget.sidebarWidth!;
        } else if (isCollapsed) {
          final double maxOverlay = constraints.maxWidth * 0.85;
          effectiveWidth =
              constraints.maxWidth.clamp(minW, maxW).clamp(0.0, maxOverlay);
        } else {
          final double cappedMax =
              constraints.maxWidth < maxW && constraints.maxWidth >= minW
                  ? constraints.maxWidth
                  : maxW;
          effectiveWidth = (constraints.maxWidth * widget.sidebarWidthFraction)
              .clamp(minW, cappedMax);
        }
        final borderColor = widget.matchContentBackground
            ? theme.colors.dividerColor
            : theme.colors.sidebarBorder;

        Widget buildSidebarPane({
          double shadowProgress = 0.0,
          bool isBottom = false,
          double? height,
        }) {
          final showShadow = widget.elevatedSidebar && shadowProgress > 0.0;
          return Container(
            width: isBottom ? double.infinity : effectiveWidth,
            height: isBottom ? height : double.infinity,
            decoration: BoxDecoration(
              color: effectiveSidebarBg,
              borderRadius: isBottom && widget.elevatedSidebar
                  ? const BorderRadius.vertical(top: Radius.circular(12.0))
                  : null,
              border: isBottom
                  ? Border(top: BorderSide(color: borderColor, width: 1.0))
                  : BorderDirectional(
                      start: isStart
                          ? BorderSide.none
                          : BorderSide(color: borderColor, width: 1.0),
                      end: isStart
                          ? BorderSide(color: borderColor, width: 1.0)
                          : BorderSide.none,
                    ),
              boxShadow: showShadow
                  ? [
                      BoxShadow(
                        color: AdwColors.dark5
                            .withValues(alpha: 0.36 * shadowProgress),
                        blurRadius: 18.0,
                        offset: isBottom
                            ? const Offset(0, -4.0)
                            : Offset(isPhysicalLeft ? 4.0 : -4.0, 0),
                      ),
                    ]
                  : null,
            ),
            child: FocusTraversalGroup(
              child: wrapPaneSafeArea(
                isMobile
                    ? Padding(
                        padding: EdgeInsets.only(bottom: navBottomInset),
                        child: AdwBottomInsetConsumer(child: widget.sidebar),
                      )
                    : widget.sidebar,
                left: isBottom ? true : isPhysicalLeft,
                right: isBottom ? true : !isPhysicalLeft,
                top: !isBottom,
              ),
            ),
          );
        }

        final bool sidebarDockedLeft =
            !_isCollapsed && widget.showSidebar && isPhysicalLeft;
        final bool sidebarDockedRight =
            !_isCollapsed && widget.showSidebar && !isPhysicalLeft;
        final bool contentHandlesTopSafeArea =
            widget.content is AdwToolbarView &&
                (widget.content as AdwToolbarView).topSafeArea;
        final wrappedContent = wrapPaneSafeArea(
          widget.content,
          left: !sidebarDockedLeft,
          right: !sidebarDockedRight,
          top: !contentHandlesTopSafeArea,
        );

        return PopScope(
          canPop: !(_isCollapsed &&
              widget.showSidebar &&
              widget.onShowSidebarChanged != null),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _isCollapsed && widget.showSidebar) {
              widget.onShowSidebarChanged?.call(false);
            }
          },
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final progress = _controller.value.clamp(0.0, 1.0);

              if (!isCollapsed) {
                final animatedSidebar = ClipRect(
                  child: Align(
                    alignment: isStart
                        ? AlignmentDirectional.centerEnd
                        : AlignmentDirectional.centerStart,
                    widthFactor: progress,
                    child: buildSidebarPane(),
                  ),
                );

                final contentPane = Expanded(
                  child: FocusTraversalGroup(child: wrappedContent),
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: isStart
                      ? [animatedSidebar, contentPane]
                      : [contentPane, animatedSidebar],
                );
              }

              if (widget.collapsedMode == AdwSplitViewCollapsedMode.bottom) {
                final double maxBottomHeight = math.max(
                  0.0,
                  constraints.maxHeight * 0.85,
                );
                final double minBottomHeight = math.min(
                  120.0,
                  maxBottomHeight,
                );
                final double effectiveBottomHeight =
                    widget.collapsedBottomHeight != null
                        ? (widget.collapsedBottomHeight! + navBottomInset)
                            .clamp(0.0, maxBottomHeight)
                        : (constraints.maxHeight *
                                widget.collapsedBottomHeightFraction)
                            .clamp(minBottomHeight, maxBottomHeight);
                final bool showBottomOverlay =
                    widget.showSidebar || progress > 0.001;

                if (!widget.elevatedSidebar) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: FocusTraversalGroup(child: wrappedContent),
                      ),
                      if (showBottomOverlay)
                        ClipRect(
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor: progress,
                            child: GestureDetector(
                              onVerticalDragUpdate: widget.enableHideGesture
                                  ? (d) => _handleBottomDragUpdate(
                                        d,
                                        effectiveHeight: effectiveBottomHeight,
                                      )
                                  : null,
                              onVerticalDragEnd: widget.enableHideGesture
                                  ? (d) => _handleBottomDragEnd(
                                        d,
                                        effectiveHeight: effectiveBottomHeight,
                                      )
                                  : null,
                              child: buildSidebarPane(
                                isBottom: true,
                                height: effectiveBottomHeight,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }

                final bottomOffset = (progress - 1.0) * effectiveBottomHeight;
                return Stack(
                  children: [
                    Positioned.fill(child: wrappedContent),
                    if (showBottomOverlay)
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: !widget.showSidebar || progress <= 0.001,
                          child: GestureDetector(
                            onTap: () =>
                                widget.onShowSidebarChanged?.call(false),
                            onVerticalDragUpdate: widget.enableHideGesture
                                ? (d) => _handleBottomDragUpdate(
                                      d,
                                      effectiveHeight: effectiveBottomHeight,
                                    )
                                : null,
                            onVerticalDragEnd: widget.enableHideGesture
                                ? (d) => _handleBottomDragEnd(
                                      d,
                                      effectiveHeight: effectiveBottomHeight,
                                    )
                                : null,
                            child: ColoredBox(
                              color: AdwColors.dark5
                                  .withValues(alpha: 0.33 * progress),
                            ),
                          ),
                        ),
                      ),
                    if (showBottomOverlay)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: bottomOffset,
                        height: effectiveBottomHeight,
                        child: IgnorePointer(
                          ignoring: !widget.showSidebar || progress <= 0.001,
                          child: GestureDetector(
                            onVerticalDragUpdate: widget.enableHideGesture
                                ? (d) => _handleBottomDragUpdate(
                                      d,
                                      effectiveHeight: effectiveBottomHeight,
                                    )
                                : null,
                            onVerticalDragEnd: widget.enableHideGesture
                                ? (d) => _handleBottomDragEnd(
                                      d,
                                      effectiveHeight: effectiveBottomHeight,
                                    )
                                : null,
                            child: buildSidebarPane(
                              isBottom: true,
                              shadowProgress: progress,
                              height: effectiveBottomHeight,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }

              final offset = (progress - 1.0) * effectiveWidth;
              final bool showOverlay = widget.showSidebar || progress > 0.001;
              return Stack(
                children: [
                  Positioned.fill(child: wrappedContent),
                  if (widget.enableShowGesture && progress == 0.0)
                    PositionedDirectional(
                      top: 0,
                      bottom: 0,
                      start: isStart ? 0 : null,
                      end: !isStart ? 0 : null,
                      width: 20.0,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragUpdate: (d) => _handleDragUpdate(
                          d,
                          effectiveWidth: effectiveWidth,
                          isStart: isPhysicalLeft,
                        ),
                        onHorizontalDragEnd: (d) => _handleDragEnd(
                          d,
                          effectiveWidth: effectiveWidth,
                          isStart: isPhysicalLeft,
                        ),
                      ),
                    ),
                  if (showOverlay)
                    Positioned.fill(
                      child: IgnorePointer(
                        ignoring: !widget.showSidebar || progress <= 0.001,
                        child: GestureDetector(
                          onTap: () => widget.onShowSidebarChanged?.call(false),
                          onHorizontalDragUpdate: widget.enableHideGesture
                              ? (d) => _handleDragUpdate(
                                    d,
                                    effectiveWidth: effectiveWidth,
                                    isStart: isPhysicalLeft,
                                  )
                              : null,
                          onHorizontalDragEnd: widget.enableHideGesture
                              ? (d) => _handleDragEnd(
                                    d,
                                    effectiveWidth: effectiveWidth,
                                    isStart: isPhysicalLeft,
                                  )
                              : null,
                          child: ColoredBox(
                            color: AdwColors.dark5
                                .withValues(alpha: 0.33 * progress),
                          ),
                        ),
                      ),
                    ),
                  if (showOverlay)
                    PositionedDirectional(
                      top: 0,
                      bottom: 0,
                      start: isStart ? offset : null,
                      end: !isStart ? offset : null,
                      width: effectiveWidth,
                      child: IgnorePointer(
                        ignoring: !widget.showSidebar || progress <= 0.001,
                        child: GestureDetector(
                          onHorizontalDragUpdate: widget.enableHideGesture
                              ? (d) => _handleDragUpdate(
                                    d,
                                    effectiveWidth: effectiveWidth,
                                    isStart: isPhysicalLeft,
                                  )
                              : null,
                          onHorizontalDragEnd: widget.enableHideGesture
                              ? (d) => _handleDragEnd(
                                    d,
                                    effectiveWidth: effectiveWidth,
                                    isStart: isPhysicalLeft,
                                  )
                              : null,
                          child: buildSidebarPane(shadowProgress: progress),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
