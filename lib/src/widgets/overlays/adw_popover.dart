import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../layout/adw_shortcut_scope.dart';
import '../layout/adw_sub_window.dart';
import '../layout/adw_window.dart';
import 'adw_popover_anchor.dart';

export 'adw_popover_anchor.dart';

/// Handle to an open floating popover menu/dialog.
class AdwPopoverHandle {
  static AdwPopoverHandle? _activePopover;
  static Object? _activeOwner;
  static Object? _lastDismissedOwner;
  static DateTime? _lastDismissedAt;

  AdwNativePopupHandle? _nativePopupHandle;
  AdwPopupWindowEntry? _popupEntry;
  PopupRoute<void>? _popupRoute;
  OverlayEntry? _barrierEntry;
  VoidCallback? _onDismiss;
  VoidCallback? _onDisposePlacement;
  VoidCallback? _onDisposeFocusWatch;
  final Object? _owner;
  FocusNode? _previousFocus;
  bool _isDismissed = false;

  AdwPopoverHandle._({VoidCallback? onDismiss, Object? owner})
      : _onDismiss = onDismiss,
        _owner = owner;

  /// Whether this popover is currently visible.
  bool get isOpen => !_isDismissed;

  /// Whether this popover is backed by an independent native OS popup window
  /// (allowing it to extend outside the parent window bounds).
  bool get isNativePopupWindow => _nativePopupHandle != null;

  void _attachFocusWatcher(BuildContext context) {
    if (_isDismissed || _onDisposeFocusWatch != null) return;
    final windowController =
        context.getInheritedWidgetOfExactType<AdwWindowScope>()?.controller;
    final activeListenable = windowController?.activeListenable;
    final stateListenable = windowController?.windowStateListenable;

    void onActiveChanged() {
      if (!_isDismissed &&
          activeListenable != null &&
          !activeListenable.value) {
        dismiss();
      }
    }

    void onWindowStateChanged() {
      if (!_isDismissed &&
          windowController != null &&
          windowController.isHidden) {
        dismiss();
      }
    }

    activeListenable?.addListener(onActiveChanged);
    stateListenable?.addListener(onWindowStateChanged);

    final observer = _AdwPopoverLifecycleObserver(
      onLifecycleChanged: (AppLifecycleState state) {
        if (_isDismissed) return;
        final bool shouldDismiss = activeListenable != null
            ? (state == AppLifecycleState.hidden ||
                state == AppLifecycleState.paused)
            : (state == AppLifecycleState.inactive ||
                state == AppLifecycleState.hidden ||
                state == AppLifecycleState.paused);
        if (shouldDismiss) {
          dismiss();
        }
      },
    );
    WidgetsBinding.instance.addObserver(observer);

    _onDisposeFocusWatch = () {
      activeListenable?.removeListener(onActiveChanged);
      stateListenable?.removeListener(onWindowStateChanged);
      WidgetsBinding.instance.removeObserver(observer);
    };
  }

  /// Closes and disposes this popover.
  void dismiss() {
    if (_isDismissed) return;
    _isDismissed = true;
    final disposeFocusWatch = _onDisposeFocusWatch;
    _onDisposeFocusWatch = null;
    disposeFocusWatch?.call();
    final disposePlacement = _onDisposePlacement;
    _onDisposePlacement = null;
    disposePlacement?.call();

    if (identical(_activePopover, this)) {
      _lastDismissedOwner = _activeOwner ?? _owner;
      _lastDismissedAt = DateTime.now();
      _activePopover = null;
      _activeOwner = null;
    }

    final barrier = _barrierEntry;
    _barrierEntry = null;
    if (barrier != null) {
      if (barrier.mounted) {
        barrier.remove();
      }
      barrier.dispose();
    }

    if (_popupEntry != null) {
      adwInternalUnregisterPopup(AdwSubWindowManager.instance, _popupEntry!);
      _popupEntry = null;
    }
    final nativeHandle = _nativePopupHandle;
    _nativePopupHandle = null;
    if (nativeHandle != null && !nativeHandle.isDestroyed) {
      nativeHandle.destroy();
    }

    final route = _popupRoute;
    _popupRoute = null;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }

    final cb = _onDismiss;
    _onDismiss = null;
    cb?.call();

    final prev = _previousFocus;
    _previousFocus = null;
    if (prev != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (prev.canRequestFocus &&
            prev.context != null &&
            prev.context!.mounted) {
          final current = FocusManager.instance.primaryFocus;
          if (current == null || current == prev.enclosingScope) {
            prev.requestFocus();
          }
        }
      });
    }
  }
}

class _AdwPopoverLifecycleObserver with WidgetsBindingObserver {
  final ValueChanged<AppLifecycleState> onLifecycleChanged;

  _AdwPopoverLifecycleObserver({required this.onLifecycleChanged});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    onLifecycleChanged(state);
  }
}

