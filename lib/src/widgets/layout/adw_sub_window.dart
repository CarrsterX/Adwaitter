// ignore_for_file: invalid_use_of_internal_member, invalid_use_of_protected_member, implementation_imports

import 'dart:ui' show Display, FlutterView;

import 'package:flutter/foundation.dart'
    show
        ChangeNotifier,
        TargetPlatform,
        ValueListenable,
        defaultTargetPlatform,
        kIsWeb;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/src/foundation/_features.dart' as flutter_features;
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';

import '../navigation/adw_navigation_transition.dart';
import 'adw_sub_window_platform_stub.dart'
    if (dart.library.io) 'adw_sub_window_platform_io.dart'
    as sub_window_platform;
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

/// Active handle to a secondary window (native on Linux and Windows, or an
/// additional pushed screen on other platforms) managed by
/// [AdwSubWindowManager].
///
/// {@category Layout}
class AdwSubWindowHandle {
  final WindowController? _windowController;
  final AdwWindowController adwController;
  final ValueNotifier<BorderRadius> borderRadiusNotifier =
      ValueNotifier<BorderRadius>(BorderRadius.zero);
  final AdwSubWindowBuilder builder;
  final VoidCallback? onClosed;
  final int _fallbackViewId;
  Route<void>? _fallbackRoute;
  bool _isClosed = false;

  AdwSubWindowHandle._({
    required WindowController? windowController,
    required this.adwController,
    required this.builder,
    required int fallbackViewId,
    this.onClosed,
  })  : _windowController = windowController,
        _fallbackViewId = fallbackViewId;

  bool get isNativeWindow => _windowController != null;

  int get viewId => _windowController?.rootView.viewId ?? _fallbackViewId;

  String get title => _windowController?.title ?? '';

  void setTitle(String title) {
    final controller = _windowController;
    if (!_isClosed && controller != null && !controller.isDestroyed) {
      controller.setTitle(title);
    }
  }

  void activate() {
    final controller = _windowController;
    if (!_isClosed && controller != null && !controller.isDestroyed) {
      controller.activate();
    }
  }

  void close() {
    AdwSubWindowManager.instance.closeWindow(this);
  }
}

/// Entry for a native floating popup window managed by [AdwSubWindowManager].
class AdwPopupWindowEntry {
  final PopupWindowController controller;
  final Widget child;
  final VoidCallback onDismiss;

  AdwPopupWindowEntry({
    required this.controller,
    required this.child,
    required this.onDismiss,
  });
}

class _AdwSubWindowDelegate with WindowControllerDelegate {
  final void Function() onDestroyedCallback;

  _AdwSubWindowDelegate({required this.onDestroyedCallback});

  @override
  void onWindowCloseRequested(WindowController controller) {
    onDestroyedCallback();
  }

  @override
  void onWindowDestroyed() {
    onDestroyedCallback();
  }
}

class _RootWindowController extends WindowController {
  _RootWindowController(FlutterView view) : super.empty() {
    rootView = view;
  }

  @override
  void activate() {}

  @override
  Size get contentSize => rootView.physicalSize / rootView.devicePixelRatio;

  @override
  void destroy() {}

  @override
  bool get isActivated => true;

  @override
  bool get isDestroyed => false;

  @override
  bool get isFullscreen => false;

  @override
  bool get isMaximized => false;

  @override
  bool get isMinimized => false;

  @override
  void setConstraints(BoxConstraints constraints) {}

  @override
  void setFullscreen(bool fullscreen, {Display? display}) {}

  @override
  void setMaximized(bool maximized) {}

  @override
  void setMinimized(bool minimized) {}

  @override
  void setSize(Size size) {}

  @override
  void setTitle(String title) {}

  @override
  String get title => '';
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
}

/// Manages secondary desktop windows (native on Linux and Windows when
/// [nativeWindowingEnabled] is `true`) and native Linux popup windows using
/// Flutter's experimental multi-window engine (`ViewCollection`), and
/// automatically falls back to additional in-app screens
/// ([AdwNavigationPageRoute]) by default and on other platforms.
///
/// {@category Layout}
class AdwSubWindowManager extends ChangeNotifier {
  AdwSubWindowManager._();

  /// Shared singleton manager instance.
  static final AdwSubWindowManager instance = AdwSubWindowManager._();

