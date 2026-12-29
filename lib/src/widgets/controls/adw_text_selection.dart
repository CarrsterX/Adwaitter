import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderMetaData;
import 'package:flutter/services.dart'
    show Clipboard, HapticFeedback, TextInputAction, TextInputFormatter;
import 'package:flutter/widgets.dart';

import '../../l10n/adw_localizations.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';
import '../layout/adw_sub_window.dart';
import '../layout/adw_window.dart';
import '../overlays/adw_popover.dart';

part 'adw_text_selection_toolbar.dart';
part 'adw_text_magnifier.dart';

/// Descriptor for an OS-provided text processing action (such as Android
/// `ACTION_PROCESS_TEXT` entries).
///
/// {@category Controls}
class AdwPlatformTextAction {
  final String id;
  final String label;
  final String packageName;
  final String className;
  final Uint8List? iconBytes;

  const AdwPlatformTextAction({
    required this.id,
    required this.label,
    required this.packageName,
    required this.className,
    this.iconBytes,
  });
}

/// Parameters describing the active text selection lens sent to a native
/// desktop text magnifier (such as Linux GTK3/Cairo).
///
/// {@category Controls}
class AdwNativeMagnifierParams {
  final double x;
  final double y;
  final String text;
  final String fontFamily;
  final double fontSize;
  final int caretIndex;
  final int selectionStart;
  final int selectionEnd;
  final bool hasSelection;
  final int textColor;
  final int bgColor;
  final int selectionColor;
  final int cursorColor;

  const AdwNativeMagnifierParams({
    required this.x,
    required this.y,
    required this.text,
    required this.fontFamily,
    required this.fontSize,
    required this.caretIndex,
    required this.selectionStart,
    required this.selectionEnd,
    required this.hasSelection,
    required this.textColor,
    required this.bgColor,
    required this.selectionColor,
    required this.cursorColor,
  });
}

/// Optional platform bridge delegate providing native text actions, OS
/// localized menu labels, system sharing, emoji picking, and native touch
/// magnifier rendering to [AdwTextSelectionControls] and `AdwTerminalView`.
///
/// Implemented and registered automatically by `libadwaitter`. When `null`,
/// `adwaitter` stays 100% pure Flutter UI with graceful cross-platform
/// fallbacks.
///
/// {@category Controls}
abstract class AdwTextPlatformDelegate {
  bool get supportsLocalizedLabels => false;
  bool get supportsShare => false;
  bool get supportsEmojiPicker => false;
  bool get supportsTextActions => false;
  bool get supportsNativeMagnifier => false;

  Future<Map<String, String>> getLocalizedLabels() async =>
      const <String, String>{};

  Future<void> shareText(String text) async {}

  Future<String?> pickEmoji({Offset? anchor}) async => null;

  Future<List<AdwPlatformTextAction>> getTextActions() async =>
      const <AdwPlatformTextAction>[];

  Future<String?> performTextAction(
    AdwPlatformTextAction action, {
    required String text,
    required bool readOnly,
  }) async =>
      null;

  Future<bool> updateMagnifier(AdwNativeMagnifierParams params) async => false;

  Future<void> hideMagnifier() async {}
}

/// Marker widget wrapping an input container (e.g. [AdwEntry], [AdwEntryRow],
/// [AdwSearchBar]) so the touch magnifier aligns with the outer input border
/// rather than the inner text line.
///
/// {@category Controls}
class AdwInputBounds extends StatelessWidget {
  /// Input widget subtree whose outer bounds are exposed to the magnifier.
  final Widget child;

  /// Creates an input-bounds marker wrapping [child].
  const AdwInputBounds({super.key, required this.child});

  static const Object _marker = Object();