/// Shows a floating Libadwaita popover menu/dialog anchored to [anchorRect]
/// (in logical coordinates of the parent window).
///
/// On desktop Linux, this creates a native `PopupWindow` (`GTK_WINDOW_POPUP`
/// positioned with `gdk_window_move_to_rect`) so the floating menu is
/// independent of the parent window and can extend outside narrow windows.
/// On non-Linux platforms (or in headless tests), it falls back to a root
/// [OverlayEntry] positioned within the current window.
AdwPopoverHandle showAdwPopover({
  required BuildContext context,
  required Rect anchorRect,
  required Widget Function(BuildContext context, AdwPopoverHandle handle)
      builder,
  Object? owner,
  AdwPopoverAnchor parentAnchor = AdwPopoverAnchor.bottomRight,
  AdwPopoverAnchor childAnchor = AdwPopoverAnchor.topRight,
  Offset offset = const Offset(0, 6),
  BoxConstraints constraints = const BoxConstraints(
    minWidth: 120,
    maxWidth: 320,
    maxHeight: 420,
  ),
  VoidCallback? onDismiss,
}) {
  final Object effectiveOwner = owner ?? anchorRect;

  // Only one popover may be open at a time. Re-invoking for the same owner
  // toggles it closed instead of opening a duplicate.
  final active = AdwPopoverHandle._activePopover;
  if (active != null && active.isOpen) {
    final sameOwner = AdwPopoverHandle._activeOwner == effectiveOwner;
    active.dismiss();
    if (sameOwner) {
      AdwPopoverHandle._lastDismissedOwner = null;
      AdwPopoverHandle._lastDismissedAt = null;
      return AdwPopoverHandle._(owner: effectiveOwner).._isDismissed = true;
    }
  } else if (AdwPopoverHandle._lastDismissedOwner == effectiveOwner &&
      AdwPopoverHandle._lastDismissedAt != null &&
      DateTime.now().difference(AdwPopoverHandle._lastDismissedAt!) <
          const Duration(milliseconds: 350)) {
    // Native PopupWindow (or overlay barrier) may dismiss on pointer-down
    // right before the invoking button's onTap fires on pointer-up.
    AdwPopoverHandle._lastDismissedOwner = null;
    AdwPopoverHandle._lastDismissedAt = null;
    return AdwPopoverHandle._(owner: effectiveOwner).._isDismissed = true;
  }

  AdwPopoverHandle._lastDismissedOwner = null;
  AdwPopoverHandle._lastDismissedAt = null;

  final handle = AdwPopoverHandle._(
    onDismiss: onDismiss,
    owner: effectiveOwner,
  );
  handle._previousFocus = FocusManager.instance.primaryFocus;
  AdwPopoverHandle._activePopover = handle;
  AdwPopoverHandle._activeOwner = effectiveOwner;

  final windowingDelegate = AdwSubWindowManager.nativeWindowingDelegate;
  if (AdwSubWindowManager.isNativeDesktopWindowingSupported &&
      windowingDelegate != null) {
    _AdwPopoverPlacement? linuxPlacement;
    ({AdwNativePopupHandle handle, VoidCallback disposePlacement})? created;
    AdwPopupWindowEntry? registeredEntry;
    OverlayEntry? insertedBarrier;
    try {
      // Leave transparent padding around the popover surface so its soft
      // drop shadow renders cleanly without clipping at the popup edges.
      const EdgeInsets shadowInsets = EdgeInsets.fromLTRB(14, 8, 14, 18);
      final safeAnchorRect = Rect.fromLTWH(
        anchorRect.left,
        anchorRect.top,
        math.max(1.0, anchorRect.width),
        math.max(1.0, anchorRect.height),
      );
      final adjustedConstraints = BoxConstraints(
        minWidth: constraints.minWidth + shadowInsets.horizontal,
        maxWidth: constraints.maxWidth.isFinite
            ? constraints.maxWidth + shadowInsets.horizontal
            : double.infinity,
        minHeight: constraints.minHeight + shadowInsets.vertical,
        maxHeight: constraints.maxHeight.isFinite
            ? constraints.maxHeight + shadowInsets.vertical
            : double.infinity,
      );

      linuxPlacement = _AdwPopoverPlacement();
      final placementRef = linuxPlacement;
      created = windowingDelegate.createPopupWindow(
        context: context,
        anchorRect: safeAnchorRect,
        parentAnchor: parentAnchor,
        childAnchor: childAnchor,
        offset: offset + _shadowAnchorOffset(childAnchor, shadowInsets),
        constraints: adjustedConstraints,
        onDestroyed: handle.dismiss,
        onPlacementChanged: ({
          required Offset offsetFromParent,
          required Offset parentViewOrigin,
        }) {
          if (!handle.isOpen) return;
          if (offsetFromParent == Offset.zero &&
              safeAnchorRect.topLeft != Offset.zero) {
            return;
          }
          final double popupLeft =
              (offsetFromParent.dx - parentViewOrigin.dx) + shadowInsets.left;
          final double popupTop =
              (offsetFromParent.dy - parentViewOrigin.dy) + shadowInsets.top;
          final double nextArrowX = safeAnchorRect.center.dx - popupLeft;
          if (placementRef.arrowCenterX != nextArrowX) {
            placementRef.arrowCenterX = nextArrowX;
            placementRef.notifyArrowRepaint();
          }

          if (parentAnchor == AdwPopoverAnchor.bottom &&
              popupTop + 2.0 < safeAnchorRect.top) {
            placementRef.updateArrowSide(AdwPopoverArrowSide.bottom);
          } else if (parentAnchor == AdwPopoverAnchor.top &&
              popupTop > safeAnchorRect.bottom - 2.0) {
            placementRef.updateArrowSide(AdwPopoverArrowSide.top);
          } else if (parentAnchor == AdwPopoverAnchor.right &&
              popupLeft + 2.0 < safeAnchorRect.left) {
            placementRef.updateArrowSide(AdwPopoverArrowSide.right);
          } else if (parentAnchor == AdwPopoverAnchor.left &&
              popupLeft > safeAnchorRect.right - 2.0) {
            placementRef.updateArrowSide(AdwPopoverArrowSide.left);
          } else {
            placementRef.updateArrowSide(null);
          }
          final double nextArrowY = safeAnchorRect.center.dy - popupTop;
          if (placementRef.arrowCenterY != nextArrowY) {
            placementRef.arrowCenterY = nextArrowY;
            placementRef.notifyArrowRepaint();
          }
        },
      );

      if (created != null) {
        final createdRef = created;
        handle._onDisposePlacement = () {
          createdRef.disposePlacement();
          placementRef.dispose();
        };

        final entry = AdwPopupWindowEntry(
          handle: createdRef.handle,
          onDismiss: handle.dismiss,
          child: _AdwPopoverPlacementScope(
            placement: placementRef,
            child: Padding(
              padding: shadowInsets,
              child: ConstrainedBox(
                constraints: constraints,
                child: Builder(
                  builder: (popupContext) => builder(popupContext, handle),
                ),
              ),
            ),
          ),
        );

        handle._nativePopupHandle = createdRef.handle;
        handle._popupEntry = entry;
        registeredEntry = entry;
        adwInternalRegisterPopup(AdwSubWindowManager.instance, entry);

        final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
        if (rootOverlay != null) {
          final barrier = OverlayEntry(
            builder: (_) => Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => handle.dismiss(),
              onPointerSignal: (_) {},
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: handle.dismiss,
                onSecondaryTap: handle.dismiss,
                onVerticalDragStart: (_) {},
                onHorizontalDragStart: (_) {},
                child: const SizedBox.expand(),
              ),
            ),
          );
          handle._barrierEntry = barrier;
          insertedBarrier = barrier;
          rootOverlay.insert(barrier);
        }

        handle._attachFocusWatcher(context);
        return handle;
      }
      linuxPlacement.dispose();
    } catch (_) {
      // Clean up any partial native resources before falling back to in-window route.
      if (insertedBarrier != null) {
        if (insertedBarrier.mounted) {
          insertedBarrier.remove();
        }
        insertedBarrier.dispose();
        handle._barrierEntry = null;
      }
      if (registeredEntry != null) {
        adwInternalUnregisterPopup(
          AdwSubWindowManager.instance,
          registeredEntry,
        );
        handle._popupEntry = null;
      }
      if (created != null) {
        created.disposePlacement();
        if (!created.handle.isDestroyed) {
          created.handle.destroy();
        }
        handle._nativePopupHandle = null;
      }
      handle._onDisposePlacement = null;
      linuxPlacement?.dispose();
    }
  }

  if (!context.mounted || handle._isDismissed) {
    return handle;
  }

  final themeData = AdwTheme.maybeOf(context);
  final nav = Navigator.of(context, rootNavigator: true);
  final placement = _AdwPopoverPlacement();
  handle._onDisposePlacement = placement.dispose;

  final route = _AdwPopoverRoute(
    onPopped: handle.dismiss,
    barrierLabel: AdwLocalizations.of(context).dismissLabel,
    pageBuilder: (routeContext) {
      final Widget popoverChild = FocusScope(
        autofocus: true,
        child: FocusTraversalGroup(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            onSecondaryTap: () {},
            child: ConstrainedBox(
              constraints: constraints,
              child: Builder(
                builder: (ctx) => builder(ctx, handle),
              ),
            ),
          ),
        ),
      );

      Widget content = _AdwPopoverPlacementScope(
        placement: placement,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): handle.dismiss,
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) => adwHandleMouseNavigationEvent(
              event,
              onBack: handle.dismiss,
            ),
            onPointerSignal: (_) {},
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: handle.dismiss,
              onSecondaryTap: handle.dismiss,
              onVerticalDragStart: (_) {},
              onHorizontalDragStart: (_) {},
              child: _AdwOverlayPopoverPositioner(
                anchorRect: anchorRect,
                parentAnchor: parentAnchor,
                childAnchor: childAnchor,
                offset: offset,
                placement: placement,
                child: popoverChild,
              ),
            ),
          ),
        ),
      );

      if (AdwTheme.maybeOf(routeContext) == null && themeData != null) {
        content = AdwTheme(data: themeData, child: content);
      }

      return content;
    },
  );

  handle._popupRoute = route;
  handle._attachFocusWatcher(context);
  nav.push<void>(route);
  return handle;
}

