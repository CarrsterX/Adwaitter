import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform, kIsWeb;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/widgets.dart';

import '../navigation/adw_navigation_transition.dart';
import '../overlays/adw_popover_anchor.dart';
import 'adw_window.dart';

/// Initial placement strategy for native secondary desktop windows opened via
/// [AdwSubWindowManager.openWindow].
///
/// {@category Layout}
enum AdwWindowPosition {
  /// Centers the secondary window over its parent window, falling back to the
  /// monitor work area if the parent is unavailable or minimized.
  centerOnParent,

  /// Centers the secondary window on the active monitor work area.
  centerOnScreen,

  /// Lets the host operating system or compositor choose the initial position.
  systemDefault,

  /// Places the secondary window at the explicit logical screen coordinates
  /// supplied via `position`.
  custom,
}

/// Builder signature for content hosted inside a native secondary [AdwWindow]
/// or fallback additional screen on unsupported platforms.
typedef AdwSubWindowBuilder = Widget Function(
  BuildContext context,
  AdwSubWindowHandle window,
);

/// Platform-provided handle to a native OS secondary window backing an
/// [AdwSubWindowHandle].
///
/// Implemented by `libadwaitter`'s native desktop windowing delegate.
///
/// {@category Layout}
abstract class AdwNativeSubWindow {
  int get viewId;
  String get title;
  bool get isDestroyed;
  bool get isReady => true;
  void setTitle(String title);
  void activate();
  void destroy();
  Widget buildView({required Key key, required Widget child});
}

/// Platform-provided handle to a native OS floating popup window (for example
/// Linux `GTK_WINDOW_POPUP`).
///
/// Implemented by `libadwaitter`'s native desktop windowing delegate.
///
/// {@category Layout}
abstract class AdwNativePopupHandle {
  int get viewId;
  bool get isDestroyed;
  bool get isReady => true;
  void destroy();
  Widget buildView({required Key key, required Widget child});
}

/// Placement update callback fired when a native floating popup window reports
/// updated coordinates relative to its parent window.
///
/// {@category Layout}
typedef AdwNativePopupPlacementCallback = void Function({
  required Offset offsetFromParent,
  required Offset parentViewOrigin,
});

/// Optional platform delegate enabling native desktop multi-window and
/// floating popup windows (Linux GTK3 / Windows Win32) in
/// [AdwSubWindowManager] and `showAdwPopover`.
///
/// Registered automatically by `libadwaitter`. When `null`, `adwaitter` uses
/// its built-in pure-Flutter in-app route and overlay fallbacks across all
/// platforms.
///
/// {@category Layout}
abstract class AdwNativeWindowingDelegate {
  bool get isNativeLinuxSupported;
  bool get isNativeWindowsSupported;
  bool get isRootWindowRegistered;

  void ensureInitialized();

  Future<bool> ensureRootWindowRegistered();

  ({AdwNativeSubWindow window, AdwWindowController controller})?
      createSubWindow({
    required Size size,
    required BoxConstraints? constraints,
    required String title,
    required int? parentViewId,
    required AdwWindowPosition initialPosition,
    required Offset? position,
    required VoidCallback onClosedBySystem,
    required VoidCallback onCloseRequested,
  });

  ({AdwNativePopupHandle handle, VoidCallback disposePlacement})?
      createPopupWindow({
    required BuildContext context,
    required Rect anchorRect,
    required AdwPopoverAnchor parentAnchor,
    required AdwPopoverAnchor childAnchor,
    required Offset offset,
    required BoxConstraints constraints,
    required VoidCallback onDestroyed,
    required AdwNativePopupPlacementCallback onPlacementChanged,
  });
}

/// Active handle to a secondary window (native on Linux and Windows when a
/// native windowing delegate is active, or an additional pushed screen on
/// other platforms) managed by [AdwSubWindowManager].
///
/// {@category Layout}
class AdwSubWindowHandle {
  final AdwNativeSubWindow? _nativeWindow;
  final AdwWindowController adwController;
  final ValueNotifier<BorderRadius> borderRadiusNotifier =
      ValueNotifier<BorderRadius>(BorderRadius.zero);
  final AdwSubWindowBuilder builder;
  final VoidCallback? onClosed;
  final int _fallbackViewId;
  String _title;
  Route<void>? _fallbackRoute;
  bool _isClosed = false;