  /// Root navigator key used for fallback in-app screens when native multi-window
  /// is unavailable.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final List<AdwSubWindowHandle> _windows = <AdwSubWindowHandle>[];
  final List<AdwPopupWindowEntry> _popups = <AdwPopupWindowEntry>[];

  int _nextFallbackViewId = -1;
  _RootWindowController? _rootWindowController;
  Future<bool>? _rootRegistrationFuture;
  bool _rootWindowRegistered = false;
  static bool _nativeWindowingUnavailable = false;

  /// Whether experimental native desktop multi-window and popup windowing
  /// (backed by Flutter's internal desktop windowing API) is enabled on Linux
  /// and Windows.
  ///
  /// Defaults to `false` to prioritize runtime stability and avoid activating
  /// Flutter's experimental `isWindowingEnabled` flag globally. When `false`,
  /// secondary windows and popovers use the same in-app route and overlay
  /// fallbacks as Android, iOS, macOS, and Web.
  static bool nativeWindowingEnabled = false;

  List<AdwSubWindowHandle> get windows =>
      List<AdwSubWindowHandle>.unmodifiable(_windows);

  bool get isRootWindowRegistered => _rootWindowRegistered;

  static bool get isNativeLinuxWindowingSupported =>
      nativeWindowingEnabled &&
      !_nativeWindowingUnavailable &&
      !kIsWeb &&
      sub_window_platform.isLinuxHost &&
      defaultTargetPlatform == TargetPlatform.linux &&
      WidgetsBinding.instance.platformDispatcher.engineId != null;

  static bool get isNativeWindowsWindowingSupported =>
      nativeWindowingEnabled &&
      !_nativeWindowingUnavailable &&
      !kIsWeb &&
      sub_window_platform.isWindowsHost &&
      defaultTargetPlatform == TargetPlatform.windows &&
      WidgetsBinding.instance.platformDispatcher.engineId != null;

  static bool get isNativeDesktopWindowingSupported =>
      isNativeLinuxWindowingSupported || isNativeWindowsWindowingSupported;

  /// Ensures Flutter's native desktop windowing subsystem is enabled on Linux
  /// and Windows when [nativeWindowingEnabled] is `true`.
  static void ensureInitialized() {
    if (!isNativeDesktopWindowingSupported) return;
    try {
      flutter_features.isWindowingEnabled = true;
      final binding = WidgetsBinding.instance;
      sub_window_platform.ensureDesktopWindowingOwner(binding);
      instance._ensureRootController();
      if (isNativeLinuxWindowingSupported) {
        instance.ensureRootWindowRegistered();
      }
    } catch (_) {
      _nativeWindowingUnavailable = true;
    }
  }

  void _ensureRootController() {
    final implicitView =
        WidgetsBinding.instance.platformDispatcher.implicitView;
    if (implicitView != null && _rootWindowController == null) {
      _rootWindowController = _RootWindowController(implicitView);
    }
  }

  /// Ensures the primary Linux GTK window (`viewId == 0`) is registered so
  /// native popup windows can anchor to it.
  Future<bool> ensureRootWindowRegistered() async {
    if (!isNativeLinuxWindowingSupported) return false;
    if (_rootWindowRegistered) return true;
    if (_rootRegistrationFuture != null) {
      return _rootRegistrationFuture!;
    }
    _rootRegistrationFuture = () async {
      final handles =
          await AdwNativeWindowController.getWindowHandles(viewId: 0);
      if (handles == null) return false;
      final registered = sub_window_platform.registerLinuxRootWindowHandles(
        WidgetsBinding.instance,
        windowHandle: handles.windowHandle,
        viewHandle: handles.viewHandle,
        implicitViewId:
            WidgetsBinding.instance.platformDispatcher.implicitView?.viewId,
      );
      if (!registered) return false;
      _rootWindowRegistered = true;
      return true;
    }();
    final result = await _rootRegistrationFuture!;
    if (!result) {
      _rootRegistrationFuture = null;
    }
    return result;
  }

