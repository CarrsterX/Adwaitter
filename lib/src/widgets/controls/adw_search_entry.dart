import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import 'adw_text_selection.dart';

/// Reusable atomic Libadwaita search input (`GtkSearchEntry`).
///
/// Wraps [AdwEditableText] inside [AdwInputBounds] with a leading magnifying
/// glass icon, placeholder text, optional trailing slot, and an optional clear
/// button. Used internally by [AdwSearchBar], [AdwComboRow], [AdwPathBar],
/// [AdwPreferencesDialog], and [AdwShortcutsDialog].
///
/// {@category Controls}
class AdwSearchEntry extends StatefulWidget {
  /// Optional controller for reading or clearing the query.
  final TextEditingController? controller;

  /// Optional focus node managing focus state and ring styling.
  final FocusNode? focusNode;

  /// Hint text displayed when the field is empty. Defaults to
  /// `AdwLocalizations.of(context).searchPlaceholder`.
  final String? placeholder;

  /// Optional override for the placeholder text style.
  final TextStyle? placeholderStyle;

  /// Optional override for the editable text style.
  final TextStyle? textStyle;

  /// Optional override for the text cursor color.
  final Color? cursorColor;

  /// Optional override for the background cursor color.
  final Color? backgroundCursorColor;

  /// Width of the insertion cursor in logical pixels. Defaults to `2.0`.
  final double cursorWidth;

  /// Fixed height when [decorated] is `true`. Defaults to `34.0`.
  final double height;

  /// Whether to render the surrounding rounded input box and focus ring.
  /// Set to `false` when embedding inside another chrome surface such as
  /// [AdwPathBar].
  final bool decorated;

  /// Whether to draw a border around the box when unfocused (defaults to `true`).
  final bool showBorder;

  /// Whether horizontal padding shrinks by `1.0` when focused with a `2.0`
  /// border so inner text stays horizontally anchored.
  final bool compensateFocusBorderPadding;

  /// Horizontal padding inside the decorated box. Defaults to `10.0`.
  final double horizontalPadding;

  /// Optional fill color override for the decorated box.
  final Color? backgroundColor;

  /// Border radius of the decorated box. Defaults to [AdwMetrics.buttonRadius].
  final double borderRadius;

  /// Border color used while focused. Defaults to `accentColor @ 0.75`.
  final Color? focusedBorderColor;

  /// Optional custom leading widget overriding the default search glyph.
  final Widget? leading;

  /// Diameter of the default leading magnifying-glass glyph. Defaults to `15.0`.
  final double leadingSize;

  /// Horizontal gap between the leading icon and the input text. Defaults to `8.0`.
  final double leadingGap;

  /// Optional widget placed between the input text and the clear button.
  final Widget? trailing;

  /// Whether to display a clear button automatically when the query is non-empty.
  final bool showClearButton;

  /// When `true`, renders the clear button as a filled circle with a punched-out
  /// cross ([AdwClearCircleGlyphPainter]) instead of a bare cross glyph.
  final bool useCircleClearIcon;

  /// Optional override replacing the default clear button entirely.
  final Widget? clearButton;

  /// Called whenever the query text changes.
  final ValueChanged<String>? onChanged;

  /// Called when the user submits the query via keyboard.
  final ValueChanged<String>? onSubmitted;

  /// Called when the user presses the default clear button.
  final VoidCallback? onClear;

  /// Called on taps outside the editable text region.
  final TapRegionCallback? onTapOutside;

  /// Creates a Libadwaita search entry.
  const AdwSearchEntry({
    super.key,
    this.controller,
    this.focusNode,
    this.placeholder,
    this.placeholderStyle,
    this.textStyle,
    this.cursorColor,
    this.backgroundCursorColor,
    this.cursorWidth = 2.0,
    this.height = 34.0,
    this.decorated = true,
    this.showBorder = true,
    this.compensateFocusBorderPadding = true,
    this.horizontalPadding = 10.0,
    this.backgroundColor,
    this.borderRadius = AdwMetrics.buttonRadius,
    this.focusedBorderColor,
    this.leading,
    this.leadingSize = 15.0,
    this.leadingGap = 8.0,
    this.trailing,
    this.showClearButton = true,
    this.useCircleClearIcon = false,
    this.clearButton,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.onTapOutside,
  });

  @override
  State<AdwSearchEntry> createState() => _AdwSearchEntryState();
}

class _AdwSearchEntryState extends State<AdwSearchEntry> {
  TextEditingController? _internalController;
  FocusNode? _internalFocusNode;
  bool _focused = false;

  TextEditingController get _controller =>
      widget.controller ?? (_internalController ??= TextEditingController());

