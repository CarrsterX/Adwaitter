import 'package:flutter/widgets.dart';

import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../overlays/adw_popover.dart';

/// Descriptor for an entry inside an [AdwSplitButton] dropdown menu.
///
/// {@category Controls}
class AdwSplitButtonMenuItem {
  /// Display label for this menu entry.
  final String label;

  /// Callback invoked when the menu entry is selected.
  final VoidCallback? onPressed;

  /// Creates a menu item descriptor for [AdwSplitButton].
  const AdwSplitButtonMenuItem({
    required this.label,
    this.onPressed,
  });
}

/// Official Libadwaita split button (`AdwSplitButton`).
///
/// Combines a primary action button on the left with a linked dropdown arrow
/// button on the right that opens an anchored [AdwPopoverSurface] menu.
///
/// ```dart
/// AdwSplitButton(
///   label: 'Open',
///   onPressed: () {},
///   menuItems: [
///     AdwSplitButtonMenuItem(label: 'Open Recent', onPressed: () {}),
///     AdwSplitButtonMenuItem(label: 'Open Folder', onPressed: () {}),
///   ],
/// )
/// ```
///
/// See also:
///
/// * [AdwButton], for single-action buttons.
/// * [AdwDropdown], for selecting a single value from a list.
///
/// {@category Controls}
class AdwSplitButton extends StatefulWidget {
  /// Optional leading icon for the primary action side.
  final Widget? icon;

  /// Optional text label for the primary action side.
  final String? label;

  /// Optional custom child overriding [icon] and [label].
  final Widget? child;

  /// Callback triggered when the primary left button is clicked.
  final VoidCallback? onPressed;

  /// Menu items displayed inside the dropdown popover.
  final List<AdwSplitButtonMenuItem> menuItems;

  /// Optional custom popover builder overriding [menuItems].
  final Widget Function(BuildContext context, AdwPopoverHandle handle)?
      menuBuilder;

  /// Whether to render using the `.flat` transparent button variant.
  final bool isFlat;

  /// Minimum height of the split button (defaults to [AdwMetrics.buttonMinHeight]).
  final double height;

  /// Creates a Libadwaita split button.
  const AdwSplitButton({
    super.key,
    this.icon,
    this.label,
    this.child,
    this.onPressed,
    this.menuItems = const <AdwSplitButtonMenuItem>[],
    this.menuBuilder,
    this.isFlat = false,
    this.height = AdwMetrics.buttonMinHeight,
  });

  @override
  State<AdwSplitButton> createState() => _AdwSplitButtonState();
}

class _AdwSplitButtonState extends State<AdwSplitButton> {
  final GlobalKey _dropdownKey = GlobalKey();
  AdwPopoverHandle? _popoverHandle;
  bool _primaryHovered = false;
  bool _primaryPressed = false;
  bool _primaryFocused = false;
  bool _dropdownHovered = false;
  bool _dropdownPressed = false;
  bool _dropdownFocused = false;
  bool _isMenuOpen = false;

  bool get _primaryEnabled => widget.onPressed != null;
  bool get _dropdownEnabled =>
      widget.menuBuilder != null || widget.menuItems.isNotEmpty;

