import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart' show kPrimaryMouseButton;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_style_manager.dart';
import '../../theme/adw_theme.dart';
import '../navigation/adw_navigation_split_view.dart';
import '../navigation/adw_overlay_split_view.dart';
import '../overlays/adw_toast.dart';
import 'adw_application.dart';
import 'adw_header_bar.dart';
import 'adw_toolbar_view.dart';

/// Window edge identifiers for native border resize operations.
///
/// {@category Layout}
enum AdwWindowEdge {
  /// Top window edge.
  top,

  /// Bottom window edge.
  bottom,

  /// Left window edge.
  left,

  /// Right window edge.
  right,

  /// Top-left window corner.
  topLeft,

  /// Top-right window corner.
  topRight,

  /// Bottom-left window corner.
  bottomLeft,

  /// Bottom-right window corner.
  bottomRight,
}

/// Factory creating a platform-backed [AdwWindowController] for a window
/// identified by [viewId].
///
/// {@category Layout}
typedef AdwWindowControllerFactory = AdwWindowController? Function({
  int viewId,
  VoidCallback? onCloseOverride,
});

/// Decoupled interface for native Client-Side Decorations (CSD) / frameless window control.
///
/// {@category Layout}
abstract class AdwWindowController {
  /// Optional platform factory registered by `libadwaitter` to create native
  /// desktop CSD window controllers.
  ///
  /// When `null` (or when it returns `null`), [AdwWindow] falls back to a
  /// pure-UI no-op controller.
  static AdwWindowControllerFactory? defaultFactory;

  bool get isMaximized;
  bool get isFullscreen => false;
  bool get isTiled => false;
  bool get isHidden => false;
  bool get isActive;
  ValueListenable<bool>? get activeListenable;
  Listenable? get windowStateListenable => null;
  ValueListenable<bool>? get maximizeButtonHoveredListenable => null;
  ValueListenable<bool>? get maximizeButtonPressedListenable => null;
  void setMaximizeButtonRect(Rect? physicalRect, {Object? owner}) {}
  void close();
  void minimize();
  void maximize();
  void toggleFullscreen() {}
  void setFullscreen(bool fullscreen) {}
  void setShadowMargin(int margin) {}
  void startDragging();
  void beginResizeDrag(AdwWindowEdge edge);
  void dispose() {}
}

/// Inherited scope providing window state and [AdwWindowController] down the widget tree.
class AdwWindowScope extends InheritedWidget {
  final AdwWindowController? controller;
  final bool isMaximized;
  final bool isActive;
  final bool isDevel;
  final bool applyTopSafeArea;
  final double bottomSafeInset;

  const AdwWindowScope({
    super.key,
    this.controller,
    required this.isMaximized,
    this.isActive = true,
    this.isDevel = false,
    this.applyTopSafeArea = true,
    this.bottomSafeInset = 0.0,
    required super.child,
  });

  static AdwWindowScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwWindowScope>();
  }

  static AdwWindowScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(
        scope != null, 'No AdwWindowScope found in the current BuildContext.');
    return scope!;
  }

  @override
  bool updateShouldNotify(covariant AdwWindowScope oldWidget) {
    return controller != oldWidget.controller ||
        isMaximized != oldWidget.isMaximized ||
        isActive != oldWidget.isActive ||
        isDevel != oldWidget.isDevel ||
        applyTopSafeArea != oldWidget.applyTopSafeArea ||
        bottomSafeInset != oldWidget.bottomSafeInset;
  }
}

/// Top-level application window container (`AdwWindow` / `AdwApplicationWindow`).
///
/// Implements GNOME Client-Side Decorations (CSD):
/// * 15px corner radius ([AdwMetrics.windowRadius]) when floating, transitioning
///   automatically to square corners (`0px`) and removing shadows when maximized.
/// * Subtle Mutter-style window drop shadow and 1px adaptive hairline border.
/// * Transparent edge/corner resize hit zones for desktop CSD windows.
/// * Edge-to-edge mobile safe-area delegation when hosting
///   [AdwNavigationSplitView].
///
/// ```dart
/// const AdwWindow(
///   headerBar: AdwHeaderBar(
///     titleWidget: AdwWindowTitle(title: 'My App'),
///   ),
///   child: Center(child: Text('Window content')),
/// )
/// ```
///
/// See also:
///
/// * [AdwApplication], the root app widget hosting [AdwWindow].
/// * [AdwHeaderBar], the standard titlebar passed to [headerBar].
///
/// {@category Layout}
class AdwWindow extends StatefulWidget {
  /// Global reactive toggle for the `.devel` window style class (`window.devel`).
  static final ValueNotifier<bool> develMode = ValueNotifier<bool>(false);

