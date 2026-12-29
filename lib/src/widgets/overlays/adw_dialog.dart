import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_spring.dart';
import '../../core/adw_insets.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_desktop_settings.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../layout/adw_shortcut_scope.dart';
import '../layout/adw_window.dart';

/// Adaptive presentation mode for [AdwDialog], matching `AdwDialogPresentationMode`.
enum AdwDialogPresentationMode {
  /// Automatically switches between [floating] and [bottomSheet] based on
  /// available window size (`maxWidth <= 450`, or `maxHeight <= 360` when
  /// `maxWidth < 540`).
  auto,

  /// Always present as a centered floating sheet.
  floating,

  /// Always present as a full-width bottom sheet.
  bottomSheet,
}

bool _isNarrowDialogViewport(Size size) {
  return size.width <= 450.0 || (size.height <= 360.0 && size.width < 540.0);
}

/// Inherited scope provided by [AdwDialog] so descendant [AdwHeaderBar]s can
/// display a dialog close button and dismiss the dialog cleanly.
class AdwDialogScope extends InheritedWidget {
  final VoidCallback close;
  final String? title;
  final bool isBottomSheet;
  final bool canClose;

  const AdwDialogScope({
    super.key,
    required this.close,
    this.title,
    this.isBottomSheet = false,
    this.canClose = true,
    required super.child,
  });

  static AdwDialogScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwDialogScope>();
  }

  @override
  bool updateShouldNotify(covariant AdwDialogScope oldWidget) {
    return close != oldWidget.close ||
        title != oldWidget.title ||
        isBottomSheet != oldWidget.isBottomSheet ||
        canClose != oldWidget.canClose;
  }
}

/// Adaptive modal dialog container matching GNOME Libadwaita's `AdwDialog`.
///
/// * On wide windows (`width > 450` and `height > 360`), renders as a centered
///   floating sheet.
/// * On narrow/mobile windows (`width <= 450` or `height <= 360`),
///   automatically transitions to a full-width bottom sheet with top rounded
///   corners and swipe-to-dismiss.
///
/// ```dart
/// showAdwDialog(
///   context: context,
///   builder: (_) => const AdwDialog(
///     title: 'Details',
///     child: AdwToolbarView(
///       topBar: AdwHeaderBar(titleWidget: AdwWindowTitle(title: 'Details')),
///       content: AdwStatusPage(title: Text('Dialog Body')),
///     ),
///   ),
/// );
/// ```
///
/// See also:
///
/// * [showAdwDialog], function used to present an [AdwDialog].
/// * [AdwAlertDialog], [AdwAboutDialog], [AdwPreferencesDialog], and
///   [AdwShortcutsDialog], specialized dialogs built on [AdwDialog].
///
/// {@category Overlays}
class AdwDialog extends StatefulWidget {
  /// Preferred content width in logical pixels (defaults to `360`).
  final double contentWidth;

  /// Preferred content height in logical pixels (optional; sizes to child if null).
  final double? contentHeight;

  /// Optional accessible/window title for the dialog.
  final String? title;

  /// Whether pressing Escape or clicking outside closes it.
  final bool canClose;

  /// Presentation mode (`auto`, `floating`, or `bottomSheet`).
  final AdwDialogPresentationMode presentationMode;

  /// Dialog body (typically an [AdwToolbarView] or [AdwNavigationView]).
  final Widget child;

  const AdwDialog({
    super.key,
    this.contentWidth = 360.0,
    this.contentHeight,
    this.title,
    this.canClose = true,
    this.presentationMode = AdwDialogPresentationMode.auto,
    required this.child,
  });

  @override
  State<AdwDialog> createState() => _AdwDialogState();
}

class _AdwDialogState extends State<AdwDialog> with WidgetsBindingObserver {
  final GlobalKey _childKey = GlobalKey();
  bool _isBottomSheet = false;
  bool _isSystemPredictiveBack = false;
  bool _lockedFullOpacity = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  _AdwDialogRoute<dynamic>? get _dialogRoute {
    final route = ModalRoute.of(context);
    return route is _AdwDialogRoute ? route : null;
  }

