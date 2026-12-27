import 'package:flutter/widgets.dart';

import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';

/// Visual style variants for [AdwButton], matching Libadwaita button classes.
///
/// {@category Controls}
enum AdwButtonStyle {
  /// Default raised button appearance (`10%` of `currentColor`).
  standard,

  /// Transparent until hovered, focused, or pressed (`.flat`).
  flat,

  /// Primary call-to-action styled with the active accent color (`.suggested-action`).
  suggested,

  /// High-emphasis alert action styled with the destructive color (`.destructive-action`).
  destructive,

  /// Translucent dark on-screen display button (`.osd`).
  osd,

  /// Flat transparent button inside an `.osd` surface (`.osd.flat`).
  osdFlat,
}

/// Official button widget adhering to Libadwaita metrics and visual states.
///
/// Supports standard, flat, suggested, destructive, pill, circular, and OSD
/// variants through dedicated named constructors.
///
/// ```dart
/// AdwButton.suggested(
///   onPressed: () {},
///   child: const Text('Save'),
/// )
/// ```
///
/// See also:
///
/// * [AdwButtonContent], for pairing an icon and label inside an [AdwButton].
/// * [AdwSplitButton], for combining a primary action with a dropdown menu.
/// * [AdwToggleGroup], for mutually exclusive segmented buttons.
///
/// {@category Controls}
class AdwButton extends StatefulWidget {
  /// Content displayed inside the button (typically [Text], [Icon], or
  /// [AdwButtonContent]).
  final Widget child;

  /// Callback invoked when the button is activated. When `null`, the button
  /// is rendered disabled.
  final VoidCallback? onPressed;

  /// Visual style variant of the button. Defaults to [AdwButtonStyle.standard].
  final AdwButtonStyle style;

  /// Whether to use fully rounded capsule corners (`.pill`). Defaults to `false`.
  final bool isPill;

  /// Whether to render as a circular icon button (`.circular`). Defaults to `false`.
  final bool isCircular;

  /// Whether the button is in a toggled/checked state. Defaults to `false`.
  final bool isChecked;

  /// Optional internal padding override.
  final EdgeInsetsGeometry? padding;

  /// Optional explicit width in logical pixels.
  final double? width;

  /// Optional explicit height in logical pixels.
  final double? height;

  /// Optional corner radius override.
  final BorderRadius? borderRadius;

  /// Creates a standard Libadwaita button.
  const AdwButton({
    super.key,
    required this.child,
    this.onPressed,
    this.style = AdwButtonStyle.standard,
    this.isPill = false,
    this.isCircular = false,
    this.isChecked = false,
    this.padding,
    this.width,
    this.height,
    this.borderRadius,
  });

  /// Flat button variant (transparent until hovered or active).
  const AdwButton.flat({
    super.key,
    required this.child,
    this.onPressed,
    this.isChecked = false,
    this.padding,
    this.width,
    this.height,
    this.borderRadius,
  })  : style = AdwButtonStyle.flat,
        isPill = false,
        isCircular = false;

  /// Suggested action button variant (styled with the active accent color).
  const AdwButton.suggested({
    super.key,
    required this.child,
    this.onPressed,
    this.isPill = false,
    this.isChecked = false,
    this.padding,
    this.width,
    this.height,
    this.borderRadius,
  })  : style = AdwButtonStyle.suggested,
        isCircular = false;

  /// Destructive action button variant (styled with GNOME red alert color).
  const AdwButton.destructive({
    super.key,
    required this.child,
    this.onPressed,
    this.isPill = false,
    this.isChecked = false,
    this.padding,
    this.width,
    this.height,
    this.borderRadius,
  })  : style = AdwButtonStyle.destructive,
        isCircular = false;

  /// Pill button variant (fully rounded capsule edges).
  const AdwButton.pill({
    super.key,
    required this.child,
    this.onPressed,
    this.style = AdwButtonStyle.standard,
    this.isChecked = false,
    this.padding,
    this.width,
    this.height,
    this.borderRadius,
  })  : isPill = true,
        isCircular = false;

  /// Circular button variant for icon actions.
  const AdwButton.circular({
    super.key,
    required this.child,
    this.onPressed,
    this.style = AdwButtonStyle.standard,
    this.isChecked = false,
    this.padding,
    double size = 34.0,
  })  : isPill = false,
        isCircular = true,
        width = size,
        height = size,
        borderRadius = null;

  /// On-screen display (`.osd`) translucent dark button variant.
  const AdwButton.osd({
    super.key,
    required this.child,
    this.onPressed,
    bool isFlat = false,
    this.isPill = false,
    this.isCircular = false,
    this.isChecked = false,
    this.padding = EdgeInsets.zero,
    this.width = 42.0,
    this.height = 42.0,
    this.borderRadius,
  }) : style = isFlat ? AdwButtonStyle.osdFlat : AdwButtonStyle.osd;

  @override
  State<AdwButton> createState() => _AdwButtonState();
}

