import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart'
    show GestureBinding, PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderEditable, RenderPointerListener;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';
import '../controls/adw_button.dart';
import '../layout/adw_window.dart';

/// Modern Libadwaita alert dialog (`AdwAlertDialog`).
///
/// Replaces legacy GTK dialogs with a clean, centered layout, rounded corners,
/// and styled response action buttons. Present with [showAdwAlertDialog].
///
/// ```dart
/// showAdwAlertDialog(
///   context: context,
///   builder: (ctx) => AdwAlertDialog(
///     heading: const Text('Save Changes?'),
///     body: const Text('Unsaved changes will be lost.'),
///     actions: [
///       AdwButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
///       AdwButton.destructive(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Discard')),
///     ],
///   ),
/// );
/// ```
///
/// See also:
///
/// * [AdwDialog], for general adaptive content dialogs.
///
/// {@category Overlays}
class AdwAlertDialog extends StatelessWidget {
  /// Optional bold title widget displayed at the top of the alert.
  final Widget? heading;

  /// Optional descriptive body widget displayed below [heading].
  final Widget? body;

  /// Optional extra custom widget placed between [body] and [actions].
  final Widget? content;

  /// Response buttons laid out along the bottom of the dialog.
  final List<Widget> actions;

  /// Optional callback invoked when dragging the dialog surface on desktop.
  final VoidCallback? onStartDrag;