  bool _hasPoppableDescendantNavigator() {
    if (!mounted) return false;
    final parentNav = _dialogRoute?.navigator;
    bool found = false;
    void visit(Element element) {
      if (found) return;
      if (element is StatefulElement && element.state is NavigatorState) {
        final navState = element.state as NavigatorState;
        if (navState != parentNav && navState.canPop()) {
          found = true;
          return;
        }
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (kIsWeb) return false;
    if (!_isBottomSheet || !widget.canClose) return false;
    final route = _dialogRoute;
    final controller = route?.dialogController;
    if (route == null || !route.isCurrent || controller == null) {
      return false;
    }
    if (route.popDisposition == RoutePopDisposition.doNotPop) {
      return false;
    }
    if (_hasPoppableDescendantNavigator()) {
      return false;
    }
    if (_isSystemPredictiveBack) return false;
    controller.stop();
    _isSystemPredictiveBack = true;
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_isSystemPredictiveBack) return;
    final controller = _dialogRoute?.dialogController;
    if (controller == null) return;
    controller.value = (1.0 - backEvent.progress).clamp(0.0, 1.0);
  }

  @override
  void handleCommitBackGesture() {
    if (!_isSystemPredictiveBack) return;
    _isSystemPredictiveBack = false;
    final route = _dialogRoute;
    if (mounted && route != null && route.isCurrent) {
      Navigator.of(context).pop();
    }
  }

  @override
  void handleCancelBackGesture() {
    if (!_isSystemPredictiveBack) return;
    _isSystemPredictiveBack = false;
    final controller = _dialogRoute?.dialogController;
    if (controller == null) return;
    final sim = AdwSpringParams.bottomSheet.createSimulation(
      start: controller.value,
      end: 1.0,
      velocity: 1.5,
      context: context,
    );
    controller.animateWith(sim).whenComplete(() {
      if (mounted && controller.value != 1.0) {
        controller.value = 1.0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final isWindowActive = AdwWindowScope.maybeOf(context)?.isActive ?? true;
    final windowSize = MediaQuery.sizeOf(context);

    return PopScope(
      canPop: widget.canClose,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) => adwHandleMouseNavigationEvent(
          event,
          onBack:
              widget.canClose ? () => Navigator.of(context).maybePop() : null,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Use the un-shrunk window size for the narrow/bottomSheet threshold
            // so opening the mobile virtual keyboard (which reduces
            // constraints.maxHeight via Padding) never flips presentation mode,
            // while wide mobile landscape viewports (width >= 540) stay floating.
            final isNarrow = _isNarrowDialogViewport(windowSize);
            final isBottomSheet = switch (widget.presentationMode) {
              AdwDialogPresentationMode.auto => isNarrow,
              AdwDialogPresentationMode.bottomSheet => true,
              AdwDialogPresentationMode.floating => false,
            };
            _isBottomSheet = isBottomSheet;

            final radius = isBottomSheet
                ? const BorderRadius.vertical(
                    top: Radius.circular(AdwMetrics.windowRadius),
                  )
                : BorderRadius.circular(AdwMetrics.windowRadius);

            final maxFloatingWidth =
                math.max(240.0, constraints.maxWidth - 32.0);
            final effectiveWidth = isBottomSheet
                ? constraints.maxWidth
                : math.min(widget.contentWidth, maxFloatingWidth);

            final topPadding = isBottomSheet
                ? 30.0 +
                    90.0 *
                        ((constraints.maxHeight - 720.0) / 720.0)
                            .clamp(0.0, 1.0)
                : 32.0;
            final maxAvailableHeight =
                math.max(120.0, constraints.maxHeight - topPadding);
            final effectiveHeight = widget.contentHeight != null
                ? math.min(widget.contentHeight!, maxAvailableHeight)
                : null;

            final sheet = AnimatedContainer(
              duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
              decoration: BoxDecoration(
                color: theme.colors.windowBackground,
                borderRadius: radius,
                boxShadow: isWindowActive
                    ? theme.colors.dialogActiveShadows
                    : theme.colors.dialogBackdropShadows,
              ),
              foregroundDecoration:
                  (theme.colors.isDark || theme.colors.isHighContrast)
                      ? BoxDecoration(
                          borderRadius: radius,
                          border: isBottomSheet
                              ? Border(
                                  top: BorderSide(
                                    color: theme.colors.dialogBorderColor,
                                    width: 1.0,
                                  ),
                                  left: BorderSide(
                                    color: theme.colors.dialogBorderColor,
                                    width: 1.0,
                                  ),
                                  right: BorderSide(
                                    color: theme.colors.dialogBorderColor,
                                    width: 1.0,
                                  ),
                                )
                              : Border.all(
                                  color: theme.colors.dialogBorderColor,
                                  width: 1.0,
                                ),
                        )
                      : null,
              child: ClipRRect(
                borderRadius: radius,
                child: AdwDialogScope(
                  close: widget.canClose
                      ? () => Navigator.of(context).maybePop()
                      : () {},
                  title: widget.title,
                  isBottomSheet: isBottomSheet,
                  canClose: widget.canClose,
                  child: () {
                    final bool isMobile = !kIsWeb &&
                        (defaultTargetPlatform == TargetPlatform.android ||
                            defaultTargetPlatform == TargetPlatform.iOS);
                    // Bottom-attached mobile modal sheets extend edge-to-edge behind
                    // the system navbar so child surfaces (e.g. AdwToolbarView,
                    // AdwOverlaySplitView) can color it. Floating dialogs never
                    // touch the navbar, so they consume the inset.
                    return Padding(
                      padding: EdgeInsets.zero,
                      child: AdwBottomInsetConsumer(
                        enabled: !(isBottomSheet && isMobile),
                        child: KeyedSubtree(
                          key: _childKey,
                          child: widget.child,
                        ),
                      ),
                    );
                  }(),
                ),
              ),
            );

            final sizedSheet = Semantics(
              scopesRoute: true,
              explicitChildNodes: true,
              label: widget.title,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: effectiveWidth,
                  minWidth: isBottomSheet
                      ? effectiveWidth
                      : math.min(effectiveWidth, 280.0),
                  maxHeight: effectiveHeight ?? maxAvailableHeight,
                  minHeight: effectiveHeight ?? 0.0,
                ),
                child: SizedBox(
                  width: effectiveWidth,
                  height: effectiveHeight,
                  child: sheet,
                ),
              ),
            );

            final animScope = _AdwDialogAnimationScope.maybeOf(context);
            final anim = animScope?.animation;
            final isReducedMotion = animScope?.reduceMotion ?? false;

            if (isBottomSheet) {
              final allowScrimTap =
                  widget.canClose && (_dialogRoute?.barrierDismissible ?? true);
              return Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: allowScrimTap
                          ? () => Navigator.of(context).maybePop()
                          : () {},
                      onVerticalDragStart: (_) {},
                      onHorizontalDragStart: (_) {},
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: AnimatedBuilder(
                      animation:
                          anim ?? const AlwaysStoppedAnimation<double>(1.0),
                      builder: (context, child) {
                        final progress = anim?.value ?? 1.0;
                        if (isReducedMotion) {
                          final opacity = progress.clamp(0.0, 1.0);
                          return Opacity(opacity: opacity, child: child);
                        }
                        final overshoot = math.max(0.0, progress - 1.0);
                        final dy = (1.0 - progress).abs() < 0.0005
                            ? 0.0
                            : (1.0 - progress);
                        return FractionalTranslation(
                          translation: Offset(0.0, dy),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: -24,
                                height: 25,
                                child: IgnorePointer(
                                  child: Visibility(
                                    visible: overshoot > 0.0,
                                    maintainState: true,
                                    maintainAnimation: true,
                                    maintainSize: true,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: theme.colors.windowBackground,
                                        border: Border(
                                          left: BorderSide(
                                            color: theme.colors.windowOutline,
                                            width: 1.0,
                                          ),
                                          right: BorderSide(
                                            color: theme.colors.windowOutline,
                                            width: 1.0,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              child!,
                            ],
                          ),
                        );
                      },
                      child: RepaintBoundary(
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          child: sizedSheet,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }

            return Center(
              child: AnimatedBuilder(
                animation: anim ?? const AlwaysStoppedAnimation<double>(1.0),
                builder: (context, child) {
                  final progress = anim?.value ?? 1.0;
                  final status = anim?.status ?? AnimationStatus.completed;
                  if (status == AnimationStatus.reverse || progress <= 0.0) {
                    _lockedFullOpacity = false;
                  } else if (progress >= 1.0) {
                    _lockedFullOpacity = true;
                  }

                  final double opacity =
                      _lockedFullOpacity && status != AnimationStatus.reverse
                          ? 1.0
                          : progress.clamp(0.0, 1.0);

                  // Always keep Opacity and Transform.scale mounted at fixed tree
                  // positions so settling at opacity == 1.0 / scale == 1.0 never
                  // unmounts and remounts sizedSheet (RenderOpacity and
                  // RenderTransform already skip offscreen layers/matrices at 1.0).
                  final double scale = isReducedMotion
                      ? 1.0
                      : ((0.8 + 0.2 * progress - 1.0).abs() < 0.0005
                          ? 1.0
                          : 0.8 + 0.2 * progress);

                  return Opacity(
                    opacity: opacity,
                    child: Transform.scale(
                      scale: scale,
                      child: child,
                    ),
                  );
                },
                child: RepaintBoundary(
                  child: sizedSheet,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AdwDialogAnimationScope extends InheritedWidget {
  final Animation<double> animation;
  final bool reduceMotion;

  const _AdwDialogAnimationScope({
    required this.animation,
    required this.reduceMotion,
    required super.child,
  });

  static _AdwDialogAnimationScope? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_AdwDialogAnimationScope>();
  }

  @override
  bool updateShouldNotify(covariant _AdwDialogAnimationScope oldWidget) {
    return animation != oldWidget.animation ||
        reduceMotion != oldWidget.reduceMotion;
  }
}

class _AdwDialogRoute<T> extends PopupRoute<T> {
  final WidgetBuilder pageBuilder;
  final bool _barrierDismissible;
  final String? _barrierLabel;
  final bool initialBottomSheet;
  final Duration _transitionDuration;
  final Duration _reverseTransitionDuration;
  final bool reduceMotion;

  _AdwDialogRoute({
    required this.pageBuilder,
    required bool barrierDismissible,
    String? barrierLabel,
    required this.initialBottomSheet,
    required Duration transitionDuration,
    required Duration reverseTransitionDuration,
    required this.reduceMotion,
  })  : _barrierDismissible = barrierDismissible,
        _barrierLabel = barrierLabel,
        _transitionDuration = transitionDuration,
        _reverseTransitionDuration = reverseTransitionDuration;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => _barrierDismissible;

  @override
  String? get barrierLabel => _barrierLabel;

  @override
  Duration get transitionDuration => _transitionDuration;

  @override
  Duration get reverseTransitionDuration => _reverseTransitionDuration;

  AnimationController? get dialogController => controller;

  @override
  AnimationController createAnimationController() {
    return AnimationController(
      lowerBound: 0.0,
      upperBound: 1.5,
      value: 0.0,
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      vsync: navigator!,
    );
  }

  @override
  TickerFuture didPush() {
    super.didPush();
    if (controller == null) {
      return TickerFuture.complete();
    }
    if (reduceMotion) {
      controller!.value = 0.0;
      return controller!.animateTo(
        1.0,
        duration: transitionDuration,
        curve: Curves.easeOut,
      );
    }
    controller!.value = 0.0;
    final spring = initialBottomSheet
        ? AdwSpringParams.bottomSheet
        : AdwSpringParams.floatingSheet;
    final sim = spring.createSimulation(
      start: 0.0,
      end: 1.0,
      velocity: 0.0,
      context: navigator?.context,
    );
    final springFuture = controller!.animateWith(sim);
    springFuture.whenComplete(() {
      if (controller != null && isCurrent && controller!.value != 1.0) {
        controller!.value = 1.0;
      }
    });
    return springFuture;
  }

  @override
  bool didPop(T? result) {
    if (controller != null && controller!.value > 1.0) {
      controller!.value = 1.0;
    }
    return super.didPop(result);
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _AdwDialogAnimationScope(
      animation: animation,
      reduceMotion: reduceMotion,
      child: pageBuilder(context),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _barrierDismissible
                ? () => Navigator.of(context).maybePop()
                : () {},
            onVerticalDragStart: (_) {},
            onHorizontalDragStart: (_) {},
            child: _AdwDialogBarrier(animation: animation),
          ),
        ),
        child,
      ],
    );
  }
}

class _AdwDialogBarrier extends StatefulWidget {
  final Animation<double> animation;

  const _AdwDialogBarrier({required this.animation});

  @override
  State<_AdwDialogBarrier> createState() => _AdwDialogBarrierState();
}

class _AdwDialogBarrierState extends State<_AdwDialogBarrier> {
  bool _lockedFullAlpha = false;

  @override
  Widget build(BuildContext context) {
    final colors = AdwTheme.of(context).colors;
    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, _) {
        final value = widget.animation.value;
        final status = widget.animation.status;
        if (status == AnimationStatus.reverse || value <= 0.0) {
          _lockedFullAlpha = false;
        } else if (value >= 1.0) {
          _lockedFullAlpha = true;
        }
        final factor = _lockedFullAlpha && status != AnimationStatus.reverse
            ? 1.0
            : value.clamp(0.0, 1.0);
        return RepaintBoundary(
          child: ColoredBox(
            color: colors.dimmingBaseColor
                .withValues(alpha: colors.dimmingAlpha * factor),
          ),
        );
      },
    );
  }
}

/// Presents an [AdwDialog] modally over the current window, propagating
/// [AdwWindowScope] so dragging any [AdwHeaderBar] inside the dialog moves
/// the host window seamlessly.
Future<T?> showAdwDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = false,
  bool dismissOnEscape = true,
}) {
  final parentWindowScope = AdwWindowScope.maybeOf(context);
  final theme = AdwTheme.of(context);
  final mediaSize = MediaQuery.sizeOf(context);
  final initialBottomSheet = _isNarrowDialogViewport(mediaSize);
  final reduceMotion =
      AdwCurves.resolve(context, AdwCurves.shortDuration) == Duration.zero;

  final previousFocus = FocusManager.instance.primaryFocus;
  final future = Navigator.of(context, rootNavigator: true).push<T>(
    _AdwDialogRoute<T>(
      barrierDismissible: barrierDismissible,
      barrierLabel: AdwLocalizations.of(context).dismissLabel,
      initialBottomSheet: initialBottomSheet,
      reduceMotion: reduceMotion ||
          !AdwDesktopSettings.animationSettings.value.enableAnimations ||
          MediaQuery.maybeDisableAnimationsOf(context) == true,
      transitionDuration: AdwCurves.normalDuration,
      reverseTransitionDuration: AdwCurves.normalDuration,
      pageBuilder: (dialogContext) {
        Widget content = CallbackShortcuts(
          bindings: {
            if (dismissOnEscape)
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  Navigator.of(dialogContext).maybePop(),
          },
          child: FocusScope(
            autofocus: true,
            child: FocusTraversalGroup(
              child: builder(dialogContext),
            ),
          ),
        );

        if (AdwTheme.maybeOf(dialogContext) == null) {
          content = AdwTheme(
            data: theme,
            child: content,
          );
        }

        if (!kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS)) {
          final double bottomInset =
              MediaQuery.viewInsetsOf(dialogContext).bottom;
          content = MediaQuery.removeViewInsets(
            context: dialogContext,
            removeBottom: true,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: AdwBottomInsetConsumer(
                // When the virtual keyboard is open, consume viewPadding.bottom
                // so bottom-attached sheets sit flush on top of the keyboard
                // rather than adding a phantom 24–48px navbar gap.
                enabled: bottomInset > 0.0,
                child: SafeArea(
                  bottom: false,
                  child: content,
                ),
              ),
            ),
          );
        }

        if (parentWindowScope != null) {
          final controller = parentWindowScope.controller;
          final activeListenable = controller?.activeListenable;
          final stateListenable = controller?.windowStateListenable;
          final listenables = <Listenable>[
            if (activeListenable != null) activeListenable,
            if (stateListenable != null) stateListenable,
          ];
          final innerContent = content;

          Widget buildScopedWindow(bool isActive, bool isMaximized) {
            Widget scoped = AdwWindowScope(
              controller: controller,
              isMaximized: isMaximized,
              isActive: isActive,
              child: innerContent,
            );
            if (controller != null) {
              scoped = AdwWindowResizeOverlay(
                controller: controller,
                enabled: !isMaximized,
                child: scoped,
              );
            }
            return scoped;
          }

          if (listenables.isNotEmpty) {
            content = ListenableBuilder(
              listenable: listenables.length == 1
                  ? listenables.first
                  : Listenable.merge(listenables),
              builder: (_, __) => buildScopedWindow(
                activeListenable?.value ?? parentWindowScope.isActive,
                controller?.isMaximized ?? parentWindowScope.isMaximized,
              ),
            );
          } else {
            content = buildScopedWindow(
              parentWindowScope.isActive,
              parentWindowScope.isMaximized,
            );
          }
        }

        return content;
      },
    ),
  );
  return future.whenComplete(() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (previousFocus != null &&
          previousFocus.canRequestFocus &&
          previousFocus.context != null &&
          previousFocus.context!.mounted) {
        previousFocus.requestFocus();
      }
    });
  });
}
