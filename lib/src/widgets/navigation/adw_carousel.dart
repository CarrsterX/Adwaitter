import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderOffstage;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';

/// Controller coordinating page transitions and position tracking for [AdwCarousel].
///
/// Follows upstream Libadwaita `AdwCarousel` API.
///
/// {@category Navigation}
class AdwCarouselController extends ChangeNotifier {
  late final PageController _pageController;
  final bool _ownsController;
  bool _disposed = false;
  bool _deferredNotifyScheduled = false;
  int _itemCount = 0;
  double? _lastKnownPage;
  bool _allowLongSwipes = false;
  DateTime? _lastExternalScrollEventTime;
  DateTime? _lastExternalScrollStepTime;
  double _externalScrollAccum = 0.0;
  bool _externalScrollConsumed = false;
  VoidCallback? _onProgrammaticNavigation;
  ValueChanged<bool>? _onProgrammaticAnimationChanged;
  Drag? Function(
    DragStartDetails details,
    VoidCallback onCancel, {
    bool isTrackpad,
  })? _onStartExternalDrag;

  AdwCarouselController({
    int initialPage = 0,
    double viewportFraction = 1.0,
  })  : _pageController = PageController(
          initialPage: initialPage,
          viewportFraction: viewportFraction,
        ),
        _ownsController = true {
    _pageController.addListener(_onPageControllerNotify);
  }

  /// Internal constructor wrapping an external [PageController].
  AdwCarouselController.fromPageController(PageController pageController)
      : _pageController = pageController,
        _ownsController = false {
    _pageController.addListener(_onPageControllerNotify);
  }

  void _onPageControllerNotify() {
    if (_pageController.hasClients &&
        _pageController.positions.length == 1 &&
        _pageController.position.hasContentDimensions) {
      _lastKnownPage = _pageController.page;
    }
    notifyListeners();
  }

  /// Access underlying [PageController].
  PageController get pageController => _pageController;

  /// Total count of pages currently registered in the carousel.
  int get itemCount => _itemCount;

  /// Internal setter invoked by [AdwCarousel].
  void updateItemCount(int count) {
    if (_itemCount != count) {
      _itemCount = count;
      final phase = SchedulerBinding.instance.schedulerPhase;
      if (phase == SchedulerPhase.persistentCallbacks ||
          phase == SchedulerPhase.midFrameMicrotasks) {
        if (!_deferredNotifyScheduled) {
          _deferredNotifyScheduled = true;
          SchedulerBinding.instance.addPostFrameCallback((_) {
            _deferredNotifyScheduled = false;
            if (!_disposed) {
              notifyListeners();
            }
          });
        }
      } else if (!_disposed) {
        notifyListeners();
      }
    }
  }

  /// Current continuous scroll position as a double.
  double get page {
    if (!_pageController.hasClients ||
        _pageController.positions.length != 1 ||
        !_pageController.position.hasContentDimensions) {
      return _lastKnownPage ?? _pageController.initialPage.toDouble();
    }
    return _pageController.page ??
        _lastKnownPage ??
        _pageController.initialPage.toDouble();
  }

  /// Current discrete rounded page index.
  int get currentPage =>
      page.round().clamp(0, _itemCount > 0 ? _itemCount - 1 : 0);

  int _animationEpoch = 0;

  /// Animate smoothly to a specific target [page] index.
  Future<void> animateToPage(
    int page, {
    Duration duration = AdwCurves.normalDuration,
    Curve curve = AdwCurves.standard,
  }) {
    if (!_pageController.hasClients) return Future.value();
    final int epoch = ++_animationEpoch;
    _onProgrammaticNavigation?.call();
    _onProgrammaticAnimationChanged?.call(true);
    final target = page.clamp(0, _itemCount > 0 ? _itemCount - 1 : 0);
    return _pageController
        .animateToPage(target, duration: duration, curve: curve)
        .whenComplete(() {
      if (!_disposed && _animationEpoch == epoch) {
        _onProgrammaticAnimationChanged?.call(false);
      }
    });
  }

  /// Advance to the next page if available.
  Future<void> nextPage({
    Duration duration = AdwCurves.normalDuration,
    Curve curve = AdwCurves.standard,
  }) {
    return animateToPage(currentPage + 1, duration: duration, curve: curve);
  }

  /// Retreat to the previous page if available.
  Future<void> previousPage({
    Duration duration = AdwCurves.normalDuration,
    Curve curve = AdwCurves.standard,
  }) {
    return animateToPage(currentPage - 1, duration: duration, curve: curve);
  }

  /// Jump immediately to the given [page] without animation.
  void jumpToPage(int page) {
    if (!_pageController.hasClients) return;
    _onProgrammaticNavigation?.call();
    _externalScrollConsumed = false;
    _externalScrollAccum = 0.0;
    _lastExternalScrollStepTime = null;
    final target = page.clamp(0, _itemCount > 0 ? _itemCount - 1 : 0);
    _pageController.jumpToPage(target);
  }

  /// Whether long swipes across multiple pages are allowed.
  bool get allowLongSwipes => _allowLongSwipes;

  /// Resets the accumulated external horizontal scroll delta.
  void resetExternalScrollAccumulator() {
    _externalScrollAccum = 0.0;
  }

