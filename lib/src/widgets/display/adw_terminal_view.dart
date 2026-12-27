import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../core/adw_scrollbar.dart';
import '../controls/adw_text_selection.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_theme.dart';
import '../overlays/adw_popover.dart';

part 'adw_terminal_controller.dart';
part 'adw_terminal_painter.dart';

/// Single-terminal GNOME Console (`kgx`) style widget.
///
/// Renders a virtualized monospace terminal backed by [AdwTerminalController]
/// with blinking cursor, mouse/touch text selection, platform-native copy/paste
/// shortcuts (`Ctrl+Shift+C`/`V` on Linux, `Ctrl+C`/`V` on Windows when text is
/// selected, `Cmd+C`/`V` on macOS), and a right-click / long-press context menu.
///
/// **Use cases:** Embedded shells, build/CI log viewers, SSH clients,
/// developer tools, or as the terminal canvas inside `AdwConsoleView`.
///
/// ```dart
/// final controller = AdwTerminalController();
/// AdwTerminalView(
///   controller: controller,
///   onInput: (data) => pty.write(data),
/// )
/// ```
///
/// {@category Display}
class AdwTerminalView extends StatefulWidget {
  final AdwTerminalController controller;
  final ValueChanged<String>? onInput;
  final void Function(int cols, int rows)? onResize;
  final bool readOnly;
  final bool autofocus;
  final double fontSize;
  final EdgeInsets padding;
  final bool enableFontZoomShortcuts;
  final VoidCallback? onOpenInFileManager;
  final List<Widget> Function(
    BuildContext context,
    AdwPopoverHandle handle,
  )? contextMenuBuilder;

  const AdwTerminalView({
    super.key,
    required this.controller,
    this.onInput,
    this.onResize,
    this.readOnly = false,
    this.autofocus = true,
    this.fontSize = 14.0,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 8),
    this.enableFontZoomShortcuts = true,
    this.onOpenInFileManager,
    this.contextMenuBuilder,
  });

  @override
  State<AdwTerminalView> createState() => _AdwTerminalViewState();
}

