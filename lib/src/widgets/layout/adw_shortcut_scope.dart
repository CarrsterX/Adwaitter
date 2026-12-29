import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart'
    show kBackMouseButton, kForwardMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'adw_window.dart';

WeakReference<PointerEvent>? _lastHandledMouseNavBackEvent;
WeakReference<PointerEvent>? _lastHandledMouseNavForwardEvent;

/// Handles mouse back/forward side buttons ([kBackMouseButton] /
/// [kForwardMouseButton]) for a [PointerDownEvent].
///
/// Deduplicates nested listeners using the untransformed root event
/// (`event.original ?? event`) with weak identity tracking so only the
/// innermost eligible handler fires across transformed coordinate spaces.
/// Returns `true` if [onBack] or [onForward] was invoked.
bool adwHandleMouseNavigationEvent(
  PointerDownEvent event, {
  VoidCallback? onBack,
  VoidCallback? onForward,
}) {
  final PointerEvent canonical = event.original ?? event;
  if ((event.buttons & kBackMouseButton) != 0 &&
      onBack != null &&
      !identical(_lastHandledMouseNavBackEvent?.target, canonical)) {
    _lastHandledMouseNavBackEvent = WeakReference<PointerEvent>(canonical);
    onBack();
    return true;
  }
  if ((event.buttons & kForwardMouseButton) != 0 &&
      onForward != null &&
      !identical(_lastHandledMouseNavForwardEvent?.target, canonical)) {
    _lastHandledMouseNavForwardEvent = WeakReference<PointerEvent>(canonical);
    onForward();
    return true;
  }
  return false;
}

/// Sentinel [ShortcutActivator] indicating that a shortcut slot should use its
/// platform-aware default (`Cmd` on macOS, `Ctrl` on Linux, Windows, Android,
/// and Web).
///
/// Pass `null` explicitly to disable a default shortcut.
const ShortcutActivator adwDefaultShortcut = _AdwDefaultShortcut();

class _AdwDefaultShortcut implements ShortcutActivator {
  const _AdwDefaultShortcut();

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) => false;

  @override
  Iterable<LogicalKeyboardKey> get triggers => const <LogicalKeyboardKey>[];

  @override
  String debugDescribeKeys() => 'default';
}

/// Builds a platform-aware [SingleActivator] using `Cmd` (`meta: true`) on
/// macOS and `Ctrl` (`control: true`) on Linux, Windows, Android, and Web.
SingleActivator adwPrimaryActivator(
  LogicalKeyboardKey key, {
  bool shift = false,
  bool alt = false,
}) {
  final isMacOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  return SingleActivator(
    key,
    control: !isMacOS,
    meta: isMacOS,
    shift: shift,
    alt: alt,
  );
}

/// Human-readable label for the primary shortcut modifier (`'Cmd'` on macOS,
/// `'Ctrl'` on Linux, Windows, Android, and Web).
String get adwPrimaryModifierLabel =>
    (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) ? 'Cmd' : 'Ctrl';

/// Formats a shortcut accelerator label using the platform-appropriate primary
/// modifier (e.g. `adwFormatShortcut('T')` → `'Ctrl+T'` or `'Cmd+T'`).
String adwFormatShortcut(
  String key, {
  bool shift = false,
  bool alt = false,
}) {
  final parts = <String>[
    if (shift) 'Shift',
    if (alt) 'Alt',
    adwPrimaryModifierLabel,
    key,
  ];
  return parts.join('+');
}

/// Adds [callback] to [bindings] unless [configured] is `null`.
///
/// When [configured] is [adwDefaultShortcut], [defaultActivator] is used;
/// otherwise [configured] replaces the default binding.
void addAdwShortcut(
  Map<ShortcutActivator, VoidCallback> bindings,
  ShortcutActivator? configured,
  ShortcutActivator defaultActivator,
  VoidCallback callback,
) {
  if (configured == null) return;
  final effective =
      identical(configured, adwDefaultShortcut) ? defaultActivator : configured;
  bindings[effective] = callback;
}