  /// Opens a secondary [AdwWindow]. On Linux and Windows this creates a native
  /// OS window; on other platforms (or when native windowing is unavailable)
  /// it pushes an additional full screen onto the app's root navigator.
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
    if (isNativeDesktopWindowingSupported) {
      try {
        ensureInitialized();
        if (!isNativeDesktopWindowingSupported) {
          throw UnsupportedError('Native desktop windowing unavailable.');
        }

        late final AdwSubWindowHandle handle;
        final delegate = _AdwSubWindowDelegate(
          onDestroyedCallback: () {
            closeWindow(handle);
          },
        );

        final subController = isNativeLinuxWindowingSupported
            ? sub_window_platform.createLinuxSubWindow(
                binding: WidgetsBinding.instance,
                delegate: delegate,
                size: size,
                constraints: constraints,
                title: title,
                parentViewId: parentViewId,
                initialPosition: initialPosition.name,
                position: position,
              )
            : sub_window_platform.createWindowsSubWindow(
                binding: WidgetsBinding.instance,
                delegate: delegate,
                size: size,
                constraints: constraints,
                title: title,
                parentViewId: parentViewId,
                initialPosition: initialPosition.name,
                position: position,
              );
        if (subController == null) {
          throw UnsupportedError('Desktop sub-window creation unavailable.');
        }

        final adwController = AdwNativeWindowController(
          viewId: subController.rootView.viewId,
          onCloseOverride: () => closeWindow(handle),
        );

        handle = AdwSubWindowHandle._(
          windowController: subController,
          adwController: adwController,
          fallbackViewId: subController.rootView.viewId,
          builder: builder,
          onClosed: onClosed,
        );

        _windows.add(handle);
        notifyListeners();
        return handle;
      } catch (_) {
        _nativeWindowingUnavailable = true;
      }
    }

    // Fallback: present the secondary window as an additional screen.
    late final AdwSubWindowHandle handle;
    final fallbackId = _nextFallbackViewId--;
    final screenController = _ScreenWindowController(
      onClose: () => closeWindow(handle),
    );
    handle = AdwSubWindowHandle._(
      windowController: null,
      adwController: screenController,
      fallbackViewId: fallbackId,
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
          handle.borderRadiusNotifier.dispose();
          handle.onClosed?.call();
          notifyListeners();
        }
      });
    } else {
      _windows.add(handle);
      notifyListeners();
    }

    return handle;
  }

  /// Closes and destroys an active secondary window or pops its fallback screen.
  void closeWindow(AdwSubWindowHandle handle) {
    if (handle._isClosed) return;
    handle._isClosed = true;
    _windows.remove(handle);
    final adwCtrl = handle.adwController;
    if (adwCtrl is AdwNativeWindowController) {
      adwCtrl.dispose();
    }
    handle.borderRadiusNotifier.dispose();
    final winCtrl = handle._windowController;
    if (winCtrl != null && !winCtrl.isDestroyed) {
      winCtrl.destroy();
    } else if (handle._fallbackRoute != null) {
      final route = handle._fallbackRoute!;
      handle._fallbackRoute = null;
      if (route.isCurrent) {
        route.navigator?.pop();
      } else if (route.isActive) {
        route.navigator?.removeRoute(route);
      }
    }
    handle.onClosed?.call();
    notifyListeners();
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

/// Package-internal Linux popup window configuration helper.
void adwInternalConfigureLinuxPopupWindow(PopupWindowController controller) {
  sub_window_platform.configureLinuxPopupWindow(controller);
}

/// Package-internal parent window controller lookup.
BaseWindowController? adwInternalResolveParentController(
  AdwSubWindowManager manager,
  BuildContext context,
) {
  if (!AdwSubWindowManager.isNativeLinuxWindowingSupported) return null;
  AdwSubWindowManager.ensureInitialized();
  return WindowScope.maybeOf(context) ?? manager._rootWindowController;
}

/// Package-internal builder for a native secondary [Window] view.
Widget adwInternalBuildWindowView({
  required AdwSubWindowHandle handle,
  required Widget child,
}) {
  AdwSubWindowManager.ensureInitialized();
  return Window(
    key: ValueKey<int>(handle.viewId),
    controller: handle._windowController!,
    child: child,
  );
}

/// Package-internal builder for a native floating [PopupWindow] view.
Widget adwInternalBuildPopupView({
  required AdwPopupWindowEntry entry,
  required Widget child,
}) {
  AdwSubWindowManager.ensureInitialized();
  return PopupWindow(
    key: ValueKey<int>(entry.controller.rootView.viewId),
    controller: entry.controller,
    child: child,
  );
}