class _AdwTerminalViewState extends State<AdwTerminalView>
    with WidgetsBindingObserver
    implements TextInputClient {
  static const String _touchImeSentinel = '\u200B';

  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<bool> _cursorBlinkNotifier = ValueNotifier<bool>(true);
  late Listenable _painterRepaint;
  final MagnifierController _magnifierController = MagnifierController();
  final ValueNotifier<MagnifierInfo> _magnifierInfo =
      ValueNotifier<MagnifierInfo>(MagnifierInfo.empty);
  final ContextMenuController _touchToolbarController = ContextMenuController();
  TextInputConnection? _textInputConnection;
  TextEditingValue _textEditingValue = TextEditingValue.empty;
  ModalRoute<dynamic>? _observedRoute;
  Animation<double>? _routeAnimation;
  ValueNotifier<bool>? _userGestureNotifier;
  Timer? _blinkTimer;
  double _fontSize = 14.0;
  double _cellWidth = 8.4;
  double _cellHeight = 18.0;
  TextStyle? _measuredBaseStyle;
  int _lastTotalLines = 0;
  int _lastBlockCount = 0;
  bool _lastHasSelection = false;
  AdwTerminalPosition? _lastSelectionStart;
  AdwTerminalPosition? _lastSelectionEnd;
  bool _pinnedToBottom = true;
  bool _touchSelectionActive = false;
  bool _attachedResponseCallback = false;
  int? _pendingResizeCols;
  int? _pendingResizeRows;
  bool? _draggingHandleIsStart;
  AdwTerminalPosition? _draggingHandleFixedAnchor;
  AdwTerminalPosition? _draggingHandleCurrentPos;

  AdwTerminalPosition? _dragAnchor;
  AdwTerminalPosition? _longPressAnchor;
  int? _secondaryPointer;
  Offset? _secondaryOrigin;
  int _tapCount = 0;
  DateTime? _lastTapTime;
  Offset? _lastTapPos;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fontSize = widget.fontSize;
    _lastTotalLines = widget.controller.totalLines;
    _lastBlockCount = widget.controller.blocks.length;
    _lastHasSelection = widget.controller.hasSelection;
    _lastSelectionStart = widget.controller.selectionStart;
    _lastSelectionEnd = widget.controller.selectionEnd;
    _painterRepaint = Listenable.merge([
      widget.controller,
      _cursorBlinkNotifier,
      _scrollController,
    ]);
    widget.controller.addListener(_handleControllerChanged);
    if (widget.controller.onTerminalResponse == null) {
      widget.controller.onTerminalResponse = _sendInput;
      _attachedResponseCallback = true;
    }
    _scrollController.addListener(_handleScroll);
    _focusNode.addListener(_handleFocusChanged);
    _startBlinkTimer();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null &&
            (!route.isCurrent ||
                (route.navigator?.userGestureInProgress ?? false) ||
                route.animation?.status == AnimationStatus.reverse ||
                route.animation?.status == AnimationStatus.dismissed)) {
          return;
        }
        _focusNode.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _observedRoute)) {
      _detachRouteListeners();
      _observedRoute = route;
      _routeAnimation = route?.animation;
      _routeAnimation?.addStatusListener(_handleRouteAnimationStatusChanged);
      _userGestureNotifier = route?.navigator?.userGestureInProgressNotifier;
      _userGestureNotifier?.addListener(_handleRouteUserGestureChanged);
    }
    if (route != null && !route.isCurrent) {
      _dismissSoftKeyboard();
    }
  }

  void _detachRouteListeners() {
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatusChanged);
    _routeAnimation = null;
    _userGestureNotifier?.removeListener(_handleRouteUserGestureChanged);
    _userGestureNotifier = null;
    _observedRoute = null;
  }

  void _handleRouteAnimationStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      _dismissSoftKeyboard();
    }
  }

  void _handleRouteUserGestureChanged() {
    if (_userGestureNotifier?.value ?? false) {
      _dismissSoftKeyboard();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _closeTextInput();
    }
  }

  @override
  void didUpdateWidget(covariant AdwTerminalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      if (_attachedResponseCallback &&
          oldWidget.controller.onTerminalResponse == _sendInput) {
        oldWidget.controller.onTerminalResponse = null;
      }
      _attachedResponseCallback = false;
      _lastTotalLines = widget.controller.totalLines;
      _lastBlockCount = widget.controller.blocks.length;
      _lastHasSelection = widget.controller.hasSelection;
      _lastSelectionStart = widget.controller.selectionStart;
      _lastSelectionEnd = widget.controller.selectionEnd;
      _pendingResizeCols = null;
      _pendingResizeRows = null;
      _draggingHandleIsStart = null;
      _draggingHandleFixedAnchor = null;
      _draggingHandleCurrentPos = null;
      _painterRepaint = Listenable.merge([
        widget.controller,
        _cursorBlinkNotifier,
        _scrollController,
      ]);
      widget.controller.addListener(_handleControllerChanged);
      if (widget.controller.onTerminalResponse == null) {
        widget.controller.onTerminalResponse = _sendInput;
        _attachedResponseCallback = true;
      }
    }
    if (oldWidget.fontSize != widget.fontSize) {
      _fontSize = widget.fontSize;
    }
    if (widget.readOnly && !oldWidget.readOnly) {
      _closeTextInput(forceHide: true);
    }
  }

  @override
  void deactivate() {
    _dismissSoftKeyboard();
    super.deactivate();
  }

  @override
  void dispose() {
    _detachRouteListeners();
    WidgetsBinding.instance.removeObserver(this);
    if (_attachedResponseCallback &&
        widget.controller.onTerminalResponse == _sendInput) {
      widget.controller.onTerminalResponse = null;
    }
    _blinkTimer?.cancel();
    _magnifierController.hide();
    _magnifierInfo.dispose();
    _touchToolbarController.remove();
    _focusNode.removeListener(_handleFocusChanged);
    final bool hadFocus = _focusNode.hasFocus;
    final bool hadConnection = _textInputConnection != null;
    if (hadFocus) {
      _focusNode.unfocus();
    }
    _closeTextInput(forceHide: hadFocus || hadConnection);
    widget.controller.removeListener(_handleControllerChanged);
    _scrollController.removeListener(_handleScroll);
    _cursorBlinkNotifier.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startBlinkTimer() {
    _blinkTimer?.cancel();
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 530), (_) {
      if (!mounted || !_focusNode.hasFocus) return;
      _cursorBlinkNotifier.value = !_cursorBlinkNotifier.value;
    });
  }

  void _handleFocusChanged() {
    if (_focusNode.hasFocus) {
      _cursorBlinkNotifier.value = true;
      if (!widget.readOnly && (_isTouchPlatform || _isDesktopImePlatform)) {
        _openTextInput();
      }
    } else {
      _closeTextInput();
      _cursorBlinkNotifier.value = false;
    }
  }

  bool get _isTouchPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _isDesktopImePlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  bool get _hasActiveComposition =>
      _textEditingValue.composing.isValid &&
      !_textEditingValue.composing.isCollapsed;

  bool get _hasAttachedDesktopIme =>
      _isDesktopImePlatform && (_textInputConnection?.attached ?? false);

  bool _canAttachTextInput() {
    if (!mounted ||
        widget.readOnly ||
        (!_isTouchPlatform && !_isDesktopImePlatform)) {
      return false;
    }
    final route = _observedRoute ?? ModalRoute.of(context);
    if (route != null) {
      if (!route.isCurrent) return false;
      if (route.navigator?.userGestureInProgress ?? false) return false;
      final anim = route.animation;
      if (anim != null &&
          (anim.status == AnimationStatus.reverse ||
              anim.status == AnimationStatus.dismissed)) {
        return false;
      }
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return false;
    }
    return true;
  }

  TextEditingValue get _initialTextEditingValue => _isTouchPlatform
      ? const TextEditingValue(
          text: _touchImeSentinel,
          selection: TextSelection.collapsed(offset: 1),
        )
      : TextEditingValue.empty;

  void _openTextInput() {
    if (!_canAttachTextInput() || !_focusNode.hasFocus) return;
    if (_textInputConnection != null && _textInputConnection!.attached) {
      _textInputConnection!.show();
      return;
    }
    _textInputConnection = TextInput.attach(
      this,
      const TextInputConfiguration(
        inputType: TextInputType.text,
        autocorrect: false,
        enableSuggestions: false,
        inputAction: TextInputAction.newline,
      ),
    );
    _textEditingValue = _initialTextEditingValue;
    _textInputConnection!
      ..setEditingState(_textEditingValue)
      ..show();
    if (_isDesktopImePlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncTextInputCursorRect();
      });
    }
  }

  void _syncTextInputCursorRect() {
    final conn = _textInputConnection;
    if (conn == null || !conn.attached || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final transform = box.getTransformTo(null);
    conn.setEditableSizeAndTransform(box.size, transform);
    final double scrollY =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final double cursorX =
        widget.padding.left + widget.controller.cursorCol * _cellWidth;
    final double cursorY = widget.padding.top +
        widget.controller.absoluteCursorRow * _cellHeight -
        scrollY;
    conn.setComposingRect(
      Rect.fromLTWH(cursorX, cursorY, _cellWidth, _cellHeight),
    );
  }

  void _dismissSoftKeyboard() {
    final bool hadFocus = _focusNode.hasFocus;
    final bool hadConnection = _textInputConnection != null;
    if (hadFocus) {
      _focusNode.unfocus();
    }
    _closeTextInput(forceHide: hadFocus || hadConnection);
  }

  void _closeTextInput({bool forceHide = false}) {
    final conn = _textInputConnection;
    final bool hadConnection = conn != null;
    _textInputConnection = null;
    _textEditingValue = TextEditingValue.empty;
    if (conn != null && conn.attached) {
      conn.close();
    }
    if (_isTouchPlatform && (hadConnection || forceHide)) {
      final primary = FocusManager.instance.primaryFocus;
      if (primary == null || primary == _focusNode) {
        unawaited(
          SystemChannels.textInput
              .invokeMethod<void>('TextInput.hide')
              .catchError((_) {}),
        );
      }
    }
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    _pinnedToBottom = (pos.maxScrollExtent - pos.pixels) <= _cellHeight * 1.5;
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    _cursorBlinkNotifier.value = true;
    final nextTotal = widget.controller.totalLines;
    final nextBlocks = widget.controller.blocks.length;
    final nextHasSel = widget.controller.hasSelection;
    final nextSelStart = widget.controller.selectionStart;
    final nextSelEnd = widget.controller.selectionEnd;
    final bool grew = nextTotal > _lastTotalLines;
    final bool shrunk = nextTotal < _lastTotalLines;
    final bool touchHandlesMoved =
        (_touchSelectionActive || _isTouchPlatform) &&
            (nextSelStart != _lastSelectionStart ||
                nextSelEnd != _lastSelectionEnd);
    final bool structuralChanged = nextTotal != _lastTotalLines ||
        nextBlocks != _lastBlockCount ||
        nextHasSel != _lastHasSelection ||
        touchHandlesMoved;
    _lastTotalLines = nextTotal;
    _lastBlockCount = nextBlocks;
    _lastHasSelection = nextHasSel;
    _lastSelectionStart = nextSelStart;
    _lastSelectionEnd = nextSelEnd;
    if (!nextHasSel) {
      _touchSelectionActive = false;
      _draggingHandleIsStart = null;
      _draggingHandleFixedAnchor = null;
      _draggingHandleCurrentPos = null;
    }
    if (shrunk) {
      _pinnedToBottom = true;
    }
    if ((_pinnedToBottom && grew) || shrunk) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      });
    }
    if (structuralChanged) {
      setState(() {});
    }
    if (_hasAttachedDesktopIme) {
      _syncTextInputCursorRect();
    }
  }

  void _sendInput(String text) {
    if (widget.readOnly || text.isEmpty) return;
    widget.onInput?.call(text);
  }

  Future<void> _copySelection() async {
    final text = widget.controller.selectedText;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _pasteFromClipboard() async {
    if (widget.readOnly) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) {
      _sendInput(text);
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    final bool ctrl = keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
    final bool shift = keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
    final bool meta = keys.contains(LogicalKeyboardKey.metaLeft) ||
        keys.contains(LogicalKeyboardKey.metaRight);
    final bool alt = keys.contains(LogicalKeyboardKey.altLeft) ||
        keys.contains(LogicalKeyboardKey.altRight);
    final key = event.logicalKey;

    // Platform-native copy / paste shortcuts:
    // - macOS: Cmd+C / Cmd+V
    // - Windows: Ctrl+C copies when selection exists (otherwise SIGINT), Ctrl+Shift+C copies, Ctrl+V pastes
    // - Linux/Web: Ctrl+Shift+C copies, Ctrl+Shift+V pastes, Ctrl+C always sends SIGINT
    if (defaultTargetPlatform == TargetPlatform.macOS && meta) {
      if (key == LogicalKeyboardKey.keyC) {
        _copySelection();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV) {
        _pasteFromClipboard();
        return KeyEventResult.handled;
      }
    }

    if (ctrl && shift) {
      if (key == LogicalKeyboardKey.keyC) {
        _copySelection();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV) {
        _pasteFromClipboard();
        return KeyEventResult.handled;
      }
    }

    if (ctrl && !shift && !alt && !meta) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        if (key == LogicalKeyboardKey.keyC && widget.controller.hasSelection) {
          _copySelection();
          widget.controller.clearSelection();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyV) {
          _pasteFromClipboard();
          return KeyEventResult.handled;
        }
      }
      // Font zoom shortcuts (disabled when an enclosing view manages zoom).
      if (widget.enableFontZoomShortcuts) {
        if (key == LogicalKeyboardKey.equal ||
            key == LogicalKeyboardKey.numpadAdd) {
          setState(() => _fontSize = (_fontSize + 1.0).clamp(9.0, 28.0));
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.minus ||
            key == LogicalKeyboardKey.numpadSubtract) {
          setState(() => _fontSize = (_fontSize - 1.0).clamp(9.0, 28.0));
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.digit0) {
          setState(() => _fontSize = widget.fontSize);
          return KeyEventResult.handled;
        }
      }
    }

    if (widget.readOnly) return KeyEventResult.ignored;

    // While an IME (IBus/Fcitx) composition is active, let navigation,
    // commit, and cancel keys stay with the input method.
    if (_hasActiveComposition &&
        !ctrl &&
        !alt &&
        !meta &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.backspace ||
            key == LogicalKeyboardKey.tab ||
            key == LogicalKeyboardKey.escape ||
            key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowLeft)) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _sendInput('\r');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _sendInput('\x7f');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab && !ctrl && !alt && !meta) {
      _sendInput(shift ? '\x1b[Z' : '\t');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _sendInput('\x1b');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _sendInput('\x1b[A');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _sendInput('\x1b[B');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _sendInput('\x1b[C');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _sendInput('\x1b[D');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _sendInput('\x1b[H');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _sendInput('\x1b[F');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete) {
      _sendInput('\x1b[3~');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp && !ctrl && !alt && !meta) {
      _sendInput('\x1b[5~');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown && !ctrl && !alt && !meta) {
      _sendInput('\x1b[6~');
      return KeyEventResult.handled;
    }

    // Ctrl+A .. Ctrl+Z -> 0x01 .. 0x1A (leave Ctrl+Shift+* for app shortcuts).
    if (ctrl && !shift && !alt && !meta && key.keyLabel.length == 1) {
      final int upper = key.keyLabel.toUpperCase().codeUnitAt(0);
      if (upper >= 0x41 && upper <= 0x5A) {
        _sendInput(String.fromCharCode(upper - 0x40));
        return KeyEventResult.handled;
      }
    }

    final String? ch = event.character;
    if (ch != null && ch.isNotEmpty && !ctrl && !meta) {
      // On Linux desktop with an active TextInput/IME connection, plain text
      // commits arrive via updateEditingValue (supporting dead keys and CJK
      // preedit). Skip event.character when Alt is not held to avoid doubles.
      if (_hasAttachedDesktopIme && !alt) {
        return KeyEventResult.ignored;
      }
      _sendInput(alt ? '\x1b$ch' : ch);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _isPointInBlock(Offset localPosition) {
    final double scrollY =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final double y = localPosition.dy + scrollY;
    for (final block in widget.controller.blocks) {
      final double top = widget.padding.top + block.startRow * _cellHeight;
      final double bottom = top + block.rowSpan * _cellHeight;
      if (y >= top && y <= bottom) {
        return true;
      }
    }
    return false;
  }

  AdwTerminalPosition _hitTestCell(Offset localPosition) {
    final double scrollY =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final int row =
        ((localPosition.dy + scrollY - widget.padding.top) / _cellHeight)
            .floor()
            .clamp(0, math.max(0, widget.controller.totalLines - 1));
    final int col = ((localPosition.dx - widget.padding.left) / _cellWidth)
        .floor()
        .clamp(0, widget.controller.cols);
    return AdwTerminalPosition(row, col);
  }

  void _showMagnifierAt(Offset globalPosition, AdwTerminalPosition cell) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final scrollOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final localTopLeft = Offset(
      widget.padding.left + cell.col * _cellWidth,
      widget.padding.top + cell.row * _cellHeight - scrollOffset,
    );
    final globalTopLeft = box.localToGlobal(localTopLeft);
    final caretRect = Rect.fromLTWH(
      globalTopLeft.dx,
      globalTopLeft.dy,
      math.max(2.0, _cellWidth),
      _cellHeight,
    );
    final fieldTopLeft = box.localToGlobal(Offset.zero);
    final fieldBounds = fieldTopLeft & box.size;
    final lineGlobalY = box.localToGlobal(Offset(0, localTopLeft.dy)).dy;
    final currentLineBoundaries = Rect.fromLTWH(
      fieldBounds.left,
      lineGlobalY,
      fieldBounds.width,
      _cellHeight,
    );
    _magnifierInfo.value = MagnifierInfo(
      globalGesturePosition: globalPosition,
      caretRect: caretRect,
      fieldBounds: fieldBounds,
      currentLineBoundaries: currentLineBoundaries,
    );
    if (!_magnifierController.shown) {
      _magnifierController.show(
        context: context,
        builder: (ctx) =>
            AdwTextSelectionControls.magnifierConfiguration.magnifierBuilder(
              ctx,
              _magnifierController,
              _magnifierInfo,
            ) ??
            const SizedBox.shrink(),
      );
    }
  }

  void _hideMagnifier() {
    _magnifierController.hide();
    _magnifierInfo.value = MagnifierInfo.empty;
  }

  void _showTouchSelectionToolbar() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final s = widget.controller.selectionStart;
    final e = widget.controller.selectionEnd;
    if (s == null || e == null || s == e) return;
    final start = s <= e ? s : e;
    final end = s <= e ? e : s;
    final scrollOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final midCol = ((start.col + end.col) / 2.0);
    final primaryLocal = Offset(
      widget.padding.left + midCol * _cellWidth,
      widget.padding.top + start.row * _cellHeight - scrollOffset,
    );
    final secondaryLocal = Offset(
      widget.padding.left + midCol * _cellWidth,
      widget.padding.top + (end.row + 1) * _cellHeight - scrollOffset,
    );
    final primaryAnchor = box.localToGlobal(primaryLocal);
    final secondaryAnchor = box.localToGlobal(secondaryLocal);

    final items = <ContextMenuButtonItem>[
      if (widget.controller.hasSelection)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.copy,
          onPressed: () {
            _touchToolbarController.remove();
            _copySelection();
          },
        ),
      if (!widget.readOnly)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.paste,
          onPressed: () {
            _touchToolbarController.remove();
            _pasteFromClipboard();
          },
        ),
      ContextMenuButtonItem(
        type: ContextMenuButtonType.selectAll,
        onPressed: () {
          widget.controller.selectAll();
          _showTouchSelectionToolbar();
        },
      ),
      if (widget.onOpenInFileManager != null)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.custom,
          label: AdwLocalizations.of(context).openInFileManagerLabel,
          onPressed: () {
            _touchToolbarController.remove();
            widget.onOpenInFileManager!();
          },
        ),
      ContextMenuButtonItem(
        type: ContextMenuButtonType.custom,
        label: AdwLocalizations.of(context).clearLabel,
        onPressed: () {
          _touchToolbarController.remove();
          widget.controller.clear();
        },
      ),
    ];

    _touchToolbarController.show(
      context: context,
      contextMenuBuilder: (_) => AdwTextSelectionControls.buildCustomToolbar(
        anchors: TextSelectionToolbarAnchors(
          primaryAnchor: primaryAnchor,
          secondaryAnchor: secondaryAnchor,
        ),
        buttonItems: items,
        selectedText: widget.controller.selectedText,
        readOnly: widget.readOnly,
        isEditable: !widget.readOnly,
        isTouchMode: true,
        onPasteRequested: widget.readOnly ? null : _pasteFromClipboard,
      ),
    );
  }

  Future<void> _openContextMenu(Offset globalPosition) async {
    final theme = AdwTheme.of(context);
    final delegate = AdwTextSelectionControls.platformDelegate;
    List<AdwPlatformTextAction> processTextActions = const [];
    if (widget.controller.hasSelection &&
        delegate != null &&
        delegate.supportsTextActions) {
      try {
        processTextActions = (await delegate.getTextActions())
            .where((a) =>
                a.label.isNotEmpty &&
                a.packageName.isNotEmpty &&
                a.className.isNotEmpty)
            .toList(growable: false);
      } catch (_) {}
    }
    if (!mounted) return;

    showAdwPopover(
      context: context,
      anchorRect: Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      owner: Object(),
      parentAnchor: AdwPopoverAnchor.bottomLeft,
      childAnchor: AdwPopoverAnchor.topLeft,
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 240),
      builder: (popoverContext, handle) => AdwPopoverSurface(
        arrowSide: AdwPopoverArrowSide.none,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.contextMenuBuilder != null
                ? widget.contextMenuBuilder!(popoverContext, handle)
                : [
                    AdwPopoverMenuItem(
                      label: AdwLocalizations.of(popoverContext).copyLabel,
                      trailing: Text(
                        defaultTargetPlatform == TargetPlatform.windows
                            ? 'Ctrl+C'
                            : 'Ctrl+Shift+C',
                        style: theme.typography.caption.copyWith(
                          color: theme.colors.secondaryForeground,
                        ),
                      ),
                      onTap: widget.controller.hasSelection
                          ? () {
                              handle.dismiss();
                              _copySelection();
                            }
                          : null,
                    ),
                    AdwPopoverMenuItem(
                      label: AdwLocalizations.of(popoverContext).pasteLabel,
                      trailing: Text(
                        defaultTargetPlatform == TargetPlatform.windows
                            ? 'Ctrl+V'
                            : 'Ctrl+Shift+V',
                        style: theme.typography.caption.copyWith(
                          color: theme.colors.secondaryForeground,
                        ),
                      ),
                      onTap: !widget.readOnly
                          ? () {
                              handle.dismiss();
                              _pasteFromClipboard();
                            }
                          : null,
                    ),
                    AdwPopoverMenuItem(
                      label: AdwLocalizations.of(popoverContext).selectAllLabel,
                      onTap: () {
                        handle.dismiss();
                        widget.controller.selectAll();
                      },
                    ),
                    if (widget.onOpenInFileManager != null)
                      AdwPopoverMenuItem(
                        label: AdwLocalizations.of(popoverContext)
                            .openInFileManagerLabel,
                        onTap: () {
                          handle.dismiss();
                          widget.onOpenInFileManager!();
                        },
                      ),
                    if (widget.controller.hasSelection &&
                        delegate != null &&
                        delegate.supportsShare)
                      AdwPopoverMenuItem(
                        label: AdwLocalizations.of(popoverContext).shareLabel,
                        onTap: () async {
                          final text = widget.controller.selectedText;
                          handle.dismiss();
                          if (text.isEmpty) return;
                          try {
                            await delegate.shareText(text);
                          } catch (_) {}
                        },
                      ),
                    if (!widget.readOnly &&
                        delegate != null &&
                        delegate.supportsEmojiPicker)
                      AdwPopoverMenuItem(
                        label: AdwLocalizations.of(popoverContext)
                            .insertEmojiLabel,
                        onTap: () async {
                          handle.dismiss();
                          try {
                            final emoji = await delegate.pickEmoji(
                              anchor: globalPosition,
                            );
                            if (emoji != null &&
                                emoji.isNotEmpty &&
                                mounted &&
                                !widget.readOnly) {
                              _sendInput(emoji);
                            }
                          } catch (_) {}
                        },
                      ),
                    for (final action in processTextActions)
                      AdwPopoverMenuItem(
                        label: action.label,
                        onTap: () async {
                          final text = widget.controller.selectedText;
                          handle.dismiss();
                          if (text.isEmpty || delegate == null) return;
                          try {
                            await delegate.performTextAction(
                              action,
                              text: text,
                              readOnly: true,
                            );
                          } catch (_) {}
                        },
                      ),
                    AdwPopoverMenuItem(
                      label: AdwLocalizations.of(popoverContext).clearLabel,
                      onTap: () {
                        handle.dismiss();
                        widget.controller.clear();
                      },
                    ),
                  ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final baseStyle = theme.typography.body.copyWith(
      fontFamily: 'AdwaitaMono',
      package: 'adwaitter',
      fontSize: _fontSize,
      height: 1.3,
      color: theme.colors.terminalForeground,
    );

    if (_measuredBaseStyle != baseStyle) {
      final painter = TextPainter(
        text: TextSpan(text: 'M', style: baseStyle),
        textDirection: TextDirection.ltr,
      );
      try {
        painter.layout();
        _cellWidth = math.max(1.0, painter.width);
        _cellHeight = math.max(1.0, painter.height);
      } finally {
        painter.dispose();
      }
      _measuredBaseStyle = baseStyle;
    }

    final bottomInset = adwBottomSystemInset(context);

    return ColoredBox(
      color: theme.colors.terminalBackground,
      child: Focus(
        focusNode: _focusNode,
        autofocus: false,
        onKeyEvent: _handleKeyEvent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double maxW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : widget.controller.cols * _cellWidth +
                    widget.padding.horizontal;
            final double maxH = constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : widget.controller.rows * _cellHeight +
                    widget.padding.vertical +
                    bottomInset;
            final double availW = math.max(
              0.0,
              maxW - widget.padding.horizontal,
            );
            final double availH = math.max(
              0.0,
              maxH - widget.padding.vertical - bottomInset,
            );
            final int cols = math.max(1, (availW / _cellWidth).floor());
            final int rows = math.max(1, (availH / _cellHeight).floor());

            if ((cols != widget.controller.cols ||
                    rows != widget.controller.rows) &&
                (cols != _pendingResizeCols || rows != _pendingResizeRows)) {
              final bool shouldSchedule =
                  _pendingResizeCols == null && _pendingResizeRows == null;
              _pendingResizeCols = cols;
              _pendingResizeRows = rows;
              if (shouldSchedule) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final targetCols = _pendingResizeCols;
                  final targetRows = _pendingResizeRows;
                  _pendingResizeCols = null;
                  _pendingResizeRows = null;
                  if (!mounted || targetCols == null || targetRows == null) {
                    return;
                  }
                  if (targetCols == widget.controller.cols &&
                      targetRows == widget.controller.rows) {
                    return;
                  }
                  widget.controller.resize(targetCols, targetRows);
                  widget.onResize?.call(targetCols, targetRows);
                });
              }
            }

            final double contentHeight = math.max(
              maxH,
              widget.padding.vertical +
                  widget.controller.totalLines * _cellHeight +
                  bottomInset,
            );

            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) {
                _touchToolbarController.remove();
                _hideMagnifier();
                if (event.kind == PointerDeviceKind.mouse) {
                  _touchSelectionActive = false;
                }
                if (event.kind != PointerDeviceKind.touch &&
                    event.kind != PointerDeviceKind.stylus) {
                  _focusNode.requestFocus();
                }
                if ((event.buttons & kSecondaryMouseButton) != 0) {
                  _secondaryPointer = event.pointer;
                  _secondaryOrigin = event.position;
                  return;
                }
                if (event.kind == PointerDeviceKind.touch) {
                  _dragAnchor = null;
                  if (widget.controller.hasSelection &&
                      !_isPointInBlock(event.localPosition)) {
                    widget.controller.clearSelection();
                  }
                  return;
                }
                if ((event.buttons & kPrimaryMouseButton) != 0) {
                  if (_isPointInBlock(event.localPosition)) {
                    _dragAnchor = null;
                    return;
                  }
                  final now = DateTime.now();
                  if (_lastTapTime != null &&
                      _lastTapPos != null &&
                      now.difference(_lastTapTime!) <
                          const Duration(milliseconds: 350) &&
                      (event.localPosition - _lastTapPos!).distance < 12.0) {
                    _tapCount++;
                  } else {
                    _tapCount = 1;
                  }
                  _lastTapTime = now;
                  _lastTapPos = event.localPosition;
                  final cell = _hitTestCell(event.localPosition);
                  if (_tapCount == 2) {
                    widget.controller.selectWordAt(cell.row, cell.col);
                  } else if (_tapCount >= 3) {
                    widget.controller.selectLineAt(cell.row);
                    _tapCount = 0;
                  } else {
                    _dragAnchor = cell;
                    widget.controller.clearSelection();
                  }
                }
              },
              onPointerMove: (event) {
                if (event.kind != PointerDeviceKind.touch &&
                    _dragAnchor != null &&
                    (event.buttons & kPrimaryMouseButton) != 0) {
                  widget.controller.setSelection(
                    _dragAnchor!,
                    _hitTestCell(event.localPosition),
                  );
                }
              },
              onPointerUp: (event) {
                _dragAnchor = null;
                if (event.pointer == _secondaryPointer) {
                  final origin = _secondaryOrigin;
                  _secondaryPointer = null;
                  _secondaryOrigin = null;
                  if (origin != null &&
                      (event.position - origin).distance <= 24.0) {
                    _openContextMenu(event.position);
                  }
                }
              },
              onPointerCancel: (event) {
                _dragAnchor = null;
                if (event.pointer == _secondaryPointer) {
                  _secondaryPointer = null;
                  _secondaryOrigin = null;
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (!_focusNode.hasFocus) {
                    _focusNode.requestFocus();
                  } else if (!widget.readOnly && _isTouchPlatform) {
                    _openTextInput();
                  }
                },
                onLongPressStart: (details) {
                  if (!_isPointInBlock(details.localPosition)) {
                    final cell = _hitTestCell(details.localPosition);
                    _longPressAnchor = cell;
                    if (!widget.controller.hasSelection) {
                      widget.controller.selectWordAt(cell.row, cell.col);
                    }
                    _touchSelectionActive = true;
                    HapticFeedback.heavyImpact();
                    _touchToolbarController.remove();
                    _showMagnifierAt(details.globalPosition, cell);
                  }
                },
                onLongPressMoveUpdate: (details) {
                  if (_longPressAnchor != null) {
                    final cell = _hitTestCell(details.localPosition);
                    widget.controller.setSelection(_longPressAnchor!, cell);
                    _showMagnifierAt(details.globalPosition, cell);
                  }
                },
                onLongPressEnd: (details) {
                  _longPressAnchor = null;
                  _hideMagnifier();
                  if (widget.controller.hasSelection) {
                    _showTouchSelectionToolbar();
                  } else {
                    _openContextMenu(details.globalPosition);
                  }
                },
                onLongPressCancel: () {
                  _longPressAnchor = null;
                  _hideMagnifier();
                },
                child: AdwScrollbar(
                  axisDirection: AxisDirection.down,
                  controller: _scrollController,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    child: SizedBox(
                      width: maxW,
                      height: contentHeight,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _AdwTerminalPainter(
                                  repaint: _painterRepaint,
                                  controller: widget.controller,
                                  baseStyle: baseStyle,
                                  cellWidth: _cellWidth,
                                  cellHeight: _cellHeight,
                                  padding: widget.padding,
                                  viewportHeight: maxH,
                                  getScrollOffset: () =>
                                      _scrollController.hasClients
                                          ? _scrollController.offset
                                          : 0.0,
                                  foreground: theme.colors.terminalForeground,
                                  background: theme.colors.terminalBackground,
                                  cursorColor: theme.colors.terminalCursorColor,
                                  selectionColor:
                                      theme.colors.terminalSelectionBackground,
                                  selectionForeground:
                                      theme.colors.terminalSelectionForeground,
                                  ansiPalette: theme.colors.terminalAnsiPalette,
                                  isCursorVisible: () =>
                                      widget.controller.cursorVisible &&
                                      _focusNode.hasFocus &&
                                      _cursorBlinkNotifier.value &&
                                      TickerMode.valuesOf(context).enabled,
                                ),
                              ),
                            ),
                          ),
                          for (final block in widget.controller.blocks)
                            Positioned(
                              left: widget.padding.left,
                              right: widget.padding.right,
                              top: widget.padding.top +
                                  block.startRow * _cellHeight,
                              height: block.rowSpan * _cellHeight,
                              child: Padding(
                                padding: block.padding,
                                child: block.widget,
                              ),
                            ),
                          if ((_touchSelectionActive || _isTouchPlatform) &&
                              widget.controller.hasSelection)
                            ..._buildSelectionHandles(theme),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildSelectionHandles(AdwThemeData theme) {
    final s = widget.controller.selectionStart;
    final e = widget.controller.selectionEnd;
    if (s == null || e == null || s == e) return const <Widget>[];
    final normStart = s <= e ? s : e;
    final normEnd = s <= e ? e : s;
    final AdwTerminalPosition startPos;
    final AdwTerminalPosition endPos;
    if (_draggingHandleIsStart == true &&
        _draggingHandleCurrentPos != null &&
        _draggingHandleFixedAnchor != null) {
      startPos = _draggingHandleCurrentPos!;
      endPos = _draggingHandleFixedAnchor!;
    } else if (_draggingHandleIsStart == false &&
        _draggingHandleCurrentPos != null &&
        _draggingHandleFixedAnchor != null) {
      startPos = _draggingHandleFixedAnchor!;
      endPos = _draggingHandleCurrentPos!;
    } else {
      startPos = normStart;
      endPos = normEnd;
    }

    final controls = AdwTextSelectionControls.forPlatform(context);
    final handleSize = controls.getHandleSize(_cellHeight);

    Widget buildHandle({
      required AdwTerminalPosition pos,
      required AdwTerminalPosition otherPos,
      required bool isStart,
    }) {
      final type = pos <= otherPos
          ? TextSelectionHandleType.left
          : TextSelectionHandleType.right;
      final anchor = controls.getHandleAnchor(type, _cellHeight);
      final double x = widget.padding.left + pos.col * _cellWidth - anchor.dx;
      final double y =
          widget.padding.top + (pos.row + 1) * _cellHeight - anchor.dy;
      return Positioned(
        key: ValueKey<String>(
          isStart ? 'adw_terminal_handle_start' : 'adw_terminal_handle_end',
        ),
        left: x,
        top: y,
        width: handleSize.width,
        height: handleSize.height,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (details) {
            final curS = widget.controller.selectionStart;
            final curE = widget.controller.selectionEnd;
            if (curS == null || curE == null || curS == curE) return;
            final curStart = curS <= curE ? curS : curE;
            final curEnd = curS <= curE ? curE : curS;
            _draggingHandleIsStart = isStart;
            _draggingHandleFixedAnchor = isStart ? curEnd : curStart;
            _draggingHandleCurrentPos = isStart ? curStart : curEnd;
            _touchToolbarController.remove();
            _showMagnifierAt(
                details.globalPosition, _draggingHandleCurrentPos!);
          },
          onPanUpdate: (details) {
            final fixedAnchor = _draggingHandleFixedAnchor;
            final box = context.findRenderObject() as RenderBox?;
            if (box == null || fixedAnchor == null) return;
            final local = box.globalToLocal(details.globalPosition);
            final next = _hitTestCell(local);
            _draggingHandleCurrentPos = next;
            if (isStart) {
              widget.controller.setSelection(next, fixedAnchor);
            } else {
              widget.controller.setSelection(fixedAnchor, next);
            }
            _showMagnifierAt(details.globalPosition, next);
          },
          onPanEnd: (_) {
            _draggingHandleIsStart = null;
            _draggingHandleFixedAnchor = null;
            _draggingHandleCurrentPos = null;
            _hideMagnifier();
            if (mounted) setState(() {});
            _showTouchSelectionToolbar();
          },
          onPanCancel: () {
            _draggingHandleIsStart = null;
            _draggingHandleFixedAnchor = null;
            _draggingHandleCurrentPos = null;
            _hideMagnifier();
            if (mounted) setState(() {});
          },
          child: controls.buildHandle(context, type, _cellHeight),
        ),
      );
    }

    return [
      buildHandle(pos: startPos, otherPos: endPos, isStart: true),
      buildHandle(pos: endPos, otherPos: startPos, isStart: false),
    ];
  }

  // --- TextInputClient (mobile soft keyboard & desktop IME / IBus) ---

  @override
  TextEditingValue? get currentTextEditingValue => _textEditingValue;

  @override
  AutofillScope? get currentAutofillScope => null;

  String _normalizeTerminalText(String input) =>
      input.replaceAll('\r\n', '\r').replaceAll('\n', '\r');

  @override
  void updateEditingValue(TextEditingValue value) {
    final bool isComposing =
        value.composing.isValid && !value.composing.isCollapsed;
    if (isComposing) {
      _textEditingValue = value;
      if (_isDesktopImePlatform) {
        _syncTextInputCursorRect();
      }
      return;
    }

    if (_isTouchPlatform) {
      final previous = _textEditingValue;
      if (value.text.isEmpty) {
        _sendInput('\x7f');
      } else if (value.text != _touchImeSentinel) {
        final committed = value.text.replaceAll(_touchImeSentinel, '');
        if (committed.isNotEmpty) {
          _sendInput(_normalizeTerminalText(committed));
        } else if (value.text.length < previous.text.length) {
          _sendInput('\x7f');
        }
      }
      _textEditingValue = _initialTextEditingValue;
      _textInputConnection?.setEditingState(_textEditingValue);
      return;
    }

    if (value.text.isNotEmpty) {
      _sendInput(_normalizeTerminalText(value.text));
      _textEditingValue = TextEditingValue.empty;
      _textInputConnection?.setEditingState(_textEditingValue);
    } else if (_textEditingValue != TextEditingValue.empty) {
      _textEditingValue = TextEditingValue.empty;
    }
  }

  @override
  void performAction(TextInputAction action) {
    if (action == TextInputAction.newline || action == TextInputAction.done) {
      _sendInput('\r');
    }
  }

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  void showAutocorrectionPromptRect(int start, int end) {}

  @override
  void connectionClosed() {
    _textInputConnection = null;
    _textEditingValue = TextEditingValue.empty;
  }

  @override
  void didChangeInputControl(
    TextInputControl? oldControl,
    TextInputControl? newControl,
  ) {}

  @override
  void insertContent(KeyboardInsertedContent content) {}

  @override
  void insertTextPlaceholder(Size size) {}

  @override
  void removeTextPlaceholder() {}

  @override
  bool onFocusReceived() => false;

  @override
  void performSelector(String selectorName) {}

  @override
  void showToolbar() {}
}
