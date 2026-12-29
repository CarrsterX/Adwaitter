import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';
import '../navigation/adw_carousel.dart';
import '../navigation/adw_navigation_split_view.dart';
import '../navigation/adw_overlay_split_view.dart';
import '../navigation/adw_tab_view.dart';
import '../navigation/adw_view_switcher.dart';
import '../overlays/adw_bottom_sheet.dart';
import '../overlays/adw_dialog.dart';
import '../display/adw_progress_bar.dart';
import 'adw_header_bar.dart';
import 'adw_window.dart';

/// Visual style for top/bottom bars in [AdwToolbarView] (`AdwToolbarStyle`).
///
/// {@category Layout}
enum AdwToolbarStyle {
  /// Flat bar with no background or border.
  flat,

  /// Raised bar with headerbar background, top border, and subtle shadow.
  raised,

  /// Raised bar with headerbar background and a crisp border without shadow.
  raisedBorder,
}

/// Structured toolbar and content layout container (`AdwToolbarView`).
///
/// Coordinates top bars (such as [AdwHeaderBar]), central scrollable content,
/// and optional bottom action bars in alignment with the Libadwaita 1.4+
/// architecture, including automatic scroll-under (`undershoot`) shadows.
///
/// ```dart
/// const AdwToolbarView(
///   topBar: AdwHeaderBar(
///     titleWidget: AdwWindowTitle(title: 'Inbox'),
///   ),
///   content: AdwStatusPage(title: Text('No messages')),
/// )
/// ```
///
/// See also:
///
/// * [AdwHeaderBar], typically passed as [topBar].
/// * [AdwToolbarStyle], controlling flat vs raised bar styling.
///
/// {@category Layout}
class AdwToolbarView extends StatefulWidget {
  /// Optional top bar widget (commonly [AdwHeaderBar] or a column containing
  /// [AdwHeaderBar] + [AdwSearchBar] / [AdwBanner]).
  final Widget? topBar;

  /// Main body content displayed between [topBar] and [bottomBar].
  final Widget content;

  /// Optional bottom bar widget (e.g. [AdwViewSwitcherBar] or an action bar).
  final Widget? bottomBar;

  /// Visual style applied to [topBar]. Defaults to [AdwToolbarStyle.flat].
  final AdwToolbarStyle topBarStyle;

  /// Visual style applied to [bottomBar]. Defaults to [AdwToolbarStyle.flat].
  final AdwToolbarStyle bottomBarStyle;

  /// Whether to render a scroll-undershoot shadow below [topBar] when content
  /// is scrolled past the top edge. Defaults to `true`.
  final bool topBarScrollShadow;

  /// Whether to render a scroll-undershoot shadow above [bottomBar] when
  /// content extends past the bottom edge. Defaults to `false`.
  final bool bottomBarScrollShadow;

  /// Whether [topBar] reserves top safe-area padding for the system status
  /// bar on mobile/edge-to-edge platforms. Defaults to `true`.
  final bool topSafeArea;

  /// Whether [content] reserves bottom safe-area padding for the system navbar
  /// when [bottomBar] is absent. Set to `false` for scrollable pages that
  /// should scroll edge-to-edge behind a transparent system navigation bar.
  final bool bottomSafeArea;

  /// Whether to display a slim `.osd` [AdwProgressBar] along the top edge of
  /// [content] (e.g. for page loading states).
  ///
  /// When [progress] is non-null, displays determinate progress; otherwise
  /// displays an indeterminate pulsing bar when [loading] is `true`.
  final bool loading;

  /// Optional determinate progress fraction in `0.0..1.0` for the `.osd`
  /// [AdwProgressBar] along the top edge of [content].
  final double? progress;

  /// Creates a Libadwaita toolbar-and-content view.
  const AdwToolbarView({
    super.key,
    this.topBar,
    required this.content,
    this.bottomBar,
    this.topBarStyle = AdwToolbarStyle.flat,
    this.bottomBarStyle = AdwToolbarStyle.flat,
    this.topBarScrollShadow = true,
    this.bottomBarScrollShadow = false,
    this.topSafeArea = true,
    this.bottomSafeArea = true,
    this.bottomBarBackgroundColor,
    this.loading = false,
    this.progress,
  });