class _AdwPopoverRoute extends PopupRoute<void> {
  final WidgetBuilder pageBuilder;
  final VoidCallback onPopped;
  final String? _barrierLabel;

  _AdwPopoverRoute({
    required this.pageBuilder,
    required this.onPopped,
    String? barrierLabel,
  }) : _barrierLabel = barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => _barrierLabel;

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return pageBuilder(context);
  }

  @override
  bool didPop(void result) {
    final popped = super.didPop(result);
    if (popped) {
      onPopped();
    }
    return popped;
  }

  @override
  void dispose() {
    onPopped();
    super.dispose();
  }
}

Offset _shadowAnchorOffset(
  AdwPopoverAnchor childAnchor,
  EdgeInsets shadowInsets,
) {
  final double dx = switch (childAnchor) {
    AdwPopoverAnchor.topLeft ||
    AdwPopoverAnchor.left ||
    AdwPopoverAnchor.bottomLeft =>
      -shadowInsets.left,
    AdwPopoverAnchor.topRight ||
    AdwPopoverAnchor.right ||
    AdwPopoverAnchor.bottomRight =>
      shadowInsets.right,
    AdwPopoverAnchor.top ||
    AdwPopoverAnchor.center ||
    AdwPopoverAnchor.bottom =>
      0.0,
  };
  final double dy = switch (childAnchor) {
    AdwPopoverAnchor.topLeft ||
    AdwPopoverAnchor.top ||
    AdwPopoverAnchor.topRight =>
      -shadowInsets.top,
    AdwPopoverAnchor.bottomLeft ||
    AdwPopoverAnchor.bottom ||
    AdwPopoverAnchor.bottomRight =>
      shadowInsets.bottom,
    AdwPopoverAnchor.left ||
    AdwPopoverAnchor.center ||
    AdwPopoverAnchor.right =>
      0.0,
  };
  return Offset(dx, dy);
}