  /// Enables native Windows 11 Snap Layouts on the maximize button.
  ///
  /// Has no effect on Windows 10, Linux, macOS, Web, Android, or iOS.
  static final ValueNotifier<bool> windowsSnapLayouts =
      ValueNotifier<bool>(true);

  /// Optional controller managing native CSD window actions and state.
  final AdwWindowController? controller;

  /// Optional override for the window's maximized state.
  final bool? isMaximized;

  /// Whether to render the `.devel` cogwheel headerbar pattern. Defaults to `false`.
  final bool isDevel;

  /// Optional header bar pinned above [child].
  final Widget? headerBar;

  /// Main content body of the window.
  final Widget child;

  /// Whether to draw floating window elevation shadows on desktop. Defaults to `true`.
  final bool showShadow;

  /// Whether to draw the 1px window outline border. Defaults to `true`.
  final bool showBorder;

  /// Whether the window pads its bottom inset when the virtual keyboard opens.
  /// Defaults to `true`.
  final bool resizeToAvoidBottomInset;

  /// Whether the window itself reserves bottom safe-area padding. Defaults to `false`.
  final bool bottomSafeArea;

  /// Whether top/cutout safe areas are delegated to [child]. Defaults to `false`.
  final bool delegateSafeAreaToChild;

  /// Creates a GNOME Libadwaita application window.
  const AdwWindow({
    super.key,
    this.controller,
    this.isMaximized,
    this.isDevel = false,
    this.headerBar,
    required this.child,
    this.showShadow = true,
    this.showBorder = true,
    this.resizeToAvoidBottomInset = true,
    this.bottomSafeArea = false,
    this.delegateSafeAreaToChild = false,
  });

  @override
  State<AdwWindow> createState() => _AdwWindowState();
}