  /// Handles horizontal scroll-overflow from a nested [AdwZoomView] with
  /// shared gesture-tail debouncing so momentum events cannot skip multiple
  /// pages when [allowLongSwipes] is `false`.
  void handleExternalScrollOverflow({
    required double overflowX,
    required Duration duration,
  }) {
    if (_itemCount <= 1 || !_pageController.hasClients) return;

    final now = DateTime.now();
    final isNewGesture = _lastExternalScrollEventTime == null ||
        now.difference(_lastExternalScrollEventTime!) >
            const Duration(milliseconds: 150);
    _lastExternalScrollEventTime = now;

    if (isNewGesture) {
      _externalScrollConsumed = false;
      _externalScrollAccum = 0.0;
    }

    if (!_allowLongSwipes && _externalScrollConsumed) return;

    if ((_externalScrollAccum > 0 && overflowX < 0) ||
        (_externalScrollAccum < 0 && overflowX > 0)) {
      _externalScrollAccum = 0.0;
    }
    _externalScrollAccum += overflowX;

    final cooldownOk = _lastExternalScrollStepTime == null ||
        now.difference(_lastExternalScrollStepTime!) >
            const Duration(milliseconds: 280);
    if (cooldownOk && _externalScrollAccum.abs() >= 48.0) {
      _externalScrollConsumed = true;
      _lastExternalScrollStepTime = now;
      final goNext = _externalScrollAccum < 0;
      _externalScrollAccum = 0.0;
      if (goNext) {
        nextPage(duration: duration);
      } else {
        previousPage(duration: duration);
      }
    }
  }

  /// Starts an interactive drag session on the underlying [PageController],
  /// preserving [AdwCarousel.allowLongSwipes] and trackpad physics when driven
  /// by a nested widget such as [AdwZoomView].
  Drag? startDrag(
    DragStartDetails details,
    VoidCallback onCancel, {
    bool isTrackpad = false,
  }) {
    if (_onStartExternalDrag != null) {
      return _onStartExternalDrag!(details, onCancel, isTrackpad: isTrackpad);
    }
    if (!_pageController.hasClients) return null;
    return _pageController.position.drag(details, onCancel);
  }

  @override
  void dispose() {
    _disposed = true;
    _pageController.removeListener(_onPageControllerNotify);
    if (_ownsController) {
      _pageController.dispose();
    }
    super.dispose();
  }
}

/// Libadwaita paginated carousel widget (`AdwCarousel`).
///
/// Supports interactive swiping, mouse drag, scroll-wheel navigation, keyboard
/// traversal, spring-physics snapping, and optional overlay previous/next arrow
/// buttons.
///
/// ```dart
/// const AdwCarousel(
///   children: [
///     AdwStatusPage(title: Text('Page 1')),
///     AdwStatusPage(title: Text('Page 2')),
///   ],
/// )
/// ```
///
/// See also:
///
/// * [AdwCarouselController], for programmatic page control and position sync.
/// * [AdwCarouselIndicatorDots] and [AdwCarouselIndicatorLines], for page
///   indicators.
///
/// {@category Navigation}
class AdwCarousel extends StatefulWidget {
  /// The list of widgets to display in sequential pages.
  final List<Widget>? children;

  /// Lazy page builder used by [AdwCarousel.builder].
  final IndexedWidgetBuilder? itemBuilder;

  /// Total number of pages when using [AdwCarousel.builder].
  final int? itemCount;

  /// External controller for orchestrating animations and monitoring positions.
  final AdwCarouselController? controller;

  /// Invoked whenever the active page changes.
  final ValueChanged<int>? onPageChanged;

  /// Scroll axis of the carousel (`Axis.horizontal` or `Axis.vertical`).
  final Axis scrollDirection;

  /// Whether mouse scroll wheel events change pages.
  final bool allowScrollWheel;

  /// Whether a fast/long swipe can jump across multiple pages at once.
  final bool allowLongSwipes;

  /// Spacing between consecutive carousel items in logical pixels.
  final double spacing;

  /// Fraction of viewport allocated per page (default 1.0 for full-bleed pages).
  final double viewportFraction;

  /// Whether to display overlay floating navigation arrow buttons on hover.
  final bool showNavigationButtons;

  /// Whether touch and mouse dragging are enabled.
  final bool interactive;

  /// Whether direct pointer drags on the carousel's `PageView` are enabled.
  ///
  /// Set to `false` when nested interactive widgets (such as [AdwZoomView])
  /// own pointer gestures and hand off edge overflows via
  /// [AdwCarouselController.startDrag].
  final bool allowDirectDrag;

  const AdwCarousel({
    super.key,
    required List<Widget> this.children,
    this.controller,
    this.onPageChanged,
    this.scrollDirection = Axis.horizontal,
    this.allowScrollWheel = true,
    this.allowLongSwipes = false,
    this.spacing = 0.0,
    this.viewportFraction = 1.0,
    this.showNavigationButtons = false,
    this.interactive = true,
    this.allowDirectDrag = true,
  })  : itemBuilder = null,
        itemCount = null;

  /// Creates a lazily-built [AdwCarousel] for large or dynamic page lists.
  const AdwCarousel.builder({
    super.key,
    required int this.itemCount,
    required IndexedWidgetBuilder this.itemBuilder,
    this.controller,
    this.onPageChanged,
    this.scrollDirection = Axis.horizontal,
    this.allowScrollWheel = true,
    this.allowLongSwipes = false,
    this.spacing = 0.0,
    this.viewportFraction = 1.0,
    this.showNavigationButtons = false,
    this.interactive = true,
    this.allowDirectDrag = true,
  }) : children = null;