class _AdwPopoverPlacement {
  double? arrowCenterX;
  double? arrowCenterY;
  bool _disposed = false;
  final ValueNotifier<AdwPopoverArrowSide?> resolvedArrowSide =
      ValueNotifier<AdwPopoverArrowSide?>(null);
  final _ArrowRepaintNotifier arrowRepaint = _ArrowRepaintNotifier();

  void updateArrowSide(AdwPopoverArrowSide? side) {
    if (_disposed || resolvedArrowSide.value == side) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        resolvedArrowSide.value = side;
      }
    });
  }

  void notifyArrowRepaint() {
    if (!_disposed) {
      arrowRepaint.notify();
    }
  }

  void dispose() {
    _disposed = true;
    resolvedArrowSide.dispose();
    arrowRepaint.dispose();
  }
}

class _ArrowRepaintNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

class _AdwPopoverPlacementScope extends InheritedWidget {
  final _AdwPopoverPlacement placement;

  const _AdwPopoverPlacementScope({
    required this.placement,
    required super.child,
  });

  static _AdwPopoverPlacement? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_AdwPopoverPlacementScope>()
        ?.placement;
  }

  @override
  bool updateShouldNotify(covariant _AdwPopoverPlacementScope oldWidget) {
    return placement != oldWidget.placement;
  }
}

class _AdwOverlayPopoverPositioner extends StatelessWidget {
  final Rect anchorRect;
  final AdwPopoverAnchor parentAnchor;
  final AdwPopoverAnchor childAnchor;
  final Offset offset;
  final _AdwPopoverPlacement placement;
  final Widget child;

  const _AdwOverlayPopoverPositioner({
    required this.anchorRect,
    required this.parentAnchor,
    required this.childAnchor,
    required this.offset,
    required this.placement,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final EdgeInsets safePadding = MediaQuery.viewPaddingOf(context);
    return CustomSingleChildLayout(
      delegate: _OverlayPopoverLayoutDelegate(
        anchorRect: anchorRect,
        parentAnchor: parentAnchor,
        childAnchor: childAnchor,
        offset: offset,
        bottomInset: bottomInset,
        safePadding: safePadding,
        placement: placement,
      ),
      child: child,
    );
  }
}

class _OverlayPopoverLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect anchorRect;
  final AdwPopoverAnchor parentAnchor;
  final AdwPopoverAnchor childAnchor;
  final Offset offset;
  final double bottomInset;
  final EdgeInsets safePadding;
  final _AdwPopoverPlacement? placement;