class _AdwWindowState extends State<AdwWindow> with WidgetsBindingObserver {
  late AdwWindowController _effectiveController;
  bool _ownsController = false;
  bool _isActive = true;
  bool _isAppHidden = false;
  bool _isAndroidDesktopWindow = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attachController(widget.controller);
    _refreshAndroidWindowMode();
  }

  void _attachController(AdwWindowController? external) {
    if (external != null) {
      _effectiveController = external;
      _ownsController = false;
    } else {
      _effectiveController = _createDefaultController();
      _ownsController = true;
    }
    _isActive = _effectiveController.isActive;
    _effectiveController.activeListenable?.addListener(_onActiveChanged);
    _effectiveController.windowStateListenable
        ?.addListener(_onWindowStateChanged);
  }

  void _detachController() {
    _effectiveController.activeListenable?.removeListener(_onActiveChanged);
    _effectiveController.windowStateListenable
        ?.removeListener(_onWindowStateChanged);
    if (_ownsController) {
      _effectiveController.dispose();
    }
  }

  @override
  void didUpdateWidget(covariant AdwWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _detachController();
      _attachController(widget.controller);
    }
  }

  Future<void> _refreshAndroidWindowMode() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final bool? inMultiWindow =
          await AdwStyleManager.queryInMultiWindowMode();
      if (mounted &&
          inMultiWindow != null &&
          inMultiWindow != _isAndroidDesktopWindow) {
        setState(() => _isAndroidDesktopWindow = inMultiWindow);
      }
    } catch (_) {}
  }

  @override
  void didChangeMetrics() {
    _refreshAndroidWindowMode();
  }

  @override
  void dispose() {
    _detachController();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onActiveChanged() {
    if (mounted) {
      setState(() => _isActive = _effectiveController.isActive);
    }
  }

  void _onWindowStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool hidden =
        state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (hidden && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      FocusManager.instance.primaryFocus?.unfocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    }
    final bool updateActive = _effectiveController.activeListenable == null;
    if (mounted && (hidden != _isAppHidden || updateActive)) {
      setState(() {
        _isAppHidden = hidden;
        if (updateActive) {
          _isActive = state == AppLifecycleState.resumed;
        }
      });
    }
  }

  AdwWindowController _createDefaultController() {
    final created = AdwWindowController.defaultFactory?.call();
    if (created != null) return created;
    return _NoopWindowController();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final bool isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final bool isWindows =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    final bool isFullViewport = kIsWeb || isMobile;
    final effectiveIsMaximized = widget.isMaximized ??
        (isFullViewport ? true : _effectiveController.isMaximized);
    final effectiveIsFullscreen = _effectiveController.isFullscreen;
    final isSquareCorners = isFullViewport ||
        isWindows ||
        effectiveIsMaximized ||
        effectiveIsFullscreen ||
        _effectiveController.isTiled;

    final borderRadius = isSquareCorners
        ? BorderRadius.zero
        : BorderRadius.circular(AdwMetrics.windowRadius);

    final shapeScope = AdwWindowShapeScope.maybeOf(context);
    if (shapeScope != null &&
        shapeScope.borderRadiusNotifier.value != borderRadius) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          shapeScope.borderRadiusNotifier.value = borderRadius;
        }
      });
    }

    final int expectedShadowMargin = (!kIsWeb &&
            defaultTargetPlatform == TargetPlatform.linux &&
            !isSquareCorners &&
            widget.showShadow)
        ? 24
        : 0;
    _effectiveController.setShadowMargin(expectedShadowMargin);

    final effectiveIsActive = _isActive;

    // When hosted inside AdwApplication (shapeScope != null), the outer
    // _AdwWindowShadowFrame paints the unclipped CSD shadow outside ClipRRect.
    final List<BoxShadow> shadows =
        (shapeScope == null && !isSquareCorners && widget.showShadow)
            ? (effectiveIsActive
                ? theme.colors.windowActiveShadows
                : theme.colors.windowBackdropShadows)
            : const [];

    final bool delegateSafeAreaToSplitView = isMobile &&
        widget.headerBar == null &&
        (widget.child is AdwNavigationSplitView ||
            widget.child is AdwOverlaySplitView ||
            widget.child is AdwToolbarView ||
            widget.delegateSafeAreaToChild);

    final bool raisedWindowHeader = isMobile &&
        !_isAndroidDesktopWindow &&
        !delegateSafeAreaToSplitView &&
        widget.headerBar is AdwHeaderBar &&
        !(widget.headerBar as AdwHeaderBar).isFlat;

    Widget windowContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.headerBar != null)
          raisedWindowHeader
              ? ColoredBox(
                  color: theme.colors.headerBarBackground,
                  child: SafeArea(
                    top: true,
                    bottom: false,
                    left: false,
                    right: false,
                    child: widget.headerBar!,
                  ),
                )
              : widget.headerBar!,
        Expanded(
          child: raisedWindowHeader
              ? MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: widget.child,
                )
              : widget.child,
        ),
      ],
    );

    double effectiveBottom = 0.0;

    if (isMobile) {
      final double bottomInset = widget.resizeToAvoidBottomInset
          ? MediaQuery.viewInsetsOf(context).bottom
          : 0.0;
      // Edge-to-edge: only pad the window for the virtual keyboard, never for
      // the system navbar (fixed bottom bars/sheets handle navbar insets).
      effectiveBottom = bottomInset;

      if (!delegateSafeAreaToSplitView) {
        windowContent = MediaQuery.removeViewInsets(
          context: context,
          removeBottom: widget.resizeToAvoidBottomInset,
          child: Padding(
            padding: EdgeInsets.only(bottom: effectiveBottom),
            child: SafeArea(
              top: !_isAndroidDesktopWindow && !raisedWindowHeader,
              bottom: widget.bottomSafeArea,
              child: AdwBottomInsetConsumer(
                enabled: widget.bottomSafeArea,
                child: windowContent,
              ),
            ),
          ),
        );
      }
    }

    if (AdwToastOverlay.maybeOf(context) == null) {
      windowContent = AdwToastOverlay(child: windowContent);
    }

    final Widget windowContentWithResizers = isMobile
        ? windowContent
        : AdwWindowResizeOverlay(
            controller: _effectiveController,
            enabled: !effectiveIsMaximized && !effectiveIsFullscreen,
            child: windowContent,
          );

    final Widget windowBodyStack = Stack(
      children: [
        windowContentWithResizers,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: (isMobile && !_isAndroidDesktopWindow
                  ? MediaQuery.paddingOf(context).top
                  : 0.0) +
              AdwMetrics.headerBarHeight,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: AdwWindow.develMode,
              builder: (context, globalDevel, _) {
                if (!globalDevel && !widget.isDevel) {
                  return const SizedBox.shrink();
                }
                return CustomPaint(
                  painter: _AdwDevelStripesPainter(
                    color: theme.colors.headerBarForeground,
                  ),
                );
              },
            ),
          ),
        ),
        if (widget.showBorder &&
            !isSquareCorners &&
            (theme.colors.isDark || theme.colors.isHighContrast))
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  border: Border.all(
                    color: theme.colors.windowInnerBorder,
                    width: 1,
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
              color: effectiveIsActive
                  ? const Color(0x00000000)
                  : theme.colors.windowBackdropOverlayColor,
            ),
          ),
        ),
      ],
    );

    // Avoid a redundant full-window anti-aliased ClipRRect when AdwApplication
    // (_AdwWindowShadowFrame) already clips the window to the exact borderRadius.
    final bool needsInnerClip =
        shapeScope == null && borderRadius != BorderRadius.zero;

    return TickerMode(
      enabled: !_effectiveController.isHidden && !_isAppHidden,
      child: AdwWindowScope(
        controller: _effectiveController,
        isMaximized: effectiveIsMaximized,
        isActive: effectiveIsActive,
        isDevel: widget.isDevel,
        applyTopSafeArea: !_isAndroidDesktopWindow,
        bottomSafeInset: delegateSafeAreaToSplitView ? effectiveBottom : 0.0,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colors.windowBackground,
            borderRadius: borderRadius,
            border: widget.showBorder && !isSquareCorners && theme.colors.isDark
                ? Border.all(
                    color: theme.colors.windowOutline,
                    width: 1,
                  )
                : null,
            boxShadow: shadows,
          ),
          child: needsInnerClip
              ? ClipRRect(
                  borderRadius: borderRadius,
                  clipBehavior: Clip.antiAlias,
                  child: windowBodyStack,
                )
              : windowBodyStack,
        ),
      ),
    );
  }
}