  int get _effectiveItemCount => itemCount ?? children?.length ?? 0;

  /// Returns the nearest ancestor [AdwCarouselController], if any.
  static AdwCarouselController? controllerOf(BuildContext context) {
    return context
        .getInheritedWidgetOfExactType<_AdwCarouselScope>()
        ?.controller;
  }

  @override
  State<AdwCarousel> createState() => _AdwCarouselState();

  /// Returns `true` when an interactive horizontal [AdwCarousel] under
  /// [globalPosition] is not at its leftmost item (`page > 0.01`), so outer
  /// navigation swipe-back gestures yield priority to the carousel.
  static bool shouldBlockParentSwipeBack(Offset globalPosition) {
    for (final state in _AdwCarouselState._activeCarousels) {
      if (state._shouldBlockSwipeBackAt(globalPosition)) {
        return true;
      }
    }
    return false;
  }
}

class _CarouselDragSession {
  int? startPage;
  int pointerDownCount = 0;
  bool isTrackpad = false;
  bool isDragging = false;
  bool allowLongSwipes = false;
  bool isAnimatingProgrammatically = false;
}

class _AdwCarouselState extends State<AdwCarousel> {
  static final Set<_AdwCarouselState> _activeCarousels = <_AdwCarouselState>{};

  late AdwCarouselController _controller;
  bool _isLocalController = false;
  bool _isHovered = false;
  bool _isFocused = false;
  DateTime _lastWheelStep = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _lastWheelEventTime;
  bool _wheelGestureConsumed = false;
  double _wheelAccumulator = 0.0;
  final _CarouselDragSession _dragSession = _CarouselDragSession();
  Drag? _activeDirectDrag;
  Drag? _webScrollDrag;
  Timer? _webScrollIdleTimer;
  double _webScrollTotalDelta = 0.0;
  VelocityTracker? _webScrollVelocityTracker;

  @override
  void initState() {
    super.initState();
    _activeCarousels.add(this);
    _dragSession.allowLongSwipes = widget.allowLongSwipes;
    _initController();
  }

  static bool _isVisibleInTree(RenderObject renderObject) {
    RenderObject? current = renderObject;
    while (current != null) {
      if (current is RenderOffstage && current.offstage) {
        return false;
      }
      current = current.parent;
    }
    return true;
  }

  bool _shouldBlockSwipeBackAt(Offset globalPosition) {
    if (!mounted ||
        !widget.interactive ||
        widget.scrollDirection != Axis.horizontal ||
        widget._effectiveItemCount <= 1) {
      return false;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.hasSize ||
        !renderObject.attached ||
        !_isVisibleInTree(renderObject)) {
      return false;
    }
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    if (!rect.contains(globalPosition)) {
      return false;
    }
    if (_webScrollDrag != null) {
      return true;
    }
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final hasItemsBeforeStart = isRtl
        ? _controller.page < widget._effectiveItemCount - 1 - 0.01
        : _controller.page > 0.01;
    return hasItemsBeforeStart;
  }

  void _initController({int initialPage = 0}) {
    if (widget.controller != null) {
      _controller = widget.controller!;
      _isLocalController = false;
    } else {
      _controller = AdwCarouselController(
        initialPage: initialPage,
        viewportFraction: widget.viewportFraction,
      );
      _isLocalController = true;
    }
    _controller._onProgrammaticNavigation = () {
      _dragSession.startPage = null;
      _dragSession.isTrackpad = false;
      _dragSession.isDragging = false;
    };
    _controller._onProgrammaticAnimationChanged = (animating) {
      _dragSession.isAnimatingProgrammatically = animating;
    };
    _controller._onStartExternalDrag = (
      details,
      onCancel, {
      bool isTrackpad = false,
    }) {
      if (!widget.interactive || !_controller.pageController.hasClients) {
        return null;
      }
      _dragSession.startPage = _controller.currentPage;
      _dragSession.isTrackpad = isTrackpad;
      _dragSession.isDragging = true;
      return _controller.pageController.position.drag(details, () {
        _dragSession.isDragging = false;
        onCancel();
      });
    };
    _controller._allowLongSwipes = widget.allowLongSwipes;
    _controller.updateItemCount(widget._effectiveItemCount);
  }

  void _detachController(AdwCarouselController controller) {
    _activeDirectDrag?.cancel();
    _activeDirectDrag = null;
    _webScrollIdleTimer?.cancel();
    _webScrollIdleTimer = null;
    _webScrollDrag?.cancel();
    _webScrollDrag = null;
    controller._onProgrammaticNavigation = null;
    controller._onProgrammaticAnimationChanged = null;
    controller._onStartExternalDrag = null;
  }

  @override
  void didUpdateWidget(covariant AdwCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _dragSession.allowLongSwipes = widget.allowLongSwipes;
    if (widget.controller != oldWidget.controller ||
        (_isLocalController &&
            widget.viewportFraction != oldWidget.viewportFraction)) {
      final int preservedPage = _controller.currentPage;
      _detachController(_controller);
      if (_isLocalController) {
        _controller.dispose();
      }
      _initController(initialPage: preservedPage);
    } else {
      _controller._allowLongSwipes = widget.allowLongSwipes;
      _controller.updateItemCount(widget._effectiveItemCount);
    }
  }

