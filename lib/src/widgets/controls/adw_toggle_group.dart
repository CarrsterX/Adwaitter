import 'package:flutter/widgets.dart';

import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../overlays/adw_tooltip.dart';

/// Single item descriptor within an [AdwToggleGroup].
///
/// {@category Controls}
class AdwToggleItem<T> {
  /// Unique value identifying this toggle segment.
  final T value;

  /// Content widget rendered inside the segment.
  final Widget child;

  /// Optional icon stored alongside [child] (populated by [AdwToggleItem.withLabel]).
  final Widget? icon;

  /// Optional label stored alongside [child] (populated by [AdwToggleItem.withLabel]).
  final Widget? label;

  /// Optional tooltip text shown when hovering this segment.
  final String? tooltip;

  /// Whether this individual segment can be selected. Defaults to `true`.
  final bool enabled;

  /// Creates a toggle segment descriptor for [AdwToggleGroup].
  const AdwToggleItem({
    required this.value,
    this.child = const SizedBox.shrink(),
    this.icon,
    this.label,
    this.tooltip,
    this.enabled = true,
  });

  /// Convenience constructor creating a standard icon + label toggle item.
  factory AdwToggleItem.withLabel({
    required T value,
    Widget? icon,
    required Widget label,
    String? tooltip,
    bool enabled = true,
  }) {
    return AdwToggleItem(
      value: value,
      icon: icon,
      label: label,
      tooltip: tooltip,
      enabled: enabled,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            icon,
            const SizedBox(width: AdwMetrics.spacingSmall),
          ],
          label,
        ],
      ),
    );
  }
}

/// Visual style variants for [AdwToggleGroup] matching Libadwaita CSS classes.
///
/// {@category Controls}
enum AdwToggleGroupStyle {
  /// Standard recessed container with rounded segments.
  standard,

  /// Transparent container with no dividers (`.flat` in Libadwaita).
  flat,

  /// Fully pill-shaped capsule container and segments (`.round` in Libadwaita).
  round,

  /// Translucent dark overlay container and segments (`.osd` in Libadwaita).
  osd,
}

/// Official Libadwaita segmented toggle group (`AdwToggleGroup`).
///
/// Displays multiple mutually-exclusive options in a unified rounded container
/// with an animated active pill indicator and 1px dividers between unselected
/// items.
///
/// ```dart
/// AdwToggleGroup<String>(
///   selectedValue: 'list',
///   items: [
///     AdwToggleItem.withLabel(value: 'list', label: const Text('List')),
///     AdwToggleItem.withLabel(value: 'grid', label: const Text('Grid')),
///   ],
///   onChanged: (value) {},
/// )
/// ```
///
/// See also:
///
/// * [AdwToggleItem], which defines each selectable segment.
/// * [AdwLinkedBox], for grouping arbitrary non-exclusive controls.
///
/// {@category Controls}
class AdwToggleGroup<T> extends StatelessWidget {
  /// The list of selectable items.
  final List<AdwToggleItem<T>> items;

  /// The currently active selected value.
  final T selectedValue;

  /// Callback emitted when a new item is selected.
  final ValueChanged<T>? onChanged;

  /// Minimum height of each toggle item (default [AdwMetrics.buttonMinHeight]).
  final double height;

  /// Padding surrounding each individual toggle segment.
  final EdgeInsetsGeometry? itemPadding;

  /// Whether all segments expand to share equal width across the container.
  final bool homogeneous;

  /// Visual style variant (`standard`, `flat`, or `round`).
  final AdwToggleGroupStyle style;

  /// Layout orientation (`Axis.horizontal` or `Axis.vertical`).
  final Axis orientation;

