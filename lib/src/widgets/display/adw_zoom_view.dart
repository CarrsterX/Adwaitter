import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderOffstage;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../theme/adw_curves.dart';
import '../navigation/adw_carousel.dart';

/// Controller for [AdwZoomView] managing zoom level, pan offset, and rotation.
///
/// {@category Display}
class AdwZoomController extends ChangeNotifier {
  double _minZoom;
  double _maxZoom;
  double _zoomStepFactor;
  double _zoom = 1.0;
  Offset _offset = Offset.zero;
  int _quarterTurns = 0;

  AdwZoomController({
    double minZoom = 0.1,
    double maxZoom = 8.0,
    double zoomStepFactor = 1.25,
    double initialZoom = 1.0,
    Offset initialOffset = Offset.zero,
    int initialQuarterTurns = 0,
  })  : _minZoom = minZoom,
        _maxZoom = maxZoom,
        _zoomStepFactor = zoomStepFactor,
        _zoom = initialZoom.clamp(minZoom, maxZoom),
        _offset = initialOffset,
        _quarterTurns = initialQuarterTurns;

  double get minZoom => _minZoom;
  double get maxZoom => _maxZoom;
  double get zoomStepFactor => _zoomStepFactor;

  double get zoom => _zoom;
  int get zoomPercent => (_zoom * 100).round();
  bool get isFitToWindow => (_zoom - 1.0).abs() < 0.005;
  Offset get offset => _offset;
  int get quarterTurns => _quarterTurns;
  int get rotationDegrees => (((_quarterTurns % 4) + 4) % 4) * 90;

  void updateLimits({
    double? minZoom,
    double? maxZoom,
    double? zoomStepFactor,
    bool notify = true,
  }) {
    _minZoom = minZoom ?? _minZoom;
    _maxZoom = maxZoom ?? _maxZoom;
    _zoomStepFactor = zoomStepFactor ?? _zoomStepFactor;
    final clamped = _zoom.clamp(_minZoom, _maxZoom);
    if (clamped != _zoom) {
      _zoom = clamped;
      if (notify) {
        notifyListeners();
      }
    }
  }

  void setZoom(double value) {
    final clamped = value.clamp(_minZoom, _maxZoom);
    if ((clamped - _zoom).abs() < 0.0005) return;
    _zoom = clamped;
    notifyListeners();
  }

  void zoomIn() => setZoom(_zoom * _zoomStepFactor);
  void zoomOut() => setZoom(_zoom / _zoomStepFactor);
  void resetZoom() => setZoom(1.0);

  void setOffset(Offset value, {bool notify = true}) {
    if (_offset == value) return;
    _offset = value;
    if (notify) {
      notifyListeners();
    }
  }

  void setQuarterTurns(int turns) {
    if (_quarterTurns == turns) return;
    _quarterTurns = turns;
    notifyListeners();
  }

  void rotateClockwise() => setQuarterTurns(_quarterTurns + 1);
  void rotateCounterClockwise() => setQuarterTurns(_quarterTurns - 1);
}

/// Reusable interactive zoom, pan, and rotation viewport (`AdwZoomView`).
///
/// Supports touch pinch-to-zoom, touchpad pinch/scroll, mouse-wheel zoom,
/// double-tap zoom, dynamic `BoxFit.scaleDown` pan bounds, and automatic
/// horizontal edge-overflow handoff to an ancestor or provided
/// [AdwCarouselController].
///
/// **Use cases:** Photo galleries, PDF/document page canvases, vector/diagram
/// inspectors, map canvases, or as the viewport inside `AdwImageViewer` and
/// `AdwDocumentView`.
///
/// ```dart
/// AdwZoomView(
///   minZoom: 0.5,
///   maxZoom: 8.0,
///   child: Image.asset('assets/photo.png'),
/// )
/// ```
///
/// {@category Display}
class AdwZoomView extends StatefulWidget {
  final Widget child;
  final AdwZoomController? controller;
  final Size? contentSize;
  final double minZoom;
  final double maxZoom;
  final double zoomStepFactor;
  final double doubleTapZoom;
  final bool enableDoubleTapZoom;
  final bool enableWheelZoom;
  final bool enablePinchZoom;
  final bool enablePan;
  final bool clipBehavior;
  final Color? backgroundColor;
  final AdwCarouselController? carouselController;
  final VoidCallback? onTap;
  final ValueChanged<double>? onZoomChanged;
  final ValueChanged<Offset>? onOffsetChanged;

