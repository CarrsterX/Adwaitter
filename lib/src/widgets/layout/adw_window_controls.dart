import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/widgets.dart';

import '../../l10n/adw_localizations.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_desktop_settings.dart';
import '../../theme/adw_theme.dart';
import '../overlays/adw_tooltip.dart';
import 'adw_window.dart';

/// Optional hook allowing host packages (such as `libadwaitter`) to replace
/// the built-in window control glyphs with icons from the active OS icon theme.
typedef AdwWindowControlIconResolver = Widget? Function(
  BuildContext context,
  String iconName, {
  required double size,
  required Color color,
  required Widget fallback,
});

/// Window control action types rendered by [AdwWindowControlButton].
///
/// {@category Layout}
enum AdwWindowButtonType {
  /// Minimizes the window.
  minimize,

  /// Maximizes or restores the window.
  maximize,

  /// Enters or exits fullscreen mode.
  fullscreen,

  /// Closes the window.
  close,
}

/// Which side of an [AdwHeaderBar] this [AdwWindowControls] renders buttons for.
///
/// {@category Layout}
enum AdwWindowControlsSide {
  /// Renders buttons configured for the start side of the titlebar.
  start,

  /// Renders buttons configured for the end side of the titlebar.
  end,

  /// Automatically resolves buttons based on the desktop layout.
  auto,
}

/// Individual GNOME window control button (Close, Maximize, Minimize, Fullscreen).
///
/// Follows upstream Libadwaita metrics (`34×34px` hitbox, `24×24px` circular
/// glyph) and dispatches pointer events directly for immediate desktop response.
///
/// {@category Layout}
class AdwWindowControlButton extends StatefulWidget {
  /// Optional global resolver for delegating window control glyphs (close,
  /// maximize, restore, minimize, fullscreen) to the host OS icon theme.
  static AdwWindowControlIconResolver? iconResolver;

  /// Action icon and behavior represented by this button.
  final AdwWindowButtonType type;

  /// Callback invoked when the button is pressed.
  final VoidCallback? onPressed;

  /// Whether the window is currently maximized (switches maximize glyph to restore).
  final bool isMaximized;

  /// Whether the window is currently fullscreen.
  final bool isFullscreen;

  /// Outer hit-target width and height in logical pixels. Defaults to `34.0`.
  final double buttonSize;

  /// Inner circular background diameter in logical pixels. Defaults to `24.0`.
  final double circleSize;

  /// Optional override enabling native Windows 11 Snap Layouts on hover.
  final bool? enableWindowsSnapLayouts;

  /// Creates an individual GNOME window control button.
  const AdwWindowControlButton({
    super.key,
    required this.type,
    this.onPressed,
    this.isMaximized = false,
    this.isFullscreen = false,
    this.buttonSize = 34.0,
    this.circleSize = 24.0,
    this.enableWindowsSnapLayouts,
  });

  @override
  State<AdwWindowControlButton> createState() => _AdwWindowControlButtonState();
}