/// Overlays transparent edge/corner resize hit-test handles onto [child] so
/// both [AdwWindow] and modal routes (`showAdwDialog`) keep window resizing
/// active when the window is not maximized.
///
/// {@category Layout}
class AdwWindowResizeOverlay extends StatelessWidget {
  final AdwWindowController controller;
  final bool enabled;
  final Widget child;

  const AdwWindowResizeOverlay({
    super.key,
    required this.controller,
    this.enabled = true,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        if (enabled) ...[
          Positioned(
            top: 0,
            left: 8,
            right: 8,
            height: 6,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeUp,
              edge: AdwWindowEdge.top,
              onResize: () => controller.beginResizeDrag(AdwWindowEdge.top),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 8,
            right: 8,
            height: 6,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeDown,
              edge: AdwWindowEdge.bottom,
              onResize: () => controller.beginResizeDrag(AdwWindowEdge.bottom),
            ),
          ),
          Positioned(
            top: 8,
            bottom: 8,
            left: 0,
            width: 6,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeLeft,
              edge: AdwWindowEdge.left,
              onResize: () => controller.beginResizeDrag(AdwWindowEdge.left),
            ),
          ),
          Positioned(
            top: 8,
            bottom: 8,
            right: 0,
            width: 6,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeRight,
              edge: AdwWindowEdge.right,
              onResize: () => controller.beginResizeDrag(AdwWindowEdge.right),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            width: 8,
            height: 8,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeUpLeft,
              edge: AdwWindowEdge.topLeft,
              onResize: () => controller.beginResizeDrag(AdwWindowEdge.topLeft),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            width: 8,
            height: 8,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeUpRight,
              edge: AdwWindowEdge.topRight,
              onResize: () =>
                  controller.beginResizeDrag(AdwWindowEdge.topRight),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            width: 8,
            height: 8,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeDownLeft,
              edge: AdwWindowEdge.bottomLeft,
              onResize: () =>
                  controller.beginResizeDrag(AdwWindowEdge.bottomLeft),
            ),
          ),
          Positioned(
            bottom: 0,
            right: 0,
            width: 8,
            height: 8,
            child: _ResizeHandle(
              cursor: SystemMouseCursors.resizeDownRight,
              edge: AdwWindowEdge.bottomRight,
              onResize: () =>
                  controller.beginResizeDrag(AdwWindowEdge.bottomRight),
            ),
          ),
        ],
      ],
    );
  }
}

class _ResizeHandle extends StatelessWidget {
  final MouseCursor cursor;
  final AdwWindowEdge edge;
  final VoidCallback onResize;

  const _ResizeHandle({
    required this.cursor,
    required this.edge,
    required this.onResize,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: cursor,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if (event.buttons == kPrimaryMouseButton) {
            onResize();
          }
        },
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _NoopWindowController implements AdwWindowController {
  @override
  bool get isMaximized => false;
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
  void close() {}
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

/// Renders the upstream `assets/devel-stripes.svg` (`64x64` repeating tile with
/// `5%` foreground opacity fading out vertically across the top bar & safe zone).
class _AdwDevelStripesPainter extends CustomPainter {
  final Color color;

  const _AdwDevelStripesPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final double fadeHeight = size.height < 50.207 ? 50.207 : size.height;
    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        color.withValues(alpha: 0.05),
        color.withValues(alpha: 0.0),
      ],
    ).createShader(Rect.fromLTWH(0, 0, size.width, fadeHeight));

    final paint = Paint()
      ..shader = shader
      ..style = PaintingStyle.fill;

    final double h = size.height;
    final double dx = h * 0.5;
    final path = Path();
    for (double x = -64.0; x < size.width + dx + 64.0; x += 64.0) {
      path
        ..moveTo(x, 0)
        ..lineTo(x + 32.0, 0)
        ..lineTo(x + 32.0 - dx, h)
        ..lineTo(x - dx, h)
        ..close();
    }
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AdwDevelStripesPainter oldDelegate) =>
      oldDelegate.color != color;
}