  const AdwZoomView({
    super.key,
    required this.child,
    this.controller,
    this.contentSize,
    this.minZoom = 0.1,
    this.maxZoom = 8.0,
    this.zoomStepFactor = 1.25,
    this.doubleTapZoom = 2.0,
    this.enableDoubleTapZoom = true,
    this.enableWheelZoom = true,
    this.enablePinchZoom = true,
    this.enablePan = true,
    this.clipBehavior = true,
    this.backgroundColor,
    this.carouselController,
    this.onTap,
    this.onZoomChanged,
    this.onOffsetChanged,
  });

  /// Returns `true` when an active [AdwZoomView] under [globalPosition] should
  /// keep ownership of horizontal trackpad/touch swipes (e.g. while pinching,
  /// panning away from the left edge, or nested inside a non-first carousel
  /// item) so outer navigation swipe-back does not hijack the gesture.
  static bool shouldBlockParentSwipeBack(Offset globalPosition) {
    for (final state in _AdwZoomViewState._activeZoomViews) {
      if (state._shouldBlockSwipeBackAt(globalPosition)) {
        return true;
      }
    }
    return false;
  }

  @override
  State<AdwZoomView> createState() => _AdwZoomViewState();
}

class _AdwZoomViewState extends State<AdwZoomView> {
  static final Set<_AdwZoomViewState> _activeZoomViews = <_AdwZoomViewState>{};

  late AdwZoomController _controller;
  bool _isLocalController = false;
  Size _viewportSize = Size.zero;

  double _gestureStartScale = 1.0;
  Offset _lastFocalPoint = Offset.zero;
  Offset? _lastDoubleTapLocalPosition;
  bool _gestureIsPinching = false;
  bool _gestureStartedAtLeftEdge = true;
  bool _gestureStartedAtRightEdge = true;
  bool _gestureLockedToImagePan = false;
  Drag? _activeCarouselDrag;

  double _trackpadStartScale = 1.0;
  VelocityTracker? _trackpadVelocityTracker;
  bool _isTrackpadPanZoom = false;
  bool _trackpadIsPinching = false;
  DateTime? _lastHorizontalScrollEventTime;
  bool _scrollStartedAtLeftEdge = true;
  bool _scrollStartedAtRightEdge = true;
  bool _scrollLockedToImagePan = false;
  Drag? _webScrollCarouselDrag;
  Timer? _webScrollIdleTimer;
  double _webScrollTotalDx = 0.0;
  VelocityTracker? _webScrollVelocityTracker;

  @override
  void initState() {
    super.initState();
    _activeZoomViews.add(this);
    _initController();
  }