  _OverlayPopoverLayoutDelegate({
    required this.anchorRect,
    required this.parentAnchor,
    required this.childAnchor,
    required this.offset,
    this.bottomInset = 0.0,
    this.safePadding = EdgeInsets.zero,
    this.placement,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final double effectiveBottom = math.max(safePadding.bottom, bottomInset);
    return BoxConstraints(
      maxWidth: math.max(
        0.0,
        constraints.maxWidth - safePadding.horizontal - 16,
      ),
      maxHeight: math.max(
        0.0,
        constraints.maxHeight - safePadding.top - effectiveBottom - 16,
      ),
    );
  }

  Offset _anchorPoint(Rect rect, AdwPopoverAnchor anchor) {
    return switch (anchor) {
      AdwPopoverAnchor.topLeft => rect.topLeft,
      AdwPopoverAnchor.top => rect.topCenter,
      AdwPopoverAnchor.topRight => rect.topRight,
      AdwPopoverAnchor.left => rect.centerLeft,
      AdwPopoverAnchor.center => rect.center,
      AdwPopoverAnchor.right => rect.centerRight,
      AdwPopoverAnchor.bottomLeft => rect.bottomLeft,
      AdwPopoverAnchor.bottom => rect.bottomCenter,
      AdwPopoverAnchor.bottomRight => rect.bottomRight,
    };
  }

  Offset _childOffset(Size size, AdwPopoverAnchor anchor) {
    return switch (anchor) {
      AdwPopoverAnchor.topLeft => Offset.zero,
      AdwPopoverAnchor.top => Offset(-size.width / 2, 0),
      AdwPopoverAnchor.topRight => Offset(-size.width, 0),
      AdwPopoverAnchor.left => Offset(0, -size.height / 2),
      AdwPopoverAnchor.center => Offset(-size.width / 2, -size.height / 2),
      AdwPopoverAnchor.right => Offset(-size.width, -size.height / 2),
      AdwPopoverAnchor.bottomLeft => Offset(0, -size.height),
      AdwPopoverAnchor.bottom => Offset(-size.width / 2, -size.height),
      AdwPopoverAnchor.bottomRight => Offset(-size.width, -size.height),
    };
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const double margin = 8.0;
    final double minLeft = safePadding.left + margin;
    final double maxRight = size.width - safePadding.right - margin;
    final double minTop = safePadding.top + margin;
    final double effectiveBottom = math.max(safePadding.bottom, bottomInset);
    final double maxBottom = size.height - effectiveBottom - margin;

    final raw = _anchorPoint(anchorRect, parentAnchor) +
        _childOffset(childSize, childAnchor) +
        offset;

    double dx = raw.dx;
    double dy = raw.dy;
    final double dxGap = offset.dx.abs();
    final double dyGap = offset.dy.abs();
    AdwPopoverArrowSide? flippedSide;

    final bool isHorizontal = parentAnchor == AdwPopoverAnchor.left ||
        parentAnchor == AdwPopoverAnchor.right;
    if (isHorizontal) {
      if (dx + childSize.width > maxRight &&
          anchorRect.left - childSize.width - dxGap >= minLeft) {
        dx = anchorRect.left - childSize.width - dxGap;
        flippedSide = AdwPopoverArrowSide.right;
      } else if (dx < minLeft &&
          anchorRect.right + childSize.width + dxGap <= maxRight) {
        dx = anchorRect.right + dxGap;
        flippedSide = AdwPopoverArrowSide.left;
      }
    } else {
      if (dy + childSize.height > maxBottom &&
          anchorRect.top - childSize.height - dyGap >= minTop) {
        dy = anchorRect.top - childSize.height - dyGap;
        flippedSide = AdwPopoverArrowSide.bottom;
      } else if (dy < minTop &&
          anchorRect.bottom + childSize.height + dyGap <= maxBottom) {
        dy = anchorRect.bottom + dyGap;
        flippedSide = AdwPopoverArrowSide.top;
      }
    }

    dx = dx.clamp(
      minLeft,
      math.max(minLeft, maxRight - childSize.width),
    );
    dy = dy.clamp(
      minTop,
      math.max(minTop, maxBottom - childSize.height),
    );
    if (placement != null) {
      placement!.arrowCenterX = anchorRect.center.dx - dx;
      placement!.arrowCenterY = anchorRect.center.dy - dy;
      placement!.updateArrowSide(flippedSide);
    }
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _OverlayPopoverLayoutDelegate oldDelegate) {
    return anchorRect != oldDelegate.anchorRect ||
        parentAnchor != oldDelegate.parentAnchor ||
        childAnchor != oldDelegate.childAnchor ||
        offset != oldDelegate.offset ||
        bottomInset != oldDelegate.bottomInset ||
        safePadding != oldDelegate.safePadding;
  }
}

/// Which edge of an [AdwPopoverSurface] displays the pointer triangle.
///
/// {@category Overlays}
enum AdwPopoverArrowSide {
  /// Renders a plain rounded popover without a pointer triangle.
  none,

  /// Renders the pointer triangle on the top edge (pointing upward to the anchor).
  top,

  /// Renders the pointer triangle on the bottom edge (pointing downward to the anchor).
  bottom,

  /// Renders the pointer triangle on the left edge (pointing left to the anchor).
  left,

  /// Renders the pointer triangle on the right edge (pointing right to the anchor).
  right,
}

/// Styled Libadwaita popover container (`popover.background > contents`).
///
/// Usually returned from [showAdwPopover]'s `builder` to host
/// [AdwPopoverMenuItem] and [AdwPopoverDivider] children or custom controls.
///
/// ```dart
/// AdwPopoverSurface(
///   arrowSide: AdwPopoverArrowSide.top,
///   child: Column(
///     mainAxisSize: MainAxisSize.min,
///     children: [
///       AdwPopoverMenuItem(label: 'Preferences', onTap: () {}),
///       AdwPopoverMenuItem(label: 'About', onTap: () {}),
///     ],
///   ),
/// )
/// ```
///
/// See also:
///
/// * [showAdwPopover], function that positions and displays a popover.
/// * [AdwContextMenu], for right-click / long-press context menus.
///
/// {@category Overlays}
class AdwPopoverSurface extends StatelessWidget {
  /// Content displayed inside the popover surface.
  final Widget child;

  /// Internal padding around [child]. Defaults to `EdgeInsets.all(6)`.
  final EdgeInsetsGeometry padding;

  /// Edge on which the pointer arrow triangle is drawn.
  /// Defaults to [AdwPopoverArrowSide.none].
  final AdwPopoverArrowSide arrowSide;

  /// Base width of the pointer triangle in logical pixels. Defaults to `18.0`.
  final double arrowWidth;

  /// Height of the pointer triangle in logical pixels. Defaults to `9.0`.
  final double arrowHeight;

  /// Optional explicit horizontal center offset for the arrow triangle.
  final double? arrowOffset;

  /// Whether to render with translucent dark `.osd` styling. Defaults to `false`.
  final bool isOsd;

  /// Creates a styled Libadwaita popover surface.
  const AdwPopoverSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(6),
    this.arrowSide = AdwPopoverArrowSide.none,
    this.arrowWidth = 18.0,
    this.arrowHeight = 9.0,
    this.arrowOffset,
    this.isOsd = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final effectiveBg =
        isOsd ? theme.colors.osdBackground : theme.colors.popoverBackground;
    final effectiveFg =
        isOsd ? theme.colors.osdForeground : theme.colors.popoverForeground;