  FocusNode get _focusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    _controller.addListener(_onTextChange);
  }

  @override
  void didUpdateWidget(covariant AdwSearchEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _internalFocusNode)
          ?.removeListener(_onFocusChange);
      _focusNode.addListener(_onFocusChange);
      _focused = _focusNode.hasFocus;
    }
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _internalController)
          ?.removeListener(_onTextChange);
      _controller.addListener(_onTextChange);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.removeListener(_onTextChange);
    _internalFocusNode?.dispose();
    _internalController?.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  void _onTextChange() {
    if (mounted) {
      setState(() {});
    }
  }

  void _handleClear() {
    _controller.clear();
    widget.onChanged?.call('');
    widget.onClear?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final hasText = _controller.text.isNotEmpty;
    final effectivePlaceholder =
        widget.placeholder ?? AdwLocalizations.of(context).searchPlaceholder;
    final effectiveTextStyle = widget.textStyle ??
        theme.typography.body.copyWith(
          height: 1.0,
          leadingDistribution: TextLeadingDistribution.even,
          color: theme.colors.windowForeground,
        );
    final effectivePlaceholderStyle = widget.placeholderStyle ??
        theme.typography.body.copyWith(
          height: 1.0,
          leadingDistribution: TextLeadingDistribution.even,
          color: theme.colors.secondaryForeground.withValues(alpha: 0.75),
        );

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        widget.leading ??
            CustomPaint(
              size: Size.square(widget.leadingSize),
              painter: AdwSearchGlyphPainter(
                color: theme.colors.secondaryForeground,
              ),
            ),
        SizedBox(width: widget.leadingGap),
        Expanded(
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              if (!hasText)
                IgnorePointer(
                  child: Text(
                    effectivePlaceholder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: effectivePlaceholderStyle,
                  ),
                ),
              AdwEditableText(
                controller: _controller,
                focusNode: _focusNode,
                cursorWidth: widget.cursorWidth,
                onTapOutside: widget.onTapOutside ??
                    (_) {
                      if (_focusNode.hasFocus) {
                        _focusNode.unfocus();
                      }
                    },
                style: effectiveTextStyle,
                cursorColor:
                    widget.cursorColor ?? theme.colors.windowForeground,
                backgroundCursorColor:
                    widget.backgroundCursorColor ?? theme.colors.borderColor,
                selectionColor:
                    theme.colors.accentColor.withValues(alpha: 0.35),
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
              ),
            ],
          ),
        ),
        if (widget.trailing != null) ...[
          const SizedBox(width: 4.0),
          widget.trailing!,
        ],
        if (widget.clearButton != null) ...[
          const SizedBox(width: 4.0),
          widget.clearButton!,
        ] else if (widget.showClearButton && hasText) ...[
          SizedBox(width: widget.useCircleClearIcon ? 4.0 : 6.0),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handleClear,
              child: widget.useCircleClearIcon
                  ? CustomPaint(
                      size: const Size(15, 15),
                      painter: AdwClearCircleGlyphPainter(
                        color: theme.colors.secondaryForeground,
                      ),
                    )
                  : SizedBox(
                      width: 22,
                      height: 22,
                      child: Center(
                        child: CustomPaint(
                          size: const Size(9, 9),
                          painter: AdwCloseGlyphPainter(
                            strokeWidth: 1.5,
                            insetFraction: 0.06,
                            color: theme.colors.secondaryForeground,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ],
    );

    if (!widget.decorated) {
      return AdwInputBounds(
        child: TextFieldTapRegion(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _focusNode.requestFocus,
            child: row,
          ),
        ),
      );
    }

    final double effectiveHPad = math.max(
      0.0,
      widget.compensateFocusBorderPadding && widget.showBorder && _focused
          ? widget.horizontalPadding - 1.0
          : widget.horizontalPadding,
    );
    final Border? border;
    if (_focused) {
      border = Border.all(
        color: widget.focusedBorderColor ??
            theme.colors.accentColor.withValues(alpha: 0.75),
        width: 2.0,
      );
    } else if (widget.showBorder) {
      border = Border.all(
        color: theme.colors.borderColor,
        width: 1.0,
      );
    } else {
      border = null;
    }

    return TextFieldTapRegion(
      onTapOutside: widget.onTapOutside ??
          (_) {
            if (_focusNode.hasFocus) {
              _focusNode.unfocus();
            }
          },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focusNode.requestFocus,
        child: AdwInputBounds(
          child: AnimatedContainer(
            duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
            curve: AdwCurves.standard,
            height: widget.height,
            padding: EdgeInsets.symmetric(horizontal: effectiveHPad),
            decoration: BoxDecoration(
              color:
                  widget.backgroundColor ?? theme.colors.dialogSearchBackground,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: border,
            ),
            child: row,
          ),
        ),
      ),
    );
  }
}