  AdwSubWindowHandle._({
    required AdwNativeSubWindow? nativeWindow,
    required this.adwController,
    required this.builder,
    required int fallbackViewId,
    String title = '',
    this.onClosed,
  })  : _nativeWindow = nativeWindow,
        _fallbackViewId = fallbackViewId,
        _title = title;

  bool get isNativeWindow => _nativeWindow != null;

  bool get isNativeWindowReady =>
      _nativeWindow != null &&
      !_nativeWindow!.isDestroyed &&
      _nativeWindow!.isReady;

  bool get isClosed => _isClosed;

  int get viewId => _nativeWindow?.viewId ?? _fallbackViewId;

  String get title {
    final nativeWindow = _nativeWindow;
    if (!_isClosed && nativeWindow != null && !nativeWindow.isDestroyed) {
      return nativeWindow.title;
    }
    return _title;
  }

  void setTitle(String title) {
    _title = title;
    final nativeWindow = _nativeWindow;
    if (!_isClosed && nativeWindow != null && !nativeWindow.isDestroyed) {
      nativeWindow.setTitle(title);
    }
  }

  void activate() {
    final nativeWindow = _nativeWindow;
    if (!_isClosed && nativeWindow != null && !nativeWindow.isDestroyed) {
      nativeWindow.activate();
    }
  }

  void close() {
    AdwSubWindowManager.instance.closeWindow(this);
  }
}

/// Entry for a native floating popup window managed by [AdwSubWindowManager].
class AdwPopupWindowEntry {
  final AdwNativePopupHandle handle;
  final Widget child;
  final VoidCallback onDismiss;

  AdwPopupWindowEntry({
    required this.handle,
    required this.child,
    required this.onDismiss,
  });
}

class _ScreenWindowController implements AdwWindowController {
  final VoidCallback onClose;

  _ScreenWindowController({required this.onClose});

  @override
  bool get isMaximized => true;

  @override
  bool get isFullscreen => false;

  @override
  bool get isTiled => false;

  @override
  bool get isHidden => false;

  @override
  bool get isActive => true;

  @override
  ValueListenable<bool>? get activeListenable => null;

  @override
  Listenable? get windowStateListenable => null;

  @override
  ValueListenable<bool>? get maximizeButtonHoveredListenable => null;

  @override
  ValueListenable<bool>? get maximizeButtonPressedListenable => null;

  @override
  void setMaximizeButtonRect(Rect? physicalRect, {Object? owner}) {}

  @override
  void close() => onClose();

  @override
  void minimize() {}

  @override
  void maximize() {}

  @override
  void toggleFullscreen() {}

  @override
  void setFullscreen(bool fullscreen) {}

  @override
  void setShadowMargin(int margin) {}

  @override
  void startDragging() {}

  @override
  void beginResizeDrag(AdwWindowEdge edge) {}

  @override
  void dispose() {}
}

/// Manages secondary desktop windows (native on Linux and Windows when
/// [nativeWindowingEnabled] is `true` and a [nativeWindowingDelegate] is
/// registered) and native Linux popup windows, automatically falling back to
/// additional in-app screens ([AdwNavigationPageRoute]) by default and on
/// other platforms.
///
/// {@category Layout}
class AdwSubWindowManager extends ChangeNotifier {
  AdwSubWindowManager._();

  /// Shared singleton manager instance.
  static final AdwSubWindowManager instance = AdwSubWindowManager._();

  /// Root navigator key used for fallback in-app screens when native
  /// multi-window is unavailable.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final List<AdwSubWindowHandle> _windows = <AdwSubWindowHandle>[];
  final List<AdwPopupWindowEntry> _popups = <AdwPopupWindowEntry>[];

  int _nextFallbackViewId = -1;
  static AdwNativeWindowingDelegate? _nativeWindowingDelegate;
  static bool _nativeWindowingUnavailable = false;

  /// Optional platform delegate enabling native desktop multi-window and
  /// floating popup windows (registered automatically by `libadwaitter`).
  static AdwNativeWindowingDelegate? get nativeWindowingDelegate =>
      _nativeWindowingDelegate;

  static set nativeWindowingDelegate(AdwNativeWindowingDelegate? value) {
    _nativeWindowingDelegate = value;
    _nativeWindowingUnavailable = false;
  }