  /// Optional background color extended behind the system bottom navigation bar
  /// when [bottomBar] is present. Defaults to [AdwColorScheme.headerBarBackground].
  final Color? bottomBarBackgroundColor;

  @override
  State<AdwToolbarView> createState() => _AdwToolbarViewState();
}

class _AdwToolbarViewState extends State<AdwToolbarView> {
  bool _isScrolledUnderTop = false;
  bool _isScrolledUnderBottom = false;
  bool _metricsRebuildScheduled = false;

  @override
  void didUpdateWidget(covariant AdwToolbarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.content.key != oldWidget.content.key ||
        widget.content.runtimeType != oldWidget.content.runtimeType) {
      _isScrolledUnderTop = false;
      _isScrolledUnderBottom = false;
    }
  }

  bool _isFromCarousel(BuildContext? notificationContext) {
    if (notificationContext == null) return false;
    return notificationContext.findAncestorWidgetOfExactType<AdwCarousel>() !=
        null;
  }

  void _updateFromMetrics(ScrollMetrics metrics, BuildContext? notifContext) {
    if (metrics.axis != Axis.vertical) return;
    if (_isFromCarousel(notifContext)) return;

    final bool isReversed = metrics.axisDirection == AxisDirection.up;
    final double distFromTop = isReversed
        ? metrics.maxScrollExtent - metrics.pixels
        : metrics.pixels - metrics.minScrollExtent;
    final double distFromBottom = isReversed
        ? metrics.pixels - metrics.minScrollExtent
        : metrics.maxScrollExtent - metrics.pixels;
    final bool underTop = distFromTop > 0.5;
    final bool underBottom = distFromBottom > 0.5;

    if (underTop != _isScrolledUnderTop ||
        underBottom != _isScrolledUnderBottom) {
      _isScrolledUnderTop = underTop;
      _isScrolledUnderBottom = underBottom;
      final phase = SchedulerBinding.instance.schedulerPhase;
      if (phase == SchedulerPhase.idle ||
          phase == SchedulerPhase.postFrameCallbacks) {
        if (mounted) setState(() {});
      } else if (!_metricsRebuildScheduled) {
        _metricsRebuildScheduled = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _metricsRebuildScheduled = false;
          if (mounted) setState(() {});
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final Color shadeColor = theme.colors.toolbarShadeColor;
    final Color shadeTransparent = theme.colors.shadeTransparent;

    Widget body = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _updateFromMetrics(notification.metrics, notification.context);
        return false;
      },
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          _updateFromMetrics(notification.metrics, notification.context);
          return false;
        },
        child: widget.content,
      ),
    );

    if (widget.topBar != null ||
        widget.bottomBar != null ||
        widget.loading ||
        widget.progress != null) {
      body = Stack(
        children: [
          Positioned.fill(child: body),
          if (widget.topBar != null &&
              widget.topBarScrollShadow &&
              theme.colors.isHighContrast &&
              _isScrolledUnderTop)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Container(
                  height: 1.0,
                  color: theme.colors.borderColor,
                ),
              ),
            ),
          if (widget.topBar != null && widget.topBarScrollShadow)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
                  curve: AdwCurves.standard,
                  opacity: _isScrolledUnderTop ? 1.0 : 0.0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(height: 1, color: shadeColor),
                      Container(
                        height: 4,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [shadeColor, shadeTransparent],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (widget.loading || widget.progress != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: AdwProgressBar(
                  value: widget.progress,
                  isOsd: true,
                ),
              ),
            ),
          if (widget.bottomBar != null && widget.bottomBarScrollShadow)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
                  curve: AdwCurves.standard,
                  opacity: _isScrolledUnderBottom ? 1.0 : 0.0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 4,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [shadeColor, shadeTransparent],
                          ),
                        ),
                      ),
                      Container(height: 1, color: shadeColor),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }

    final bool applyTopSafeArea = widget.topSafeArea &&
        (AdwWindowScope.maybeOf(context)?.applyTopSafeArea ?? true) &&
        AdwDialogScope.maybeOf(context) == null &&
        AdwBottomSheetScope.maybeOf(context) == null;

    final bool inferredRaisedTop = widget.topBarStyle == AdwToolbarStyle.flat &&
        widget.topBar is AdwHeaderBar &&
        !(widget.topBar as AdwHeaderBar).isFlat;

    Widget? resolvedTopBar = widget.topBar;
    if (resolvedTopBar != null && applyTopSafeArea) {
      resolvedTopBar = SafeArea(
        top: true,
        bottom: false,
        left: false,
        right: false,
        child: resolvedTopBar,
      );
      if (inferredRaisedTop) {
        resolvedTopBar = ColoredBox(
          color: theme.colors.headerBarBackground,
          child: resolvedTopBar,
        );
      }
    }
    if (resolvedTopBar != null && widget.topBarStyle != AdwToolbarStyle.flat) {
      final raisedShade = shadeColor.withValues(alpha: shadeColor.a * 0.5);
      resolvedTopBar = Container(
        decoration: BoxDecoration(
          color: theme.colors.headerBarBackground,
          border: widget.topBarStyle == AdwToolbarStyle.raisedBorder
              ? Border(
                  bottom: BorderSide(color: shadeColor, width: 1.0),
                )
              : null,
          boxShadow: widget.topBarStyle == AdwToolbarStyle.raised
              ? [
                  BoxShadow(
                    color: raisedShade,
                    blurRadius: 0.0,
                    offset: const Offset(0, 1),
                  ),
                  BoxShadow(
                    color: raisedShade,
                    blurRadius: 4.0,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: resolvedTopBar,
      );
    }

    Widget? resolvedBottomBar = widget.bottomBar;
    if (resolvedBottomBar != null &&
        widget.bottomBarStyle != AdwToolbarStyle.flat) {
      final raisedShade = shadeColor.withValues(alpha: shadeColor.a * 0.5);
      resolvedBottomBar = Container(
        decoration: BoxDecoration(
          color: theme.colors.headerBarBackground,
          border: widget.bottomBarStyle == AdwToolbarStyle.raisedBorder
              ? Border(
                  top: BorderSide(color: shadeColor, width: 1.0),
                )
              : null,
          boxShadow: widget.bottomBarStyle == AdwToolbarStyle.raised
              ? [
                  BoxShadow(
                    color: raisedShade,
                    blurRadius: 0.0,
                    offset: const Offset(0, -1),
                  ),
                  BoxShadow(
                    color: raisedShade,
                    blurRadius: 4.0,
                    offset: const Offset(0, -2),
                  ),
                ]
              : null,
        ),
        child: resolvedBottomBar,
      );
    }

    final bool bottomBarRevealed = resolvedBottomBar != null &&
        !(widget.bottomBar is AdwViewSwitcherBar &&
            !(widget.bottomBar as AdwViewSwitcherBar).reveal);

    // Paint topBar last so raised headerbar shadows cast cleanly onto the
    // content area below it, while preserving logical top -> content -> bottom
    // keyboard Tab order and avoiding RenderFlex overflow on transient small
    // window sizes (e.g., first frame of Wayland subwindows).
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: ClipRect(
        child: CustomMultiChildLayout(
          delegate: _AdwToolbarLayoutDelegate(),
          children: [
            if (resolvedBottomBar != null)
              LayoutId(
                id: _AdwToolbarSlot.bottomBar,
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(3.0),
                  child: bottomBarRevealed
                      ? _BottomInsetPadding(
                          backgroundColor: widget.bottomBarBackgroundColor ??
                              (widget.bottomBarStyle != AdwToolbarStyle.flat ||
                                      widget.bottomBar is AdwTabBottomBar ||
                                      (widget.bottomBar is AdwViewSwitcherBar &&
                                          !(widget.bottomBar
                                                  as AdwViewSwitcherBar)
                                              .isFlat)
                                  ? theme.colors.headerBarBackground
                                  : null),
                          child: resolvedBottomBar,
                        )
                      : resolvedBottomBar,
                ),
              ),
            LayoutId(
              id: _AdwToolbarSlot.body,
              child: FocusTraversalOrder(
                order: const NumericFocusOrder(2.0),
                child: Builder(
                  builder: (bodyContext) {
                    final bool delegateBottomInsetToChild =
                        widget.content is AdwOverlaySplitView ||
                            widget.content is AdwNavigationSplitView;
                    Widget resolvedBody = (!bottomBarRevealed &&
                            widget.bottomSafeArea &&
                            !delegateBottomInsetToChild)
                        ? _BottomInsetPadding(child: body)
                        : (bottomBarRevealed
                            ? AdwBottomInsetConsumer(child: body)
                            : body);
                    if (resolvedTopBar != null && applyTopSafeArea) {
                      resolvedBody = MediaQuery.removePadding(
                        context: bodyContext,
                        removeTop: true,
                        child: resolvedBody,
                      );
                    }
                    return resolvedBody;
                  },
                ),
              ),
            ),
            if (resolvedTopBar != null)
              LayoutId(
                id: _AdwToolbarSlot.topBar,
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(1.0),
                  child: resolvedTopBar,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum _AdwToolbarSlot { bottomBar, body, topBar }

class _AdwToolbarLayoutDelegate extends MultiChildLayoutDelegate {
  _AdwToolbarLayoutDelegate();

  @override
  void performLayout(Size size) {
    final widthConstraints = BoxConstraints(
      minWidth: size.width,
      maxWidth: size.width,
    );
    Size topSize = Size.zero;
    if (hasChild(_AdwToolbarSlot.topBar)) {
      topSize = layoutChild(_AdwToolbarSlot.topBar, widthConstraints);
      positionChild(_AdwToolbarSlot.topBar, Offset.zero);
    }
    Size bottomSize = Size.zero;
    if (hasChild(_AdwToolbarSlot.bottomBar)) {
      bottomSize = layoutChild(_AdwToolbarSlot.bottomBar, widthConstraints);
    }
    final double bodyHeight =
        math.max(0.0, size.height - topSize.height - bottomSize.height);
    if (hasChild(_AdwToolbarSlot.body)) {
      layoutChild(
        _AdwToolbarSlot.body,
        BoxConstraints.tight(Size(size.width, bodyHeight)),
      );
      positionChild(_AdwToolbarSlot.body, Offset(0, topSize.height));
    }
    if (hasChild(_AdwToolbarSlot.bottomBar)) {
      positionChild(
        _AdwToolbarSlot.bottomBar,
        Offset(0, math.max(topSize.height, size.height - bottomSize.height)),
      );
    }
  }

  @override
  bool shouldRelayout(covariant _AdwToolbarLayoutDelegate oldDelegate) => false;
}

/// Reserves the system navigation bar inset below [child] and marks it as
/// consumed so nested widgets do not pad twice.
class _BottomInsetPadding extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;

  const _BottomInsetPadding({
    required this.child,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final double inset = adwBottomSystemInset(context);
    final data = MediaQuery.maybeOf(context);
    // Keep Container + MediaQuery unconditionally mounted even when inset == 0.0
    // so opening/closing the mobile virtual keyboard (which flips inset between
    // navbar height and 0.0) never changes tree depth, remounts pages, or drops
    // text-field focus.
    return Container(
      color: backgroundColor,
      padding: EdgeInsets.only(bottom: inset),
      child: data == null
          ? child
          : MediaQuery(
              data: inset > 0.0
                  ? data.copyWith(
                      padding: data.padding.copyWith(bottom: 0.0),
                      viewPadding: data.viewPadding.copyWith(bottom: 0.0),
                    )
                  : data,
              child: child,
            ),
    );
  }
}