  const AdwToggleGroup({
    super.key,
    required this.items,
    required this.selectedValue,
    this.onChanged,
    this.height = AdwMetrics.buttonMinHeight,
    this.itemPadding,
    this.homogeneous = false,
    this.style = AdwToggleGroupStyle.standard,
    this.orientation = Axis.horizontal,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final isFlat = style == AdwToggleGroupStyle.flat;
    final isRound = style == AdwToggleGroupStyle.round;
    final isOsd = style == AdwToggleGroupStyle.osd;
    final isVertical = orientation == Axis.vertical;
    final outerRadius = isRound ? 999.0 : AdwMetrics.buttonRadius;
    final innerRadius = isRound
        ? 999.0
        : (isFlat ? AdwMetrics.buttonRadius : AdwMetrics.buttonRadius - 3.0);
    final List<Widget> children = [];

    for (int index = 0; index < items.length; index++) {
      final item = items[index];
      final isSelected = item.value == selectedValue;
      final isLast = index == items.length - 1;
      final nextIsSelected = !isLast && items[index + 1].value == selectedValue;
      final effectivePadding = itemPadding ??
          (item.label != null
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 2)
              : const EdgeInsets.symmetric(horizontal: 6, vertical: 2));

      final double segMinWidth =
          item.label == null ? (isVertical && !isFlat ? 28.0 : 34.0) : 0.0;
      final double segMinHeight = isFlat ? height : height - 6.0;

      final segment = _AdwToggleSegment<T>(
        item: item,
        isSelected: isSelected,
        isFlat: isFlat,
        isOsd: isOsd,
        constrainLabel: homogeneous && !isVertical,
        padding: effectivePadding,
        borderRadius: innerRadius,
        minWidth: segMinWidth,
        minHeight: segMinHeight,
        onSelected: item.enabled && onChanged != null
            ? () => onChanged!(item.value)
            : null,
      );

      children.add(homogeneous ? Expanded(child: segment) : segment);

      if (!isLast) {
        final showDivider = !isFlat && !isSelected && !nextIsSelected;
        final dividerDuration =
            AdwCurves.resolve(context, const Duration(milliseconds: 240));
        final inset = isRound ? 6.0 : 3.0;
        final dividerColor = isOsd
            ? theme.colors.osdForeground.withValues(alpha: 0.18)
            : theme.colors.dividerColor;
        children.add(
          AnimatedContainer(
            duration: dividerDuration,
            curve: Curves.easeOutCubic,
            margin: isVertical
                ? EdgeInsets.symmetric(vertical: 1.0, horizontal: inset)
                : EdgeInsets.symmetric(horizontal: 1.0, vertical: inset),
            width: isVertical ? double.infinity : 1.0,
            height: isVertical ? 1.0 : null,
            color: showDivider
                ? dividerColor
                : dividerColor.withValues(alpha: 0.0),
          ),
        );
      }
    }

    final trackColor = isFlat
        ? const Color(0x00000000)
        : (isOsd
            ? theme.colors.osdBackground
            : theme.colors.toggleGroupTrackColor);

    return Container(
      height: isVertical ? null : height,
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(outerRadius),
        boxShadow: isOsd
            ? [
                BoxShadow(
                  color: theme.colors.osdShadowColor,
                  blurRadius: 8.0,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      foregroundDecoration: (!isFlat && theme.colors.isHighContrast)
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(outerRadius),
              border: Border.all(
                color: theme.colors.borderColor,
                width: 1.0,
              ),
            )
          : null,
      padding: isFlat ? EdgeInsets.zero : const EdgeInsets.all(3),
      child: isVertical
          ? IntrinsicWidth(
              child: Column(
                mainAxisSize: homogeneous ? MainAxisSize.max : MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            )
          : Row(
              mainAxisSize: homogeneous ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
    );
  }
}

class _AdwToggleSegment<T> extends StatefulWidget {
  final AdwToggleItem<T> item;
  final bool isSelected;
  final bool isFlat;
  final bool isOsd;
  final bool constrainLabel;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double minWidth;
  final double minHeight;
  final VoidCallback? onSelected;

  const _AdwToggleSegment({
    required this.item,
    required this.isSelected,
    this.isFlat = false,
    this.isOsd = false,
    this.constrainLabel = false,
    required this.padding,
    required this.borderRadius,
    this.minWidth = 0.0,
    this.minHeight = 0.0,
    this.onSelected,
  });

  @override
  State<_AdwToggleSegment<T>> createState() => _AdwToggleSegmentState<T>();
}

class _AdwToggleSegmentState<T> extends State<_AdwToggleSegment<T>> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  bool get _isClickable => widget.item.enabled && widget.onSelected != null;

  @override
  void didUpdateWidget(covariant _AdwToggleSegment<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isClickable) {
      _isHovered = false;
      _isPressed = false;
      _isFocused = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final duration =
        AdwCurves.resolve(context, const Duration(milliseconds: 240));

    final Color baseFg =
        widget.isOsd ? theme.colors.osdForeground : theme.colors.foreground;
    final Color selectedBg = widget.isOsd
        ? theme.colors.osdForeground.withValues(alpha: 0.22)
        : (widget.isFlat
            ? theme.colors.toggleGroupFlatSelectedBackground
            : theme.colors.toggleGroupSelectedBackground);

    Color bg = selectedBg.withValues(alpha: 0.0);
    Color fg = baseFg;

    if (widget.isSelected) {
      bg = selectedBg;
      fg = baseFg;
    } else if (_isClickable) {
      if (_isPressed) {
        bg = widget.isOsd
            ? theme.colors.osdForeground.withValues(alpha: 0.30)
            : selectedBg.withValues(alpha: 0.55);
      } else if (_isHovered || _isFocused) {
        bg = widget.isOsd
            ? theme.colors.osdForeground.withValues(alpha: 0.12)
            : selectedBg.withValues(alpha: 0.30);
      }
    }

    if (!_isClickable) {
      fg = fg.withValues(alpha: 0.4);
    }

    Widget content = widget.item.child;
    if (widget.item.icon != null || widget.item.label != null) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.item.icon != null) ...[
            IconTheme(
              data: IconThemeData(
                color: fg,
                size: AdwMetrics.iconSizeSmall,
              ),
              child: widget.item.icon!,
            ),
            if (widget.item.label != null)
              const SizedBox(width: AdwMetrics.spacingSmall),
          ],
          if (widget.item.label != null)
            if (widget.constrainLabel)
              Flexible(
                child: DefaultTextStyle(
                  style: theme.typography.heading.copyWith(
                    color: fg,
                    height: 1.0,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: widget.item.label!,
                ),
              )
            else
              DefaultTextStyle(
                style: theme.typography.heading.copyWith(
                  color: fg,
                  height: 1.0,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: widget.item.label!,
              ),
        ],
      );
    }

    final segment = Semantics(
      button: true,
      selected: widget.isSelected,
      enabled: _isClickable,
      label: widget.item.tooltip,
      onTap: _isClickable ? widget.onSelected : null,
      child: FocusableActionDetector(
        enabled: _isClickable,
        mouseCursor:
            _isClickable ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowHoverHighlight: (hovered) {
          if (!hovered) {
            if (_isHovered || _isPressed) {
              setState(() {
                _isHovered = false;
                _isPressed = false;
              });
            }
          } else if (_isClickable && !_isHovered) {
            setState(() => _isHovered = true);
          }
        },
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) setState(() => _isFocused = focused);
        },
        actions: _isClickable
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onSelected?.call();
                    return null;
                  },
                ),
              }
            : const <Type, Action<Intent>>{},
        child: GestureDetector(
          onTapDown: (_) {
            if (_isClickable) setState(() => _isPressed = true);
          },
          onTapUp: (_) {
            if (_isClickable) setState(() => _isPressed = false);
          },
          onTapCancel: () {
            if (_isClickable) setState(() => _isPressed = false);
          },
          onTap: widget.onSelected,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            constraints: BoxConstraints(
              minWidth: widget.minWidth,
              minHeight: widget.minHeight,
            ),
            padding: widget.padding,
            foregroundDecoration: _isFocused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.borderRadius),
                    border: Border.all(
                      color: theme.colors.focusBorderColor,
                      width: 2.0,
                    ),
                  )
                : (theme.colors.isHighContrast &&
                        (widget.isSelected || _isHovered || _isPressed))
                    ? BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(widget.borderRadius),
                        border: Border.all(
                          color: theme.colors.borderColor,
                          width: 1.0,
                        ),
                      )
                    : null,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              boxShadow: (widget.isFlat || widget.isOsd)
                  ? null
                  : [
                      BoxShadow(
                        color: widget.isSelected
                            ? theme.colors.toggleGroupSelectedShadowColor
                            : const Color(0x00000000),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
            ),
            child: Center(
              child: DefaultTextStyle(
                style: theme.typography.body.copyWith(
                  color: fg,
                  fontWeight:
                      widget.isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
    final tooltip = widget.item.tooltip;
    if (tooltip != null && tooltip.isNotEmpty) {
      return AdwTooltip(message: tooltip, child: segment);
    }
    return segment;
  }
}