class _AdwWindowControlButtonState extends State<AdwWindowControlButton>
    with WidgetsBindingObserver {
  bool _isHovered = false;
  bool _isPressed = false;
  int? _pressedPointer;
  AdwWindowController? _boundController;
  bool _nativeHovered = false;
  bool _nativePressed = false;
  bool _rectSyncScheduled = false;
  bool _observerAttached = false;
  Timer? _rectSettleTimer;

  bool get _isWindowsMaximizeButton =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.windows &&
      widget.type == AdwWindowButtonType.maximize;

  bool get _isWindowsSnapLayoutsEnabled =>
      _isWindowsMaximizeButton &&
      (widget.enableWindowsSnapLayouts ?? AdwWindow.windowsSnapLayouts.value);

  @override
  void initState() {
    super.initState();
    AdwWindow.windowsSnapLayouts.addListener(_scheduleSettledRectSync);
  }

  void _bindController(AdwWindowController? controller) {
    if (_boundController == controller) return;
    _unbindController();
    _boundController = controller;
    if (_boundController != null && _isWindowsMaximizeButton) {
      _boundController!.maximizeButtonHoveredListenable
          ?.addListener(_onNativeStateChanged);
      _boundController!.maximizeButtonPressedListenable
          ?.addListener(_onNativeStateChanged);
      _boundController!.windowStateListenable
          ?.addListener(_scheduleMaximizeRectSync);
      _nativeHovered =
          _boundController!.maximizeButtonHoveredListenable?.value ?? false;
      _nativePressed =
          _boundController!.maximizeButtonPressedListenable?.value ?? false;
    }
  }

  void _unbindController() {
    if (_boundController == null) return;
    _boundController!.maximizeButtonHoveredListenable
        ?.removeListener(_onNativeStateChanged);
    _boundController!.maximizeButtonPressedListenable
        ?.removeListener(_onNativeStateChanged);
    _boundController!.windowStateListenable
        ?.removeListener(_scheduleMaximizeRectSync);
    _boundController!.setMaximizeButtonRect(null, owner: this);
    _boundController = null;
    _nativeHovered = false;
    _nativePressed = false;
  }

  void _onNativeStateChanged() {
    if (!mounted || _boundController == null) return;
    final bool hovered =
        _boundController!.maximizeButtonHoveredListenable?.value ?? false;
    final bool pressed =
        _boundController!.maximizeButtonPressedListenable?.value ?? false;
    if (hovered != _nativeHovered || pressed != _nativePressed) {
      setState(() {
        _nativeHovered = hovered;
        _nativePressed = pressed;
      });
    }
  }

  void _scheduleMaximizeRectSync() {
    if (!_isWindowsMaximizeButton || _rectSyncScheduled || !mounted) return;
    _rectSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rectSyncScheduled = false;
      _syncMaximizeButtonRect();
    });
  }

  void _scheduleSettledRectSync() {
    _scheduleMaximizeRectSync();
    if (!_isWindowsMaximizeButton || !mounted) return;
    _rectSettleTimer?.cancel();
    _rectSettleTimer = Timer(const Duration(milliseconds: 60), () {
      if (mounted) {
        _syncMaximizeButtonRect();
      }
    });
  }

  void _syncMaximizeButtonRect() {
    if (!mounted || !_isWindowsMaximizeButton || _boundController == null) {
      return;
    }
    if (!_isWindowsSnapLayoutsEnabled) {
      _boundController!.setMaximizeButtonRect(null, owner: this);
      return;
    }
    final bool routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final RenderObject? ro = context.findRenderObject();
    if (!routeCurrent ||
        ro is! RenderBox ||
        !ro.hasSize ||
        !ro.attached ||
        ro.size.isEmpty) {
      _boundController!.setMaximizeButtonRect(null, owner: this);
      return;
    }
    final Offset topLeft = ro.localToGlobal(Offset.zero);
    final Size windowSize = MediaQuery.sizeOf(context);
    if (topLeft.dx < -1.0 ||
        topLeft.dy < -1.0 ||
        topLeft.dx + ro.size.width > windowSize.width + 1.0 ||
        topLeft.dy + ro.size.height > windowSize.height + 1.0) {
      _boundController!.setMaximizeButtonRect(null, owner: this);
      return;
    }
    final double dpr = View.of(context).devicePixelRatio;
    _boundController!.setMaximizeButtonRect(
      Rect.fromLTWH(
        topLeft.dx * dpr,
        topLeft.dy * dpr,
        ro.size.width * dpr,
        ro.size.height * dpr,
      ),
      owner: this,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isWindowsMaximizeButton) {
      if (!_observerAttached) {
        WidgetsBinding.instance.addObserver(this);
        _observerAttached = true;
      }
      _bindController(AdwWindowScope.maybeOf(context)?.controller);
      _scheduleSettledRectSync();
    } else {
      if (_observerAttached) {
        WidgetsBinding.instance.removeObserver(this);
        _observerAttached = false;
      }
      _unbindController();
    }
  }

  @override
  void didUpdateWidget(covariant AdwWindowControlButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isWindowsMaximizeButton) {
      if (!_observerAttached) {
        WidgetsBinding.instance.addObserver(this);
        _observerAttached = true;
      }
      _bindController(AdwWindowScope.maybeOf(context)?.controller);
      _scheduleSettledRectSync();
    } else {
      if (_observerAttached) {
        WidgetsBinding.instance.removeObserver(this);
        _observerAttached = false;
      }
      _unbindController();
    }
  }

  @override
  void didChangeMetrics() {
    _scheduleSettledRectSync();
  }

  @override
  void dispose() {
    AdwWindow.windowsSnapLayouts.removeListener(_scheduleSettledRectSync);
    _rectSettleTimer?.cancel();
    _rectSettleTimer = null;
    if (_observerAttached) {
      WidgetsBinding.instance.removeObserver(this);
      _observerAttached = false;
    }
    _unbindController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMaximizeRectSync();
    final theme = AdwTheme.of(context);
    final l10n = AdwLocalizations.of(context);
    final Color currentColor = theme.colors.windowForeground;

    final String tooltip = switch (widget.type) {
      AdwWindowButtonType.close => l10n.closeButtonTooltip,
      AdwWindowButtonType.minimize => l10n.minimizeButtonTooltip,
      AdwWindowButtonType.maximize => widget.isMaximized
          ? l10n.restoreButtonTooltip
          : l10n.maximizeButtonTooltip,
      AdwWindowButtonType.fullscreen => widget.isFullscreen
          ? l10n.restoreButtonTooltip
          : l10n.maximizeButtonTooltip,
    };

    // Upstream Libadwaita CSS:
    // windowcontrols > button > image: background-color: color-mix(in srgb, currentColor 10%, transparent);
    // windowcontrols > button:hover > image: background-color: color-mix(in srgb, currentColor 15%, transparent);
    // windowcontrols > button:active > image: background-color: color-mix(in srgb, currentColor 30%, transparent);
    final bool effectiveHovered = _isHovered || _nativeHovered;
    final bool effectivePressed = _isPressed || _nativePressed;
    final Color bg;
    if (effectivePressed) {
      bg = theme.colors.buttonActiveBackground;
    } else if (effectiveHovered) {
      bg = theme.colors.buttonHoverBackground;
    } else {
      bg = theme.colors.buttonBackground;
    }

    return Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: tooltip,
      onTap: widget.onPressed,
      child: AdwTooltip(
        message: tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.basic,
          onEnter: (_) {
            setState(() => _isHovered = true);
          },
          onExit: (_) {
            setState(() {
              _isHovered = false;
            });
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              final isMouseLike = event.kind == PointerDeviceKind.mouse ||
                  event.kind == PointerDeviceKind.trackpad;
              if (isMouseLike && (event.buttons & kPrimaryMouseButton) == 0) {
                return;
              }
              _pressedPointer = event.pointer;
              setState(() => _isPressed = true);
            },
            onPointerUp: (event) {
              if (_pressedPointer != event.pointer) return;
              _pressedPointer = null;
              final wasPressed = _isPressed;
              setState(() => _isPressed = false);
              const double slop = 12.0;
              final inBounds = event.localPosition.dx >= -slop &&
                  event.localPosition.dx <= widget.buttonSize + slop &&
                  event.localPosition.dy >= -slop &&
                  event.localPosition.dy <= widget.buttonSize + slop;
              if (wasPressed && inBounds) {
                widget.onPressed?.call();
              }
            },
            onPointerCancel: (event) {
              if (_pressedPointer == event.pointer) {
                _pressedPointer = null;
                setState(() => _isPressed = false);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              onVerticalDragStart: (_) {},
              onHorizontalDragStart: (_) {},
              child: SizedBox(
                width: widget.buttonSize,
                height: widget.buttonSize,
                child: Center(
                  child: AnimatedContainer(
                    duration:
                        AdwCurves.resolve(context, AdwCurves.shortDuration),
                    curve: AdwCurves.standard,
                    width: widget.circleSize,
                    height: widget.circleSize,
                    decoration: BoxDecoration(
                      color: bg,
                      shape: BoxShape.circle,
                      border: theme.colors.isHighContrast
                          ? Border.all(
                              color: theme.colors.borderColor,
                              width: 1.0,
                            )
                          : null,
                    ),
                    child: Center(
                      child: Builder(
                        builder: (iconContext) {
                          final fallback = SizedBox(
                            width: 16,
                            height: 16,
                            child: CustomPaint(
                              painter: _GnomeWindowControlSvgPainter(
                                type: widget.type,
                                color: currentColor,
                                isMaximized: widget.isMaximized,
                                isFullscreen: widget.isFullscreen,
                              ),
                            ),
                          );
                          final resolver = AdwWindowControlButton.iconResolver;
                          if (resolver == null) return fallback;
                          final iconName = switch (widget.type) {
                            AdwWindowButtonType.close =>
                              'window-close-symbolic',
                            AdwWindowButtonType.minimize =>
                              'window-minimize-symbolic',
                            AdwWindowButtonType.maximize => widget.isMaximized
                                ? 'window-restore-symbolic'
                                : 'window-maximize-symbolic',
                            AdwWindowButtonType.fullscreen =>
                              widget.isFullscreen
                                  ? 'view-restore-symbolic'
                                  : 'view-fullscreen-symbolic',
                          };
                          return resolver(
                                iconContext,
                                iconName,
                                size: 16,
                                color: currentColor,
                                fallback: fallback,
                              ) ??
                              fallback;
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Exact vector painter for official GNOME window control SVGs:
/// - `window-close-symbolic.svg`
/// - `window-maximize-symbolic.svg`
/// - `window-restore-symbolic.svg`
/// - `window-minimize-symbolic.svg`
class _GnomeWindowControlSvgPainter extends CustomPainter {
  final AdwWindowButtonType type;
  final Color color;
  final bool isMaximized;
  final bool isFullscreen;

  _GnomeWindowControlSvgPainter({
    required this.type,
    required this.color,
    this.isMaximized = false,
    this.isFullscreen = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 16.0;
    canvas.save();
    canvas.scale(scale, scale);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (type) {
      case AdwWindowButtonType.close:
        // Exact vector path from upstream `window-close-symbolic.svg` (viewBox 0 0 16 16)
        final path = Path()
          ..moveTo(4, 4)
          ..lineTo(5.03125, 4)
          ..cubicTo(5.285156, 4.011719, 5.542969, 4.128906, 5.71875, 4.3125)
          ..lineTo(8, 6.59375)
          ..lineTo(10.3125, 4.3125)
          ..cubicTo(10.578125, 4.082031, 10.757812, 4.007812, 11, 4)
          ..lineTo(12, 4)
          ..lineTo(12, 5)
          ..cubicTo(12, 5.285156, 11.964844, 5.550781, 11.75, 5.75)
          ..lineTo(9.46875, 8.03125)
          ..lineTo(11.71875, 10.28125)
          ..cubicTo(11.90625, 10.46875, 12, 10.734375, 12, 11)
          ..lineTo(12, 12)
          ..lineTo(11, 12)
          ..cubicTo(10.734375, 12, 10.46875, 11.90625, 10.28125, 11.71875)
          ..lineTo(8, 9.4375)
          ..lineTo(5.71875, 11.71875)
          ..cubicTo(5.53125, 11.90625, 5.265625, 12, 5, 12)
          ..lineTo(4, 12)
          ..lineTo(4, 11)
          ..cubicTo(4, 10.734375, 4.09375, 10.46875, 4.28125, 10.28125)
          ..lineTo(6.5625, 8.03125)
          ..lineTo(4.28125, 5.75)
          ..cubicTo(4.070312, 5.554688, 3.976562, 5.28125, 4, 5)
          ..close();
        canvas.drawPath(path, paint);
        break;

      case AdwWindowButtonType.maximize:
        if (isMaximized) {
          // Exact vector path from upstream `window-restore-symbolic.svg`
          final path = Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(const Rect.fromLTWH(4.99, 4.99, 6.01, 6.01))
            ..addRect(const Rect.fromLTWH(6.99, 6.99, 2.01, 2.01));
          canvas.drawPath(path, paint);
        } else {
          // Exact vector path from upstream `window-maximize-symbolic.svg` (8x8 outer, 4x4 cutout)
          final path = Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(const Rect.fromLTWH(3.99, 3.99, 8.01, 8.01))
            ..addRect(const Rect.fromLTWH(5.99, 5.99, 4.01, 4.01));
          canvas.drawPath(path, paint);
        }
        break;

      case AdwWindowButtonType.minimize:
        // Exact vector path from upstream `window-minimize-symbolic.svg` (8x2 bottom bar)
        canvas.drawRect(const Rect.fromLTWH(4, 10, 8, 2), paint);
        break;

      case AdwWindowButtonType.fullscreen:
        final strokePaint = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        if (isFullscreen) {
          // `view-restore-symbolic`: inward corner arrows
          final p = Path()
            // Top-right inward arrow
            ..moveTo(12.5, 3.5)
            ..lineTo(9.0, 7.0)
            ..moveTo(9.0, 4.5)
            ..lineTo(9.0, 7.0)
            ..lineTo(11.5, 7.0)
            // Bottom-left inward arrow
            ..moveTo(3.5, 12.5)
            ..lineTo(7.0, 9.0)
            ..moveTo(7.0, 11.5)
            ..lineTo(7.0, 9.0)
            ..lineTo(4.5, 9.0);
          canvas.drawPath(p, strokePaint);
        } else {
          // `view-fullscreen-symbolic`: outward corner arrows
          final p = Path()
            // Top-right outward arrow
            ..moveTo(9.0, 7.0)
            ..lineTo(12.5, 3.5)
            ..moveTo(9.5, 3.5)
            ..lineTo(12.5, 3.5)
            ..lineTo(12.5, 6.5)
            // Bottom-left outward arrow
            ..moveTo(7.0, 9.0)
            ..lineTo(3.5, 12.5)
            ..moveTo(6.5, 12.5)
            ..lineTo(3.5, 12.5)
            ..lineTo(3.5, 9.5);
          canvas.drawPath(p, strokePaint);
        }
        break;
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GnomeWindowControlSvgPainter oldDelegate) {
    return oldDelegate.type != type ||
        oldDelegate.color != color ||
        oldDelegate.isMaximized != isMaximized ||
        oldDelegate.isFullscreen != isFullscreen;
  }
}

/// Official in-app GNOME window control buttons container (`−`, `□`, `✕`).
///
/// Follows upstream Libadwaita CSS (`windowcontrols { border-spacing: 3px; }`)
/// and synchronizes button visibility and order with the host desktop shell
/// (`org.gnome.desktop.wm.preferences` `button-layout`) when explicit overrides
/// are not provided. Automatically hides itself on Android, iOS, and Web.
///
/// ```dart
/// const AdwWindowControls(side: AdwWindowControlsSide.end)
/// ```
///
/// See also:
///
/// * [AdwHeaderBar], which embeds [AdwWindowControls] automatically.
/// * [AdwWindowControlButton], for rendering an individual control button.
///
/// {@category Layout}
class AdwWindowControls extends StatelessWidget {
  /// Optional override for the close button action.
  final VoidCallback? onClose;

  /// Optional override for the maximize/restore button action.
  final VoidCallback? onMaximize;

  /// Optional override for the minimize button action.
  final VoidCallback? onMinimize;

  /// Optional override controlling whether the minimize button is shown.
  final bool? showMinimize;

  /// Optional override controlling whether the maximize button is shown.
  final bool? showMaximize;

  /// Optional override controlling whether the close button is shown.
  final bool? showClose;

  /// Horizontal gap between buttons in logical pixels. Defaults to `3.0`.
  final double spacing;

  /// Titlebar side represented by this group. Defaults to [AdwWindowControlsSide.auto].
  final AdwWindowControlsSide side;

  /// Optional override enabling native Windows 11 Snap Layouts on hover.
  final bool? enableWindowsSnapLayouts;

  /// Creates a GNOME window controls button group.
  const AdwWindowControls({
    super.key,
    this.onClose,
    this.onMaximize,
    this.onMinimize,
    this.showMinimize,
    this.showMaximize,
    this.showClose,
    this.spacing = 3.0,
    this.side = AdwWindowControlsSide.auto,
    this.enableWindowsSnapLayouts,
  });

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      return const SizedBox.shrink();
    }

    final windowScope = AdwWindowScope.maybeOf(context);
    final controller = windowScope?.controller;
    final isMaximized = windowScope?.isMaximized ?? false;

    final effectiveOnClose = onClose ?? controller?.close;
    final effectiveOnMaximize = onMaximize ?? controller?.maximize;
    final effectiveOnMinimize = onMinimize ?? controller?.minimize;

    return ValueListenableBuilder<AdwWindowButtonLayout>(
      valueListenable: AdwDesktopSettings.windowButtonLayout,
      builder: (context, layout, _) {
        final List<String> tokens;
        if (showMinimize == null && showMaximize == null && showClose == null) {
          tokens = switch (side) {
            AdwWindowControlsSide.start => layout.startButtons,
            AdwWindowControlsSide.end => layout.endButtons,
            AdwWindowControlsSide.auto => layout.endButtons.isNotEmpty
                ? layout.endButtons
                : layout.startButtons,
          };
        } else {
          tokens = <String>[
            if (showMinimize ?? layout.hasMinimize) 'minimize',
            if (showMaximize ?? layout.hasMaximize) 'maximize',
            if (showClose ?? layout.hasClose) 'close',
          ];
        }
        if (tokens.isEmpty) return const SizedBox.shrink();

        final children = <Widget>[];
        for (int i = 0; i < tokens.length; i++) {
          if (i > 0) {
            children.add(SizedBox(width: spacing));
          }
          switch (tokens[i]) {
            case 'minimize':
              children.add(
                AdwWindowControlButton(
                  type: AdwWindowButtonType.minimize,
                  onPressed: effectiveOnMinimize,
                ),
              );
              break;
            case 'maximize':
              children.add(
                AdwWindowControlButton(
                  type: AdwWindowButtonType.maximize,
                  isMaximized: isMaximized,
                  onPressed: effectiveOnMaximize,
                  enableWindowsSnapLayouts: enableWindowsSnapLayouts,
                ),
              );
              break;
            case 'close':
              children.add(
                AdwWindowControlButton(
                  type: AdwWindowButtonType.close,
                  onPressed: effectiveOnClose,
                ),
              );
              break;
          }
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: children,
        );
      },
    );
  }
}
