import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import 'adw_search_entry.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../containers/adw_preferences_group.dart';
import '../overlays/adw_popover.dart';

/// Preference row with a native GTK4/Libadwaita popover dropdown (`AdwComboRow`).
///
/// Displays the currently selected value next to a trailing dropdown indicator
/// and opens an anchored popover menu below (or above) the chevron when
/// activated. Set [enableSearch] to `true` to include a live filter field.
///
/// ```dart
/// AdwComboRow<String>(
///   title: const Text('Color Scheme'),
///   items: const ['System', 'Light', 'Dark'],
///   selectedItem: 'System',
///   onSelected: (value) {},
/// )
/// ```
///
/// See also:
///
/// * [AdwDropdown], for a standalone dropdown button outside preference lists.
/// * [AdwPreferencesGroup], which hosts combo rows.
///
/// {@category Controls}
class AdwComboRow<T> extends StatefulWidget {
  /// Primary label widget for the row.
  final Widget title;

  /// Optional secondary description displayed below [title].
  final Widget? subtitle;

  /// Optional leading widget placed before [title].
  final Widget? prefix;

  /// Selectable options displayed in the popover menu.
  final List<T> items;

  /// Currently selected option from [items].
  final T selectedItem;

  /// Optional formatter converting an item to its display string.
  /// Defaults to `item.toString()`.
  final String Function(T item)? itemTitleBuilder;

  /// Called when the user selects a new item from the popover.
  final ValueChanged<T>? onSelected;

  /// Whether to show a search input at the top of the popover menu.
  /// Defaults to `false`.
  final bool enableSearch;

  /// Optional placeholder text for the search input when [enableSearch] is `true`.
  final String? searchPlaceholder;

  /// Creates a Libadwaita combo preference row.
  const AdwComboRow({
    super.key,
    required this.title,
    this.subtitle,
    this.prefix,
    required this.items,
    required this.selectedItem,
    this.itemTitleBuilder,
    this.onSelected,
    this.enableSearch = false,
    this.searchPlaceholder,
  });

  @override
  State<AdwComboRow<T>> createState() => _AdwComboRowState<T>();
}

class _AdwComboRowState<T> extends State<AdwComboRow<T>> {
  final GlobalKey _chevronKey = GlobalKey();
  AdwPopoverHandle? _popoverHandle;
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;
  final FocusNode _focusNode = FocusNode(debugLabel: 'AdwComboRow');

  bool get _isEnabled => widget.onSelected != null && widget.items.isNotEmpty;

  @override
  void didUpdateWidget(covariant AdwComboRow<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEnabled) {
      _isHovered = false;
      _isPressed = false;
      _isFocused = false;
      _removeOverlay();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _popoverHandle?.dismiss();
    _popoverHandle = null;
  }

  String _formatItem(T item) {
    if (widget.itemTitleBuilder != null) {
      return widget.itemTitleBuilder!(item);
    }
    return item.toString();
  }

