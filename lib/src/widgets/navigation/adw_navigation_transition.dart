import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_spring.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../display/adw_zoom_view.dart';
import 'adw_carousel.dart';
import '../../theme/adw_theme.dart';

/// Visual transition matching GNOME Libadwaita's `AdwNavigationView`.
///
/// Slides the active page `1:1` horizontally while the underlying page performs
/// a subtle parallax shift (`-33%`) with a progressive dimming scrim and a soft
/// left-edge drop shadow.
///
/// {@category Navigation}
class AdwNavigationPageTransition extends StatefulWidget {
  /// Entrance/exit animation for the active page.
  final Animation<double> primaryAnimation;

  /// Animation driven when another route is pushed on top of this page.
  final Animation<double> secondaryAnimation;

  /// Page subtree animated by this transition.
  final Widget child;

  /// Whether to track [primaryAnimation] linearly (used during interactive
  /// drag gestures). Defaults to `false`.
  final bool linearTransition;

  /// Creates a Libadwaita horizontal parallax navigation transition.
  const AdwNavigationPageTransition({
    super.key,
    required this.primaryAnimation,
    required this.secondaryAnimation,
    required this.child,
    this.linearTransition = false,
  });

  @override
  State<AdwNavigationPageTransition> createState() =>
      _AdwNavigationPageTransitionState();
}