    final content = _AdwPopoverMenuScope(
      isOsd: isOsd,
      child: DefaultTextStyle(
        style: theme.typography.body.copyWith(
          color: effectiveFg,
        ),
        child: child,
      ),
    );

    if (arrowSide == AdwPopoverArrowSide.none) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: effectiveBg,
          borderRadius: BorderRadius.circular(AdwMetrics.cardRadius),
          border: theme.colors.isHighContrast
              ? Border.all(color: theme.colors.borderColor, width: 1.0)
              : (isOsd
                  ? Border.all(color: theme.colors.osdBorderColor, width: 1.0)
                  : null),
          boxShadow: theme.colors.popoverShadows,
        ),
        child: content,
      );
    }

    final placement = _AdwPopoverPlacementScope.maybeOf(context);

    Widget buildWithArrowSide(AdwPopoverArrowSide effectiveArrowSide) {
      final arrowInset = EdgeInsets.only(
        top: effectiveArrowSide == AdwPopoverArrowSide.top ? arrowHeight : 0,
        bottom:
            effectiveArrowSide == AdwPopoverArrowSide.bottom ? arrowHeight : 0,
        left: effectiveArrowSide == AdwPopoverArrowSide.left ? arrowHeight : 0,
        right:
            effectiveArrowSide == AdwPopoverArrowSide.right ? arrowHeight : 0,
      );

      return CustomPaint(
        painter: _AdwPopoverSurfacePainter(
          backgroundColor: effectiveBg,
          borderColor: theme.colors.isHighContrast
              ? theme.colors.borderColor
              : (isOsd ? theme.colors.osdBorderColor : null),
          shadowAmbientColor: theme.colors.popoverShadowAmbientColor,
          shadowKeyColor: theme.colors.popoverShadowKeyColor,
          radius: AdwMetrics.cardRadius,
          arrowSide: effectiveArrowSide,
          arrowWidth: arrowWidth,
          arrowHeight: arrowHeight,
          arrowOffset: arrowOffset,
          placement: placement,
        ),
        child: Padding(
          padding: arrowInset,
          child: Padding(
            padding: padding,
            child: content,
          ),
        ),
      );
    }

    if (placement == null) {
      return buildWithArrowSide(arrowSide);
    }

    return ValueListenableBuilder<AdwPopoverArrowSide?>(
      valueListenable: placement.resolvedArrowSide,
      builder: (context, overriddenSide, _) {
        return buildWithArrowSide(overriddenSide ?? arrowSide);
      },
    );
  }
}

class _AdwPopoverSurfacePainter extends CustomPainter {
  final Color backgroundColor;
  final Color? borderColor;
  final Color shadowAmbientColor;
  final Color shadowKeyColor;
  final double radius;
  final AdwPopoverArrowSide arrowSide;
  final double arrowWidth;
  final double arrowHeight;
  final double? arrowOffset;
  final _AdwPopoverPlacement? placement;

  _AdwPopoverSurfacePainter({
    required this.backgroundColor,
    this.borderColor,
    required this.shadowAmbientColor,
    required this.shadowKeyColor,
    required this.radius,
    required this.arrowSide,
    required this.arrowWidth,
    required this.arrowHeight,
    this.arrowOffset,
    this.placement,
  }) : super(repaint: placement?.arrowRepaint);

  Path _buildPath(Size size) {
    final topInset = arrowSide == AdwPopoverArrowSide.top ? arrowHeight : 0.0;
    final bottomInset =
        arrowSide == AdwPopoverArrowSide.bottom ? arrowHeight : 0.0;
    final leftInset = arrowSide == AdwPopoverArrowSide.left ? arrowHeight : 0.0;
    final rightInset =
        arrowSide == AdwPopoverArrowSide.right ? arrowHeight : 0.0;
    final bodyRect = Rect.fromLTRB(
      leftInset,
      topInset,
      size.width - rightInset,
      size.height - bottomInset,
    );

    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(bodyRect, Radius.circular(radius)));