  /// Returns the global [Rect] of the nearest enclosing [AdwInputBounds], or
  /// `null` for plain selectable text without an input frame.
  static Rect? resolveBounds(BuildContext? context) {
    if (context == null || !context.mounted) return null;
    RenderObject? obj = context.findRenderObject();
    while (obj != null) {
      if (obj is RenderMetaData && identical(obj.metaData, _marker)) {
        if (obj.hasSize) {
          return obj.localToGlobal(Offset.zero) & obj.size;
        }
      }
      obj = obj.parent;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return MetaData(
      metaData: _marker,
      behavior: HitTestBehavior.translucent,
      child: child,
    );
  }
}

/// Pure-Dart Adwaita-styled [TextSelectionControls] implementing:
/// - Libadwaita teardrop `cursor-handle`s (`20×20 px` with one sharp `0px`
///   corner, rotated `45°` for `.insertion-cursor`) on touch input.
/// - Libadwaita OSD `popover.touch-selection` (horizontal dark OSD bar with
///   pointing arrow, Cut/Copy/Paste/Select All/Insert Emoji/Share/ProcessText)
///   for touch selection.
/// - Libadwaita vertical `GtkPopoverMenu` inside a free native `PopupWindow`
///   for mouse right-click (`secondaryTap`).
///
/// {@category Controls}
class AdwTextSelectionControls extends TextSelectionControls
    with TextSelectionHandleControls {
  final Color? accentColor;

  AdwTextSelectionControls({this.accentColor});

  static const double _kHandleTouchSize = 44.0;
  static const double _kHandleVisualSize = 20.0;

  /// Key attached to the active Libadwaita text magnifier widget.
  static const Key magnifierKey = ValueKey<String>('adw_text_magnifier');

  static DateTime? _lastToolbarPointerDown;

  static void _markToolbarPointerDown() {
    _lastToolbarPointerDown = DateTime.now();
  }

  static bool get _isRecentToolbarPointerDown {
    final ts = _lastToolbarPointerDown;
    if (ts == null) return false;
    return DateTime.now().difference(ts) < const Duration(milliseconds: 150);
  }

  /// Builds a [TextMagnifierConfiguration] that aligns the magnifier with the
  /// enclosing [AdwInputBounds] top border when present, or with the text
  /// line (`caretRect.top`) for plain selectable text.
  ///
  /// When [resolveEditableText] is provided, renders a crisp `2.0×` vector
  /// [TextPainter] lens instead of blurry `BackdropFilter` pixel upscaling.
  static TextMagnifierConfiguration magnifierConfigurationFor(
    Rect? Function() resolveInputBounds, {
    EditableTextState? Function()? resolveEditableText,
  }) {
    return TextMagnifierConfiguration(
      shouldDisplayHandlesInMagnifier: false,
      magnifierBuilder: (
        BuildContext context,
        MagnifierController magnifierController,
        ValueNotifier<MagnifierInfo> magnifierInfo,
      ) {
        return _AdwTextMagnifier(
          magnifierInfo: magnifierInfo,
          resolveInputBounds: resolveInputBounds,
          resolveEditableText: resolveEditableText,
        );
      },
    );
  }

  /// Default Libadwaita `popover.magnifier` configuration (aligns with text).
  static final TextMagnifierConfiguration magnifierConfiguration =
      magnifierConfigurationFor(() => null);

  /// Returns [AdwTextSelectionControls] configured with the current Adwaita
  /// accent color. Mouse gestures automatically keep handles hidden via
  /// [EditableText.showSelectionHandles], while touch gestures on Android,
  /// iOS, and Linux touchscreens display the Libadwaita teardrop handles.
  static TextSelectionControls forPlatform(BuildContext context) {
    return AdwTextSelectionControls(
      accentColor: AdwTheme.maybeOf(context)?.colors.accentColor,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdwTextSelectionControls && other.accentColor == accentColor;

  @override
  int get hashCode => accentColor.hashCode;

  static AdwTextPlatformDelegate? _platformDelegate;
  static final Map<String, Map<String, String>> _localizedLabelsByLocale =
      <String, Map<String, String>>{};
  static final Set<String> _requestedLabelLocales = <String>{};

  /// Active platform text-actions and portal delegate, or `null` in pure-UI
  /// mode (registered automatically by `libadwaitter`).
  static AdwTextPlatformDelegate? get platformDelegate => _platformDelegate;

  static set platformDelegate(AdwTextPlatformDelegate? value) {
    if (identical(_platformDelegate, value)) return;
    _platformDelegate = value;
    _localizedLabelsByLocale.clear();
    _requestedLabelLocales.clear();
    _AdwTextMagnifierState._nativeLinuxMagnifierUnsupported = false;
  }

  static String _localeCacheKey(BuildContext context) {
    return Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? 'en';
  }

  static Map<String, String> _fallbackLocalizedLabels(BuildContext context) {
    final l10n = AdwLocalizations.of(context);
    return <String, String>{
      'copy': l10n.copyLabel,
      'paste': l10n.pasteLabel,
      'selectAll': l10n.selectAllLabel,
      'share': l10n.shareLabel,
      'insertEmoji': l10n.insertEmojiLabel,
    };
  }

  static Map<String, String> _cachedLocalizedLabels(BuildContext context) {
    if (!_shouldUseOsLocalizedLabels(context)) {
      return const <String, String>{};
    }
    final key = _localeCacheKey(context);
    final cached = _localizedLabelsByLocale[key];
    if (cached != null) return cached;
    return _fallbackLocalizedLabels(context);
  }

  static bool _shouldUseOsLocalizedLabels(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    return locale != null && locale.languageCode != 'en';
  }

  static Future<Map<String, String>> _ensureLocalizedLabels(
    BuildContext context,
  ) async {
    if (!_shouldUseOsLocalizedLabels(context)) {
      return const <String, String>{};
    }
    final key = _localeCacheKey(context);
    final fallback = _fallbackLocalizedLabels(context);
    final existing = _localizedLabelsByLocale[key];
    if (existing != null) return existing;
    final delegate = _platformDelegate;
    if (!_requestedLabelLocales.contains(key) &&
        delegate != null &&
        delegate.supportsLocalizedLabels) {
      _requestedLabelLocales.add(key);
      try {
        final raw = await delegate.getLocalizedLabels();
        if (raw.isNotEmpty) {
          final merged = <String, String>{...fallback, ...raw};
          _localizedLabelsByLocale[key] = merged;
          return merged;
        }
      } catch (_) {
        // Fall back to AdwLocalizations / English defaults if delegate fails.
      }
    }
    return _localizedLabelsByLocale[key] ?? fallback;
  }

  /// Adwaita context menu builder for [EditableText.contextMenuBuilder].
  ///
  /// Distinguishes mouse right-click (`lastSecondaryTapDownPosition != null`,
  /// rendered as a vertical `GtkPopoverMenu`) from touch selection
  /// (`lastSecondaryTapDownPosition == null`, rendered as a horizontal OSD
  /// `popover.touch-selection` with pointing arrow).
  static Widget contextMenuBuilder(
    BuildContext context,
    EditableTextState editableTextState, {
    bool? isTouch,
  }) {
    final items = List<ContextMenuButtonItem>.of(
      editableTextState.contextMenuButtonItems,
    );
    final value = editableTextState.textEditingValue;
    final hasSelection =
        value.selection.isValid && !value.selection.isCollapsed;
    final selectedText =
        hasSelection ? value.selection.textInside(value.text) : '';
    final isSecondaryTap =
        editableTextState.renderEditable.lastSecondaryTapDownPosition != null;
    final isTouchMode = isTouch ??
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS ||
            !isSecondaryTap);
    final delegate = _platformDelegate;

    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        selectedText.isNotEmpty &&
        delegate != null &&
        delegate.supportsShare &&
        !items.any((i) => i.type == ContextMenuButtonType.share)) {
      items.add(
        ContextMenuButtonItem(
          type: ContextMenuButtonType.share,
          label: 'Share',
          onPressed: () {
            ContextMenuController.removeAny();
            delegate.shareText(selectedText).catchError((_) {});
          },
        ),
      );
    }

    if (!editableTextState.widget.readOnly &&
        delegate != null &&
        delegate.supportsEmojiPicker) {
      final anchor = editableTextState.contextMenuAnchors.primaryAnchor;
      items.add(
        ContextMenuButtonItem(
          type: ContextMenuButtonType.custom,
          label: 'Insert Emoji',
          onPressed: () {
            ContextMenuController.removeAny();
            _insertNativeEmoji(delegate, editableTextState, anchor);
          },
        ),
      );
    }

    return _AdwTextSelectionToolbar(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: items,
      selectedText: selectedText,
      readOnly: editableTextState.widget.readOnly,
      isEditable: true,
      isTouchMode: isTouchMode,
      onPasteRequested: editableTextState.widget.readOnly
          ? null
          : () {
              if (editableTextState.mounted) {
                editableTextState.pasteText(SelectionChangedCause.toolbar);
              }
            },
      onReplaceSelectedText: (replacement) {
        if (!editableTextState.mounted || editableTextState.widget.readOnly) {
          return;
        }
        final current = editableTextState.textEditingValue;
        final sel = current.selection;
        if (!sel.isValid) return;
        final nextText =
            current.text.replaceRange(sel.start, sel.end, replacement);
        editableTextState.userUpdateTextEditingValue(
          current.copyWith(
            text: nextText,
            selection:
                TextSelection.collapsed(offset: sel.start + replacement.length),
            composing: TextRange.empty,
          ),
          SelectionChangedCause.toolbar,
        );
      },
    );
  }

  static Future<void> _insertNativeEmoji(
    AdwTextPlatformDelegate delegate,
    EditableTextState editableTextState,
    Offset anchor,
  ) async {
    try {
      final emoji = await delegate.pickEmoji(anchor: anchor);
      if (emoji != null &&
          emoji.isNotEmpty &&
          editableTextState.mounted &&
          !editableTextState.widget.readOnly) {
        final current = editableTextState.textEditingValue;
        final sel = current.selection;
        final start = sel.isValid ? sel.start : current.text.length;
        final end = sel.isValid ? sel.end : current.text.length;
        final nextText = current.text.replaceRange(start, end, emoji);
        editableTextState.userUpdateTextEditingValue(
          current.copyWith(
            text: nextText,
            selection: TextSelection.collapsed(offset: start + emoji.length),
            composing: TextRange.empty,
          ),
          SelectionChangedCause.toolbar,
        );
      }
    } catch (_) {
      // Ignore if delegate does not support emoji picking.
    }
  }

  /// Builds the Libadwaita OSD `popover.touch-selection` or desktop context
  /// toolbar for custom text widgets such as `AdwTerminalView`.
  static Widget buildCustomToolbar({
    required TextSelectionToolbarAnchors anchors,
    required List<ContextMenuButtonItem> buttonItems,
    String selectedText = '',
    bool readOnly = false,
    bool isEditable = true,
    bool isTouchMode = true,
    VoidCallback? onPasteRequested,
  }) {
    return _AdwTextSelectionToolbar(
      anchors: anchors,
      buttonItems: buttonItems,
      selectedText: selectedText,
      readOnly: readOnly,
      isEditable: isEditable,
      isTouchMode: isTouchMode,
      onPasteRequested: onPasteRequested,
    );
  }

  /// Adwaita context menu builder for [SelectableRegion.contextMenuBuilder].
  ///
  /// On Linux, touch selection on non-input selectable text hides the touch
  /// menu by default (matching native GTK4 / Libadwaita) unless
  /// [enableLinuxTouchMenu] is `true`. Mouse right-click always shows the
  /// vertical desktop popover menu, and Android/iOS always show the touch bar.
  static Widget selectableContextMenuBuilder(
    BuildContext context,
    SelectableRegionState selectableRegionState, {
    bool enableLinuxTouchMenu = false,
  }) {
    final anchors = selectableRegionState.contextMenuAnchors;
    final isTouchMode = anchors.secondaryAnchor != null ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    if (isTouchMode &&
        !enableLinuxTouchMenu &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.linux) {
      return const SizedBox.shrink();
    }
    return _AdwTextSelectionToolbar(
      anchors: anchors,
      buttonItems: selectableRegionState.contextMenuButtonItems,
      isTouchMode: isTouchMode,
    );
  }

  @override
  Size getHandleSize(double textLineHeight) =>
      const Size(_kHandleTouchSize, _kHandleTouchSize);

  @override
  Offset getHandleAnchor(TextSelectionHandleType type, double textLineHeight) {
    const double leftInset = (_kHandleTouchSize - _kHandleVisualSize) / 2;
    switch (type) {
      case TextSelectionHandleType.left:
        // cursor-handle.top: sharp top-right corner of the 20x20 teardrop.
        return const Offset(leftInset + _kHandleVisualSize, 2.0);
      case TextSelectionHandleType.right:
        // cursor-handle.bottom: sharp top-left corner of the 20x20 teardrop
        // shifted +1px (transform: translateX(1px)).
        return const Offset(leftInset + 1.0, 2.0);
      case TextSelectionHandleType.collapsed:
        // cursor-handle.insertion-cursor: top vertex of the 45-degree rotated
        // 20x20 teardrop.
        return const Offset(_kHandleTouchSize / 2, 2.0);
    }
  }

  @override
  Widget buildHandle(
    BuildContext context,
    TextSelectionHandleType type,
    double textLineHeight, [
    VoidCallback? onTap,
  ]) {
    final theme = AdwTheme.maybeOf(context);
    final Color color =
        accentColor ?? theme?.colors.accentColor ?? AdwColors.accentBlue;

    final Widget handle = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => HapticFeedback.mediumImpact(),
      child: _AdwSelectionHandle(
        type: type,
        color: color,
      ),
    );

    if (onTap == null) return handle;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap,
      child: handle,
    );
  }
}