class _AdwNavigationPageTransitionState
    extends State<AdwNavigationPageTransition> {
  CurvedAnimation? _curvedPrimary;
  CurvedAnimation? _curvedSecondary;
  late Listenable _mergedAnimation;

  void _syncAnimations() {
    _curvedPrimary?.dispose();
    _curvedSecondary?.dispose();
    if (widget.linearTransition) {
      _curvedPrimary = null;
      _curvedSecondary = null;
      _mergedAnimation = Listenable.merge([
        widget.primaryAnimation,
        widget.secondaryAnimation,
      ]);
    } else {
      _curvedPrimary = CurvedAnimation(
        parent: widget.primaryAnimation,
        curve: Curves.easeOutQuart,
        reverseCurve: Curves.easeInOutCubic,
      );
      _curvedSecondary = CurvedAnimation(
        parent: widget.secondaryAnimation,
        curve: Curves.easeOutQuart,
        reverseCurve: Curves.easeInOutCubic,
      );
      _mergedAnimation = Listenable.merge([
        _curvedPrimary!,
        _curvedSecondary!,
      ]);
    }
  }

  @override
  void initState() {
    super.initState();
    _syncAnimations();
  }

  @override
  void didUpdateWidget(covariant AdwNavigationPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.primaryAnimation != widget.primaryAnimation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation ||
        oldWidget.linearTransition != widget.linearTransition) {
      _syncAnimations();
    }
  }

  @override
  void dispose() {
    _curvedPrimary?.dispose();
    _curvedSecondary?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.maybeOf(context);
    final isDark = theme?.colors.isDark ?? false;
    final Animation<double> effectivePrimary =
        _curvedPrimary ?? widget.primaryAnimation;
    final Animation<double> effectiveSecondary =
        _curvedSecondary ?? widget.secondaryAnimation;

    final Color pageBackground = theme?.colors.windowBackground ??
        (isDark ? AdwColors.fallbackDarkWindow : AdwColors.fallbackLightWindow);

    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return AnimatedBuilder(
      animation: _mergedAnimation,
      builder: (context, builtChild) {
        final double enterProgress = effectivePrimary.value.clamp(0.0, 1.0);
        final double exitProgress = effectiveSecondary.value.clamp(0.0, 1.0);

        // Primary slide: enters from 1.0 (end edge) to 0.0 (center) while the
        // underlying page stays stationary behind it.
        final double dx =
            isRtl ? -(1.0 - enterProgress) : (1.0 - enterProgress);

        // Start-edge shadow opacity stays visible throughout the slide and fades
        // smoothly right at the start/end edges so it never pops in/out.
        final double shadowFactor = (enterProgress > 0.0 && enterProgress < 1.0)
            ? math.min(
                1.0,
                math.min(enterProgress * 6.0, (1.0 - enterProgress) * 6.0),
              )
            : 0.0;

        // Subtle dimming overlay on the underlying page as a new page slides above it
        final double maxDimAlpha = isDark ? 0.18 : 0.10;
        final double dimAlpha = (exitProgress * maxDimAlpha).clamp(0.0, 1.0);

        return FractionalTranslation(
          translation: Offset(dx, 0.0),
          transformHitTests: true,
          child: Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              // Start-edge cast shadow matching Libadwaita's `--shade-color`
              if (shadowFactor > 0.0)
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: isRtl ? null : -18,
                  right: isRtl ? -18 : null,
                  width: 18,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: isRtl
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          end: isRtl
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          colors: [
                            AdwColors.dark5.withValues(
                              alpha: (isDark ? 0.28 : 0.14) * shadowFactor,
                            ),
                            const Color(0x00000000),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              // Opaque page surface so underlying pages never bleed through during slide
              ColoredBox(
                color: pageBackground,
                child: builtChild!,
              ),
              // Subtle dimming overlay on the underlying page
              if (dimAlpha > 0.0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: AdwColors.dark5.withValues(alpha: dimAlpha),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// A [PageRoute] implementing GNOME Libadwaita's predictive navigation gestures.
///
/// Supports:
/// - Touch and optional mouse horizontal swipe-back (`AdwSwipeTracker` semantics).
/// - Two-finger trackpad horizontal pan gestures (`PointerPanZoomEvent`).
/// - System-level predictive back events (`WidgetsBindingObserver`) on mobile
///   platforms, rendering Libadwaita's horizontal slide instead of Android's scale-down.
/// - Velocity-preserving [AdwSpringParams.navigation] physics on release.
class AdwNavigationPageRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final bool allowSwipeBack;

  /// Deprecated: mouse-drag swipe-back is disabled to avoid interfering with
  /// text selection. Two-finger trackpad and touch swipe gestures remain active.
  @Deprecated(
    'Mouse-drag swipe-back is disabled to avoid interfering with text '
    'selection; trackpad and touch gestures remain active automatically.',
  )
  final bool allowMouseDrag;
  final bool edgeOnly;
  final double edgeWidth;
  final AdwSpringParams springParams;

  @override
  final bool maintainState;

  AdwNavigationPageRoute({
    required this.builder,
    super.settings,
    this.maintainState = true,
    super.fullscreenDialog = false,
    this.allowSwipeBack = true,
    @Deprecated(
      'Mouse-drag swipe-back is disabled to avoid interfering with text '
      'selection; trackpad and touch gestures remain active automatically.',
    )
    this.allowMouseDrag = true,
    this.edgeOnly = false,
    this.edgeWidth = 36.0,
    this.springParams = AdwSpringParams.navigation,
  });

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration =>
      AdwCurves.resolveGlobal(AdwCurves.normalDuration);

  @override
  Duration get reverseTransitionDuration =>
      AdwCurves.resolveGlobal(AdwCurves.normalDuration);

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) {
    return nextRoute is AdwNavigationPageRoute || nextRoute is PageRoute;
  }

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) {
    return previousRoute is AdwNavigationPageRoute ||
        previousRoute is PageRoute;
  }

  bool _skipReverseOnSpringPop = false;
  bool _isDisposed = false;
  final ValueNotifier<bool> _interactiveGestureNotifier =
      ValueNotifier<bool>(false);

  void _setInteractiveGesture(bool value) {
    if (!_isDisposed && _interactiveGestureNotifier.value != value) {
      _interactiveGestureNotifier.value = value;
    }
  }

  @override
  bool get opaque {
    if (_interactiveGestureNotifier.value ||
        (navigator?.userGestureInProgress ?? false)) {
      return false;
    }
    return super.opaque;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _interactiveGestureNotifier.dispose();
    super.dispose();
  }

  void _dismissRouteKeyboard() {
    final primaryFocus = FocusManager.instance.primaryFocus;
    final focusContext = primaryFocus?.context;
    final bool belongsToThisRoute = primaryFocus != null &&
        (focusContext == null || ModalRoute.of(focusContext) == this);
    if (belongsToThisRoute) {
      primaryFocus.unfocus();
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        unawaited(
          SystemChannels.textInput
              .invokeMethod<void>('TextInput.hide')
              .catchError((_) {}),
        );
      }
    }
  }

  @override
  bool didPop(T? result) {
    _dismissRouteKeyboard();
    if (_skipReverseOnSpringPop) {
      _skipReverseOnSpringPop = false;
      controller?.value = 0.0;
    }
    return super.didPop(result);
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final nav = navigator;
    final listenable = nav != null
        ? Listenable.merge([
            _interactiveGestureNotifier,
            nav.userGestureInProgressNotifier,
          ])
        : _interactiveGestureNotifier;

    return _AdwPredictiveBackScope<T>(
      route: this,
      allowSwipeBack: allowSwipeBack,
      edgeOnly: edgeOnly,
      edgeWidth: edgeWidth,
      springParams: springParams,
      child: AnimatedBuilder(
        animation: listenable,
        builder: (context, builtChild) {
          final bool linear = _interactiveGestureNotifier.value ||
              (nav?.userGestureInProgress ?? false);
          return AdwNavigationPageTransition(
            primaryAnimation: animation,
            secondaryAnimation: secondaryAnimation,
            linearTransition: linear,
            child: builtChild!,
          );
        },
        child: child,
      ),
    );
  }
}

class _AdwPredictiveBackScope<T> extends StatefulWidget {
  final AdwNavigationPageRoute<T> route;
  final bool allowSwipeBack;
  final bool edgeOnly;
  final double edgeWidth;
  final AdwSpringParams springParams;
  final Widget child;

  const _AdwPredictiveBackScope({
    required this.route,
    required this.allowSwipeBack,
    required this.edgeOnly,
    required this.edgeWidth,
    required this.springParams,
    required this.child,
  });

  @override
  State<_AdwPredictiveBackScope<T>> createState() =>
      _AdwPredictiveBackScopeState<T>();
}

class _AdwPredictiveBackScopeState<T> extends State<_AdwPredictiveBackScope<T>>
    with WidgetsBindingObserver {
  static DateTime? _lastInteractivePopAt;
  static const Duration _duplicateBackGuard = Duration(milliseconds: 500);
  static const double _edgeProtectionMargin = 72.0;

  bool _isDragging = false;
  bool _isSystemPredictiveBack = false;
  bool _isAnimatingOut = false;
  VoidCallback? _pendingPopCompletion;
  bool _hasActiveUserGesture = false;
  int _gestureEpoch = 0;
  double _trackpadAccumulatedDx = 0.0;
  bool _trackpadActive = false;
  bool _trackpadBlockedByCarousel = false;
  VelocityTracker? _trackpadVelocityTracker;
  double _webScrollAccumulatedDx = 0.0;
  double _webScrollAccumulatedDy = 0.0;
  bool _webScrollActive = false;
  bool _webScrollBlocked = false;
  double _webScrollTotalDx = 0.0;
  Timer? _webScrollIdleTimer;
  VelocityTracker? _webScrollVelocityTracker;

  bool _shouldBlockSwipeBack(Offset globalPosition) {
    if (HardwareKeyboard.instance.isControlPressed) return true;
    if (AdwCarousel.shouldBlockParentSwipeBack(globalPosition)) return true;
    if (AdwZoomView.shouldBlockParentSwipeBack(globalPosition)) return true;
    return false;
  }

  bool get _recentlyPoppedInteractively {
    if (!kIsWeb) return false;
    final last = _lastInteractivePopAt;
    if (last == null) return false;
    return DateTime.now().difference(last) < _duplicateBackGuard;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _webScrollIdleTimer?.cancel();
    _webScrollIdleTimer = null;
    _pendingPopCompletion = null;
    _isAnimatingOut = false;
    if (_hasActiveUserGesture) {
      final nav = widget.route.navigator;
      _hasActiveUserGesture = false;
      widget.route._setInteractiveGesture(false);
      if (nav != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (nav.mounted) {
            nav.didStopUserGesture();
          }
        });
      }
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _isAndroidGestureNav(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    final insets =
        MediaQuery.maybeSystemGestureInsetsOf(context) ?? EdgeInsets.zero;
    return insets.left > 0.0 || insets.right > 0.0;
  }

  bool _isTopmostInAncestorNavigators() {
    final navContext = widget.route.navigator?.context;
    if (navContext == null) return true;
    final parentRoute = ModalRoute.of(navContext);
    return parentRoute == null || parentRoute.isCurrent;
  }

  bool _hasPoppableDescendantNavigator() {
    if (!mounted) return false;
    bool found = false;
    void visit(Element element) {
      if (found) return;
      if (element is StatefulElement && element.state is NavigatorState) {
        final navState = element.state as NavigatorState;
        if (navState != widget.route.navigator && navState.canPop()) {
          found = true;
          return;
        }
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  bool get _isTopmostRoute {
    final nav = widget.route.navigator;
    if (nav == null || _isAnimatingOut) return false;
    if (widget.route.isFirst || !widget.route.isCurrent) return false;
    if (!_isTopmostInAncestorNavigators()) return false;
    if (_hasPoppableDescendantNavigator()) return false;
    return true;
  }

  bool get _canHandleSystemBack =>
      _isTopmostRoute &&
      widget.route.popDisposition != RoutePopDisposition.doNotPop;

  bool get _canInteractivePop {
    final nav = widget.route.navigator;
    if (!widget.allowSwipeBack || nav == null || _isAnimatingOut) {
      return false;
    }
    if (widget.route.isFirst || !widget.route.isCurrent) {
      return false;
    }
    return widget.route.popDisposition != RoutePopDisposition.doNotPop;
  }

  AnimationController? get _controller {
    // ignore: invalid_use_of_protected_member
    return widget.route.controller;
  }

  void _beginUserGesture() {
    if (!_hasActiveUserGesture) {
      _hasActiveUserGesture = true;
      widget.route.navigator?.didStartUserGesture();
    }
    widget.route._setInteractiveGesture(true);
    // ignore: invalid_use_of_protected_member
    widget.route.changedInternalState();
  }

  void _finishUserGesture(NavigatorState? nav) {
    widget.route._setInteractiveGesture(false);
    if (_hasActiveUserGesture) {
      _hasActiveUserGesture = false;
      nav?.didStopUserGesture();
    }
    // ignore: invalid_use_of_protected_member
    widget.route.changedInternalState();
  }

  void _startGesture() {
    if (_isDragging) return;
    if (_isAnimatingOut) {
      _pendingPopCompletion?.call();
      return;
    }
    _gestureEpoch++;
    _isDragging = true;
    widget.route._dismissRouteKeyboard();
    _beginUserGesture();
  }

  void _updateGestureDelta(double dx, double viewportWidth) {
    final controller = _controller;
    if (controller == null || viewportWidth <= 0) return;
    final double deltaProgress = dx / viewportWidth;
    controller.value = (controller.value - deltaProgress).clamp(0.0, 1.0);
  }

  void _endGesture(double velocityPxPerSec, double viewportWidth) {
    final controller = _controller;
    final nav = widget.route.navigator;
    if (!_isDragging) return;
    _isDragging = false;

    if (controller == null || nav == null) {
      _finishUserGesture(nav);
      return;
    }

    final int gestureToken = _gestureEpoch;
    final double normalizedVelocity = viewportWidth > 0
        ? -(velocityPxPerSec / viewportWidth).clamp(-3.5, 3.5)
        : 0.0;
    final bool shouldPop = velocityPxPerSec > 420.0 ||
        (velocityPxPerSec > -200.0 && controller.value < 0.50);

    if (shouldPop) {
      _isAnimatingOut = true;
      var completed = false;
      late final VoidCallback onTick;
      void completePop() {
        if (completed) return;
        completed = true;
        controller.removeListener(onTick);
        if (identical(_pendingPopCompletion, completePop)) {
          _pendingPopCompletion = null;
        }
        _isAnimatingOut = false;
        if (!mounted || _gestureEpoch != gestureToken) return;
        if (widget.route.isCurrent && nav.canPop()) {
          if (controller.value != 0.0) {
            controller.value = 0.0;
          }
          _finishUserGesture(nav);
          _lastInteractivePopAt = DateTime.now();
          widget.route._skipReverseOnSpringPop = true;
          nav.pop();
        } else {
          if (controller.value != 1.0) {
            controller.value = 1.0;
          }
          _finishUserGesture(nav);
        }
      }

      _pendingPopCompletion = completePop;

      onTick = () {
        if (!mounted || _gestureEpoch != gestureToken) {
          controller.removeListener(onTick);
          return;
        }
        if (controller.value <= 0.008) {
          completePop();
        }
      };

      final sim = widget.springParams.createSimulation(
        start: controller.value,
        end: 0.0,
        velocity: normalizedVelocity,
        context: context,
      );
      controller.addListener(onTick);
      controller.animateWith(sim).whenComplete(completePop);
    } else {
      var completed = false;
      late final VoidCallback onTick;
      void completeCancel() {
        if (completed) return;
        completed = true;
        controller.removeListener(onTick);
        if (!mounted || _gestureEpoch != gestureToken) return;
        if (!_isDragging && controller.value != 1.0) {
          controller.value = 1.0;
        }
        _finishUserGesture(nav);
      }

      onTick = () {
        if (!mounted || _gestureEpoch != gestureToken) {
          controller.removeListener(onTick);
          return;
        }
        if (!_isDragging && controller.value >= 0.992) {
          completeCancel();
        }
      };

      final sim = widget.springParams.createSimulation(
        start: controller.value,
        end: 1.0,
        velocity: normalizedVelocity,
        context: context,
      );
      controller.addListener(onTick);
      controller.animateWith(sim).whenComplete(completeCancel);
    }
  }

  void _cancelGesture() {
    if (!_isDragging) return;
    // A cancelled drag (e.g. OS/browser stole the pointer for a system back
    // gesture) must always snap back and never pop the route.
    _endGesture(-600.0, context.size?.width ?? 1.0);
  }

  // --- System Predictive Back (Android 14+ / platform back gestures) ---

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (kIsWeb) return false;
    // Flush an in-flight predictive-back pop synchronously so a rapid second
    // back gesture never leaves the departing route stuck on top of the stack.
    if (_isAnimatingOut) {
      _pendingPopCompletion?.call();
      return false;
    }
    if (!_canHandleSystemBack || _isDragging || _recentlyPoppedInteractively) {
      return false;
    }
    _isSystemPredictiveBack = true;
    _startGesture();
    return true;
  }

  @override
  Future<bool> didPopRoute() async {
    if (_isAnimatingOut) {
      _pendingPopCompletion?.call();
      return true;
    }
    // Absorb duplicate Android/browser back events that arrive while an
    // interactive swipe-back is already dragging or just completed.
    if (_isDragging || _recentlyPoppedInteractively) {
      return true;
    }
    if (!_isTopmostRoute) return false;
    final nav = widget.route.navigator;
    if (nav == null) return false;
    widget.route._dismissRouteKeyboard();
    return nav.maybePop();
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_isSystemPredictiveBack) return;
    final controller = _controller;
    if (controller == null) return;
    controller.value = (1.0 - backEvent.progress).clamp(0.0, 1.0);
  }

  @override
  void handleCommitBackGesture() {
    if (!_isSystemPredictiveBack) return;
    _isSystemPredictiveBack = false;
    final width = context.size?.width ?? 400.0;
    _endGesture(600.0, width);
  }

  @override
  void handleCancelBackGesture() {
    if (!_isSystemPredictiveBack) return;
    _isSystemPredictiveBack = false;
    final width = context.size?.width ?? 400.0;
    _endGesture(-300.0, width);
  }

  // --- Trackpad two-finger pan support (Linux/macOS desktop) ---

  static const double _trackpadSensitivity = 0.22;
  static const double _trackpadMinDistance = 480.0;

  void _clearWebScrollState() {
    _webScrollIdleTimer?.cancel();
    _webScrollIdleTimer = null;
    _webScrollAccumulatedDx = 0.0;
    _webScrollAccumulatedDy = 0.0;
    _webScrollBlocked = false;
    _webScrollActive = false;
    _webScrollVelocityTracker = null;
  }

  void _handlePointerPanZoomStart(PointerPanZoomStartEvent event) {
    if (_isDragging && !_trackpadActive) return;
    if (_trackpadActive) {
      final tracker = _trackpadVelocityTracker;
      _trackpadActive = false;
      _trackpadVelocityTracker = null;
      final double effectiveDistance =
          math.max(context.size?.width ?? 400.0, _trackpadMinDistance);
      final double velocityDx =
          tracker?.getVelocity().pixelsPerSecond.dx ?? 0.0;
      _endGesture(velocityDx, effectiveDistance);
    }
    _trackpadBlockedByCarousel = _shouldBlockSwipeBack(event.position);
    if (_trackpadBlockedByCarousel || !_canInteractivePop) return;
    _trackpadAccumulatedDx = 0.0;
    _trackpadActive = false;
    _trackpadVelocityTracker =
        VelocityTracker.withKind(PointerDeviceKind.trackpad)
          ..addPosition(event.timeStamp, Offset.zero);
  }

  void _handlePointerPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (_trackpadBlockedByCarousel) return;
    if ((event.scale - 1.0).abs() > 0.001 ||
        HardwareKeyboard.instance.isControlPressed) {
      _trackpadBlockedByCarousel = true;
      _trackpadVelocityTracker = null;
      if (_trackpadActive) {
        _trackpadActive = false;
        _endGesture(-600.0, context.size?.width ?? 1.0);
      }
      return;
    }
    if (!_canInteractivePop && !_trackpadActive) return;
    _trackpadAccumulatedDx += event.panDelta.dx;
    _trackpadVelocityTracker?.addPosition(
      event.timeStamp,
      event.localPan * _trackpadSensitivity,
    );
    if (!_trackpadActive) {
      if (_trackpadAccumulatedDx < -12.0) {
        _trackpadBlockedByCarousel = true;
        _trackpadVelocityTracker = null;
        return;
      }
      // Activate only on clear rightward horizontal intent
      if (_trackpadAccumulatedDx > 16.0 &&
          event.panDelta.dx.abs() > event.panDelta.dy.abs()) {
        _trackpadActive = true;
        _startGesture();
      }
      return;
    }
    final double effectiveDistance =
        math.max(context.size?.width ?? 400.0, _trackpadMinDistance);
    // Match Libadwaita's 1:1 touchpad swipe sensitivity without libinput acceleration spikes
    _updateGestureDelta(
      event.panDelta.dx * _trackpadSensitivity,
      effectiveDistance,
    );
  }

  void _handlePointerPanZoomEnd(PointerPanZoomEndEvent event) {
    if (_trackpadBlockedByCarousel) {
      _trackpadBlockedByCarousel = false;
      _trackpadVelocityTracker = null;
      return;
    }
    final tracker = _trackpadVelocityTracker;
    _trackpadVelocityTracker = null;
    if (!_trackpadActive) return;
    _trackpadActive = false;
    final double effectiveDistance =
        math.max(context.size?.width ?? 400.0, _trackpadMinDistance);
    final double velocityDx = tracker?.getVelocity().pixelsPerSecond.dx ?? 0.0;
    _endGesture(velocityDx, effectiveDistance);
  }

  // --- Web two-finger trackpad horizontal scroll support (PointerScrollEvent) ---

  static const double _webScrollSensitivity = 0.22;
  static const double _webScrollMaxStep = 40.0;
  static const double _webScrollReferenceDistance = 480.0;
  static const Duration _webScrollIdleTimeout = Duration(milliseconds: 140);

  void _resetWebScrollIdleTimer() {
    _webScrollIdleTimer?.cancel();
    _webScrollIdleTimer = Timer(
      _webScrollIdleTimeout,
      _finishWebScrollGesture,
    );
  }

  void _handleWebPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollInertiaCancelEvent) {
      _finishWebScrollGesture();
      return;
    }
    if (event is! PointerScrollEvent) return;
    if (_trackpadActive || (_isDragging && !_webScrollActive)) return;
    if (!_canInteractivePop && !_webScrollActive) return;

    if (_webScrollBlocked) {
      _resetWebScrollIdleTimer();
      return;
    }

    final double rawDx = event.scrollDelta.dx;
    final double rawDy = event.scrollDelta.dy;

    if (!_webScrollActive) {
      // Respect zoom (Ctrl+scroll, AdwZoomView) and carousel gesture hierarchy
      // for the entire scroll stream including momentum tail events.
      if (_shouldBlockSwipeBack(event.position)) {
        _webScrollBlocked = true;
        _resetWebScrollIdleTimer();
        return;
      }
      _webScrollAccumulatedDy += rawDy.abs();
      // Only lock out the stream after clear vertical scrolling, not tiny
      // landing wobble when two fingers first touch the trackpad.
      if (_webScrollAccumulatedDy > 18.0 &&
          _webScrollAccumulatedDy > _webScrollAccumulatedDx.abs() * 1.2) {
        _webScrollBlocked = true;
        _resetWebScrollIdleTimer();
        return;
      }
      if (rawDx == 0.0) {
        _resetWebScrollIdleTimer();
        return;
      }
    } else if (rawDx == 0.0) {
      return;
    }

    // With natural scrolling, swiping two fingers right produces negative dx.
    final double dx = -rawDx;
    _webScrollAccumulatedDx += dx;

    if (!_webScrollActive) {
      // Only lock out the stream after a clear leftward swipe, not tiny
      // micro-jitter when fingers first land on the trackpad.
      if (_webScrollAccumulatedDx < -16.0) {
        _webScrollAccumulatedDx = 0.0;
        _webScrollBlocked = true;
        _resetWebScrollIdleTimer();
        return;
      }
      if (_webScrollAccumulatedDx < 0.0) {
        _resetWebScrollIdleTimer();
        return;
      }
      if (_webScrollAccumulatedDx > 14.0) {
        if (rawDx.abs() <= rawDy.abs()) {
          _resetWebScrollIdleTimer();
          return;
        }
        _webScrollActive = true;
        _webScrollTotalDx = 0.0;
        _webScrollVelocityTracker =
            VelocityTracker.withKind(PointerDeviceKind.trackpad)
              ..addPosition(event.timeStamp, Offset.zero);
        _startGesture();
      } else {
        _resetWebScrollIdleTimer();
        return;
      }
    }

    final double scaledDx = (dx * _webScrollSensitivity)
        .clamp(-_webScrollMaxStep, _webScrollMaxStep);
    _webScrollTotalDx += scaledDx;
    _webScrollVelocityTracker?.addPosition(
      event.timeStamp,
      Offset(_webScrollTotalDx, 0.0),
    );
    // Keep physical touchpad travel consistent across wide and resized viewports
    // (mirroring AdwCarousel's viewport-normalized trackpad scaling).
    _updateGestureDelta(scaledDx, _webScrollReferenceDistance);

    _resetWebScrollIdleTimer();
  }

  void _finishWebScrollGesture() {
    _webScrollIdleTimer?.cancel();
    _webScrollIdleTimer = null;
    _webScrollAccumulatedDx = 0.0;
    _webScrollAccumulatedDy = 0.0;
    _webScrollBlocked = false;
    final tracker = _webScrollVelocityTracker;
    _webScrollVelocityTracker = null;
    if (!_webScrollActive) return;
    _webScrollActive = false;
    final double velocityDx = tracker?.getVelocity().pixelsPerSecond.dx ?? 0.0;
    _endGesture(velocityDx, _webScrollReferenceDistance);
  }

  @override
  Widget build(BuildContext context) {
    final platform = defaultTargetPlatform;
    final bool isAndroidGestureNav = !kIsWeb && _isAndroidGestureNav(context);
    final bool isIOS = !kIsWeb && platform == TargetPlatform.iOS;
    final bool allowWindowSwipe = !isAndroidGestureNav;
    final bool effectiveEdgeOnly = isIOS ? true : widget.edgeOnly;
    final double effectiveEdgeWidth = isIOS
        ? math.max(
            widget.edgeWidth,
            (MediaQuery.maybePaddingOf(context)?.left ?? 0.0) + 28.0,
          )
        : widget.edgeWidth;
    final bool allowTrackpadSwipe =
        platform != TargetPlatform.android && platform != TargetPlatform.iOS;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: kIsWeb ? _handleWebPointerSignal : null,
      onPointerPanZoomStart:
          allowTrackpadSwipe ? _handlePointerPanZoomStart : null,
      onPointerPanZoomUpdate:
          allowTrackpadSwipe ? _handlePointerPanZoomUpdate : null,
      onPointerPanZoomEnd: allowTrackpadSwipe ? _handlePointerPanZoomEnd : null,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: !allowWindowSwipe
            ? const <Type, GestureRecognizerFactory>{}
            : <Type, GestureRecognizerFactory>{
                _AdwSwipeBackGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        _AdwSwipeBackGestureRecognizer>(
                  // Trackpad gestures are handled exclusively via PointerPanZoom events above
                  // to avoid double-counting deltas with HorizontalDragGestureRecognizer.
                  () => _AdwSwipeBackGestureRecognizer(
                    // Mouse drags must never hijack text selection or trigger
                    // swipe-back; trackpad uses PointerPanZoom above.
                    supportedDevices: const {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.stylus,
                    },
                  ),
                  (_AdwSwipeBackGestureRecognizer instance) {
                    instance
                      ..shouldAcceptPointer = (PointerEvent event) {
                        if (!_canInteractivePop) return false;
                        if (effectiveEdgeOnly) {
                          final renderObject = context.findRenderObject();
                          final localDx = renderObject is RenderBox &&
                                  renderObject.attached &&
                                  renderObject.hasSize
                              ? renderObject.globalToLocal(event.position).dx
                              : event.position.dx;
                          if (localDx > effectiveEdgeWidth) {
                            return false;
                          }
                        }
                        // On touch Web (Android, iOS, Linux phones), reject
                        // touches starting in the left or right OS edge-gesture
                        // zones BEFORE entering the gesture arena so Adwaita's
                        // swipe-back never collides with OS/browser edge back.
                        // Native Android/iOS/desktop behavior is untouched.
                        if (kIsWeb) {
                          final screenWidth = MediaQuery.sizeOf(context).width;
                          final gx = event.position.dx;
                          if (gx < _edgeProtectionMargin ||
                              gx > screenWidth - _edgeProtectionMargin) {
                            return false;
                          }
                        }
                        if (_shouldBlockSwipeBack(event.position)) {
                          return false;
                        }
                        return true;
                      }
                      ..onStart = (details) {
                        if (_isDragging || !_canInteractivePop) return;
                        _clearWebScrollState();
                        _startGesture();
                      }
                      ..onUpdate = (details) {
                        if (!_isDragging) return;
                        final width = context.size?.width ?? 400.0;
                        _updateGestureDelta(details.delta.dx, width);
                      }
                      ..onEnd = (details) {
                        if (!_isDragging) return;
                        final width = context.size?.width ?? 400.0;
                        _endGesture(details.velocity.pixelsPerSecond.dx, width);
                      }
                      ..onCancel = _cancelGesture;
                  },
                ),
              },
        child: IgnorePointer(
          ignoring: _isAnimatingOut,
          child: widget.child,
        ),
      ),
    );
  }
}

class _AdwSwipeBackGestureRecognizer extends HorizontalDragGestureRecognizer {
  bool Function(PointerEvent event)? shouldAcceptPointer;

  Offset? _initialPosition;
  bool _accepted = false;

  _AdwSwipeBackGestureRecognizer({super.supportedDevices});

  @override
  bool isPointerAllowed(PointerEvent event) {
    if (shouldAcceptPointer != null && !shouldAcceptPointer!(event)) {
      return false;
    }
    return super.isPointerAllowed(event);
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _accepted = false;
    _initialPosition = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void acceptGesture(int pointer) {
    _accepted = true;
    super.acceptGesture(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (!_accepted && event is PointerMoveEvent && _initialPosition != null) {
      final delta = event.position - _initialPosition!;
      // Swipe-back is strictly left-to-right (dx > 0); reject leftward drags
      // early so child recognizers (e.g. AdwZoomView's ScaleGestureRecognizer)
      // never lose the arena to swipe-back.
      if (delta.dx <= -4.0 && delta.dx.abs() > delta.dy.abs()) {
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