/// Adds zoom-in, zoom-out, and zoom-reset bindings to [bindings].
///
/// Each slot defaults to [adwDefaultShortcut], which binds standard, shifted
/// `+`, and numpad variants for international/Spanish keyboard layouts. Pass a
/// custom [ShortcutActivator] to replace a slot, or `null` to disable it.
void addAdwZoomShortcuts(
  Map<ShortcutActivator, VoidCallback> bindings, {
  required VoidCallback onZoomIn,
  required VoidCallback onZoomOut,
  required VoidCallback onResetZoom,
  ShortcutActivator? zoomIn = adwDefaultShortcut,
  ShortcutActivator? zoomOut = adwDefaultShortcut,
  ShortcutActivator? resetZoom = adwDefaultShortcut,
  bool requirePrimaryModifier = true,
}) {
  final isMacOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  if (zoomIn != null) {
    if (identical(zoomIn, adwDefaultShortcut)) {
      if (requirePrimaryModifier) {
        bindings[adwPrimaryActivator(LogicalKeyboardKey.equal)] = onZoomIn;
        bindings[adwPrimaryActivator(LogicalKeyboardKey.equal, shift: true)] =
            onZoomIn;
        bindings[adwPrimaryActivator(LogicalKeyboardKey.add)] = onZoomIn;
        bindings[adwPrimaryActivator(LogicalKeyboardKey.add, shift: true)] =
            onZoomIn;
        bindings[adwPrimaryActivator(LogicalKeyboardKey.numpadAdd)] = onZoomIn;
      } else {
        bindings[const SingleActivator(LogicalKeyboardKey.equal)] = onZoomIn;
        bindings[const SingleActivator(LogicalKeyboardKey.equal, shift: true)] =
            onZoomIn;
        bindings[const SingleActivator(LogicalKeyboardKey.add)] = onZoomIn;
        bindings[const SingleActivator(LogicalKeyboardKey.add, shift: true)] =
            onZoomIn;
        bindings[const SingleActivator(LogicalKeyboardKey.numpadAdd)] =
            onZoomIn;
        bindings[SingleActivator(
          LogicalKeyboardKey.equal,
          control: !isMacOS,
          meta: isMacOS,
        )] = onZoomIn;
      }
    } else {
      bindings[zoomIn] = onZoomIn;
    }
  }

  if (zoomOut != null) {
    if (identical(zoomOut, adwDefaultShortcut)) {
      if (requirePrimaryModifier) {
        bindings[adwPrimaryActivator(LogicalKeyboardKey.minus)] = onZoomOut;
        bindings[adwPrimaryActivator(LogicalKeyboardKey.numpadSubtract)] =
            onZoomOut;
      } else {
        bindings[const SingleActivator(LogicalKeyboardKey.minus)] = onZoomOut;
        bindings[const SingleActivator(LogicalKeyboardKey.numpadSubtract)] =
            onZoomOut;
        bindings[SingleActivator(
          LogicalKeyboardKey.minus,
          control: !isMacOS,
          meta: isMacOS,
        )] = onZoomOut;
      }
    } else {
      bindings[zoomOut] = onZoomOut;
    }
  }

  if (resetZoom != null) {
    if (identical(resetZoom, adwDefaultShortcut)) {
      if (requirePrimaryModifier) {
        bindings[adwPrimaryActivator(LogicalKeyboardKey.digit0)] = onResetZoom;
        bindings[adwPrimaryActivator(LogicalKeyboardKey.numpad0)] = onResetZoom;
      } else {
        bindings[const SingleActivator(LogicalKeyboardKey.digit0)] =
            onResetZoom;
        bindings[const SingleActivator(LogicalKeyboardKey.numpad0)] =
            onResetZoom;
        bindings[SingleActivator(
          LogicalKeyboardKey.digit0,
          control: !isMacOS,
          meta: isMacOS,
        )] = onResetZoom;
      }
    } else {
      bindings[resetZoom] = onResetZoom;
    }
  }
}