  /// Creates a Libadwaita alert dialog.
  const AdwAlertDialog({
    super.key,
    this.heading,
    this.body,
    this.content,
    this.actions = const <Widget>[],
    this.onStartDrag,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    final effectiveStartDrag =
        onStartDrag ?? AdwWindowScope.maybeOf(context)?.controller?.startDragging;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 280,
          maxWidth: 380,
        ),
        child: _AlertWindowDragListener(
          onStartDrag: effectiveStartDrag,
          child: Container(
            margin: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colors.dialogBackground,
              borderRadius: BorderRadius.circular(18),
              border: theme.colors.isDark
                  ? Border.all(
                      color: theme.colors.alertDialogBorderColor,
                      width: 1,
                    )
                  : null,
              boxShadow: theme.colors.alertDialogShadows,
            ),
            clipBehavior: Clip.antiAlias,
            child: AdwBottomInsetConsumer(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 32, 22, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (heading != null)
                            DefaultTextStyle(
                              style: theme.typography.title2,
                              textAlign: TextAlign.center,
                              child: heading!,
                            ),
                          if (body != null) ...[
                            const SizedBox(height: 10),
                            DefaultTextStyle(
                              style: theme.typography.body,
                              textAlign: TextAlign.center,
                              child: body!,
                            ),
                          ],
                          if (content != null) ...[
                            const SizedBox(height: 8),
                            content!,
                          ],
                        ],
                      ),
                    ),
                    if (actions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                        child: AdwButtonDefaults(
                          minHeight: 44.0,
                          borderRadius: 12.0,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (int i = actions.length - 1; i >= 0; i--) ...[
                                if (i < actions.length - 1)
                                  const SizedBox(height: 12),
                                actions[i],
                              ],
                            ],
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

/// Displays an [AdwAlertDialog] with smooth GNOME transition animation.
Future<T?> showAdwAlertDialog<T>({
  required BuildContext context,
  Widget? heading,
  Widget? body,
  Widget? content,
  List<Widget> actions = const <Widget>[],
  bool barrierDismissible = true,
  bool dismissOnEscape = true,
}) {
  final themeData = AdwTheme.maybeOf(context);
  final parentWindowScope = AdwWindowScope.maybeOf(context);
  final windowController = parentWindowScope?.controller;
  final reduceMotion =
      AdwCurves.resolve(context, AdwCurves.shortDuration) == Duration.zero;
  final previousFocus = FocusManager.instance.primaryFocus;

  final future = Navigator.of(context, rootNavigator: true).push<T>(
    PageRouteBuilder<T>(
      opaque: false,
      barrierDismissible: false,
      barrierColor:
          themeData?.colors.dimmingColor ?? AdwColors.fallbackDimmingLight,
      transitionDuration:
          reduceMotion ? AdwCurves.normalDuration : AdwCurves.mediumDuration,
      reverseTransitionDuration: AdwCurves.normalDuration,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final double bottomInset =
            MediaQuery.viewInsetsOf(dialogContext).bottom;
        Widget dialog = PopScope(
          canPop: barrierDismissible,
          child: CallbackShortcuts(
            bindings: {
              if (dismissOnEscape && barrierDismissible)
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    Navigator.of(dialogContext).maybePop(),
            },
            child: FocusScope(
              autofocus: true,
              child: FocusTraversalGroup(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _AlertBackdropInteraction(
                        barrierDismissible: barrierDismissible,
                        onDismiss: () => Navigator.of(dialogContext).maybePop(),
                        onStartDrag: windowController?.startDragging,
                      ),
                    ),
                    MediaQuery.removeViewInsets(
                      context: dialogContext,
                      removeBottom: true,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: bottomInset),
                        child: SafeArea(
                          bottom: false,
                          child: Semantics(
                            scopesRoute: true,
                            explicitChildNodes: true,
                            child: AdwAlertDialog(
                              heading: heading,
                              body: body,
                              content: content,
                              actions: actions,
                              onStartDrag: windowController?.startDragging,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        if (AdwTheme.maybeOf(dialogContext) == null && themeData != null) {
          dialog = AdwTheme(data: themeData, child: dialog);
        }
        if (windowController != null) {
          dialog = AdwWindowResizeOverlay(
            controller: windowController,
            enabled: !(parentWindowScope?.isMaximized ?? false),
            child: dialog,
          );
        }
        return dialog;
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final fadeAnimation = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        );
        if (reduceMotion) {
          return FadeTransition(
            opacity: fadeAnimation,
            child: child,
          );
        }
        final scaleAnimation = CurvedAnimation(
          parent: animation,
          curve: AdwCurves.spring,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: fadeAnimation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.85, end: 1.0).animate(scaleAnimation),
            child: child,
          ),
        );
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

bool get _isDesktopDragPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Zero-delay pointer drag host on the alert dialog card so dragging any
/// non-interactive region of the alert moves the host window on desktop
/// (matching native Libadwaita's `GtkWindowHandle` behavior).
class _AlertWindowDragListener extends StatefulWidget {
  final VoidCallback? onStartDrag;
  final Widget child;

  const _AlertWindowDragListener({
    required this.onStartDrag,
    required this.child,
  });

  @override
  State<_AlertWindowDragListener> createState() =>
      _AlertWindowDragListenerState();
}

class _AlertWindowDragListenerState extends State<_AlertWindowDragListener> {
  final GlobalKey _listenerKey = GlobalKey();
  int? _pointer;
  Offset? _downPos;
  bool _dragStarted = false;

  bool _hitInteractive(PointerDownEvent event) {
    final hitResult = BoxHitTestResult();
    WidgetsBinding.instance.hitTestInView(
      hitResult,
      event.position,
      event.viewId,
    );
    final selfRenderObject = _listenerKey.currentContext?.findRenderObject();
    for (final entry in hitResult.path) {
      if (entry.target == selfRenderObject) break;
      if (entry.target is RenderEditable) return true;
      if (entry.target is RenderPointerListener &&
          (entry.target as RenderPointerListener).onPointerDown != null) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (!_isDesktopDragPlatform || widget.onStartDrag == null) {
      return widget.child;
    }
    return Listener(
      key: _listenerKey,
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kPrimaryMouseButton) == 0) {
          return;
        }
        if (_hitInteractive(event)) return;
        _pointer = event.pointer;
        _downPos = event.position;
        _dragStarted = false;
      },
      onPointerMove: (event) {
        if (_pointer != event.pointer || _dragStarted || _downPos == null) {
          return;
        }
        if ((event.position - _downPos!).distance >= 4.0) {
          _dragStarted = true;
          GestureBinding.instance.cancelPointer(event.pointer);
          widget.onStartDrag!();
        }
      },
      onPointerUp: (event) {
        if (_pointer == event.pointer) {
          _pointer = null;
          _downPos = null;
          _dragStarted = false;
        }
      },
      onPointerCancel: (event) {
        if (_pointer == event.pointer) {
          _pointer = null;
          _downPos = null;
          _dragStarted = false;
        }
      },
      child: widget.child,
    );
  }
}

/// Full-window backdrop layer behind [AdwAlertDialog] that supports both
/// click-to-dismiss (when [barrierDismissible] is `true`) and drag-to-move
/// the host window on desktop (so grabbing the dimmed header bar or backdrop
/// moves the window seamlessly like native Libadwaita).
class _AlertBackdropInteraction extends StatefulWidget {
  final bool barrierDismissible;
  final VoidCallback onDismiss;
  final VoidCallback? onStartDrag;

  const _AlertBackdropInteraction({
    required this.barrierDismissible,
    required this.onDismiss,
    required this.onStartDrag,
  });

  @override
  State<_AlertBackdropInteraction> createState() =>
      _AlertBackdropInteractionState();
}

class _AlertBackdropInteractionState extends State<_AlertBackdropInteraction> {
  int? _pointer;
  Offset? _downPos;
  bool _dragStarted = false;

  @override
  Widget build(BuildContext context) {
    final canDrag = _isDesktopDragPlatform && widget.onStartDrag != null;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kPrimaryMouseButton) == 0) {
          return;
        }
        _pointer = event.pointer;
        _downPos = event.position;
        _dragStarted = false;
      },
      onPointerMove: (event) {
        if (!canDrag ||
            _pointer != event.pointer ||
            _dragStarted ||
            _downPos == null) {
          return;
        }
        if ((event.position - _downPos!).distance >= 4.0) {
          _dragStarted = true;
          GestureBinding.instance.cancelPointer(event.pointer);
          widget.onStartDrag!();
        }
      },
      onPointerUp: (event) {
        if (_pointer != event.pointer) return;
        final wasDrag = _dragStarted;
        _pointer = null;
        _downPos = null;
        _dragStarted = false;
        if (!wasDrag && widget.barrierDismissible) {
          widget.onDismiss();
        }
      },
      onPointerCancel: (event) {
        if (_pointer == event.pointer) {
          _pointer = null;
          _downPos = null;
          _dragStarted = false;
        }
      },
      child: const SizedBox.expand(),
    );
  }
}