    final halfW = arrowWidth / 2;
    final double rawCenterX =
        arrowOffset ?? placement?.arrowCenterX ?? (size.width / 2);
    final double minCenterX = leftInset + radius + halfW + 2.0;
    final double maxCenterX =
        math.max(minCenterX, size.width - rightInset - radius - halfW - 2.0);
    final double centerX = rawCenterX.clamp(minCenterX, maxCenterX);
    final double rawCenterY =
        arrowOffset ?? placement?.arrowCenterY ?? (size.height / 2);
    final double minCenterY = topInset + radius + halfW + 2.0;
    final double maxCenterY =
        math.max(minCenterY, size.height - bottomInset - radius - halfW - 2.0);
    final double centerY = rawCenterY.clamp(minCenterY, maxCenterY);
    if (arrowSide == AdwPopoverArrowSide.top) {
      final arrowPath = Path()
        ..moveTo(centerX - halfW, topInset + 1)
        ..lineTo(centerX, 0)
        ..lineTo(centerX + halfW, topInset + 1)
        ..close();
      return Path.combine(PathOperation.union, path, arrowPath);
    } else if (arrowSide == AdwPopoverArrowSide.bottom) {
      final baseY = size.height - bottomInset - 1;
      final arrowPath = Path()
        ..moveTo(centerX - halfW, baseY)
        ..lineTo(centerX, size.height)
        ..lineTo(centerX + halfW, baseY)
        ..close();
      return Path.combine(PathOperation.union, path, arrowPath);
    } else if (arrowSide == AdwPopoverArrowSide.left) {
      final arrowPath = Path()
        ..moveTo(leftInset + 1, centerY - halfW)
        ..lineTo(0, centerY)
        ..lineTo(leftInset + 1, centerY + halfW)
        ..close();
      return Path.combine(PathOperation.union, path, arrowPath);
    } else if (arrowSide == AdwPopoverArrowSide.right) {
      final baseX = size.width - rightInset - 1;
      final arrowPath = Path()
        ..moveTo(baseX, centerY - halfW)
        ..lineTo(size.width, centerY)
        ..lineTo(baseX, centerY + halfW)
        ..close();
      return Path.combine(PathOperation.union, path, arrowPath);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildPath(size);

    // Outer ambient shadow (0 2px 14px 3px rgb(0 0 0 / 5%))
    canvas.drawPath(
      path.shift(const Offset(0, 2)),
      Paint()
        ..color = shadowAmbientColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );

    // Key shadow (0 1px 5px 1px rgb(0 0 0 / 9%))
    canvas.drawPath(
      path.shift(const Offset(0, 1)),
      Paint()
        ..color = shadowKeyColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );

    // Subtle 1px rim (0 0 0 1px rgb(0 0 0 / 5%))
    canvas.drawPath(
      path,
      Paint()
        ..color = shadowAmbientColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Popover surface fill
    canvas.drawPath(
      path,
      Paint()
        ..color = backgroundColor
        ..style = PaintingStyle.fill,
    );

    if (borderColor != null) {
      canvas.drawPath(
        path,
        Paint()
          ..color = borderColor!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AdwPopoverSurfacePainter oldDelegate) {
    return backgroundColor != oldDelegate.backgroundColor ||
        borderColor != oldDelegate.borderColor ||
        shadowAmbientColor != oldDelegate.shadowAmbientColor ||
        shadowKeyColor != oldDelegate.shadowKeyColor ||
        radius != oldDelegate.radius ||
        arrowSide != oldDelegate.arrowSide ||
        arrowWidth != oldDelegate.arrowWidth ||
        arrowHeight != oldDelegate.arrowHeight ||
        arrowOffset != oldDelegate.arrowOffset ||
        placement != oldDelegate.placement;
  }
}

class _AdwPopoverMenuScope extends StatefulWidget {
  final bool isOsd;
  final Widget child;

  const _AdwPopoverMenuScope({
    this.isOsd = false,
    required this.child,
  });

  static _AdwPopoverMenuScopeData? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_AdwPopoverMenuScopeData>();
  }

  @override
  State<_AdwPopoverMenuScope> createState() => _AdwPopoverMenuScopeState();
}

class _AdwPopoverMenuScopeState extends State<_AdwPopoverMenuScope> {
  final ValueNotifier<Object?> _highlightedToken = ValueNotifier<Object?>(null);

  @override
  void dispose() {
    _highlightedToken.dispose();
    super.dispose();
  }

  bool _claimInitial(Object token) {
    _highlightedToken.value ??= token;
    return _highlightedToken.value == token;
  }

  void _setHighlighted(Object token) {
    if (_highlightedToken.value != token) {
      _highlightedToken.value = token;
    }
  }

  void _clearHighlighted(Object token) {
    if (_highlightedToken.value == token) {
      _highlightedToken.value = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AdwPopoverMenuScopeData(
      isOsd: widget.isOsd,
      highlightedTokenListenable: _highlightedToken,
      claimInitial: _claimInitial,
      setHighlighted: _setHighlighted,
      clearHighlighted: _clearHighlighted,
      child: widget.child,
    );
  }
}

class _AdwPopoverMenuScopeData extends InheritedWidget {
  final bool isOsd;
  final ValueNotifier<Object?> highlightedTokenListenable;
  final bool Function(Object token) claimInitial;
  final void Function(Object token) setHighlighted;
  final void Function(Object token) clearHighlighted;

  const _AdwPopoverMenuScopeData({
    required this.isOsd,
    required this.highlightedTokenListenable,
    required this.claimInitial,
    required this.setHighlighted,
    required this.clearHighlighted,
    required super.child,
  });

  Object? get highlightedToken => highlightedTokenListenable.value;

  @override
  bool updateShouldNotify(covariant _AdwPopoverMenuScopeData oldWidget) {
    return isOsd != oldWidget.isOsd ||
        highlightedTokenListenable != oldWidget.highlightedTokenListenable;
  }
}

/// Selectable menu item inside an [AdwPopoverSurface].
///
/// {@category Overlays}
class AdwPopoverMenuItem extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;
  final bool isHighlighted;
  final bool enabled;
  final bool? checked;
  final ValueChanged<bool>? onHoverChanged;

  const AdwPopoverMenuItem({
    super.key,
    required this.label,
    this.onTap,
    this.leading,
    this.trailing,
    this.isHighlighted = false,
    this.enabled = true,
    this.checked,
    this.onHoverChanged,
  });

  @override
  State<AdwPopoverMenuItem> createState() => _AdwPopoverMenuItemState();
}

class _AdwPopoverMenuItemState extends State<AdwPopoverMenuItem> {
  final Object _itemToken = Object();
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final menuScope = _AdwPopoverMenuScope.maybeOf(context);
    final isOsd = menuScope?.isOsd ?? false;
    final isEnabled = widget.enabled && widget.onTap != null;
    final isHighlighted = widget.isHighlighted;
    final fgColor =
        isOsd ? theme.colors.osdForeground : theme.colors.popoverForeground;
    final hoverFill = isOsd
        ? theme.colors.osdFlatHoverBackground
        : theme.colors.popoverItemHoverColor;
    final activeFill =
        isOsd ? theme.colors.osdFlatActiveBackground : theme.colors.activeColor;
    final focusColor = isOsd
        ? theme.colors.osdFocusBorderColor
        : theme.colors.focusBorderColor;
    final highContrastBorder =
        isOsd ? theme.colors.osdBorderColor : theme.colors.borderColor;

    Color bg = hoverFill.withValues(alpha: 0.0);
    if (isEnabled) {
      if (_isPressed) {
        bg = activeFill;
      } else if (_isHovered || _isFocused || isHighlighted) {
        bg = hoverFill;
      }
    }

    return Semantics(
      button: isEnabled,
      enabled: isEnabled,
      checked: widget.checked,
      label: widget.label,
      onTap: isEnabled ? widget.onTap : null,
      child: FocusableActionDetector(
        enabled: isEnabled,
        mouseCursor:
            isEnabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowHoverHighlight: (hovered) {
          if (!isEnabled) return;
          if (_isHovered != hovered) {
            setState(() {
              _isHovered = hovered;
              if (!hovered) _isPressed = false;
            });
            if (hovered) {
              menuScope?.setHighlighted(_itemToken);
            } else {
              menuScope?.clearHighlighted(_itemToken);
            }
            widget.onHoverChanged?.call(hovered);
          }
        },
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) {
            setState(() => _isFocused = focused);
          }
        },
        actions: isEnabled
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onTap?.call();
                    return null;
                  },
                ),
              }
            : const <Type, Action<Intent>>{},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown:
              isEnabled ? (_) => setState(() => _isPressed = true) : null,
          onTapUp: isEnabled ? (_) => setState(() => _isPressed = false) : null,
          onTapCancel:
              isEnabled ? () => setState(() => _isPressed = false) : null,
          onTap: isEnabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
            curve: AdwCurves.standard,
            alignment: AlignmentDirectional.centerStart,
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(9.0),
            ),
            foregroundDecoration: _isFocused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(9.0),
                    border: Border.all(
                      color: focusColor,
                      width: 2.0,
                    ),
                  )
                : (theme.colors.isHighContrast &&
                        isEnabled &&
                        (_isHovered || _isPressed))
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(9.0),
                        border: Border.all(
                          color: highContrastBorder,
                          width: 1.0,
                        ),
                      )
                    : null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.leading != null) ...[
                  IconTheme(
                    data: IconThemeData(
                      color:
                          isEnabled ? fgColor : fgColor.withValues(alpha: 0.45),
                      size: 16.0,
                    ),
                    child: widget.leading!,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textHeightBehavior: const TextHeightBehavior(
                      applyHeightToFirstAscent: false,
                      applyHeightToLastDescent: false,
                    ),
                    style: theme.typography.body.copyWith(
                      height: 1.0,
                      leadingDistribution: TextLeadingDistribution.even,
                      color:
                          isEnabled ? fgColor : fgColor.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                if (widget.trailing != null) ...[
                  const SizedBox(width: 12),
                  IconTheme(
                    data: IconThemeData(
                      color:
                          isEnabled ? fgColor : fgColor.withValues(alpha: 0.45),
                      size: 16.0,
                    ),
                    child: widget.trailing!,
                  ),
                ] else if (widget.checked == true) ...[
                  const SizedBox(width: 12),
                  CustomPaint(
                    size: const Size(14, 14),
                    painter: AdwCheckGlyphPainter(
                      strokeWidth: 1.8,
                      color:
                          isEnabled ? fgColor : fgColor.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Radio-selectable menu item inside an [AdwPopoverSurface], matching
/// GNOME Libadwaita's monochrome `GtkPopoverMenu` radio indicator.
///
/// {@category Overlays}
class AdwPopoverRadioItem extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool isHighlighted;
  final ValueChanged<bool>? onHoverChanged;

  const AdwPopoverRadioItem({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.trailing,
    this.isHighlighted = false,
    this.onHoverChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final isOsd = _AdwPopoverMenuScope.maybeOf(context)?.isOsd ?? false;
    final fg =
        isOsd ? theme.colors.osdForeground : theme.colors.popoverForeground;
    final isEnabled = onTap != null;
    final ringColor = fg.withValues(alpha: isEnabled ? 0.35 : 0.2);
    final dotColor = isEnabled ? fg : fg.withValues(alpha: 0.45);

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: AdwPopoverMenuItem(
        label: label,
        onTap: onTap,
        trailing: trailing,
        isHighlighted: isHighlighted,
        onHoverChanged: onHoverChanged,
        leading: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ringColor, width: 1.25),
          ),
          child: selected
              ? Center(
                  child: Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor,
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// Horizontal separator inside an [AdwPopoverSurface].
///
/// {@category Overlays}
class AdwPopoverDivider extends StatelessWidget {
  const AdwPopoverDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final isOsd = _AdwPopoverMenuScope.maybeOf(context)?.isOsd ?? false;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        height: 1,
        color: isOsd ? theme.colors.osdBorderColor : theme.colors.borderColor,
      ),
    );
  }
}