  void _initController() {
    if (widget.controller != null) {
      _controller = widget.controller!;
      _isLocalController = false;
    } else {
      _controller = AdwZoomController(
        minZoom: widget.minZoom,
        maxZoom: widget.maxZoom,
        zoomStepFactor: widget.zoomStepFactor,
      );
      _isLocalController = true;
    }
    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant AdwZoomView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _controller.removeListener(_onControllerChanged);
      if (_isLocalController) {
        _controller.dispose();
      }
      _initController();
    } else if (_isLocalController &&
        (widget.minZoom != oldWidget.minZoom ||
            widget.maxZoom != oldWidget.maxZoom ||
            widget.zoomStepFactor != oldWidget.zoomStepFactor)) {
      _controller.updateLimits(
        minZoom: widget.minZoom,
        maxZoom: widget.maxZoom,
        zoomStepFactor: widget.zoomStepFactor,
        notify: false,
      );
    }
  }

  @override
  void dispose() {
    _activeZoomViews.remove(this);
    _webScrollIdleTimer?.cancel();
    _webScrollCarouselDrag?.cancel();
    _webScrollCarouselDrag = null;
    _activeCarouselDrag?.cancel();
    _controller.removeListener(_onControllerChanged);
    if (_isLocalController) {
      _controller.dispose();
    }
    super.dispose();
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
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) {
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
    if (_trackpadIsPinching ||
        _webScrollCarouselDrag != null ||
        _activeCarouselDrag != null) {
      return true;
    }
    final activeScrollPanLock = _scrollLockedToImagePan &&
        _lastHorizontalScrollEventTime != null &&
        DateTime.now().difference(_lastHorizontalScrollEventTime!) <=
            const Duration(milliseconds: 160);
    if (activeScrollPanLock) {
      return true;
    }
    final (maxPanX, _) = _computePanBounds(_controller.zoom);
    if (maxPanX > 0.5 && _controller.offset.dx < maxPanX - 1.0) {
      return true;
    }
    final carousel = _resolveCarouselController();
    if (carousel != null && carousel.itemCount > 1 && carousel.page > 0.01) {
      return true;
    }
    return false;
  }

  AdwCarouselController? _resolveCarouselController() {
    return widget.carouselController ?? AdwCarousel.controllerOf(context);
  }

  (double maxPanX, double maxPanY) _computePanBounds(double scale) {
    if (_viewportSize.isEmpty) return (0.0, 0.0);

    final sourceSize = widget.contentSize;
    if (sourceSize != null && !sourceSize.isEmpty) {
      final baseSize = applyBoxFit(
        BoxFit.scaleDown,
        sourceSize,
        _viewportSize,
      ).destination;
      final isRotated90 = _controller.quarterTurns.abs() % 2 != 0;
      final visualBaseSize =
          isRotated90 ? Size(baseSize.height, baseSize.width) : baseSize;

      final maxPanX = math.max(
        0.0,
        (visualBaseSize.width * scale - _viewportSize.width) / 2.0,
      );
      final maxPanY = math.max(
        0.0,
        (visualBaseSize.height * scale - _viewportSize.height) / 2.0,
      );
      return (maxPanX, maxPanY);
    }

    if (scale <= 1.0) return (0.0, 0.0);
    final maxPanX = math.max(
      0.0,
      (_viewportSize.width * scale - _viewportSize.width) / 2.0,
    );
    final maxPanY = math.max(
      0.0,
      (_viewportSize.height * scale - _viewportSize.height) / 2.0,
    );
    return (maxPanX, maxPanY);
  }

  Offset _clampOffset(Offset offset, double scale) {
    final (maxPanX, maxPanY) = _computePanBounds(scale);
    return Offset(
      offset.dx.clamp(-maxPanX, maxPanX),
      offset.dy.clamp(-maxPanY, maxPanY),
    );
  }

  void _applyZoom(
    double nextScale, {
    Offset? focalPoint,
    Offset panDelta = Offset.zero,
  }) {
    if (!nextScale.isFinite) return;
    final oldScale = _controller.zoom;
    final oldOffset = _controller.offset;
    final clampedScale =
        nextScale.clamp(_controller.minZoom, _controller.maxZoom).toDouble();

    Offset nextOffset = oldOffset;
    if (widget.enablePan &&
        !_viewportSize.isEmpty &&
        _viewportSize.width.isFinite &&
        _viewportSize.height.isFinite &&
        oldScale > 0) {
      final viewportCenter = Offset(
        _viewportSize.width / 2.0,
        _viewportSize.height / 2.0,
      );
      if (focalPoint != null &&
          focalPoint.dx.isFinite &&
          focalPoint.dy.isFinite) {
        final newLocalDelta = focalPoint - viewportCenter;
        final oldLocalDelta = newLocalDelta - panDelta;
        nextOffset = newLocalDelta -
            (oldLocalDelta - oldOffset) * (clampedScale / oldScale);
      } else {
        nextOffset = oldOffset * (clampedScale / oldScale) + panDelta;
      }
    }

    final clampedOffset = _clampOffset(nextOffset, clampedScale);
    final zoomChanged = (clampedScale - oldScale).abs() >= 0.0005;
    final offsetChanged = clampedOffset != oldOffset;
    if (!zoomChanged && !offsetChanged) return;

    if (zoomChanged) {
      _controller.setOffset(clampedOffset, notify: false);
      _controller.setZoom(clampedScale);
      widget.onZoomChanged?.call(clampedScale);
      if (offsetChanged) {
        widget.onOffsetChanged?.call(clampedOffset);
      }
    } else if (offsetChanged) {
      _controller.setOffset(clampedOffset);
      widget.onOffsetChanged?.call(clampedOffset);
    }
  }

  void _captureGestureEdgeState() {
    final (maxPanX, _) = _computePanBounds(_controller.zoom);
    _gestureStartedAtLeftEdge =
        maxPanX <= 0.5 || _controller.offset.dx >= maxPanX - 1.0;
    _gestureStartedAtRightEdge =
        maxPanX <= 0.5 || _controller.offset.dx <= -maxPanX + 1.0;
    _gestureLockedToImagePan = false;
  }

  void _applyPanDelta(
    Offset delta,
    Offset globalPosition, {
    bool isTrackpad = false,
  }) {
    final carousel = _resolveCarouselController();

    if (_activeCarouselDrag != null) {
      _activeCarouselDrag!.update(
        DragUpdateDetails(
          delta: Offset(delta.dx, 0),
          primaryDelta: delta.dx,
          globalPosition: globalPosition,
        ),
      );
      return;
    }

    final (maxPanX, maxPanY) = _computePanBounds(_controller.zoom);

    if (!_gestureLockedToImagePan && maxPanX > 0.5 && delta.dx.abs() > 0.5) {
      final pushingRightToPrev = delta.dx > 0 && _gestureStartedAtLeftEdge;
      final pushingLeftToNext = delta.dx < 0 && _gestureStartedAtRightEdge;
      if (!pushingRightToPrev && !pushingLeftToNext) {
        _gestureLockedToImagePan = true;
      }
    }

    final currentOffset = _controller.offset;
    final nextX = widget.enablePan ? currentOffset.dx + delta.dx : 0.0;
    final clampedX = widget.enablePan ? nextX.clamp(-maxPanX, maxPanX) : 0.0;
    final overflowX = widget.enablePan ? (nextX - clampedX) : delta.dx;
    final nextY = widget.enablePan
        ? (currentOffset.dy + delta.dy).clamp(-maxPanY, maxPanY)
        : 0.0;

    final nextOffset = Offset(clampedX, nextY);
    if (nextOffset != currentOffset) {
      _controller.setOffset(nextOffset);
      widget.onOffsetChanged?.call(nextOffset);
    }

    if (_gestureLockedToImagePan) return;

    final pushingAllowedEdge = (overflowX > 0.5 && _gestureStartedAtLeftEdge) ||
        (overflowX < -0.5 && _gestureStartedAtRightEdge);
    final canHandoff = pushingAllowedEdge &&
        (maxPanY <= 0.5 || overflowX.abs() >= delta.dy.abs());
    if (canHandoff && carousel != null && carousel.itemCount > 1) {
      _activeCarouselDrag = carousel.startDrag(
        DragStartDetails(
          globalPosition: globalPosition,
          kind: isTrackpad ? PointerDeviceKind.trackpad : null,
        ),
        () => _activeCarouselDrag = null,
        isTrackpad: isTrackpad,
      );
      _activeCarouselDrag?.update(
        DragUpdateDetails(
          delta: Offset(overflowX, 0),
          primaryDelta: overflowX,
          globalPosition: globalPosition,
        ),
      );
    }
  }

  void _finishWebScrollCarouselDrag() {
    _webScrollIdleTimer?.cancel();
    _webScrollIdleTimer = null;
    final drag = _webScrollCarouselDrag;
    final tracker = _webScrollVelocityTracker;
    _webScrollCarouselDrag = null;
    _webScrollVelocityTracker = null;
    _webScrollTotalDx = 0.0;
    if (drag == null) return;
    final vx = tracker?.getVelocity().pixelsPerSecond.dx ?? 0.0;
    drag.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: Offset(vx, 0.0)),
        primaryVelocity: vx,
      ),
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScaleEvent) {
      if (!widget.enablePinchZoom) return;
      GestureBinding.instance.pointerSignalResolver.register(event, (
        resolvedEvent,
      ) {
        if (!mounted) return;
        final scaleEvent = resolvedEvent as PointerScaleEvent;
        _applyZoom(
          _controller.zoom * scaleEvent.scale,
          focalPoint: scaleEvent.localPosition,
        );
      });
      return;
    }

    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (
      resolvedEvent,
    ) {
      if (!mounted) return;
      final scrollEvent = resolvedEvent as PointerScrollEvent;
      final dx = scrollEvent.scrollDelta.dx;
      final dy = scrollEvent.scrollDelta.dy;
      final carousel = _resolveCarouselController();

      // If a Web touchpad carousel drag is already active, keep driving it 1:1
      // regardless of small vertical jitter until the gesture idles out.
      if (kIsWeb && _webScrollCarouselDrag != null) {
        final dragDx = -dx;
        if (dragDx != 0.0) {
          _webScrollTotalDx += dragDx;
          _webScrollVelocityTracker?.addPosition(
            scrollEvent.timeStamp,
            Offset(_webScrollTotalDx, 0.0),
          );
          _webScrollCarouselDrag!.update(
            DragUpdateDetails(
              delta: Offset(dragDx, 0.0),
              primaryDelta: dragDx,
              globalPosition: scrollEvent.position,
            ),
          );
        }
        _webScrollIdleTimer?.cancel();
        _webScrollIdleTimer = Timer(
          const Duration(milliseconds: 140),
          _finishWebScrollCarouselDrag,
        );
        return;
      }

      // Mouse wheel or Ctrl+scroll -> zoom (Tier 1).
      // On Web, two-finger horizontal trackpad swipes arrive as
      // PointerDeviceKind.mouse with small vertical jitter (dy != 0), so only
      // treat pure vertical scrolls (or Ctrl+scroll) as zoom.
      final isCtrlZoom = HardwareKeyboard.instance.isControlPressed && dy != 0;
      final isPureVerticalMouseWheel =
          scrollEvent.kind == PointerDeviceKind.mouse &&
              dy != 0 &&
              dx.abs() < dy.abs() * 0.25;
      if (isCtrlZoom || isPureVerticalMouseWheel) {
        if (widget.enableWheelZoom) {
          if (dy < 0) {
            _applyZoom(
              _controller.zoom * _controller.zoomStepFactor,
              focalPoint: scrollEvent.localPosition,
            );
          } else {
            _applyZoom(
              _controller.zoom / _controller.zoomStepFactor,
              focalPoint: scrollEvent.localPosition,
            );
          }
        }
        return;
      }

      // Touchpad 2-finger scroll -> Tier 2: 2D pan within zoomed bounds,
      // Tier 3: horizontal edge overflow -> page switch (never accidental zoom).
      final (maxPanX, maxPanY) = _computePanBounds(_controller.zoom);
      final currentOffset = _controller.offset;
      final panDx = -dx;
      final panDy = -dy;

      final now = DateTime.now();
      if (_lastHorizontalScrollEventTime == null ||
          now.difference(_lastHorizontalScrollEventTime!) >
              const Duration(milliseconds: 150)) {
        _scrollStartedAtLeftEdge =
            maxPanX <= 0.5 || currentOffset.dx >= maxPanX - 1.0;
        _scrollStartedAtRightEdge =
            maxPanX <= 0.5 || currentOffset.dx <= -maxPanX + 1.0;
        _scrollLockedToImagePan = false;
      }
      _lastHorizontalScrollEventTime = now;

      if (!_scrollLockedToImagePan && maxPanX > 0.5 && panDx.abs() > 0.5) {
        final pushingRightToPrev = panDx > 0 && _scrollStartedAtLeftEdge;
        final pushingLeftToNext = panDx < 0 && _scrollStartedAtRightEdge;
        if (!pushingRightToPrev && !pushingLeftToNext) {
          _scrollLockedToImagePan = true;
        }
      }

      final nextX = widget.enablePan ? currentOffset.dx + panDx : 0.0;
      final clampedX = widget.enablePan ? nextX.clamp(-maxPanX, maxPanX) : 0.0;
      final overflowX = widget.enablePan ? (nextX - clampedX) : panDx;

      final nextY = widget.enablePan
          ? (currentOffset.dy + panDy).clamp(-maxPanY, maxPanY)
          : 0.0;

      final nextOffset = Offset(clampedX, nextY);
      if (nextOffset != currentOffset) {
        if ((clampedX - currentOffset.dx).abs() > 0.01 &&
            overflowX.abs() <= 0.5) {
          carousel?.resetExternalScrollAccumulator();
        }
        _controller.setOffset(nextOffset);
        widget.onOffsetChanged?.call(nextOffset);
      }

      final pushingAllowedEdge =
          (overflowX > 0.5 && _scrollStartedAtLeftEdge) ||
              (overflowX < -0.5 && _scrollStartedAtRightEdge);
      if (!_scrollLockedToImagePan &&
          dx.abs() > dy.abs() &&
          pushingAllowedEdge &&
          carousel != null &&
          carousel.itemCount > 1) {
        if (kIsWeb) {
          final atStartEdge = carousel.page <= 0.01;
          final atEndEdge = carousel.page >= carousel.itemCount - 1 - 0.01;
          if ((overflowX > 0.5 && atStartEdge) ||
              (overflowX < -0.5 && atEndEdge)) {
            return;
          }
          _webScrollTotalDx = overflowX;
          _webScrollVelocityTracker = VelocityTracker.withKind(
            PointerDeviceKind.trackpad,
          )
            ..addPosition(scrollEvent.timeStamp, Offset.zero)
            ..addPosition(scrollEvent.timeStamp, Offset(overflowX, 0.0));
          _webScrollCarouselDrag = carousel.startDrag(
            DragStartDetails(
              globalPosition: scrollEvent.position,
              kind: PointerDeviceKind.trackpad,
            ),
            () => _webScrollCarouselDrag = null,
            isTrackpad: true,
          );
          _webScrollCarouselDrag?.update(
            DragUpdateDetails(
              delta: Offset(overflowX, 0.0),
              primaryDelta: overflowX,
              globalPosition: scrollEvent.position,
            ),
          );
          _webScrollIdleTimer?.cancel();
          _webScrollIdleTimer = Timer(
            const Duration(milliseconds: 140),
            _finishWebScrollCarouselDrag,
          );
        } else {
          carousel.handleExternalScrollOverflow(
            overflowX: overflowX,
            duration: AdwCurves.resolve(context, AdwCurves.normalDuration),
          );
        }
      }
    });
  }

  void _handlePanZoomStart(PointerPanZoomStartEvent event) {
    _isTrackpadPanZoom = true;
    _trackpadIsPinching = false;
    _trackpadStartScale = _controller.zoom;
    _trackpadVelocityTracker = VelocityTracker.withKind(
      PointerDeviceKind.trackpad,
    )..addPosition(event.timeStamp, Offset.zero);
    _captureGestureEdgeState();
    _activeCarouselDrag?.cancel();
    _activeCarouselDrag = null;
  }

  void _handlePanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (widget.enablePinchZoom && (event.scale - 1.0).abs() > 0.001) {
      _trackpadIsPinching = true;
      _activeCarouselDrag?.cancel();
      _activeCarouselDrag = null;
      _applyZoom(
        _trackpadStartScale * event.scale,
        focalPoint: event.localPosition,
      );
      return;
    }

    if (!_trackpadIsPinching && event.panDelta != Offset.zero) {
      _trackpadVelocityTracker?.addPosition(event.timeStamp, event.pan);
      _applyPanDelta(event.panDelta, event.position, isTrackpad: true);
    }
  }

  void _handlePanZoomEnd(PointerPanZoomEndEvent event) {
    _isTrackpadPanZoom = false;
    _trackpadIsPinching = false;
    _gestureLockedToImagePan = false;
    final drag = _activeCarouselDrag;
    final tracker = _trackpadVelocityTracker;
    _trackpadVelocityTracker = null;
    if (drag != null) {
      _activeCarouselDrag = null;
      final vx = tracker?.getVelocity().pixelsPerSecond.dx ?? 0.0;
      drag.end(
        DragEndDetails(
          velocity: Velocity(pixelsPerSecond: Offset(vx, 0.0)),
          primaryVelocity: vx,
        ),
      );
    }
  }

  void _handleScaleStart(ScaleStartDetails details) {
    if (_isTrackpadPanZoom) return;
    _gestureStartScale = _controller.zoom;
    _lastFocalPoint = details.focalPoint;
    _gestureIsPinching = details.pointerCount >= 2;
    _captureGestureEdgeState();
    _activeCarouselDrag?.cancel();
    _activeCarouselDrag = null;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    if (_isTrackpadPanZoom) return;

    if (widget.enablePinchZoom &&
        (details.pointerCount >= 2 || (details.scale - 1.0).abs() > 0.001)) {
      _gestureIsPinching = true;
      _activeCarouselDrag?.cancel();
      _activeCarouselDrag = null;
      final focalDelta = details.focalPoint - _lastFocalPoint;
      _lastFocalPoint = details.focalPoint;
      _applyZoom(
        _gestureStartScale * details.scale,
        focalPoint: details.localFocalPoint,
        panDelta: widget.enablePan ? focalDelta : Offset.zero,
      );
      return;
    }

    if (_gestureIsPinching) {
      _lastFocalPoint = details.focalPoint;
      return;
    }

    final delta = details.focalPoint - _lastFocalPoint;
    _lastFocalPoint = details.focalPoint;
    _applyPanDelta(delta, details.focalPoint);
  }

  void _handleScaleEnd(ScaleEndDetails details) {
    if (_isTrackpadPanZoom) return;
    _gestureIsPinching = false;
    _gestureLockedToImagePan = false;
    final drag = _activeCarouselDrag;
    if (drag != null) {
      _activeCarouselDrag = null;
      final vx = details.velocity.pixelsPerSecond.dx;
      drag.end(
        DragEndDetails(
          velocity: Velocity(pixelsPerSecond: Offset(vx, 0.0)),
          primaryVelocity: vx,
        ),
      );
    }
  }

  bool _shouldYieldRightwardSwipe(double dx) {
    if (dx <= 0) return false;
    final (maxPanX, _) = _computePanBounds(_controller.zoom);
    final atLeftEdge = maxPanX <= 0.5 || _controller.offset.dx >= maxPanX - 1.0;
    if (!atLeftEdge) return false;
    final carousel = _resolveCarouselController();
    if (carousel != null && carousel.itemCount > 1 && carousel.page > 0.01) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _handlePointerSignal,
      onPointerPanZoomStart: _handlePanZoomStart,
      onPointerPanZoomUpdate: _handlePanZoomUpdate,
      onPointerPanZoomEnd: _handlePanZoomEnd,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: <Type, GestureRecognizerFactory>{
          if (widget.onTap != null)
            TapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              () => TapGestureRecognizer(),
              (TapGestureRecognizer instance) {
                instance.onTap = widget.onTap;
              },
            ),
          if (widget.enableDoubleTapZoom)
            DoubleTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                DoubleTapGestureRecognizer>(
              () => DoubleTapGestureRecognizer(),
              (DoubleTapGestureRecognizer instance) {
                instance
                  ..onDoubleTapDown = (details) {
                    _lastDoubleTapLocalPosition = details.localPosition;
                  }
                  ..onDoubleTap = () {
                    if (_controller.isFitToWindow) {
                      _applyZoom(
                        widget.doubleTapZoom,
                        focalPoint: _lastDoubleTapLocalPosition,
                      );
                    } else {
                      _applyZoom(1.0);
                    }
                  };
              },
            ),
          _AdwZoomScaleGestureRecognizer: GestureRecognizerFactoryWithHandlers<
              _AdwZoomScaleGestureRecognizer>(
            () => _AdwZoomScaleGestureRecognizer(),
            (_AdwZoomScaleGestureRecognizer instance) {
              instance
                ..shouldRejectHorizontalDrag = _shouldYieldRightwardSwipe
                ..onStart = _handleScaleStart
                ..onUpdate = _handleScaleUpdate
                ..onEnd = _handleScaleEnd;
            },
          ),
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final safeW =
                constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0;
            final safeH =
                constraints.maxHeight.isFinite ? constraints.maxHeight : 0.0;
            _viewportSize = Size(safeW, safeH);
            final clampedOffset = _clampOffset(
              _controller.offset,
              _controller.zoom,
            );
            if (clampedOffset != _controller.offset) {
              _controller.setOffset(clampedOffset, notify: false);
            }

            Widget content = Center(
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(
                    clampedOffset.dx,
                    clampedOffset.dy,
                    0.0,
                    1.0,
                  )
                  ..scaleByDouble(
                    _controller.zoom,
                    _controller.zoom,
                    1.0,
                    1.0,
                  ),
                child: AnimatedRotation(
                  turns: _controller.quarterTurns / 4.0,
                  duration: AdwCurves.resolve(
                    context,
                    const Duration(milliseconds: 220),
                  ),
                  curve: Curves.easeOutCubic,
                  child: widget.child,
                ),
              ),
            );

            if (widget.clipBehavior) {
              content = ClipRect(child: content);
            }

            if (widget.backgroundColor != null) {
              content = DecoratedBox(
                decoration: BoxDecoration(color: widget.backgroundColor),
                child: content,
              );
            }

            return content;
          },
        ),
      ),
    );
  }
}

class _AdwZoomScaleGestureRecognizer extends ScaleGestureRecognizer {
  bool Function(double dx)? shouldRejectHorizontalDrag;

  final Map<int, Offset> _pointerDownPositions = <int, Offset>{};
  bool _accepted = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointerDownPositions.isEmpty) {
      _accepted = false;
    }
    _pointerDownPositions[event.pointer] = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void acceptGesture(int pointer) {
    _accepted = true;
    super.acceptGesture(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (!_accepted &&
        _pointerDownPositions.length == 1 &&
        event is PointerMoveEvent) {
      final start = _pointerDownPositions[event.pointer];
      if (start != null) {
        final delta = event.position - start;
        if (delta.dx.abs() >= 4.0 &&
            delta.dx.abs() > delta.dy.abs() &&
            (shouldRejectHorizontalDrag?.call(delta.dx) ?? false)) {
          resolve(GestureDisposition.rejected);
          stopTrackingPointer(event.pointer);
          return;
        }
      }
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointerDownPositions.remove(event.pointer);
    }
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _accepted = false;
    _pointerDownPositions.clear();
    super.didStopTrackingLastPointer(pointer);
  }
}