  /// Whether experimental native desktop multi-window and popup windowing is
  /// enabled on Linux and Windows.
  ///
  /// Defaults to `false` to prioritize runtime stability. When `false` (or
  /// when [nativeWindowingDelegate] is `null`), secondary windows and popovers
  /// use the same in-app route and overlay fallbacks as Android, iOS, macOS,
  /// and Web.
  static bool nativeWindowingEnabled = false;

  List<AdwSubWindowHandle> get windows =>
      List<AdwSubWindowHandle>.unmodifiable(_windows);

  bool get isRootWindowRegistered =>
      _nativeWindowingDelegate?.isRootWindowRegistered ?? false;

  static bool get isNativeLinuxWindowingSupported =>
      nativeWindowingEnabled &&
      !_nativeWindowingUnavailable &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.linux &&
      (_nativeWindowingDelegate?.isNativeLinuxSupported ?? false);

  static bool get isNativeWindowsWindowingSupported =>
      nativeWindowingEnabled &&
      !_nativeWindowingUnavailable &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.windows &&
      (_nativeWindowingDelegate?.isNativeWindowsSupported ?? false);

  static bool get isNativeDesktopWindowingSupported =>
      isNativeLinuxWindowingSupported || isNativeWindowsWindowingSupported;

  /// Ensures the registered desktop windowing delegate is initialized when
  /// [nativeWindowingEnabled] is `true`.
  static void ensureInitialized() {
    if (!isNativeDesktopWindowingSupported) return;
    try {
      _nativeWindowingDelegate?.ensureInitialized();
    } catch (_) {
      _nativeWindowingUnavailable = true;
    }
  }

  /// Ensures the primary Linux GTK window (`viewId == 0`) is registered so
  /// native popup windows can anchor to it.
  Future<bool> ensureRootWindowRegistered() async {
    if (!isNativeLinuxWindowingSupported) return false;
    final delegate = _nativeWindowingDelegate;
    if (delegate == null) return false;
    return delegate.ensureRootWindowRegistered();
  }

  /// Opens a secondary [AdwWindow]. On Linux and Windows with an active native
  /// windowing delegate this creates a native OS window; otherwise it pushes
  /// an additional full screen onto the app's root navigator.
  AdwSubWindowHandle openWindow({
    Size size = const Size(800, 600),
    BoxConstraints? constraints = const BoxConstraints(
      minWidth: 360,
      minHeight: 294,
    ),
    String title = '',
    int? parentViewId = 0,
    AdwWindowPosition initialPosition = AdwWindowPosition.centerOnParent,
    Offset? position,
    BuildContext? context,
    bool delegateSafeAreaToChild = true,
    required AdwSubWindowBuilder builder,
    VoidCallback? onClosed,
  }) {
    final delegate = _nativeWindowingDelegate;
    if (isNativeDesktopWindowingSupported && delegate != null) {
      try {
        ensureInitialized();
        if (!isNativeDesktopWindowingSupported) {
          throw UnsupportedError('Native desktop windowing unavailable.');
        }

        late final AdwSubWindowHandle handle;
        final created = delegate.createSubWindow(
          size: size,
          constraints: constraints,
          title: title,
          parentViewId: parentViewId,
          initialPosition: initialPosition,
          position: position,
          onClosedBySystem: () => closeWindow(handle),
          onCloseRequested: () => closeWindow(handle),
        );
        if (created == null) {
          throw UnsupportedError('Desktop sub-window creation unavailable.');
        }

        handle = AdwSubWindowHandle._(
          nativeWindow: created.window,
          adwController: created.controller,
          fallbackViewId: created.window.viewId,
          title: title,
          builder: builder,
          onClosed: onClosed,
        );

        _windows.add(handle);
        _notifyListenersSafely();
        return handle;
      } on UnsupportedError {
        _nativeWindowingUnavailable = true;
      } catch (_) {
        // Transient creation failure: fall back for this window without
        // permanently disabling native windowing for future windows.
      }
    }

    // Fallback: present the secondary window as an additional screen.
    late final AdwSubWindowHandle handle;
    final fallbackId = _nextFallbackViewId--;
    final screenController = _ScreenWindowController(
      onClose: () => closeWindow(handle),
    );
    handle = AdwSubWindowHandle._(
      nativeWindow: null,
      adwController: screenController,
      fallbackViewId: fallbackId,
      title: title,
      builder: builder,
      onClosed: onClosed,
    );

    final nav = navigatorKey.currentState ??
        (context != null
            ? Navigator.maybeOf(context, rootNavigator: true)
            : null);
    if (nav != null) {
      final route = AdwNavigationPageRoute<void>(
        builder: (routeContext) => AdwWindow(
          controller: handle.adwController,
          showShadow: false,
          showBorder: false,
          delegateSafeAreaToChild: delegateSafeAreaToChild,
          child: handle.builder(routeContext, handle),
        ),
      );
      handle._fallbackRoute = route;
      _windows.add(handle);
      nav.push(route).whenComplete(() {
        if (!handle._isClosed) {
          handle._isClosed = true;
          _windows.remove(handle);
          handle.onClosed?.call();
          _notifyListenersSafely();
          _disposeHandleResourcesAfterFrame(handle);
        }
      });
    } else {
      _windows.add(handle);
      _notifyListenersSafely();
    }

    return handle;
  }