/// Exact Libadwaita teardrop `cursor-handle` widget:
/// - `cursor-handle > contents`: `20×20 px`, `border-radius: 50%`,
///   `background-color: var(--accent-bg-color)`.
/// - `.top` ([TextSelectionHandleType.left]): `border-top-right-radius: 0`.
/// - `.bottom` ([TextSelectionHandleType.right]): `border-top-left-radius: 0`,
///   `translateX(1px)`.
/// - `.insertion-cursor` ([TextSelectionHandleType.collapsed]):
///   `border-top-left-radius: 0`, `rotate(45deg)`.
class _AdwSelectionHandle extends StatefulWidget {
  final TextSelectionHandleType type;
  final Color color;

  const _AdwSelectionHandle({
    required this.type,
    required this.color,
  });

  @override
  State<_AdwSelectionHandle> createState() => _AdwSelectionHandleState();
}

class _AdwSelectionHandleState extends State<_AdwSelectionHandle> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    const double touchSize = AdwTextSelectionControls._kHandleTouchSize;
    const double visualSize = AdwTextSelectionControls._kHandleVisualSize;
    const double leftInset = (touchSize - visualSize) / 2;
    const Radius round = Radius.circular(visualSize / 2);

    final BorderRadius borderRadius = switch (widget.type) {
      TextSelectionHandleType.left => const BorderRadius.only(
          topLeft: round,
          bottomLeft: round,
          bottomRight: round,
          topRight: Radius.zero,
        ),
      TextSelectionHandleType.right ||
      TextSelectionHandleType.collapsed =>
        const BorderRadius.only(
          topRight: round,
          bottomLeft: round,
          bottomRight: round,
          topLeft: Radius.zero,
        ),
    };

    Widget droplet = AnimatedScale(
      scale: _pressed ? 1.12 : 1.0,
      duration: AdwCurves.resolve(
        context,
        const Duration(milliseconds: 120),
      ),
      curve: Curves.easeOutCubic,
      child: Container(
        width: visualSize,
        height: visualSize,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: borderRadius,
          boxShadow: AdwTheme.maybeOf(context)?.colors.selectionHandleShadows ??
              AdwColors.selectionHandleShadows,
        ),
      ),
    );

    final double left;
    final double top;
    if (widget.type == TextSelectionHandleType.collapsed) {
      // Center of the 20x20 square at (22, 16) so its rotated top vertex
      // (14.14px above center) lands at (22, 2).
      left = leftInset;
      top = 6.0;
      droplet = Transform.rotate(
        angle: math.pi / 4,
        alignment: Alignment.center,
        child: droplet,
      );
    } else if (widget.type == TextSelectionHandleType.right) {
      left = leftInset + 1.0;
      top = 2.0;
    } else {
      left = leftInset;
      top = 2.0;
    }

    return TextFieldTapRegion(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          if (mounted && !_pressed) setState(() => _pressed = true);
        },
        onPointerUp: (_) {
          if (mounted && _pressed) setState(() => _pressed = false);
        },
        onPointerCancel: (_) {
          if (mounted && _pressed) setState(() => _pressed = false);
        },
        child: SizedBox(
          width: touchSize,
          height: touchSize,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: left,
                top: top,
                child: droplet,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable [SelectableRegion] wrapper with consistent Adwaita styling,
/// teardrop touch handles, OSD touch selection toolbar, vertical desktop
/// popover menu, touch magnifier, and tap-outside unfocus handling.
///
/// {@category Controls}
class AdwSelectableRegion extends StatefulWidget {
  final Widget child;
  final FocusNode? focusNode;

  /// Whether to show the touch selection toolbar on Linux touchscreens.
  ///
  /// Defaults to `false` to match native GTK4 / Libadwaita behavior, where
  /// non-input selectable text does not open a touch selection popover on
  /// Linux (mouse right-click still opens the vertical desktop popover menu).
  /// On Android and iOS the touch selection toolbar is always shown.
  final bool enableLinuxTouchMenu;

  const AdwSelectableRegion({
    super.key,
    required this.child,
    this.focusNode,
    this.enableLinuxTouchMenu = false,
  });

  @override
  State<AdwSelectableRegion> createState() => _AdwSelectableRegionState();
}

class _AdwSelectableRegionState extends State<AdwSelectableRegion> {
  FocusNode? _internalFocusNode;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void dispose() {
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.maybeOf(context);
    final accentColor = theme?.colors.accentColor ?? AdwColors.accentBlue;
    final hasOverlay = Overlay.maybeOf(context) != null;

    return DefaultSelectionStyle(
      selectionColor: accentColor.withValues(alpha: 0.3),
      cursorColor: accentColor,
      child: TextFieldTapRegion(
        onTapOutside: (_) {
          if (AdwTextSelectionControls._isRecentToolbarPointerDown) {
            return;
          }
          if (_focusNode.hasFocus) {
            _focusNode.unfocus();
          }
        },
        child: SelectableRegion(
          focusNode: _focusNode,
          selectionControls: AdwTextSelectionControls.forPlatform(context),
          contextMenuBuilder: hasOverlay
              ? (ctx, state) =>
                  AdwTextSelectionControls.selectableContextMenuBuilder(
                    ctx,
                    state,
                    enableLinuxTouchMenu: widget.enableLinuxTouchMenu,
                  )
              : null,
          magnifierConfiguration: hasOverlay
              ? AdwTextSelectionControls.magnifierConfiguration
              : TextMagnifierConfiguration.disabled,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Reusable [EditableText] wrapper with full touch & pointer text selection
/// ([TextSelectionGestureDetectorBuilder], Libadwaita teardrop `cursor-handle`s
/// on touch, OSD `popover.touch-selection` on touch, and vertical
/// `GtkPopoverMenu` on mouse right-click).
///
/// {@category Controls}
class AdwEditableText extends StatefulWidget {
  final GlobalKey<EditableTextState>? editableTextKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final TextStyle style;
  final Color cursorColor;
  final Color backgroundCursorColor;
  final Color selectionColor;
  final bool obscureText;
  final bool readOnly;
  final double cursorWidth;
  final bool? cursorOpacityAnimates;
  final bool showCursor;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextAlign textAlign;
  final TextInputAction? textInputAction;
  final int? maxLines;
  final int? minLines;
  final bool expands;
  final ScrollController? scrollController;
  final ScrollPhysics? scrollPhysics;
  final UndoHistoryController? undoController;
  final bool autofocus;
  final EdgeInsets scrollPadding;
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TapRegionCallback? onTapOutside;

  const AdwEditableText({
    super.key,
    this.editableTextKey,
    required this.controller,
    required this.focusNode,
    required this.style,
    required this.cursorColor,
    required this.backgroundCursorColor,
    required this.selectionColor,
    this.obscureText = false,
    this.readOnly = false,
    this.cursorWidth = 1.5,
    this.cursorOpacityAnimates,
    this.showCursor = true,
    this.textAlign = TextAlign.start,
    this.keyboardType,
    this.textInputAction,
    this.maxLines = 1,
    this.minLines,
    this.expands = false,
    this.scrollController,
    this.scrollPhysics,
    this.undoController,
    this.autofocus = false,
    this.scrollPadding = const EdgeInsets.fromLTRB(20.0, 20.0, 20.0, 96.0),
    this.inputFormatters,
    this.onEditingComplete,
    this.onChanged,
    this.onSubmitted,
    this.onTapOutside,
  });

  @override
  State<AdwEditableText> createState() => _AdwEditableTextState();
}

class _AdwEditableTextState extends State<AdwEditableText>
    implements TextSelectionGestureDetectorBuilderDelegate {
  final GlobalKey<EditableTextState> _internalEditableTextKey =
      GlobalKey<EditableTextState>();

  @override
  GlobalKey<EditableTextState> get editableTextKey =>
      widget.editableTextKey ?? _internalEditableTextKey;

  late final TextSelectionGestureDetectorBuilder
      _selectionGestureDetectorBuilder;
  late final TextMagnifierConfiguration _magnifierConfiguration;
  bool _showSelectionHandles = false;
  PointerDeviceKind _lastPointerKind = PointerDeviceKind.mouse;

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  @override
  void initState() {
    super.initState();
    _selectionGestureDetectorBuilder =
        _AdwSelectionGestureDetectorBuilder(delegate: this);
    _magnifierConfiguration =
        AdwTextSelectionControls.magnifierConfigurationFor(
      () => mounted ? AdwInputBounds.resolveBounds(context) : null,
      resolveEditableText: () => editableTextKey.currentState,
    );
  }

  bool _shouldShowSelectionHandles(SelectionChangedCause? cause) {
    if (!_selectionGestureDetectorBuilder.shouldShowSelectionToolbar ||
        !_selectionGestureDetectorBuilder.shouldShowSelectionHandles) {
      return false;
    }
    if (cause == SelectionChangedCause.keyboard) {
      return false;
    }
    if (widget.readOnly && widget.controller.selection.isCollapsed) {
      return false;
    }
    if (cause == SelectionChangedCause.longPress ||
        cause == SelectionChangedCause.stylusHandwriting) {
      return true;
    }
    if (widget.controller.text.isNotEmpty) {
      return true;
    }
    return false;
  }

  void _handleSelectionChanged(
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    final willShow = _shouldShowSelectionHandles(cause);
    if (willShow != _showSelectionHandles) {
      setState(() {
        _showSelectionHandles = willShow;
      });
    }
    if (cause == SelectionChangedCause.longPress) {
      editableTextKey.currentState?.bringIntoView(selection.extent);
    }
  }

  void _handleSelectionHandleTapped() {
    if (widget.controller.selection.isCollapsed) {
      editableTextKey.currentState?.toggleToolbar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasOverlay = Overlay.maybeOf(context) != null;
    final bool isWindowActive =
        AdwWindowScope.maybeOf(context)?.isActive ?? true;
    final bool effectiveCursorOpacityAnimates = widget.cursorOpacityAnimates ??
        (!kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.iOS ||
                defaultTargetPlatform == TargetPlatform.android));
    return TextFieldTapRegion(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _lastPointerKind = event.kind;
        },
        child: _selectionGestureDetectorBuilder.buildGestureDetector(
          behavior: HitTestBehavior.translucent,
          child: RepaintBoundary(
            child: EditableText(
              key: editableTextKey,
              controller: widget.controller,
              focusNode: widget.focusNode,
              style: widget.style,
              cursorColor: widget.cursorColor,
              backgroundCursorColor: widget.backgroundCursorColor,
              selectionColor: widget.selectionColor,
              cursorWidth: widget.cursorWidth,
              cursorOpacityAnimates: effectiveCursorOpacityAnimates,
              showCursor: widget.showCursor && isWindowActive,
              showSelectionHandles: _showSelectionHandles,
              onSelectionChanged: _handleSelectionChanged,
              onSelectionHandleTapped: _handleSelectionHandleTapped,
              rendererIgnoresPointer: true,
              enableInteractiveSelection: true,
              scrollPadding: widget.scrollPadding,
              maxLines: widget.maxLines,
              minLines: widget.minLines,
              expands: widget.expands,
              scrollController: widget.scrollController,
              scrollPhysics: widget.scrollPhysics,
              undoController: widget.undoController,
              autofocus: widget.autofocus,
              selectionControls: hasOverlay
                  ? AdwTextSelectionControls.forPlatform(context)
                  : null,
              contextMenuBuilder: hasOverlay
                  ? (ctx, state) => AdwTextSelectionControls.contextMenuBuilder(
                        ctx,
                        state,
                        isTouch: _lastPointerKind == PointerDeviceKind.touch ||
                            _lastPointerKind == PointerDeviceKind.stylus,
                      )
                  : null,
              magnifierConfiguration: hasOverlay
                  ? _magnifierConfiguration
                  : TextMagnifierConfiguration.disabled,
              obscureText: widget.obscureText,
              autocorrect: !widget.obscureText,
              enableSuggestions: !widget.obscureText,
              enableIMEPersonalizedLearning: !widget.obscureText,
              readOnly: widget.readOnly,
              textAlign: widget.textAlign,
              keyboardType: widget.keyboardType ??
                  (widget.maxLines == 1
                      ? TextInputType.text
                      : TextInputType.multiline),
              textInputAction: widget.textInputAction,
              inputFormatters: widget.inputFormatters,
              onEditingComplete: widget.onEditingComplete,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              onTapOutside: widget.onTapOutside == null
                  ? null
                  : (event) {
                      if (AdwTextSelectionControls
                          ._isRecentToolbarPointerDown) {
                        return;
                      }
                      widget.onTapOutside!(event);
                    },
            ),
          ),
        ),
      ),
    );
  }
}

/// Extends [TextSelectionGestureDetectorBuilder] to match Libadwaita's touch
/// selection behavior:
/// - Long-press starts at the exact character under the finger (without
///   selecting the whole word) and opens the magnifier on Android, iOS, and
///   Linux touchscreens.
/// - Dragging while holding selects character-by-character from the initial
///   touch point to the current finger position while tracking the magnifier.
class _AdwSelectionGestureDetectorBuilder
    extends TextSelectionGestureDetectorBuilder {
  _AdwSelectionGestureDetectorBuilder({required super.delegate});

  Offset? _longPressOrigin;

  @override
  void onSingleLongTapStart(LongPressStartDetails details) {
    if (!delegate.selectionEnabled) return;
    _longPressOrigin = details.globalPosition;
    renderEditable.selectPositionAt(
      from: details.globalPosition,
      cause: SelectionChangedCause.longPress,
    );
    if (editableText.context.mounted) {
      Feedback.forLongPress(editableText.context);
    }
    editableText.showMagnifier(details.globalPosition);
  }

  @override
  void onSingleLongTapMoveUpdate(LongPressMoveUpdateDetails details) {
    if (!delegate.selectionEnabled) return;
    final origin =
        _longPressOrigin ?? (details.globalPosition - details.offsetFromOrigin);
    renderEditable.selectPositionAt(
      from: origin,
      to: details.globalPosition,
      cause: SelectionChangedCause.longPress,
    );
    editableText.showMagnifier(details.globalPosition);
  }

  @override
  void onSingleLongTapEnd(LongPressEndDetails details) {
    _longPressOrigin = null;
    editableText.hideMagnifier();
    if (shouldShowSelectionToolbar) {
      editableText.showToolbar();
    }
  }

  @override
  void onSingleLongTapCancel() {
    _longPressOrigin = null;
    editableText.hideMagnifier();
  }
}