class _AdwButtonState extends State<AdwButton> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;
  bool _focusedByPointer = false;
  final FocusNode _focusNode = FocusNode(debugLabel: 'AdwButton');

  bool get _isEnabled => widget.onPressed != null;

  @override
  void didUpdateWidget(covariant AdwButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onPressed != null && widget.onPressed == null) {
      _isHovered = false;
      _isPressed = false;
      _isFocused = false;
      _focusedByPointer = false;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    // Compute background and foreground colors according to style and state
    Color backgroundColor;
    Color foregroundColor;
    Color borderColor = const Color(0x00000000);

    final bool isHighlighted = _isEnabled && (_isHovered || _isFocused);

    switch (widget.style) {
      case AdwButtonStyle.suggested:
        backgroundColor = theme.colors.accentColor;
        foregroundColor = theme.colors.accentForeground;
        if (_isPressed) {
          backgroundColor = Color.lerp(backgroundColor, AdwColors.dark5, 0.15)!;
        } else if (isHighlighted) {
          backgroundColor =
              Color.lerp(backgroundColor, AdwColors.light1, 0.12)!;
        }
        break;

      case AdwButtonStyle.destructive:
        // Matches upstream `_buttons.scss` `%destructive_button`:
        foregroundColor = theme.colors.standaloneErrorColor;
        if (_isPressed) {
          backgroundColor = widget.isChecked
              ? foregroundColor.withValues(alpha: 0.45)
              : theme.colors.destructiveButtonActiveBackground;
        } else if (widget.isChecked) {
          backgroundColor = foregroundColor.withValues(
            alpha: isHighlighted ? 0.40 : 0.35,
          );
        } else if (isHighlighted) {
          backgroundColor = theme.colors.destructiveButtonHoverBackground;
        } else {
          backgroundColor = theme.colors.destructiveButtonBackground;
        }
        break;

      case AdwButtonStyle.flat:
        foregroundColor = theme.colors.windowForeground;
        if (_isPressed && _isEnabled) {
          backgroundColor = widget.isChecked
              ? foregroundColor.withValues(alpha: 0.19)
              : theme.colors.activeColor;
        } else if (widget.isChecked) {
          backgroundColor = foregroundColor.withValues(
            alpha: (isHighlighted && _isEnabled) ? 0.13 : 0.10,
          );
        } else if (isHighlighted && _isEnabled) {
          backgroundColor = theme.colors.hoverColor;
        } else {
          backgroundColor = const Color(0x00000000);
        }
        break;

      case AdwButtonStyle.standard:
        foregroundColor = theme.colors.windowForeground;
        if (_isPressed) {
          backgroundColor = foregroundColor.withValues(
            alpha: widget.isChecked ? 0.40 : 0.30,
          );
        } else if (widget.isChecked) {
          backgroundColor = foregroundColor.withValues(
            alpha: isHighlighted ? 0.35 : 0.30,
          );
        } else if (isHighlighted) {
          backgroundColor = foregroundColor.withValues(alpha: 0.15);
        } else {
          backgroundColor = foregroundColor.withValues(
            alpha: theme.colors.isDark ? 0.12 : 0.08,
          );
        }
        break;

      case AdwButtonStyle.osd:
        foregroundColor = theme.colors.osdForeground;
        if (_isPressed) {
          backgroundColor = theme.colors.osdActiveBackground;
        } else if (isHighlighted) {
          backgroundColor = theme.colors.osdHoverBackground;
        } else {
          backgroundColor = theme.colors.osdBackground;
        }
        break;

      case AdwButtonStyle.osdFlat:
        foregroundColor = theme.colors.osdForeground;
        if (_isPressed) {
          backgroundColor = theme.colors.osdFlatActiveBackground;
        } else if (isHighlighted) {
          backgroundColor = theme.colors.osdFlatHoverBackground;
        } else {
          backgroundColor = const Color(0x00000000);
        }
        break;
    }

    if (!_isEnabled) {
      if (widget.style != AdwButtonStyle.flat &&
          widget.style != AdwButtonStyle.osdFlat) {
        backgroundColor =
            backgroundColor.withValues(alpha: backgroundColor.a * 0.5);
      }
      foregroundColor =
          foregroundColor.withValues(alpha: foregroundColor.a * 0.4);
    }

    final buttonDefaults = AdwButtonDefaults.maybeOf(context);
    final borderRadius = widget.isCircular || widget.isPill
        ? BorderRadius.circular(AdwMetrics.pillRadius)
        : BorderRadius.circular(
            buttonDefaults?.borderRadius ?? AdwMetrics.buttonRadius,
          );

    final defaultPadding = widget.isCircular
        ? EdgeInsets.zero
        : (widget.isPill
            ? const EdgeInsets.symmetric(horizontal: 32, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 6));

    Widget buttonContent = AnimatedDefaultTextStyle(
      duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
      style: theme.typography.heading.copyWith(
        color: foregroundColor,
      ),
      child: IconTheme(
        data: IconThemeData(
          color: foregroundColor,
          size: AdwMetrics.iconSizeMedium,
        ),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: widget.child,
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: _isEnabled,
      toggled: widget.isChecked ? true : null,
      onTap: _isEnabled ? widget.onPressed : null,
      child: FocusableActionDetector(
        focusNode: _focusNode,
        enabled: _isEnabled,
        mouseCursor:
            _isEnabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowHoverHighlight: (hovered) {
          if (_isEnabled && _isHovered != hovered) {
            setState(() => _isHovered = hovered);
          }
        },
        onShowFocusHighlight: (focused) {
          if (!focused) {
            _focusedByPointer = false;
          }
          final showRing = focused && !_focusedByPointer;
          if (_isFocused != showRing) {
            setState(() => _isFocused = showRing);
          }
        },
        actions: _isEnabled
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onPressed?.call();
                    return null;
                  },
                ),
              }
            : const <Type, Action<Intent>>{},
        child: _isEnabled
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _isPressed = true),
                onTapUp: (_) => setState(() => _isPressed = false),
                onTapCancel: () => setState(() => _isPressed = false),
                onTap: () {
                  _focusedByPointer = true;
                  if (_isFocused) setState(() => _isFocused = false);
                  _focusNode.requestFocus();
                  widget.onPressed?.call();
                },
                child: _buildButtonBody(
                  context,
                  theme,
                  backgroundColor,
                  borderColor,
                  borderRadius,
                  defaultPadding,
                  buttonContent,
                ),
              )
            : _buildButtonBody(
                context,
                theme,
                backgroundColor,
                borderColor,
                borderRadius,
                defaultPadding,
                buttonContent,
              ),
      ),
    );
  }

  Widget _buildButtonBody(
    BuildContext context,
    AdwThemeData theme,
    Color backgroundColor,
    Color borderColor,
    BorderRadius borderRadius,
    EdgeInsets defaultPadding,
    Widget buttonContent,
  ) {
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
          curve: AdwCurves.standard,
          constraints: BoxConstraints(
            minWidth: widget.width ?? 0.0,
            maxWidth: widget.width ?? double.infinity,
            minHeight: widget.height ??
                (widget.isCircular
                    ? 0.0
                    : (AdwButtonDefaults.maybeOf(context)?.minHeight ??
                        AdwMetrics.buttonMinHeight)),
            maxHeight: widget.height ?? double.infinity,
          ),
          padding: widget.padding ?? defaultPadding,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: widget.borderRadius ?? borderRadius,
            border: Border.all(
              color: (theme.colors.isHighContrast &&
                      borderColor == const Color(0x00000000) &&
                      (widget.style != AdwButtonStyle.flat ||
                          _isHovered ||
                          _isPressed))
                  ? (widget.style == AdwButtonStyle.destructive
                      ? theme.colors.destructiveBorderColor
                      : theme.colors.borderColor)
                  : borderColor,
              width: 1,
            ),
          ),
          foregroundDecoration:
              (_isFocused && widget.style != AdwButtonStyle.suggested)
                  ? BoxDecoration(
                      borderRadius: widget.borderRadius ?? borderRadius,
                      border: Border.all(
                        color: widget.style == AdwButtonStyle.destructive
                            ? theme.colors.standaloneErrorColor
                                .withValues(alpha: 0.70)
                            : (widget.style == AdwButtonStyle.osd ||
                                    widget.style == AdwButtonStyle.osdFlat)
                                ? theme.colors.osdFocusBorderColor
                                : theme.colors.focusBorderColor,
                        width: 2.0,
                      ),
                    )
                  : null,
          child: buttonContent,
        ),
        if (_isFocused && widget.style == AdwButtonStyle.suggested)
          Positioned(
            left: -3.5,
            right: -3.5,
            top: -3.5,
            bottom: -3.5,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: () {
                    final r = widget.borderRadius ?? borderRadius;
                    return BorderRadius.only(
                      topLeft: r.topLeft + const Radius.circular(3.5),
                      topRight: r.topRight + const Radius.circular(3.5),
                      bottomLeft: r.bottomLeft + const Radius.circular(3.5),
                      bottomRight: r.bottomRight + const Radius.circular(3.5),
                    );
                  }(),
                  border: Border.all(
                    color: theme.colors.focusBorderColor,
                    width: 2.0,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Inherited default sizing overrides for descendant [AdwButton] widgets
/// (used by [AdwAlertDialog] to apply native Libadwaita 44px response buttons).
class AdwButtonDefaults extends InheritedWidget {
  /// Default minimum button height when [AdwButton.height] is not set.
  final double? minHeight;

  /// Default corner radius when [AdwButton.borderRadius] is not set.
  final double? borderRadius;

  /// Creates an [AdwButtonDefaults] scope.
  const AdwButtonDefaults({
    super.key,
    this.minHeight,
    this.borderRadius,
    required super.child,
  });

  /// Returns the nearest [AdwButtonDefaults], if any.
  static AdwButtonDefaults? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwButtonDefaults>();
  }

  @override
  bool updateShouldNotify(covariant AdwButtonDefaults oldWidget) =>
      minHeight != oldWidget.minHeight ||
      borderRadius != oldWidget.borderRadius;
}