  @override
  void didUpdateWidget(covariant AdwSplitButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_primaryEnabled) {
      _primaryHovered = false;
      _primaryPressed = false;
      _primaryFocused = false;
    }
    if (!_dropdownEnabled) {
      _dropdownHovered = false;
      _dropdownPressed = false;
      _dropdownFocused = false;
      if (_popoverHandle != null) {
        _popoverHandle!.dismiss();
        _popoverHandle = null;
        _isMenuOpen = false;
      }
    }
  }

  @override
  void dispose() {
    _popoverHandle?.dismiss();
    super.dispose();
  }

  void _toggleMenu(BuildContext context) {
    if (_popoverHandle != null && _popoverHandle!.isOpen) {
      _popoverHandle!.dismiss();
      _popoverHandle = null;
      return;
    }
    if (widget.menuBuilder == null && widget.menuItems.isEmpty) return;

    final RenderBox? renderBox =
        _dropdownKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;
    final Rect anchorRect =
        renderBox.localToGlobal(Offset.zero) & renderBox.size;

    setState(() => _isMenuOpen = true);

    final handle = showAdwPopover(
      context: context,
      anchorRect: anchorRect,
      owner: this,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: Offset.zero,
      constraints: const BoxConstraints(minWidth: 120, maxWidth: 240),
      onDismiss: () {
        if (mounted) {
          setState(() {
            _isMenuOpen = false;
            _popoverHandle = null;
          });
        }
      },
      builder: (popoverContext, handle) {
        if (widget.menuBuilder != null) {
          return widget.menuBuilder!(popoverContext, handle);
        }
        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.top,
          padding: const EdgeInsets.all(6),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in widget.menuItems)
                  AdwPopoverMenuItem(
                    label: item.label,
                    enabled: item.onPressed != null,
                    onTap: item.onPressed != null
                        ? () {
                            handle.dismiss();
                            item.onPressed!();
                          }
                        : null,
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (mounted && handle.isOpen) {
      _popoverHandle = handle;
    } else {
      handle.dismiss();
      if (mounted) setState(() => _isMenuOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final duration = AdwCurves.resolve(context, AdwCurves.shortDuration);

    final fg = theme.colors.windowForeground;
    final primaryFg = _primaryEnabled ? fg : fg.withValues(alpha: fg.a * 0.4);
    final dropdownFg = _dropdownEnabled ? fg : fg.withValues(alpha: fg.a * 0.4);
    final baseBg = widget.isFlat
        ? theme.colors.splitButtonFlatSiblingColor.withValues(alpha: 0.0)
        : theme.colors.splitButtonBackground;
    final bool isAnyActive =
        (_primaryEnabled && (_primaryHovered || _primaryPressed)) ||
            (_dropdownEnabled &&
                (_dropdownHovered || _dropdownPressed || _isMenuOpen));
    final nonFlatHoverBg = Color.lerp(baseBg, fg, 0.08)!;
    final nonFlatActiveBg = Color.lerp(baseBg, fg, 0.16)!;
    final primaryBg = (_primaryEnabled && _primaryPressed)
        ? (widget.isFlat ? theme.colors.activeColor : nonFlatActiveBg)
        : (_primaryEnabled && _primaryHovered)
            ? (widget.isFlat
                ? theme.colors.splitButtonFlatHoverColor
                : nonFlatHoverBg)
            : baseBg;
    final dropdownBg = (_dropdownEnabled && (_dropdownPressed || _isMenuOpen))
        ? (widget.isFlat ? theme.colors.activeColor : nonFlatActiveBg)
        : (_dropdownEnabled && _dropdownHovered)
            ? (widget.isFlat
                ? theme.colors.splitButtonFlatHoverColor
                : nonFlatHoverBg)
            : baseBg;

    Widget primaryContent = widget.child != null
        ? Opacity(
            opacity: _primaryEnabled ? 1.0 : 0.4,
            child: widget.child!,
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                IconTheme(
                  data: IconThemeData(
                    color: primaryFg,
                    size: AdwMetrics.iconSizeSmall,
                  ),
                  child: widget.icon!,
                ),
                if (widget.label != null)
                  const SizedBox(width: AdwMetrics.spacingSmall),
              ],
              if (widget.label != null)
                Text(
                  widget.label!,
                  style: theme.typography.heading.copyWith(color: primaryFg),
                ),
            ],
          );

    final primaryHorizontalPadding =
        (widget.label != null || widget.child != null) ? 10.0 : 8.0;

    final splitContent = AnimatedContainer(
      duration: duration,
      decoration: BoxDecoration(
        color: (widget.isFlat && isAnyActive)
            ? theme.colors.splitButtonFlatSiblingColor
            : baseBg,
        borderRadius: BorderRadius.circular(AdwMetrics.buttonRadius),
        border: widget.isFlat
            ? Border.all(
                color: (theme.colors.isHighContrast && isAnyActive)
                    ? theme.colors.splitButtonFlatSiblingBorderColor
                    : const Color(0x00000000),
                width: 1.0,
              )
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AdwMetrics.buttonRadius),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              enabled: _primaryEnabled,
              onTap: _primaryEnabled ? widget.onPressed : null,
              child: FocusableActionDetector(
                enabled: _primaryEnabled,
                mouseCursor: _primaryEnabled
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onShowHoverHighlight: (hovered) {
                  if (!_primaryEnabled) return;
                  if (_primaryHovered != hovered) {
                    setState(() {
                      _primaryHovered = hovered;
                      if (!hovered) _primaryPressed = false;
                    });
                  }
                },
                onShowFocusHighlight: (focused) {
                  if (_primaryFocused != focused) {
                    setState(() => _primaryFocused = focused);
                  }
                },
                actions: _primaryEnabled
                    ? <Type, Action<Intent>>{
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            widget.onPressed?.call();
                            return null;
                          },
                        ),
                      }
                    : const <Type, Action<Intent>>{},
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: _primaryEnabled
                      ? (_) => setState(() => _primaryPressed = true)
                      : null,
                  onTapUp: _primaryEnabled
                      ? (_) => setState(() => _primaryPressed = false)
                      : null,
                  onTapCancel: _primaryEnabled
                      ? () => setState(() => _primaryPressed = false)
                      : null,
                  onTap: _primaryEnabled ? widget.onPressed : null,
                  child: AnimatedContainer(
                    duration: duration,
                    height: widget.height,
                    padding: EdgeInsets.symmetric(
                      horizontal: primaryHorizontalPadding,
                    ),
                    decoration: BoxDecoration(
                      color: primaryBg,
                      borderRadius: widget.isFlat
                          ? BorderRadius.circular(AdwMetrics.buttonRadius)
                          : null,
                    ),
                    foregroundDecoration: _primaryFocused
                        ? BoxDecoration(
                            borderRadius:
                                BorderRadius.circular(AdwMetrics.buttonRadius),
                            border: Border.all(
                              color: theme.colors.focusBorderColor,
                              width: 2.0,
                            ),
                          )
                        : (widget.isFlat &&
                                theme.colors.isHighContrast &&
                                (_primaryHovered || _primaryPressed))
                            ? BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                    AdwMetrics.buttonRadius),
                                border: Border.all(
                                  color: theme.colors.borderColor,
                                  width: 1.0,
                                ),
                              )
                            : null,
                    child: Center(child: primaryContent),
                  ),
                ),
              ),
            ),
            AnimatedOpacity(
              duration: duration,
              opacity: (widget.isFlat &&
                      (_primaryHovered ||
                          _primaryPressed ||
                          _dropdownHovered ||
                          _dropdownPressed ||
                          _isMenuOpen))
                  ? 0.0
                  : 1.0,
              child: Container(
                width: 1,
                height: widget.isFlat ? widget.height - 10.0 : widget.height,
                color: theme.colors.isHighContrast
                    ? theme.colors.splitButtonDividerHighContrastColor
                    : (widget.isFlat
                        ? theme.colors.splitButtonFlatDividerColor
                        : theme.colors.splitButtonDividerColor),
              ),
            ),
            Semantics(
              button: true,
              enabled: _dropdownEnabled,
              onTap: _dropdownEnabled ? () => _toggleMenu(context) : null,
              child: FocusableActionDetector(
                enabled: _dropdownEnabled,
                mouseCursor: _dropdownEnabled
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onShowHoverHighlight: (hovered) {
                  if (!_dropdownEnabled) return;
                  if (_dropdownHovered != hovered) {
                    setState(() {
                      _dropdownHovered = hovered;
                      if (!hovered) _dropdownPressed = false;
                    });
                  }
                },
                onShowFocusHighlight: (focused) {
                  if (_dropdownFocused != focused) {
                    setState(() => _dropdownFocused = focused);
                  }
                },
                actions: _dropdownEnabled
                    ? <Type, Action<Intent>>{
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            _toggleMenu(context);
                            return null;
                          },
                        ),
                      }
                    : const <Type, Action<Intent>>{},
                child: GestureDetector(
                  key: _dropdownKey,
                  behavior: HitTestBehavior.opaque,
                  onTapDown: _dropdownEnabled
                      ? (_) => setState(() => _dropdownPressed = true)
                      : null,
                  onTapUp: _dropdownEnabled
                      ? (_) => setState(() => _dropdownPressed = false)
                      : null,
                  onTapCancel: _dropdownEnabled
                      ? () => setState(() => _dropdownPressed = false)
                      : null,
                  onTap: _dropdownEnabled ? () => _toggleMenu(context) : null,
                  child: AnimatedContainer(
                    duration: duration,
                    height: widget.height,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: dropdownBg,
                      borderRadius: widget.isFlat
                          ? BorderRadius.circular(AdwMetrics.buttonRadius)
                          : null,
                    ),
                    foregroundDecoration: _dropdownFocused
                        ? BoxDecoration(
                            borderRadius:
                                BorderRadius.circular(AdwMetrics.buttonRadius),
                            border: Border.all(
                              color: theme.colors.focusBorderColor,
                              width: 2.0,
                            ),
                          )
                        : (widget.isFlat &&
                                theme.colors.isHighContrast &&
                                (_dropdownHovered ||
                                    _dropdownPressed ||
                                    _isMenuOpen))
                            ? BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                    AdwMetrics.buttonRadius),
                                border: Border.all(
                                  color: theme.colors.borderColor,
                                  width: 1.0,
                                ),
                              )
                            : null,
                    child: Center(
                      child: CustomPaint(
                        size: const Size(14, 14),
                        painter: _SplitArrowPainter(color: dropdownFg),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (theme.colors.isHighContrast && !widget.isFlat) {
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AdwMetrics.buttonRadius),
          border: Border.all(
            color: theme.colors.borderColor,
            width: 1.0,
          ),
        ),
        child: splitContent,
      );
    }

    return splitContent;
  }
}

class _SplitArrowPainter extends CustomPainter {
  final Color color;

  const _SplitArrowPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.24, size.height * 0.42)
      ..lineTo(size.width * 0.50, size.height * 0.68)
      ..lineTo(size.width * 0.76, size.height * 0.42);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SplitArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}
