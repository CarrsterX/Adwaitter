import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart'
    show
        HorizontalDragGestureRecognizer,
        PointerDeviceKind,
        PointerPanZoomEndEvent,
        PointerPanZoomStartEvent,
        PointerPanZoomUpdateEvent,
        VelocityTracker;
import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';
import '../layout/adw_shortcut_scope.dart';
import 'adw_popover.dart';

class _AdwDrilldownMenuPage {
  final String? title;
  final WidgetBuilder builder;

  const _AdwDrilldownMenuPage({
    this.title,
    required this.builder,
  });
}

/// Inherited navigation handle provided inside an [AdwDrilldownMenu].
///
/// Call [push] to slide a submenu page into view, or [pop] to return to the
/// previous page.
///
/// {@category Overlays}
class AdwDrilldownMenuScope extends InheritedWidget {
  /// Pushes a submenu page headed by [title] and built with [builder].
  final void Function(String title, WidgetBuilder builder) push;

  /// Pops the current submenu page and returns to the previous level.
  final VoidCallback pop;

  /// Creates an [AdwDrilldownMenuScope].
  const AdwDrilldownMenuScope({
    super.key,
    required this.push,
    required this.pop,
    required super.child,
  });

  /// Returns the nearest enclosing [AdwDrilldownMenuScope], if any.
  static AdwDrilldownMenuScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AdwDrilldownMenuScope>();

  @override
  bool updateShouldNotify(covariant AdwDrilldownMenuScope oldWidget) => false;
}

/// Multi-level sliding popover menu container backed by [AdwDrilldownMenuScope].
///
/// Renders [rootItems] on the initial page and smoothly slides nested submenu
/// pages horizontally inside an [AdwPopoverSurface] while preserving the active
/// page's widget state across animation boundaries.
///
/// {@category Overlays}
class AdwDrilldownMenu extends StatefulWidget {
  /// Menu items displayed on the root level.
  final List<Widget> rootItems;

  /// Optional slide transition duration before [AdwCurves.resolve].
  /// Defaults to [AdwCurves.normalDuration] (`200ms`).
  final Duration transitionDuration;

  /// Creates an [AdwDrilldownMenu].
  const AdwDrilldownMenu({
    super.key,
    required this.rootItems,
    this.transitionDuration = AdwCurves.normalDuration,
  });

  @override
  State<AdwDrilldownMenu> createState() => _AdwDrilldownMenuState();
}