  void _disposeHandleResourcesAfterFrame(AdwSubWindowHandle handle) {
    void disposeResources() {
      handle.adwController.dispose();
      handle.borderRadiusNotifier.dispose();
      final nativeWin = handle._nativeWindow;
      if (nativeWin != null && !nativeWin.isDestroyed) {
        nativeWin.destroy();
      }
    }

    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle &&
        !handle.isNativeWindow &&
        handle._fallbackRoute == null) {
      disposeResources();
      return;
    }

    SchedulerBinding.instance.addPostFrameCallback((_) {
      disposeResources();
    });
  }

  /// Closes and destroys an active secondary window or pops its fallback screen.
  void closeWindow(AdwSubWindowHandle handle) {
    if (handle._isClosed) return;
    handle._isClosed = true;
    _windows.remove(handle);
    if (handle._fallbackRoute != null) {
      final route = handle._fallbackRoute!;
      handle._fallbackRoute = null;
      if (route.isCurrent) {
        route.navigator?.pop();
      } else if (route.isActive) {
        route.navigator?.removeRoute(route);
      }
    }
    handle.onClosed?.call();
    _notifyListenersSafely();
    _disposeHandleResourcesAfterFrame(handle);
  }

  bool _deferredNotifyScheduled = false;

  void _notifyListenersSafely() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_deferredNotifyScheduled) return;
      _deferredNotifyScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _deferredNotifyScheduled = false;
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  /// Schedules a listener update after an asynchronous native view finishes
  /// creation and becomes ready to mount inside `ViewCollection`.
  void notifyNativeViewReady() => _notifyListenersSafely();

  /// Dismisses all active native floating popups.
  void dismissAllPopups() {
    if (_popups.isEmpty) return;
    final copy = List<AdwPopupWindowEntry>.from(_popups);
    for (final entry in copy) {
      entry.onDismiss();
    }
  }
}

/// Package-internal list of active native floating popups.
List<AdwPopupWindowEntry> adwInternalPopups(AdwSubWindowManager manager) =>
    List<AdwPopupWindowEntry>.unmodifiable(manager._popups);

/// Package-internal registration for a native floating popup entry.
void adwInternalRegisterPopup(
  AdwSubWindowManager manager,
  AdwPopupWindowEntry entry,
) {
  manager._popups.add(entry);
  manager._notifyListenersSafely();
}

/// Package-internal removal for a native floating popup entry.
void adwInternalUnregisterPopup(
  AdwSubWindowManager manager,
  AdwPopupWindowEntry entry,
) {
  if (manager._popups.remove(entry)) {
    manager._notifyListenersSafely();
  }
}

/// Package-internal builder for a native secondary window view.
Widget adwInternalBuildWindowView({
  required AdwSubWindowHandle handle,
  required Widget child,
}) {
  AdwSubWindowManager.ensureInitialized();
  return handle._nativeWindow!.buildView(
    key: ValueKey<int>(handle.viewId),
    child: child,
  );
}

/// Package-internal builder for a native floating popup window view.
Widget adwInternalBuildPopupView({
  required AdwPopupWindowEntry entry,
  required Widget child,
}) {
  AdwSubWindowManager.ensureInitialized();
  return entry.handle.buildView(
    key: ValueKey<int>(entry.handle.viewId),
    child: child,
  );
}