  @override
  void dispose() {
    _activeCarousels.remove(this);
    _detachController(_controller);
    if (_isLocalController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _finishWebScrollDrag() {
    _webScrollIdleTimer?.cancel();
    _webScrollIdleTimer = null;
    final drag = _webScrollDrag;
    final tracker = _webScrollVelocityTracker;
    _webScrollDrag = null;
    _webScrollVelocityTracker = null;
    _webScrollTotalDelta = 0.0;
    if (drag == null) return;
    final rawVel = tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
    final primaryVel =
        widget.scrollDirection == Axis.horizontal ? rawVel.dx : rawVel.dy;
    drag.end(
      DragEndDetails(
        velocity: Velocity(
          pixelsPerSecond: widget.scrollDirection == Axis.horizontal
              ? Offset(primaryVel, 0.0)
              : Offset(0.0, primaryVel),
        ),
        primaryVelocity: primaryVel,
      ),
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!widget.interactive || !widget.allowScrollWheel) {
      if (!widget.allowScrollWheel) {
        // Claim the event so PageView's internal Scrollable does not cancel
        // an in-flight animateToPage() or jump/snap back on trackpad inertia.
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {});
      }
      return;
    }
    if ((_dragSession.isDragging && _webScrollDrag == null) ||
        (!kIsWeb &&
            (_dragSession.isTrackpad ||
                event.kind == PointerDeviceKind.trackpad))) {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {});
      return;
    }

    GestureBinding.instance.pointerSignalResolver.register(event, (
      resolvedEvent,
    ) {
      if (!mounted) return;
      final scrollEvent = resolvedEvent as PointerScrollEvent;
      final isHorizontal = widget.scrollDirection == Axis.horizontal;
      final delta = isHorizontal
          ? (scrollEvent.scrollDelta.dx.abs() > scrollEvent.scrollDelta.dy.abs()
              ? scrollEvent.scrollDelta.dx
              : scrollEvent.scrollDelta.dy)
          : scrollEvent.scrollDelta.dy;

      if (delta.abs() < 0.5) return;

      // On Web, two-finger trackpad swipes arrive as PointerScrollEvent streams.
      // Drive PageView's Drag directly so the carousel follows the gesture 1:1
      // and _AdwCarouselScrollPhysics strictly enforces allowLongSwipes.
      if (kIsWeb) {
        final dragDelta = -delta;
        if (_webScrollDrag == null) {
          final isRtl = Directionality.of(context) == TextDirection.rtl;
          final atStartEdge = _controller.page <= 0.01;
          final pushingPastStart = isRtl ? dragDelta < 0 : dragDelta > 0;
          if (isHorizontal && atStartEdge && pushingPastStart) {
            return;
          }
          _webScrollTotalDelta = 0.0;
          _webScrollVelocityTracker = VelocityTracker.withKind(
            PointerDeviceKind.trackpad,
          )..addPosition(scrollEvent.timeStamp, Offset.zero);
          _webScrollDrag = _controller.startDrag(
            DragStartDetails(
              globalPosition: scrollEvent.position,
              kind: PointerDeviceKind.trackpad,
            ),
            () => _webScrollDrag = null,
            isTrackpad: true,
          );
        }
        if (_webScrollDrag != null) {
          _webScrollTotalDelta += dragDelta;
          final offset = isHorizontal
              ? Offset(_webScrollTotalDelta, 0.0)
              : Offset(0.0, _webScrollTotalDelta);
          _webScrollVelocityTracker?.addPosition(
            scrollEvent.timeStamp,
            offset,
          );
          _webScrollDrag!.update(
            DragUpdateDetails(
              delta: isHorizontal
                  ? Offset(dragDelta, 0.0)
                  : Offset(0.0, dragDelta),
              primaryDelta: dragDelta,
              globalPosition: scrollEvent.position,
            ),
          );
          _webScrollIdleTimer?.cancel();
          _webScrollIdleTimer = Timer(
            const Duration(milliseconds: 140),
            _finishWebScrollDrag,
          );
        }
        return;
      }

      final now = DateTime.now();
      final isNewGesture = _lastWheelEventTime == null ||
          now.difference(_lastWheelEventTime!) >
              const Duration(milliseconds: 150);
      _lastWheelEventTime = now;

      if (isNewGesture) {
        _wheelGestureConsumed = false;
        _wheelAccumulator = 0.0;
      }

      if (!widget.allowLongSwipes && _wheelGestureConsumed) return;
      if (now.difference(_lastWheelStep).inMilliseconds < 240) return;

      // Accumulate fine-grained smooth scroll deltas (e.g. high-res mice)
      // so a single light touch doesn't fire multiple page jumps.
      if ((_wheelAccumulator > 0 && delta < 0) ||
          (_wheelAccumulator < 0 && delta > 0)) {
        _wheelAccumulator = 0.0;
      }
      _wheelAccumulator += delta;

      if (_wheelAccumulator.abs() < 32.0) return;

      final stepPositive = _wheelAccumulator > 0;
      _wheelAccumulator = 0.0;
      _wheelGestureConsumed = true;
      _lastWheelStep = now;

      final duration = AdwCurves.resolve(context, AdwCurves.normalDuration);
      if (stepPositive) {
        _controller.nextPage(duration: duration);
      } else {
        _controller.previousPage(duration: duration);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = widget._effectiveItemCount;
    _dragSession.allowLongSwipes = widget.allowLongSwipes;
    final parentScrollBehavior = ScrollConfiguration.of(context);

    Widget pageView = Listener(
      onPointerDown: (_) {
        _dragSession.pointerDownCount++;
        _dragSession.startPage = _controller.currentPage;
        _dragSession.isTrackpad = false;
      },
      onPointerUp: (_) {
        _dragSession.pointerDownCount =
            math.max(0, _dragSession.pointerDownCount - 1);
        if (!_dragSession.isDragging && _dragSession.pointerDownCount == 0) {
          _dragSession.startPage = null;
        }
      },
      onPointerCancel: (_) {
        _dragSession.pointerDownCount =
            math.max(0, _dragSession.pointerDownCount - 1);
        if (!_dragSession.isDragging && _dragSession.pointerDownCount == 0) {
          _dragSession.startPage = null;
        }
      },
      onPointerPanZoomStart: (_) {
        _dragSession.startPage = _controller.currentPage;
        _dragSession.isTrackpad = true;
      },
      onPointerPanZoomEnd: (_) {
        if (!_dragSession.isDragging) {
          _dragSession.startPage = null;
          _dragSession.isTrackpad = false;
        }
      },
      onPointerSignal: _handlePointerSignal,
      child: NotificationListener<OverscrollIndicatorNotification>(
        onNotification: (notification) {
          notification.disallowIndicator();
          return true;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.depth != 0) return false;
            if (notification is ScrollStartNotification) {
              if (notification.dragDetails != null) {
                _dragSession.isDragging = true;
                _dragSession.isTrackpad = notification.dragDetails!.kind ==
                    PointerDeviceKind.trackpad;
                _dragSession.startPage ??= _controller.currentPage;
              }
            } else if (notification is ScrollEndNotification) {
              _dragSession.isDragging = false;
              if (_dragSession.pointerDownCount == 0) {
                _dragSession.startPage = null;
              }
              _dragSession.isTrackpad = false;
            }
            return false;
          },
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              scrollbars: false,
              overscroll: false,
              dragDevices: !widget.allowDirectDrag
                  ? const <PointerDeviceKind>{}
                  : (widget.scrollDirection == Axis.horizontal
                      ? const <PointerDeviceKind>{
                          PointerDeviceKind.mouse,
                          PointerDeviceKind.trackpad,
                        }
                      : const <PointerDeviceKind>{
                          PointerDeviceKind.touch,
                          PointerDeviceKind.mouse,
                          PointerDeviceKind.stylus,
                          PointerDeviceKind.trackpad,
                        }),
            ),
            child: RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              gestures: (widget.interactive &&
                      widget.allowDirectDrag &&
                      widget.scrollDirection == Axis.horizontal)
                  ? <Type, GestureRecognizerFactory>{
                      _CarouselHorizontalDragGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                              _CarouselHorizontalDragGestureRecognizer>(
                        () => _CarouselHorizontalDragGestureRecognizer(
                          supportedDevices: const <PointerDeviceKind>{
                            PointerDeviceKind.touch,
                            PointerDeviceKind.stylus,
                          },
                        ),
                        (_CarouselHorizontalDragGestureRecognizer instance) {
                          instance
                            ..shouldRejectDirection = (dx) {
                              final isRtl = Directionality.of(context) ==
                                  TextDirection.rtl;
                              final atStartEdge = _controller.page <= 0.01;
                              if (!atStartEdge) return false;
                              return isRtl ? dx < 0 : dx > 0;
                            }
                            ..onStart = (details) {
                              _activeDirectDrag = _controller.startDrag(
                                details,
                                () => _activeDirectDrag = null,
                                isTrackpad:
                                    details.kind == PointerDeviceKind.trackpad,
                              );
                            }
                            ..onUpdate = (details) {
                              _activeDirectDrag?.update(details);
                            }
                            ..onEnd = (details) {
                              final drag = _activeDirectDrag;
                              _activeDirectDrag = null;
                              drag?.end(details);
                            }
                            ..onCancel = () {
                              final drag = _activeDirectDrag;
                              _activeDirectDrag = null;
                              drag?.cancel();
                            };
                        },
                      ),
                    }
                  : const <Type, GestureRecognizerFactory>{},
              child: PageView.builder(
                scrollDirection: widget.scrollDirection,
                controller: _controller.pageController,
                pageSnapping: false,
                physics: widget.interactive
                    ? _AdwCarouselScrollPhysics(
                        allowLongSwipes: widget.allowLongSwipes,
                        dragSession: _dragSession,
                      )
                    : const NeverScrollableScrollPhysics(),
                onPageChanged: widget.onPageChanged,
                itemCount: count,
                itemBuilder: (context, index) {
                  final child = widget.itemBuilder != null
                      ? widget.itemBuilder!(context, index)
                      : widget.children![index];
                  // Restore parent ScrollBehavior so AdwCarousel's custom
                  // dragDevices (which excludes touch on horizontal carousels
                  // to avoid fighting _CarouselHorizontalDragGestureRecognizer)
                  // never disables touch scrolling inside nested scrollables
                  // such as AdwStatusPage or preference pages.
                  Widget page = ScrollConfiguration(
                    behavior: parentScrollBehavior,
                    child: _CarouselNestedScrollBridge(
                      controller: _controller,
                      axis: widget.scrollDirection,
                      interactive: widget.interactive,
                      allowLongSwipes: widget.allowLongSwipes,
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerSignal: _handlePointerSignal,
                        child: Center(child: child),
                      ),
                    ),
                  );
                  if (widget.spacing == 0.0) {
                    return page;
                  }
                  return Padding(
                    padding: widget.scrollDirection == Axis.horizontal
                        ? EdgeInsets.symmetric(horizontal: widget.spacing / 2)
                        : EdgeInsets.symmetric(vertical: widget.spacing / 2),
                    child: page,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    final bool isTouchPlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final bool isVertical = widget.scrollDirection == Axis.vertical;
    final duration = AdwCurves.resolve(context, AdwCurves.shortDuration);

    // Always keep MouseRegion + Stack mounted around pageView so toggling
    // showNavigationButtons never unmounts PageView (which would reset the
    // page to 0) and so _isHovered is already tracked on desktop.
    final Widget carouselContent = MouseRegion(
      onEnter: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          pageView,
          if (widget.showNavigationButtons && count > 1) ...[
            // Previous button overlay
            Positioned(
              left: isVertical ? null : 12,
              top: isVertical ? 12 : null,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final canGoBack = _controller.currentPage > 0;
                  final isVisible =
                      (isTouchPlatform || _isHovered || _isFocused) &&
                          canGoBack;

                  return AnimatedOpacity(
                    opacity: isVisible ? 1.0 : 0.0,
                    duration: duration,
                    curve: AdwCurves.standard,
                    child: IgnorePointer(
                      ignoring: !isVisible,
                      child: _CarouselNavButton(
                        direction: _NavDirection.previous,
                        axis: widget.scrollDirection,
                        onPressed: () => _controller.previousPage(
                          duration: AdwCurves.resolve(
                              context, AdwCurves.normalDuration),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            // Next button overlay
            Positioned(
              right: isVertical ? null : 12,
              bottom: isVertical ? 12 : null,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final canGoForward = _controller.currentPage < count - 1;
                  final isVisible =
                      (isTouchPlatform || _isHovered || _isFocused) &&
                          canGoForward;

                  return AnimatedOpacity(
                    opacity: isVisible ? 1.0 : 0.0,
                    duration: duration,
                    curve: AdwCurves.standard,
                    child: IgnorePointer(
                      ignoring: !isVisible,
                      child: _CarouselNavButton(
                        direction: _NavDirection.next,
                        axis: widget.scrollDirection,
                        onPressed: () => _controller.nextPage(
                          duration: AdwCurves.resolve(
                              context, AdwCurves.normalDuration),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );

    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final canNavigate = widget.interactive && count > 1;

    void stepNext() {
      if (!canNavigate) return;
      _controller.nextPage(
        duration: AdwCurves.resolve(context, AdwCurves.normalDuration),
      );
    }

    void stepPrevious() {
      if (!canNavigate) return;
      _controller.previousPage(
        duration: AdwCurves.resolve(context, AdwCurves.normalDuration),
      );
    }

    final shortcuts = widget.scrollDirection == Axis.horizontal
        ? <ShortcutActivator, Intent>{
            const SingleActivator(LogicalKeyboardKey.arrowRight):
                _CarouselStepIntent(isRtl ? -1 : 1),
            const SingleActivator(LogicalKeyboardKey.arrowLeft):
                _CarouselStepIntent(isRtl ? 1 : -1),
          }
        : const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.arrowDown):
                _CarouselStepIntent(1),
            SingleActivator(LogicalKeyboardKey.arrowUp):
                _CarouselStepIntent(-1),
          };

    return _AdwCarouselScope(
      controller: _controller,
      child: Semantics(
        container: true,
        onScrollLeft: canNavigate ? stepNext : null,
        onScrollRight: canNavigate ? stepPrevious : null,
        child: FocusableActionDetector(
          enabled: canNavigate,
          onShowFocusHighlight: (focused) {
            if (_isFocused != focused) setState(() => _isFocused = focused);
          },
          shortcuts:
              canNavigate ? shortcuts : const <ShortcutActivator, Intent>{},
          actions: canNavigate
              ? <Type, Action<Intent>>{
                  _CarouselStepIntent: CallbackAction<_CarouselStepIntent>(
                    onInvoke: (intent) {
                      if (intent.delta > 0) {
                        stepNext();
                      } else {
                        stepPrevious();
                      }
                      return null;
                    },
                  ),
                }
              : const <Type, Action<Intent>>{},
          child: carouselContent,
        ),
      ),
    );
  }
}

class _AdwCarouselScope extends InheritedWidget {
  final AdwCarouselController controller;

  const _AdwCarouselScope({
    required this.controller,
    required super.child,
  });

  @override
  bool updateShouldNotify(covariant _AdwCarouselScope oldWidget) {
    return controller != oldWidget.controller;
  }
}

class _CarouselStepIntent extends Intent {
  final int delta;
  const _CarouselStepIntent(this.delta);
}

enum _NavDirection { previous, next }

class _CarouselNavButton extends StatefulWidget {
  final _NavDirection direction;
  final Axis axis;
  final VoidCallback onPressed;

  const _CarouselNavButton({
    required this.direction,
    required this.axis,
    required this.onPressed,
  });

  @override
  State<_CarouselNavButton> createState() => _CarouselNavButtonState();
}

class _CarouselNavButtonState extends State<_CarouselNavButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final duration = AdwCurves.resolve(context, AdwCurves.shortDuration);

    Color bg = theme.colors.carouselButtonBackground;
    if (_isPressed) {
      bg = theme.colors.carouselButtonActiveBackground;
    } else if (_isHovered) {
      bg = theme.colors.osdBackground;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: duration,
          curve: AdwCurves.standard,
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            boxShadow: theme.colors.carouselButtonShadows,
          ),
          child: Center(
            child: CustomPaint(
              size: const Size(18, 18),
              painter: AdwChevronPainter(
                direction: (() {
                  final isPrev = widget.direction == _NavDirection.previous;
                  if (widget.axis == Axis.vertical) {
                    return isPrev
                        ? AdwGlyphDirection.up
                        : AdwGlyphDirection.down;
                  }
                  final isRtl = Directionality.of(context) == TextDirection.rtl;
                  return (isPrev ^ isRtl)
                      ? AdwGlyphDirection.left
                      : AdwGlyphDirection.right;
                })(),
                strokeWidth: 2.0,
                color: AdwColors.light1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdwCarouselScrollPhysics extends PageScrollPhysics {
  final bool allowLongSwipes;
  final _CarouselDragSession? dragSession;

  const _AdwCarouselScrollPhysics({
    super.parent,
    this.allowLongSwipes = false,
    this.dragSession,
  });

  @override
  _AdwCarouselScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _AdwCarouselScrollPhysics(
      parent: buildParent(ancestor),
      allowLongSwipes: allowLongSwipes,
      dragSession: dragSession,
    );
  }

  @override
  bool shouldUpdate(covariant _AdwCarouselScrollPhysics old) {
    if (allowLongSwipes != old.allowLongSwipes ||
        dragSession != old.dragSession) {
      return true;
    }
    return super.shouldUpdate(old);
  }

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) {
    // Prevent PageView's default pointerScroll handler from cancelling an
    // in-flight animateToPage() when Scrollable ignores children during a
    // programmatic transition.
    if (dragSession?.isAnimatingProgrammatically ?? false) {
      return false;
    }
    return super.shouldAcceptUserOffset(position);
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final effectiveAllowLongSwipes =
        dragSession?.allowLongSwipes ?? allowLongSwipes;
    final startPage = dragSession?.startPage;
    if (!effectiveAllowLongSwipes && startPage != null) {
      final viewport = position.viewportDimension;
      if (viewport > 0) {
        final minAllowed = math.max(
          position.minScrollExtent,
          (startPage - 1) * viewport,
        );
        final maxAllowed = math.min(
          position.maxScrollExtent,
          (startPage + 1) * viewport,
        );
        if (value < position.pixels && position.pixels <= minAllowed) {
          return value - position.pixels;
        }
        if (maxAllowed <= position.pixels && position.pixels < value) {
          return value - position.pixels;
        }
        if (value < minAllowed && minAllowed < position.pixels) {
          return value - minAllowed;
        }
        if (position.pixels < maxAllowed && maxAllowed < value) {
          return value - maxAllowed;
        }
        return 0.0;
      }
    }
    return super.applyBoundaryConditions(position, value);
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (dragSession?.isTrackpad ?? false) {
      final viewport = math.max(1.0, position.viewportDimension);
      // Keep physical touchpad travel per page consistent on narrow mobile viewports.
      final double scale = 0.31 * (viewport / math.max(viewport, 680.0));
      return super.applyPhysicsToUserOffset(position, offset * scale);
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final isTrackpad = dragSession?.isTrackpad ?? false;
    final effectiveVelocity = isTrackpad ? velocity * 0.31 : velocity;
    final effectiveAllowLongSwipes =
        dragSession?.allowLongSwipes ?? allowLongSwipes;

    if ((effectiveVelocity <= 0.0 &&
            position.pixels <= position.minScrollExtent) ||
        (effectiveVelocity >= 0.0 &&
            position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, effectiveVelocity);
    }

    final tolerance = toleranceFor(position);
    final viewport = math.max(1.0, position.viewportDimension);
    final currentPageDouble = position.pixels / viewport;

    int targetPage;
    if (!effectiveAllowLongSwipes) {
      double page = currentPageDouble;
      if (effectiveVelocity < -tolerance.velocity) {
        page -= 0.5;
      } else if (effectiveVelocity > tolerance.velocity) {
        page += 0.5;
      }
      targetPage = page.round();
      final anchorPage = dragSession?.startPage ?? currentPageDouble.round();
      targetPage = targetPage.clamp(anchorPage - 1, anchorPage + 1);
    } else {
      if (effectiveVelocity.abs() <= tolerance.velocity) {
        targetPage = currentPageDouble.round();
      } else {
        final projectionTime = isTrackpad ? 0.16 : 0.25;
        final projectedPage =
            (position.pixels + effectiveVelocity * projectionTime) / viewport;
        if (effectiveVelocity > tolerance.velocity) {
          targetPage = math.max(
            projectedPage.round(),
            (currentPageDouble + 0.5).round(),
          );
        } else {
          targetPage = math.min(
            projectedPage.round(),
            (currentPageDouble - 0.5).round(),
          );
        }
      }
    }

    final targetPixels = (targetPage * viewport)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();

    if ((targetPixels - position.pixels).abs() < tolerance.distance &&
        effectiveVelocity.abs() < tolerance.velocity) {
      return null;
    }

    if (targetPixels != position.pixels ||
        effectiveVelocity.abs() >= tolerance.velocity) {
      return ScrollSpringSimulation(
        spring,
        position.pixels,
        targetPixels,
        effectiveVelocity,
        tolerance: tolerance,
      );
    }
    return null;
  }
}

class _CarouselHorizontalDragGestureRecognizer
    extends HorizontalDragGestureRecognizer {
  bool Function(double dx)? shouldRejectDirection;

  Offset? _initialPosition;
  bool _accepted = false;

  _CarouselHorizontalDragGestureRecognizer({super.supportedDevices});

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _accepted = false;
    _initialPosition = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    _accepted = false;
    _initialPosition = Offset.zero;
    super.addAllowedPointerPanZoom(event);
  }

  @override
  void acceptGesture(int pointer) {
    _accepted = true;
    super.acceptGesture(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (!_accepted) {
      double? dx;
      double? dy;
      if (event is PointerMoveEvent && _initialPosition != null) {
        final delta = event.position - _initialPosition!;
        dx = delta.dx;
        dy = delta.dy;
      } else if (event is PointerPanZoomUpdateEvent) {
        dx = event.pan.dx;
        dy = event.pan.dy;
      }
      if (dx != null &&
          dy != null &&
          dx.abs() >= 4.0 &&
          dx.abs() > dy.abs() &&
          (shouldRejectDirection?.call(dx) ?? false)) {
        resolve(GestureDisposition.rejected);
        stopTrackingPointer(event.pointer);
        return;
      }
    }
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _accepted = false;
    _initialPosition = null;
    super.didStopTrackingLastPointer(pointer);
  }
}

/// Bridges same-axis nested [Scrollable] edge overscrolls (for example,
/// scrolling [AdwStatusPage] vertically inside a vertical [AdwCarousel]) to
/// [AdwCarouselController.startDrag], matching [AdwZoomView]'s edge handoff
/// behavior.
class _CarouselNestedScrollBridge extends StatefulWidget {
  final AdwCarouselController controller;
  final Axis axis;
  final bool interactive;
  final bool allowLongSwipes;
  final Widget child;

  const _CarouselNestedScrollBridge({
    required this.controller,
    required this.axis,
    required this.interactive,
    required this.allowLongSwipes,
    required this.child,
  });

  @override
  State<_CarouselNestedScrollBridge> createState() =>
      _CarouselNestedScrollBridgeState();
}

class _CarouselNestedScrollBridgeState
    extends State<_CarouselNestedScrollBridge> {
  Drag? _activeDrag;
  bool _startedAtStart = false;
  bool _startedAtEnd = false;
  bool _isTrackpad = false;

  void _reset() {
    _startedAtStart = false;
    _startedAtEnd = false;
    _isTrackpad = false;
  }

  @override
  void dispose() {
    _activeDrag?.cancel();
    _activeDrag = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (!widget.interactive ||
            widget.controller.itemCount <= 1 ||
            notification.metrics.axis != widget.axis) {
          return false;
        }
        if (notification is ScrollStartNotification) {
          if (notification.dragDetails != null) {
            final m = notification.metrics;
            _startedAtStart = m.pixels <= m.minScrollExtent + 0.5;
            _startedAtEnd = m.pixels >= m.maxScrollExtent - 0.5;
            _isTrackpad =
                notification.dragDetails!.kind == PointerDeviceKind.trackpad;
          }
          return false;
        }
        if (notification is OverscrollNotification) {
          final details = notification.dragDetails;
          if (details == null || notification.overscroll == 0.0) {
            return false;
          }
          if (_activeDrag == null) {
            final pushingStart = notification.overscroll < -0.5 &&
                (widget.allowLongSwipes || _startedAtStart);
            final pushingEnd = notification.overscroll > 0.5 &&
                (widget.allowLongSwipes || _startedAtEnd);
            if (!pushingStart && !pushingEnd) {
              return false;
            }
            _activeDrag = widget.controller.startDrag(
              DragStartDetails(
                globalPosition: details.globalPosition,
                kind: details.kind,
              ),
              () => _activeDrag = null,
              isTrackpad: _isTrackpad,
            );
          }
          if (_activeDrag != null) {
            final primaryDelta = -notification.overscroll;
            _activeDrag!.update(
              DragUpdateDetails(
                delta: widget.axis == Axis.horizontal
                    ? Offset(primaryDelta, 0.0)
                    : Offset(0.0, primaryDelta),
                primaryDelta: primaryDelta,
                globalPosition: details.globalPosition,
              ),
            );
          }
          return false;
        }
        if (notification is ScrollEndNotification) {
          final drag = _activeDrag;
          _activeDrag = null;
          if (drag != null) {
            final vel = notification.dragDetails?.velocity ?? Velocity.zero;
            final primaryVel = notification.dragDetails?.primaryVelocity ??
                (widget.axis == Axis.horizontal
                    ? vel.pixelsPerSecond.dx
                    : vel.pixelsPerSecond.dy);
            drag.end(
              DragEndDetails(
                velocity: vel,
                primaryVelocity: primaryVel,
              ),
            );
          }
          _reset();
          return false;
        }
        return false;
      },
      child: widget.child,
    );
  }
}