/// Pure Flutter widget that scopes keyboard shortcut bindings to a view or
/// region and keeps focus alive across clicks, window activation changes, and
/// closed overlays (`AdwPopover`, `AdwDialog`).
///
/// ## Recommended Architecture
///
/// * **One scope per view/screen:** Wrap each top-level view or page in a
///   single [AdwShortcutScope] rather than wrapping individual buttons or
///   actions in separate [Focus] widgets, which causes competing focus nodes.
/// * **Platform-aware modifiers:** Use [adwPrimaryActivator] to map `Cmd` on
///   macOS and `Ctrl` on Linux, Windows, Android, and Web automatically.
/// * **Zoom keys across keyboard layouts:** Use [addAdwZoomShortcuts] to bind
///   standard, shifted `+`, and numpad variants for international keyboards.
/// * **Focus restoration:** Closing an `AdwDialog` or `AdwPopover` restores
///   focus to the active [AdwShortcutScope], and editing inside an
///   [EditableText] is never interrupted.
/// * **Overridable/disableable defaults:** For configurable shortcut objects,
///   use [adwDefaultShortcut] with [addAdwShortcut] so callers can keep the
///   platform default, replace the activator, or pass `null` to disable it.
///
/// ```dart
/// AdwWindow(
///   headerBar: const AdwHeaderBar(
///     titleWidget: AdwWindowTitle(title: 'My App'),
///   ),
///   child: AdwShortcutScope(
///     debugLabel: 'MainView',
///     bindings: {
///       adwPrimaryActivator(LogicalKeyboardKey.keyN): _createNew,
///       adwPrimaryActivator(LogicalKeyboardKey.keyF): _openSearch,
///     },
///     extraShortcuts: customShortcuts,
///     child: const MyContent(),
///   ),
/// )
/// ```
///
/// {@category Layout}
class AdwShortcutScope extends StatefulWidget {
  /// Primary shortcut bindings for this scope.
  final Map<ShortcutActivator, VoidCallback> bindings;

  /// Optional extra shortcuts merged on top of [bindings].
  final Map<ShortcutActivator, VoidCallback>? extraShortcuts;

  /// Optional callback invoked when the mouse back button is pressed inside
  /// this scope (only when non-null, so unhandled events can bubble to an
  /// enclosing navigation view).
  final VoidCallback? onMouseBack;

  /// Optional callback invoked when the mouse forward button is pressed inside
  /// this scope (only when non-null, so unhandled events can bubble to an
  /// enclosing navigation view).
  final VoidCallback? onMouseForward;

  /// Whether this scope should request focus automatically when mounted.
  final bool autofocus;

  /// Optional debug label for the internal [FocusNode].
  final String? debugLabel;

  /// Descendant subtree covered by these shortcuts.
  final Widget child;

  const AdwShortcutScope({
    super.key,
    required this.bindings,
    this.extraShortcuts,
    this.onMouseBack,
    this.onMouseForward,
    this.autofocus = true,
    this.debugLabel,
    required this.child,
  });

  @override
  State<AdwShortcutScope> createState() => _AdwShortcutScopeState();
}

class _AdwShortcutScopeState extends State<AdwShortcutScope> {
  late final FocusNode _focusNode = FocusNode(
    debugLabel: widget.debugLabel ?? 'AdwShortcutScope',
  );
  bool _wasWindowActive = false;
  bool _isWindowActive = true;
  ModalRoute<dynamic>? _route;

  void _ensureFocusIfIdle() {
    if (!widget.autofocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focusNode.hasFocus || !_focusNode.canRequestFocus) {
        return;
      }
      if (!_isWindowActive || (_route != null && !_route!.isCurrent)) {
        return;
      }
      final primary = FocusManager.instance.primaryFocus;
      final scope = _focusNode.enclosingScope;
      // Only claim focus when focus is genuinely idle (not held by a modal
      // dialog, popover, button, or editable text field).
      if (primary == null || primary == scope) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onGlobalFocusChange);
    _ensureFocusIfIdle();
  }

  void _onGlobalFocusChange() {
    if (!mounted || _focusNode.hasFocus || !widget.autofocus) return;
    if (!_isWindowActive || (_route != null && !_route!.isCurrent)) return;
    final primary = FocusManager.instance.primaryFocus;
    final scope = _focusNode.enclosingScope;
    if (primary == null || primary == scope) {
      _ensureFocusIfIdle();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    final isActive = AdwWindowScope.maybeOf(context)?.isActive ?? true;
    _isWindowActive = isActive;
    if (isActive && !_wasWindowActive) {
      _ensureFocusIfIdle();
    }
    _wasWindowActive = isActive;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onGlobalFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBindings = <ShortcutActivator, VoidCallback>{
      ...widget.bindings,
      ...?widget.extraShortcuts,
    };
    return CallbackShortcuts(
      bindings: effectiveBindings,
      child: Focus(
        focusNode: _focusNode,
        autofocus: widget.autofocus,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if (!_focusNode.hasFocus) {
              _focusNode.requestFocus();
            }
            adwHandleMouseNavigationEvent(
              event,
              onBack: widget.onMouseBack,
              onForward: widget.onMouseForward,
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}