  void _showPopoverMenu(BuildContext context) {
    if (!_isEnabled) return;
    if (_popoverHandle != null && _popoverHandle!.isOpen) {
      _removeOverlay();
      return;
    }

    final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final Offset rowOrigin = renderBox.localToGlobal(Offset.zero);
    final Size rowSize = renderBox.size;
    final Rect anchorRect = rowOrigin & rowSize;

    final RenderBox? chevronBox =
        _chevronKey.currentContext?.findRenderObject() as RenderBox?;
    final Rect chevronRect = (chevronBox != null && chevronBox.hasSize)
        ? (chevronBox.localToGlobal(Offset.zero) & chevronBox.size)
        : Rect.fromCenter(
            center: Offset(anchorRect.right - 20.0, anchorRect.center.dy),
            width: 16,
            height: 16,
          );

    final theme = AdwTheme.of(context);
    final textDirection = Directionality.of(context);
    final l10n = AdwLocalizations.of(context);
    final itemStyle = theme.typography.body;

    double maxItemTextWidth = 0.0;
    for (final item in widget.items) {
      final painter = TextPainter(
        text: TextSpan(text: _formatItem(item), style: itemStyle),
        maxLines: 1,
        textDirection: textDirection,
      )..layout();
      if (painter.width > maxItemTextWidth) {
        maxItemTextWidth = painter.width;
      }
      painter.dispose();
    }
    // Container padding (12) + item horizontal padding (24) + gap (8) + checkmark (16) + scrollbar clearance (10).
    final double popoverWidth = (maxItemTextWidth + 70.0).clamp(
      widget.enableSearch ? 180.0 : 140.0,
      280.0,
    );

    final handle = showAdwPopover(
      context: context,
      anchorRect: chevronRect,
      owner: this,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: BoxConstraints(
        minWidth: popoverWidth,
        maxWidth: popoverWidth,
        maxHeight: widget.enableSearch ? 380 : 320,
      ),
      onDismiss: () {
        if (mounted) {
          _popoverHandle = null;
        }
      },
      builder: (popoverContext, handle) {
        return _AdwComboPopover<T>(
          items: widget.items,
          selectedItem: widget.selectedItem,
          formatItem: _formatItem,
          enableSearch: widget.enableSearch,
          searchPlaceholder: widget.searchPlaceholder ?? l10n.searchPlaceholder,
          onSelected: (item) {
            handle.dismiss();
            widget.onSelected?.call(item);
          },
        );
      },
    );

    if (mounted && handle.isOpen) {
      _popoverHandle = handle;
    } else {
      handle.dismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final fgColor = _isEnabled
        ? theme.colors.windowForeground
        : theme.colors.windowForeground
            .withValues(alpha: theme.colors.windowForeground.a * 0.45);

    Color rowBg = const Color(0x00000000);
    if (_isEnabled) {
      if (_isPressed) {
        rowBg = theme.colors.activeColor;
      } else if (_isHovered || _isFocused) {
        rowBg = theme.colors.hoverBackground;
      }
    }

    return Semantics(
      button: true,
      enabled: _isEnabled,
      onTap: _isEnabled ? () => _showPopoverMenu(context) : null,
      child: FocusableActionDetector(
        focusNode: _focusNode,
        enabled: _isEnabled,
        mouseCursor:
            _isEnabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowHoverHighlight: (hovered) {
          if (!_isEnabled) return;
          if (_isHovered != hovered) {
            setState(() {
              _isHovered = hovered;
              if (!hovered) _isPressed = false;
            });
          }
        },
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) {
            setState(() => _isFocused = focused);
          }
        },
        actions: _isEnabled
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    _showPopoverMenu(context);
                    return null;
                  },
                ),
              }
            : const <Type, Action<Intent>>{},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown:
              _isEnabled ? (_) => setState(() => _isPressed = true) : null,
          onTapUp:
              _isEnabled ? (_) => setState(() => _isPressed = false) : null,
          onTapCancel:
              _isEnabled ? () => setState(() => _isPressed = false) : null,
          onTap: _isEnabled
              ? () {
                  _focusNode.requestFocus();
                  _showPopoverMenu(context);
                }
              : null,
          child: AnimatedContainer(
            duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
            curve: AdwCurves.standard,
            constraints:
                const BoxConstraints(minHeight: AdwMetrics.rowMinHeight),
            color: rowBg,
            foregroundDecoration: _isFocused
                ? BoxDecoration(
                    borderRadius: AdwGroupRowShape.borderRadiusOf(context),
                    border: Border.all(
                      color: theme.colors.focusBorderColor,
                      width: 2.0,
                    ),
                  )
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                if (widget.prefix != null) ...[
                  IconTheme(
                    data: IconThemeData(
                      color: fgColor,
                      size: AdwMetrics.iconSizeMedium,
                    ),
                    child: widget.prefix!,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DefaultTextStyle(
                        style: theme.typography.body.copyWith(color: fgColor),
                        child: widget.title,
                      ),
                      if (widget.subtitle != null) ...[
                        const SizedBox(height: 2),
                        DefaultTextStyle(
                          style: theme.typography.subtitle.copyWith(
                            color: _isEnabled
                                ? theme.colors.secondaryForeground
                                : theme.colors.secondaryForeground.withValues(
                                    alpha: theme.colors.secondaryForeground.a *
                                        0.55,
                                  ),
                          ),
                          child: widget.subtitle!,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        _formatItem(widget.selectedItem),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.body.copyWith(
                          color: fgColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    CustomPaint(
                      key: _chevronKey,
                      size: const Size(16, 16),
                      painter: AdwChevronPainter(
                        direction: AdwGlyphDirection.down,
                        strokeWidth: 2.0,
                        color: fgColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdwComboPopover<T> extends StatefulWidget {
  final List<T> items;
  final T selectedItem;
  final String Function(T item) formatItem;
  final bool enableSearch;
  final String searchPlaceholder;
  final ValueChanged<T> onSelected;

  const _AdwComboPopover({
    required this.items,
    required this.selectedItem,
    required this.formatItem,
    required this.enableSearch,
    required this.searchPlaceholder,
    required this.onSelected,
  });

  @override
  State<_AdwComboPopover<T>> createState() => _AdwComboPopoverState<T>();
}

class _AdwComboPopoverState<T> extends State<_AdwComboPopover<T>> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.enableSearch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    final filteredItems = _query.isEmpty
        ? widget.items
        : widget.items
            .where((item) => widget
                .formatItem(item)
                .toLowerCase()
                .contains(_query.toLowerCase()))
            .toList(growable: false);

    final searchBg = theme.colors.comboSearchBackground;

    return AdwPopoverSurface(
      arrowSide: AdwPopoverArrowSide.top,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.enableSearch) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: AdwSearchEntry(
                controller: _searchController,
                focusNode: _searchFocusNode,
                placeholder: widget.searchPlaceholder,
                placeholderStyle: theme.typography.body.copyWith(
                  fontSize: 14,
                  color: theme.colors.secondaryForeground,
                ),
                textStyle: theme.typography.body.copyWith(
                  fontSize: 14,
                  color: theme.colors.popoverForeground,
                ),
                backgroundCursorColor:
                    theme.colors.windowForeground.withValues(alpha: 0.14),
                cursorWidth: 1.0,
                backgroundColor: searchBg,
                borderRadius: 8.0,
                compensateFocusBorderPadding: false,
                leadingSize: 14.0,
                showClearButton: false,
                onChanged: (val) => setState(() => _query = val),
              ),
            ),
          ],
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: filteredItems.map((item) {
                  final isSelected = item == widget.selectedItem;
                  return _AdwPopoverItem(
                    label: widget.formatItem(item),
                    isSelected: isSelected,
                    onTap: () => widget.onSelected(item),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdwPopoverItem extends StatefulWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _AdwPopoverItem({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_AdwPopoverItem> createState() => _AdwPopoverItemState();
}

class _AdwPopoverItemState extends State<_AdwPopoverItem> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    Color bg = const Color(0x00000000);
    if (_isPressed) {
      bg = theme.colors.activeColor;
    } else if (_isHovered || _isFocused) {
      bg = theme.colors.hoverColor;
    }

    return Semantics(
      button: true,
      selected: widget.isSelected,
      label: widget.label,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (hovered) {
          if (_isHovered != hovered) {
            setState(() {
              _isHovered = hovered;
              if (!hovered) _isPressed = false;
            });
          }
        },
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) {
            setState(() => _isFocused = focused);
          }
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) => setState(() => _isPressed = false),
          onTapCancel: () => setState(() => _isPressed = false),
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AdwMetrics.buttonRadius),
            ),
            foregroundDecoration: _isFocused
                ? BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(AdwMetrics.buttonRadius),
                    border: Border.all(
                      color: theme.colors.focusBorderColor,
                      width: 2.0,
                    ),
                  )
                : null,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.label,
                    style: theme.typography.body.copyWith(
                      color: theme.colors.popoverForeground,
                    ),
                  ),
                ),
                if (widget.isSelected) ...[
                  const SizedBox(width: 8),
                  CustomPaint(
                    size: const Size(16, 16),
                    painter: AdwCheckGlyphPainter(
                      color: theme.colors.popoverForeground,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