class _AdwDrilldownMenuState extends State<AdwDrilldownMenu>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final List<_AdwDrilldownMenuPage> _stack = [];
  late final AnimationController _controller;
  late final Animation<double> _progress;
  _AdwDrilldownMenuPage? _outgoing;
  Widget? _outgoingWidget;
  bool _popping = false;
  bool _isPredictiveBack = false;
  bool _isInteractivePop = false;
  bool _trackpadActive = false;
  bool _trackpadBlocked = false;
  double _trackpadAccumulatedDx = 0.0;
  VelocityTracker? _trackpadVelocityTracker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: widget.transitionDuration,
      value: 1.0,
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _controller.addStatusListener((status) {
      if (!mounted) return;
      if ((status == AnimationStatus.completed ||
              (status == AnimationStatus.dismissed && _isInteractivePop)) &&
          _outgoing != null) {
        setState(() {
          _outgoing = null;
          _outgoingWidget = null;
          _isPredictiveBack = false;
          _isInteractivePop = false;
        });
      }
    });
    _stack.add(
      _AdwDrilldownMenuPage(
        builder: (_) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.rootItems,
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration =
        AdwCurves.resolve(context, widget.transitionDuration);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  void _dispatchNavigationNotification() {
    if (!mounted) return;
    NavigationNotification(canHandlePop: _stack.length > 1).dispatch(context);
  }

  void _beginInteractivePop() {
    if (_stack.length <= 1 || _isInteractivePop) return;
    _controller.stop();
    final topPage = _stack.last;
    final topWidget = _buildPage(context, topPage, _stack.length);
    setState(() {
      _isInteractivePop = true;
      _popping = true;
      _outgoing = topPage;
      _outgoingWidget = topWidget;
    });
    _controller.value = 0.0;
  }

  void _updateInteractivePop(double progress) {
    if (!_isInteractivePop) return;
    _controller.value = progress.clamp(0.0, 1.0);
  }

  void _commitInteractivePop() {
    if (!_isInteractivePop) return;
    if (_stack.length <= 1) {
      setState(() {
        _isPredictiveBack = false;
        _isInteractivePop = false;
        _outgoing = null;
        _outgoingWidget = null;
      });
      return;
    }
    setState(() {
      _stack.removeLast();
    });
    _dispatchNavigationNotification();
    if (_controller.value >= 0.99) {
      setState(() {
        _isPredictiveBack = false;
        _isInteractivePop = false;
        _outgoing = null;
        _outgoingWidget = null;
      });
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  void _cancelInteractivePop() {
    if (!_isInteractivePop) return;
    if (_controller.value <= 0.01) {
      setState(() {
        _isPredictiveBack = false;
        _isInteractivePop = false;
        _outgoing = null;
        _outgoingWidget = null;
      });
      _controller.value = 1.0;
    } else {
      _controller.reverse();
    }
  }

  @override
  Future<bool> didPopRoute() async {
    if (_stack.length <= 1) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (_isInteractivePop) return true;
    _pop();
    return true;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (kIsWeb || _stack.length <= 1 || _isInteractivePop) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    _isPredictiveBack = true;
    _beginInteractivePop();
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_isPredictiveBack) return;
    _updateInteractivePop(backEvent.progress);
  }

  @override
  void handleCommitBackGesture() {
    if (!_isPredictiveBack) return;
    _isPredictiveBack = false;
    _commitInteractivePop();
  }

  @override
  void handleCancelBackGesture() {
    if (!_isPredictiveBack) return;
    _isPredictiveBack = false;
    _cancelInteractivePop();
  }

  void _handlePanZoomStart(PointerPanZoomStartEvent event) {
    _trackpadActive = false;
    _trackpadBlocked = _stack.length <= 1 || _isInteractivePop;
    _trackpadAccumulatedDx = 0.0;
    _trackpadVelocityTracker =
        VelocityTracker.withKind(PointerDeviceKind.trackpad)
          ..addPosition(event.timeStamp, Offset.zero);
  }

  void _handlePanZoomUpdate(PointerPanZoomUpdateEvent event, double dirSign) {
    if (_trackpadBlocked || _stack.length <= 1) return;
    final double dx = event.panDelta.dx * dirSign;
    _trackpadAccumulatedDx += dx;
    _trackpadVelocityTracker?.addPosition(
      event.timeStamp,
      Offset(event.localPan.dx * dirSign * 0.25, 0.0),
    );
    if (!_trackpadActive) {
      if (_trackpadAccumulatedDx < -10.0) {
        _trackpadBlocked = true;
        _trackpadVelocityTracker = null;
        return;
      }
      if (_trackpadAccumulatedDx > 14.0 &&
          event.panDelta.dx.abs() > event.panDelta.dy.abs()) {
        _trackpadActive = true;
        _beginInteractivePop();
      }
      return;
    }
    final width = (context.size?.width ?? 220.0).clamp(160.0, 480.0);
    _updateInteractivePop(_controller.value + (dx * 0.35) / width);
  }

  void _handlePanZoomEnd(PointerPanZoomEndEvent event) {
    final tracker = _trackpadVelocityTracker;
    _trackpadVelocityTracker = null;
    _trackpadBlocked = false;
    if (!_trackpadActive) return;
    _trackpadActive = false;
    final velocityDx = tracker?.getVelocity().pixelsPerSecond.dx ?? 0.0;
    if (velocityDx > 320.0 ||
        (velocityDx > -150.0 && _controller.value > 0.45)) {
      _commitInteractivePop();
    } else {
      _cancelInteractivePop();
    }
  }

  void _push(String title, WidgetBuilder builder) {
    final prevPage = _stack.last;
    final prevDepth = _stack.length;
    final prevWidget = _buildPage(context, prevPage, prevDepth);
    setState(() {
      _isPredictiveBack = false;
      _isInteractivePop = false;
      _outgoing = prevPage;
      _outgoingWidget = prevWidget;
      _popping = false;
      _stack.add(_AdwDrilldownMenuPage(title: title, builder: builder));
    });
    _dispatchNavigationNotification();
    _controller.forward(from: 0.0);
  }

  void _pop() {
    if (_stack.length <= 1) return;
    final prevPage = _stack.last;
    final prevDepth = _stack.length;
    final prevWidget = _buildPage(context, prevPage, prevDepth);
    setState(() {
      _isPredictiveBack = false;
      _isInteractivePop = false;
      _outgoing = prevPage;
      _outgoingWidget = prevWidget;
      _popping = true;
      _stack.removeLast();
    });
    _dispatchNavigationNotification();
    _controller.forward(from: 0.0);
  }

  Widget _buildPage(
    BuildContext context,
    _AdwDrilldownMenuPage page,
    int depth,
  ) {
    final theme = AdwTheme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return KeyedSubtree(
      key: ValueKey<String>('menu_depth_${depth}_${page.title ?? ''}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (page.title != null)
            AdwPopoverMenuItem(
              label: page.title!,
              leading: SizedBox(
                width: 16,
                height: 16,
                child: CustomPaint(
                  painter: AdwChevronPainter(
                    direction: isRtl
                        ? AdwGlyphDirection.right
                        : AdwGlyphDirection.left,
                    color: theme.colors.secondaryForeground,
                  ),
                ),
              ),
              onTap: _pop,
            ),
          Builder(builder: page.builder),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final dirSign = isRtl ? -1.0 : 1.0;
    final previewing = _isInteractivePop && _stack.length > 1;
    final current = previewing ? _stack[_stack.length - 2] : _stack.last;
    final currentDepth = previewing ? _stack.length - 1 : _stack.length;
    final outgoingWidget = _outgoingWidget;

    final currentWidget = RepaintBoundary(
      child: _buildPage(context, current, currentDepth),
    );

    // Keep the Stack and child[0] slot stable across animation start/end so
    // the active page's State (e.g. async loaders) is never torn down and
    // re-mounted when the outgoing page clears.
    final Animation<double> effectiveAnim =
        _isInteractivePop ? _controller : _progress;
    return PopScope(
      canPop: _stack.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _stack.length > 1) {
          _pop();
        }
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) => adwHandleMouseNavigationEvent(
          event,
          onBack: _stack.length > 1 ? _pop : null,
        ),
        onPointerPanZoomStart: _handlePanZoomStart,
        onPointerPanZoomUpdate: (event) => _handlePanZoomUpdate(event, dirSign),
        onPointerPanZoomEnd: _handlePanZoomEnd,
        child: RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          gestures: _stack.length <= 1
              ? const <Type, GestureRecognizerFactory>{}
              : <Type, GestureRecognizerFactory>{
                  HorizontalDragGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                          HorizontalDragGestureRecognizer>(
                    () => HorizontalDragGestureRecognizer(
                      supportedDevices: const {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.stylus,
                      },
                    ),
                    (instance) {
                      instance
                        ..onStart = (_) {
                          if (_stack.length <= 1 || _isInteractivePop) return;
                          _beginInteractivePop();
                        }
                        ..onUpdate = (details) {
                          if (!_isInteractivePop || _isPredictiveBack) return;
                          final width = (context.size?.width ?? 220.0)
                              .clamp(160.0, 480.0);
                          _updateInteractivePop(
                            _controller.value +
                                (details.delta.dx * dirSign) / width,
                          );
                        }
                        ..onEnd = (details) {
                          if (!_isInteractivePop || _isPredictiveBack) return;
                          final vx =
                              details.velocity.pixelsPerSecond.dx * dirSign;
                          if (vx > 320.0 ||
                              (vx > -150.0 && _controller.value > 0.45)) {
                            _commitInteractivePop();
                          } else {
                            _cancelInteractivePop();
                          }
                        }
                        ..onCancel = () {
                          if (!_isInteractivePop || _isPredictiveBack) return;
                          _cancelInteractivePop();
                        };
                    },
                  ),
                },
          child: AdwDrilldownMenuScope(
            push: _push,
            pop: _pop,
            child: ClipRect(
              child: AnimatedSize(
                duration: AdwCurves.resolve(
                  context,
                  const Duration(milliseconds: 180),
                ),
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional.topStart,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    AnimatedBuilder(
                      animation: effectiveAnim,
                      builder: (context, child) {
                        final inDx = outgoingWidget == null
                            ? 0.0
                            : (_popping
                                ? (effectiveAnim.value - 1.0) * dirSign
                                : (1.0 - effectiveAnim.value) * dirSign);
                        return FractionalTranslation(
                          translation: Offset(inDx, 0.0),
                          child: child,
                        );
                      },
                      child: currentWidget,
                    ),
                    if (outgoingWidget != null)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: AnimatedBuilder(
                            animation: effectiveAnim,
                            builder: (context, child) {
                              final t = effectiveAnim.value;
                              final outDx = (_popping ? t : -t) * dirSign;
                              return FractionalTranslation(
                                translation: Offset(outDx, 0.0),
                                child: child,
                              );
                            },
                            child: RepaintBoundary(
                              child: outgoingWidget,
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
      ),
    );
  }
}
