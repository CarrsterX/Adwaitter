import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../overlays/adw_popover.dart';

/// Display mode for [AdwItemView].
///
/// {@category Display}
enum AdwItemViewMode {
  /// Multi-column icon grid layout (Nautilus Grid View).
  grid,

  /// Single-column table/list layout with optional sortable columns (Nautilus List View).
  list,
}

/// Zoom level presets for [AdwItemView], controlling icon size, tile
/// dimensions, and row height.
///
/// {@category Display}
enum AdwItemZoomLevel {
  small,
  medium,
  large,
  extraLarge;

  /// Compact selectable card width in [AdwItemViewMode.grid].
  double get gridTileWidth => switch (this) {
        AdwItemZoomLevel.small => 100.0,
        AdwItemZoomLevel.medium => 128.0,
        AdwItemZoomLevel.large => 160.0,
        AdwItemZoomLevel.extraLarge => 200.0,
      };

  /// Tile height in [AdwItemViewMode.grid] (accommodates icon + 3 wrapped lines).
  double get gridTileHeight => switch (this) {
        AdwItemZoomLevel.small => 154.0,
        AdwItemZoomLevel.medium => 186.0,
        AdwItemZoomLevel.large => 218.0,
        AdwItemZoomLevel.extraLarge => 258.0,
      };

  /// Icon size in [AdwItemViewMode.grid] (`NAUTILUS_GRID_ICON_SIZE`).
  double get gridIconSize => switch (this) {
        AdwItemZoomLevel.small => 64.0,
        AdwItemZoomLevel.medium => 96.0,
        AdwItemZoomLevel.large => 128.0,
        AdwItemZoomLevel.extraLarge => 168.0,
      };

  /// Row height in [AdwItemViewMode.list].
  double get listRowHeight => switch (this) {
        AdwItemZoomLevel.small => 40.0,
        AdwItemZoomLevel.medium => 46.0,
        AdwItemZoomLevel.large => 60.0,
        AdwItemZoomLevel.extraLarge => 76.0,
      };

  /// Icon size in [AdwItemViewMode.list] (`NAUTILUS_LIST_ICON_SIZE`).
  double get listIconSize => switch (this) {
        AdwItemZoomLevel.small => 24.0,
        AdwItemZoomLevel.medium => 32.0,
        AdwItemZoomLevel.large => 48.0,
        AdwItemZoomLevel.extraLarge => 64.0,
      };

  /// Human-readable zoom percentage.
  int get percentage => switch (this) {
        AdwItemZoomLevel.small => 67,
        AdwItemZoomLevel.medium => 100,
        AdwItemZoomLevel.large => 133,
        AdwItemZoomLevel.extraLarge => 175,
      };

  bool get canZoomIn => index < AdwItemZoomLevel.values.length - 1;
  bool get canZoomOut => index > 0;

  AdwItemZoomLevel zoomIn() =>
      canZoomIn ? AdwItemZoomLevel.values[index + 1] : this;

  AdwItemZoomLevel zoomOut() =>
      canZoomOut ? AdwItemZoomLevel.values[index - 1] : this;
}

/// Column definition for [AdwItemView] when displayed in [AdwItemViewMode.list].
///
/// {@category Display}
class AdwItemViewColumn<T> {
  /// Header label for this column.
  final String label;

  /// Fixed width of this column in logical pixels. Defaults to `100.0`.
  final double width;

  /// Alignment of the header label and cell content. Defaults to [Alignment.centerRight].
  final Alignment alignment;

  /// Minimum viewport width required to display this column. Defaults to `0.0`.
  final double minViewportWidth;

  /// Builds the cell widget for `item`.
  final Widget Function(BuildContext context, T item) cellBuilder;

  /// Whether clicking this column header triggers sorting. Defaults to `true`.
  final bool sortable;

  /// Creates a list-mode column definition.
  const AdwItemViewColumn({
    required this.label,
    this.width = 100.0,
    this.alignment = Alignment.centerRight,
    this.minViewportWidth = 0.0,
    required this.cellBuilder,
    this.sortable = true,
  });
}

/// Controller for querying item layout bounds in [AdwItemView] (e.g. to
/// anchor a rename popover directly beneath a specific item card).
///
/// {@category Display}
class AdwItemViewController {
  _AdwItemViewState<dynamic>? _state;
  double _scrollOffset = 0.0;
  final ValueNotifier<Object?> _dropTargetKeyNotifier =
      ValueNotifier<Object?>(null);

  /// Current vertical scroll offset tracked by this controller.
  double get scrollOffset => _scrollOffset;

  /// Key of the item currently highlighted as a drag-and-drop target.
  Object? get dropTargetKey => _dropTargetKeyNotifier.value;

  set dropTargetKey(Object? key) {
    if (_dropTargetKeyNotifier.value == key) return;
    _dropTargetKeyNotifier.value = key;
  }

  /// Requests keyboard focus on the underlying [AdwItemView].
  void requestFocus() => _state?._focusNode.requestFocus();

  /// Releases resources held by this controller.
  void dispose() {
    _dropTargetKeyNotifier.dispose();
  }

  /// Resets the vertical scroll offset back to `0.0`.
  void resetScroll() {
    _scrollOffset = 0.0;
    final state = _state;
    if (state != null && state._scrollController.hasClients) {
      state._scrollController.jumpTo(0.0);
    }
  }

  /// Returns the global bounding [Rect] of the currently mounted item card
  /// identified by [key], or `null` if the item is not currently rendered.
  Rect? itemGlobalRect(Object key) => _state?._globalRectForKey(key);

  /// Updates edge auto-scrolling during an active external drag-and-drop
  /// session based on the pointer's [globalPosition].
  void updateDragAutoScroll(Offset globalPosition) =>
      _state?._updateExternalDragAutoScroll(globalPosition);

  /// Stops any active drag-and-drop edge auto-scrolling.
  void stopDragAutoScroll() => _state?._stopExternalDragAutoScroll();

  /// Returns the item key whose rendered card contains [globalPosition],
  /// or `null` if no rendered item card contains that point.
  Object? itemKeyAtGlobalPosition(Offset globalPosition) =>
      _state?._itemKeyAtGlobalPosition(globalPosition);
}

/// Animated, virtualized grid/list item view (`NautilusView` / `GtkGridView` +
/// `GtkColumnView`).
///
/// Smoothly animates item positions and sizes when resizing the viewport,
/// changing [zoomLevel], toggling between [AdwItemViewMode.grid] and
/// [AdwItemViewMode.list], or re-sorting [items]. Supports single/multi-selection
/// (`Ctrl`/`Shift`), rubber-band marquee selection, keyboard navigation, and
/// item/background context menus.
///
/// {@category Display}
class AdwItemView<T> extends StatefulWidget {
  /// Items to display.
  final List<T> items;

  /// Stable unique key for each item, enabling smooth reflow animations.
  final Object Function(T item) itemKey;

  /// Primary label builder for each item.
  final String Function(T item) titleBuilder;

  /// Optional secondary caption builder for each item.
  final String? Function(T item)? subtitleBuilder;

  /// Icon builder receiving the target `iconSize` for the current mode/zoom.
  final Widget Function(BuildContext context, T item, double iconSize)
      iconBuilder;

  /// Current layout mode (`grid` or `list`). Defaults to [AdwItemViewMode.grid].
  final AdwItemViewMode mode;

  /// Current zoom level. Defaults to [AdwItemZoomLevel.medium].
  final AdwItemZoomLevel zoomLevel;

  /// Currently selected item keys.
  final Set<Object> selectedKeys;

  /// Called when selection changes.
  final ValueChanged<Set<Object>>? onSelectionChanged;

  /// Called when an item is activated (double-click on desktop, or single-click
  /// when [singleClickActivate] is `true`, or pressing `Enter`).
  final ValueChanged<T>? onItemActivated;

  /// Whether a single primary tap activates the item. Defaults to `false`.
  final bool singleClickActivate;

  /// Whether dragging on empty canvas space draws a rubber-band selection box.
  /// Defaults to `true`.
  final bool enableRubberBand;

  /// Extra columns displayed in [AdwItemViewMode.list].
  final List<AdwItemViewColumn<T>> columns;

  /// Header label for the primary name column in [AdwItemViewMode.list].
  final String nameColumnLabel;

  /// Currently active sort column (`0` = name column, `1..N` = `columns[i - 1]`).
  final int? sortColumnIndex;

  /// Whether the active sort is ascending. Defaults to `true`.
  final bool sortAscending;

  /// Called when the user clicks a sortable column header in list mode.
  final void Function(int columnIndex, bool ascending)? onSortChanged;

  /// Context menu items builder when right-clicking or long-pressing an item.
  final List<Widget> Function(
    BuildContext context,
    T item,
    AdwPopoverHandle handle,
  )? itemContextMenuBuilder;

  /// Context menu items builder when right-clicking or long-pressing empty space.
  final List<Widget> Function(
    BuildContext context,
    AdwPopoverHandle handle,
  )? backgroundContextMenuBuilder;

  /// Widget shown when [items] is empty.
  final Widget? emptyState;

  /// Outer padding around the item canvas.
  final EdgeInsets padding;

  /// Optional external scroll controller.
  final ScrollController? scrollController;

  /// Optional controller for querying rendered item bounds.
  final AdwItemViewController? controller;

  /// Whether to show [subtitleBuilder] below the title in [AdwItemViewMode.grid].
  /// Defaults to `false` (matching native GNOME Files).
  final bool showGridSubtitle;

  /// Whether truncated filenames preserve their file extension (e.g. `.tar.gz`).
  /// Defaults to `true`.
  final bool preserveFileExtension;

  /// Maximum number of lines for item titles in [AdwItemViewMode.grid].
  /// Defaults to `3` (matching native `nautilus-grid-cell.ui`).
  final int gridMaxLines;

  /// Optional override for the selected item background tint.
  final Color? selectionColor;

  /// Optional key of the item currently highlighted as a drag-and-drop target.
  final Object? dropTargetKey;

  /// Optional callback invoked when a primary mouse/trackpad drag starts on
  /// an item tile (after moving past the drag threshold), or when a touch/stylus
  /// press-and-hold on an already-selected item is dragged. Consumers can use
  /// this to start an outgoing native Drag & Drop session via
  /// `AdwDragAndDrop.startDrag`.
  final void Function(T item, Offset globalPosition)? onItemDragStart;

  /// Creates an animated GNOME-style grid/list item view.
  const AdwItemView({
    super.key,
    required this.items,
    required this.itemKey,
    required this.titleBuilder,
    this.subtitleBuilder,
    required this.iconBuilder,
    this.mode = AdwItemViewMode.grid,
    this.zoomLevel = AdwItemZoomLevel.medium,
    this.selectedKeys = const {},
    this.onSelectionChanged,
    this.onItemActivated,
    this.singleClickActivate = false,
    this.enableRubberBand = true,
    this.columns = const [],
    this.nameColumnLabel = 'Name',
    this.sortColumnIndex,
    this.sortAscending = true,
    this.onSortChanged,
    this.itemContextMenuBuilder,
    this.backgroundContextMenuBuilder,
    this.emptyState,
    this.padding = const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
    this.scrollController,
    this.controller,
    this.showGridSubtitle = false,
    this.preserveFileExtension = true,
    this.gridMaxLines = 3,
    this.selectionColor,
    this.dropTargetKey,
    this.onItemDragStart,
  });

  @override
  State<AdwItemView<T>> createState() => _AdwItemViewState<T>();
}

class _AdwItemViewState<T> extends State<AdwItemView<T>> {
  ScrollController? _internalScrollController;
  final FocusNode _focusNode = FocusNode();
  final Map<Object, GlobalKey> _tileCardKeys = <Object, GlobalKey>{};
  final GlobalKey _contentStackKey = GlobalKey();
  final GlobalKey _viewportKey = GlobalKey();

  ScrollController get _scrollController =>
      widget.scrollController ??
      (_internalScrollController ??= ScrollController(
        initialScrollOffset: widget.controller?.scrollOffset ?? 0.0,
      ));

  Object? _anchorKey;
  Object? _focusedKey;
  bool _showKeyboardFocus = false;
  bool _focusingFromPointer = false;
  int? _secondaryPointer;
  Offset? _secondaryOrigin;
  T? _secondaryHitItem;
  bool _secondaryHitWasTile = false;
  Timer? _touchHoldTimer;
  int? _touchHoldPointer;
  Offset? _touchHoldGlobalOrigin;
  Offset? _touchHoldLocalOrigin;
  T? _touchHoldItem;
  T? _lastTouchDownItem;
  bool _touchMarqueeActive = false;
  bool _touchDragReady = false;
  bool _touchDragTriggered = false;
  bool _suppressNextCanvasTap = false;
  bool _suppressNextItemTap = false;
  int? _marqueePointer;
  Offset? _marqueeOrigin;
  bool _marqueeDidDrag = false;
  Offset? _marqueeStart;
  Offset? _marqueeCurrent;
  Timer? _autoScrollTimer;
  double _autoScrollVelocity = 0.0;
  Offset? _lastMarqueeViewportPos;
  _ItemLayoutMetrics? _lastMetrics;
  double _lastViewportWidth = 600.0;
  double _lastViewportHeight = 400.0;
  double _lastCanvasHeight = 400.0;
  double _scrollOffset = 0.0;
  int _lastColumnCount = 1;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    widget.controller?._dropTargetKeyNotifier
        .addListener(_handleControllerDropTargetChanged);
    _scrollOffset = widget.controller?.scrollOffset ?? 0.0;
    _scrollController.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant AdwItemView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._dropTargetKeyNotifier
          .removeListener(_handleControllerDropTargetChanged);
      if (oldWidget.controller?._state == this) {
        oldWidget.controller?._state = null;
      }
      widget.controller?._state = this;
      widget.controller?._dropTargetKeyNotifier
          .addListener(_handleControllerDropTargetChanged);
    }
    if (oldWidget.scrollController != widget.scrollController) {
      (oldWidget.scrollController ?? _internalScrollController)
          ?.removeListener(_handleScroll);
      _scrollController.addListener(_handleScroll);
      _scrollOffset =
          _scrollController.hasClients ? _scrollController.offset : 0.0;
    }
    if (oldWidget.mode != widget.mode) {
      _scrollOffset = 0.0;
      widget.controller?._scrollOffset = 0.0;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0.0);
      }
    }
  }

  @override
  void dispose() {
    widget.controller?._dropTargetKeyNotifier
        .removeListener(_handleControllerDropTargetChanged);
    if (widget.controller?._state == this) {
      widget.controller?._state = null;
    }
    _touchHoldTimer?.cancel();
    _stopAutoScroll();
    _stopExternalDragAutoScroll();
    _scrollController.removeListener(_handleScroll);
    _internalScrollController?.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleControllerDropTargetChanged() {
    if (mounted) setState(() {});
  }

  void _handleScroll() {
    if (!mounted || !_scrollController.hasClients) return;
    final nextOffset = _scrollController.offset;
    widget.controller?._scrollOffset = nextOffset;
    if ((nextOffset - _scrollOffset).abs() >= 4.0) {
      setState(() => _scrollOffset = nextOffset);
    }
  }

  bool get _isControlPressed {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight) ||
        keys.contains(LogicalKeyboardKey.metaLeft) ||
        keys.contains(LogicalKeyboardKey.metaRight);
  }

  bool get _isShiftPressed {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
  }

  void _handleItemTap(T item, int index) {
    if (_suppressNextItemTap) {
      _suppressNextItemTap = false;
      return;
    }
    _focusingFromPointer = true;
    _focusNode.requestFocus();
    final key = widget.itemKey(item);
    _focusedKey = key;
    if (_showKeyboardFocus) {
      setState(() => _showKeyboardFocus = false);
    }

    if (widget.onSelectionChanged == null) {
      if (widget.singleClickActivate) {
        widget.onItemActivated?.call(item);
      }
      return;
    }

    if (_isControlPressed) {
      final next = Set<Object>.from(widget.selectedKeys);
      if (!next.add(key)) {
        next.remove(key);
      }
      _anchorKey = key;
      widget.onSelectionChanged!(next);
      return;
    }

    if (_isShiftPressed && _anchorKey != null) {
      final anchorIndex = widget.items
          .indexWhere((element) => widget.itemKey(element) == _anchorKey);
      if (anchorIndex != -1) {
        final start = math.min(anchorIndex, index);
        final end = math.max(anchorIndex, index);
        final next = <Object>{
          for (int i = start; i <= end; i++) widget.itemKey(widget.items[i]),
        };
        widget.onSelectionChanged!(next);
        return;
      }
    }

    _anchorKey = key;
    widget.onSelectionChanged!({key});
    if (widget.singleClickActivate) {
      widget.onItemActivated?.call(item);
    }
  }

  void _handleItemDoubleTap(T item) {
    if (!widget.singleClickActivate) {
      widget.onItemActivated?.call(item);
    }
  }

  void _clearSelection() {
    if (_suppressNextCanvasTap) {
      _suppressNextCanvasTap = false;
      return;
    }
    if (_marqueeDidDrag) {
      _marqueeDidDrag = false;
      return;
    }
    _focusingFromPointer = true;
    _focusNode.requestFocus();
    if (_showKeyboardFocus) {
      setState(() => _showKeyboardFocus = false);
    }
    if (widget.selectedKeys.isNotEmpty) {
      widget.onSelectionChanged?.call({});
    }
  }

  void _selectAll() {
    if (widget.items.isEmpty) return;
    widget.onSelectionChanged?.call({
      for (final item in widget.items) widget.itemKey(item),
    });
  }

  void _scrollIndexIntoView(int index) {
    if (!_scrollController.hasClients || _lastMetrics == null) return;
    final rect = _rectForIndex(index, _lastMetrics!);
    final offset = _scrollController.offset;
    final viewportBottom = offset + _lastViewportHeight;
    final pos = _scrollController.position;
    if (rect.top < offset) {
      _scrollController.jumpTo(
        rect.top.clamp(pos.minScrollExtent, pos.maxScrollExtent),
      );
    } else if (rect.bottom > viewportBottom) {
      _scrollController.jumpTo(
        (rect.bottom - _lastViewportHeight)
            .clamp(pos.minScrollExtent, pos.maxScrollExtent),
      );
    }
  }

  void _handleFocusChange(bool hasFocus) {
    if (!mounted) return;
    if (!hasFocus) {
      if (_showKeyboardFocus) {
        setState(() => _showKeyboardFocus = false);
      }
      return;
    }
    if (_focusingFromPointer) {
      _focusingFromPointer = false;
      if (_showKeyboardFocus) {
        setState(() => _showKeyboardFocus = false);
      }
      return;
    }
    if (widget.items.isEmpty) return;

    Object? targetKey = _focusedKey;
    if (targetKey == null ||
        !widget.items.any((e) => widget.itemKey(e) == targetKey)) {
      targetKey = widget.selectedKeys.firstWhere(
        (k) => widget.items.any((e) => widget.itemKey(e) == k),
        orElse: () => widget.itemKey(widget.items.first),
      );
    }
    final targetIndex =
        widget.items.indexWhere((e) => widget.itemKey(e) == targetKey);
    if (targetIndex != -1) {
      _focusedKey = targetKey;
      _anchorKey ??= targetKey;
      if (!widget.selectedKeys.contains(targetKey)) {
        widget.onSelectionChanged?.call({targetKey});
      }
      _scrollIndexIntoView(targetIndex);
    }
    setState(() => _showKeyboardFocus = true);
  }

  void _moveSelectionBy(int delta) {
    if (widget.items.isEmpty) return;
    int currentIndex = -1;
    final targetKey = _focusedKey ??
        (widget.selectedKeys.isNotEmpty ? widget.selectedKeys.first : null);
    if (targetKey != null) {
      currentIndex = widget.items
          .indexWhere((element) => widget.itemKey(element) == targetKey);
    }
    final int nextIndex = currentIndex == -1
        ? 0
        : (currentIndex + delta).clamp(0, widget.items.length - 1);
    if (_isShiftPressed &&
        (_anchorKey == null ||
            !widget.items.any((e) => widget.itemKey(e) == _anchorKey))) {
      _anchorKey = currentIndex != -1
          ? widget.itemKey(widget.items[currentIndex])
          : widget.itemKey(widget.items.first);
    }
    _selectIndexWithKeyboard(nextIndex);
  }

  void _selectIndexWithKeyboard(int nextIndex) {
    if (widget.items.isEmpty) return;
    final clamped = nextIndex.clamp(0, widget.items.length - 1);
    final nextItem = widget.items[clamped];
    final nextKey = widget.itemKey(nextItem);
    _focusedKey = nextKey;
    if (!_showKeyboardFocus) {
      setState(() => _showKeyboardFocus = true);
    }
    if (_isShiftPressed && _anchorKey != null) {
      final anchorIndex =
          widget.items.indexWhere((e) => widget.itemKey(e) == _anchorKey);
      if (anchorIndex != -1) {
        final start = math.min(anchorIndex, clamped);
        final end = math.max(anchorIndex, clamped);
        widget.onSelectionChanged?.call({
          for (int i = start; i <= end; i++) widget.itemKey(widget.items[i]),
        });
        _scrollIndexIntoView(clamped);
        return;
      }
    }
    _anchorKey = nextKey;
    widget.onSelectionChanged?.call({nextKey});
    _scrollIndexIntoView(clamped);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (!_focusNode.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (widget.mode == AdwItemViewMode.grid) {
        _moveSelectionBy(-1);
        return KeyEventResult.handled;
      }
      return _isShiftPressed ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (widget.mode == AdwItemViewMode.grid) {
        _moveSelectionBy(1);
        return KeyEventResult.handled;
      }
      return _isShiftPressed ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveSelectionBy(-_lastColumnCount);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveSelectionBy(_lastColumnCount);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _selectIndexWithKeyboard(0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _selectIndexWithKeyboard(widget.items.length - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _activateFocused();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _clearSelection();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyA && _isControlPressed) {
      _selectAll();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _activateFocused() {
    if (widget.items.isEmpty) return;
    final targetKey = _focusedKey ??
        (widget.selectedKeys.length == 1 ? widget.selectedKeys.first : null);
    if (targetKey == null) return;
    final index = widget.items
        .indexWhere((element) => widget.itemKey(element) == targetKey);
    if (index != -1) {
      widget.onItemActivated?.call(widget.items[index]);
    }
  }

  Rect? _globalRectForKey(Object key) {
    final box =
        _tileCardKeys[key]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Object? _itemKeyAtGlobalPosition(Offset globalPosition) {
    for (final entry in _tileCardKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || !box.attached) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.contains(globalPosition)) {
        return entry.key;
      }
    }
    return null;
  }

  void _openContextMenu({
    required BuildContext context,
    required Offset globalPosition,
    required List<Widget> Function(BuildContext, AdwPopoverHandle) builder,
  }) {
    if (!mounted) return;
    final anchorRect = Rect.fromLTWH(
      globalPosition.dx,
      globalPosition.dy,
      1.0,
      1.0,
    );
    showAdwPopover(
      context: this.context,
      anchorRect: anchorRect,
      owner: Object(),
      parentAnchor: AdwPopoverAnchor.bottomLeft,
      childAnchor: AdwPopoverAnchor.topLeft,
      offset: Offset.zero,
      constraints: const BoxConstraints(minWidth: 180.0, maxWidth: 260.0),
      builder: (popoverContext, handle) {
        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.none,
          child: SizedBox(
            width: 220.0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: builder(popoverContext, handle),
            ),
          ),
        );
      },
    );
  }

  _ItemLayoutMetrics _computeMetrics(
    double viewportWidth,
    double bottomInset,
    double textScale,
  ) {
    final usableWidth =
        math.max(0.0, viewportWidth - widget.padding.horizontal);
    final double extraTextHeight = (textScale - 1.0).clamp(0.0, 2.0) * 32.0;
    if (widget.mode == AdwItemViewMode.grid) {
      const double minColumnGap = 16.0;
      const double rowSpacing = 12.0;
      final double baseTileWidth = widget.zoomLevel.gridTileWidth;
      final int columnCount = math.max(
        1,
        ((usableWidth + minColumnGap) / (baseTileWidth + minColumnGap)).floor(),
      );
      final double trackWidth = usableWidth / columnCount;
      final double cellWidth = columnCount == 1
          ? math.min(baseTileWidth, usableWidth)
          : math.min(baseTileWidth, math.max(0.0, trackWidth - 8.0));
      final double subtitleExtra =
          (widget.showGridSubtitle && widget.subtitleBuilder != null)
              ? 18.0
              : 0.0;
      final double cellHeight =
          widget.zoomLevel.gridTileHeight + extraTextHeight + subtitleExtra;
      final int rowCount =
          widget.items.isEmpty ? 0 : (widget.items.length / columnCount).ceil();
      final double totalHeight = widget.padding.vertical +
          rowCount * cellHeight +
          math.max(0, rowCount - 1) * rowSpacing +
          bottomInset;
      return _ItemLayoutMetrics(
        columnCount: columnCount,
        trackWidth: trackWidth,
        cellWidth: cellWidth,
        cellHeight: cellHeight,
        verticalSpacing: rowSpacing,
        totalHeight: totalHeight,
      );
    } else {
      const double rowSpacing = 2.0;
      final double rowHeight =
          widget.zoomLevel.listRowHeight + (extraTextHeight * 0.5);
      final double totalHeight = widget.padding.vertical +
          widget.items.length * rowHeight +
          math.max(0, widget.items.length - 1) * rowSpacing +
          bottomInset;
      return _ItemLayoutMetrics(
        columnCount: 1,
        trackWidth: usableWidth,
        cellWidth: usableWidth,
        cellHeight: rowHeight,
        verticalSpacing: rowSpacing,
        totalHeight: totalHeight,
      );
    }
  }

  Rect _rectForIndex(int index, _ItemLayoutMetrics metrics) {
    final int col = index % metrics.columnCount;
    final int row = index ~/ metrics.columnCount;
    final double horizontalInset =
        math.max(0.0, (metrics.trackWidth - metrics.cellWidth) / 2);
    return Rect.fromLTWH(
      widget.padding.left + col * metrics.trackWidth + horizontalInset,
      widget.padding.top + row * (metrics.cellHeight + metrics.verticalSpacing),
      metrics.cellWidth,
      metrics.cellHeight,
    );
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _autoScrollVelocity = 0.0;
  }

  void _ensureAutoScrollTimer() {
    _autoScrollTimer ??= Timer.periodic(
        const Duration(milliseconds: 16), (_) => _tickAutoScroll());
  }

  Timer? _externalDragScrollTimer;
  double _externalDragScrollVelocity = 0.0;

  void _updateExternalDragAutoScroll(Offset globalPosition) {
    if (!mounted || !_scrollController.hasClients) {
      _stopExternalDragAutoScroll();
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.height <= 0) {
      _stopExternalDragAutoScroll();
      return;
    }
    final localY = box.globalToLocal(globalPosition).dy;
    const double edgeZone = 56.0;
    const double maxStep = 14.0;
    double velocity = 0.0;
    if (localY < edgeZone) {
      final double t = ((edgeZone - localY) / edgeZone).clamp(0.0, 1.0);
      velocity = -maxStep * t;
    } else if (localY > box.size.height - edgeZone) {
      final double t =
          ((localY - (box.size.height - edgeZone)) / edgeZone).clamp(0.0, 1.0);
      velocity = maxStep * t;
    }
    if (velocity.abs() < 0.25) {
      _stopExternalDragAutoScroll();
      return;
    }
    _externalDragScrollVelocity = velocity;
    _externalDragScrollTimer ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _tickExternalDragAutoScroll(),
    );
  }

  void _tickExternalDragAutoScroll() {
    if (!mounted ||
        !_scrollController.hasClients ||
        _externalDragScrollVelocity == 0.0) {
      _stopExternalDragAutoScroll();
      return;
    }
    final pos = _scrollController.position;
    final nextOffset = (pos.pixels + _externalDragScrollVelocity)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((nextOffset - pos.pixels).abs() < 0.01) return;
    _scrollController.jumpTo(nextOffset);
    _scrollOffset = nextOffset;
  }

  void _stopExternalDragAutoScroll() {
    _externalDragScrollVelocity = 0.0;
    _externalDragScrollTimer?.cancel();
    _externalDragScrollTimer = null;
  }

  void _tickAutoScroll() {
    if (!mounted ||
        _marqueeStart == null ||
        !_scrollController.hasClients ||
        _autoScrollVelocity == 0.0 ||
        _lastMarqueeViewportPos == null ||
        _lastMetrics == null) {
      _stopAutoScroll();
      return;
    }
    final pos = _scrollController.position;
    final nextOffset = (pos.pixels + _autoScrollVelocity)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    final double targetX =
        _lastMarqueeViewportPos!.dx.clamp(0.0, _lastViewportWidth);
    final double targetY =
        (_lastMarqueeViewportPos!.dy + nextOffset).clamp(0.0, _lastCanvasHeight);
    final nextCurrent = Offset(targetX, targetY);
    if ((nextOffset - pos.pixels).abs() < 0.01) {
      if (_marqueeCurrent != nextCurrent) {
        setState(() {
          _marqueeCurrent = nextCurrent;
        });
        _updateMarqueeSelection(_lastMetrics!);
      }
      _stopAutoScroll();
      return;
    }
    _scrollController.jumpTo(nextOffset);
    _scrollOffset = nextOffset;
    setState(() {
      _marqueeCurrent = nextCurrent;
    });
    _updateMarqueeSelection(_lastMetrics!);
  }

  Rect _itemSelectionRect(int index, _ItemLayoutMetrics metrics) {
    final key = widget.itemKey(widget.items[index]);
    final cardBox =
        _tileCardKeys[key]?.currentContext?.findRenderObject() as RenderBox?;
    final stackBox =
        _contentStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (cardBox != null &&
        cardBox.hasSize &&
        cardBox.attached &&
        stackBox != null &&
        stackBox.hasSize &&
        stackBox.attached) {
      final topLeft = cardBox.localToGlobal(Offset.zero, ancestor: stackBox);
      return topLeft & cardBox.size;
    }
    return _rectForIndex(index, metrics);
  }

  void _updateMarqueeSelection(_ItemLayoutMetrics metrics) {
    if (_marqueeStart == null || _marqueeCurrent == null) return;
    if (widget.onSelectionChanged == null) return;
    if (!_focusNode.hasFocus) {
      _focusingFromPointer = true;
      _focusNode.requestFocus();
    }
    final marqueeRect = Rect.fromPoints(_marqueeStart!, _marqueeCurrent!);
    final next = <Object>{};
    for (int i = 0; i < widget.items.length; i++) {
      if (_itemSelectionRect(i, metrics).overlaps(marqueeRect)) {
        next.add(widget.itemKey(widget.items[i]));
      }
    }
    if (next.isNotEmpty) {
      _anchorKey = next.first;
      _focusedKey = next.last;
    }
    if (next.length == widget.selectedKeys.length &&
        next.containsAll(widget.selectedKeys)) {
      return;
    }
    widget.onSelectionChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final bottomInset = adwBottomSystemInset(context);

    return Focus(
      focusNode: _focusNode,
      canRequestFocus: widget.items.isNotEmpty,
      onFocusChange: _handleFocusChange,
      onKeyEvent: _handleKeyEvent,
      child: ExcludeFocus(
        excluding: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final viewportWidth =
                constraints.maxWidth.isFinite ? constraints.maxWidth : 600.0;
            final showListHeader = widget.mode == AdwItemViewMode.list &&
                (widget.columns.isNotEmpty || widget.onSortChanged != null);
            final visibleColumns = widget.columns
                .where((c) => viewportWidth >= c.minViewportWidth)
                .toList(growable: false);

            return Column(
              children: [
                if (showListHeader)
                  _AdwListColumnHeader<T>(
                    nameLabel: widget.nameColumnLabel,
                    columns: visibleColumns,
                    allColumns: widget.columns,
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.padding.left + 8.0,
                    ),
                    sortColumnIndex: widget.sortColumnIndex,
                    sortAscending: widget.sortAscending,
                    onSortChanged: widget.onSortChanged,
                  ),
                Expanded(
                  child: widget.items.isEmpty
                      ? Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (event) {
                            if ((event.buttons & kSecondaryMouseButton) != 0 &&
                                widget.backgroundContextMenuBuilder != null) {
                              _secondaryPointer = event.pointer;
                              _secondaryOrigin = event.position;
                              _secondaryHitItem = null;
                              _secondaryHitWasTile = false;
                            }
                          },
                          onPointerUp: (event) {
                            if (event.pointer == _secondaryPointer) {
                              final origin = _secondaryOrigin;
                              _secondaryPointer = null;
                              _secondaryOrigin = null;
                              if (origin != null &&
                                  (event.position - origin).distance <= 24.0 &&
                                  widget.backgroundContextMenuBuilder != null) {
                                _openContextMenu(
                                  context: context,
                                  globalPosition: event.position,
                                  builder: widget.backgroundContextMenuBuilder!,
                                );
                              }
                            }
                          },
                          onPointerCancel: (event) {
                            if (event.pointer == _secondaryPointer) {
                              _secondaryPointer = null;
                              _secondaryOrigin = null;
                            }
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onLongPressStart: widget
                                        .backgroundContextMenuBuilder !=
                                    null
                                ? (details) => _openContextMenu(
                                      context: context,
                                      globalPosition: details.globalPosition,
                                      builder:
                                          widget.backgroundContextMenuBuilder!,
                                    )
                                : null,
                            child: widget.emptyState ?? const SizedBox.shrink(),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, scrollConstraints) {
                            final viewportHeight =
                                scrollConstraints.maxHeight.isFinite
                                    ? scrollConstraints.maxHeight
                                    : 400.0;
                            _lastViewportHeight = viewportHeight;
                            final double textScale = math.max(
                              1.0,
                              MediaQuery.textScalerOf(context).scale(1.0),
                            );
                            final metrics = _computeMetrics(
                              viewportWidth,
                              bottomInset,
                              textScale,
                            );
                            _lastMetrics = metrics;
                            _lastColumnCount = metrics.columnCount;

                            const double cacheExtent = 260.0;
                            final double maxScrollExtent = math.max(
                              0.0,
                              metrics.totalHeight - viewportHeight,
                            );
                            final double effectiveScrollOffset =
                                (_scrollController.hasClients
                                        ? _scrollController.offset
                                        : _scrollOffset)
                                    .clamp(0.0, maxScrollExtent);
                            final double minY = math.max(
                              0.0,
                              effectiveScrollOffset - cacheExtent,
                            );
                            final double maxY = effectiveScrollOffset +
                                viewportHeight +
                                cacheExtent;
                            final double rowStride =
                                metrics.cellHeight + metrics.verticalSpacing;
                            final int firstRow = rowStride > 0
                                ? math.max(
                                    0,
                                    ((minY - widget.padding.top) / rowStride)
                                        .floor(),
                                  )
                                : 0;
                            final int lastRow = rowStride > 0
                                ? math.max(
                                    firstRow,
                                    ((maxY - widget.padding.top) / rowStride)
                                        .ceil(),
                                  )
                                : 0;
                            final int firstIndex = math.min(
                              widget.items.length,
                              firstRow * metrics.columnCount,
                            );
                            final int lastIndex = math.min(
                              widget.items.length,
                              (lastRow + 1) * metrics.columnCount,
                            );

                            final double canvasHeight =
                                math.max(viewportHeight, metrics.totalHeight);
                            _lastViewportWidth = viewportWidth;
                            _lastCanvasHeight = canvasHeight;

                            return ScrollConfiguration(
                              behavior:
                                  ScrollConfiguration.of(context).copyWith(
                                dragDevices: const {
                                  PointerDeviceKind.touch,
                                  PointerDeviceKind.trackpad,
                                  PointerDeviceKind.stylus,
                                  PointerDeviceKind.invertedStylus,
                                },
                              ),
                              child: SingleChildScrollView(
                                key: _viewportKey,
                                controller: _scrollController,
                                physics:
                                    (_touchMarqueeActive || _touchDragReady)
                                        ? const NeverScrollableScrollPhysics()
                                        : null,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: _clearSelection,
                                  child: Listener(
                                    behavior: HitTestBehavior.translucent,
                                    onPointerDown: (event) {
                                      _suppressNextCanvasTap = false;
                                      _suppressNextItemTap = false;
                                      if ((event.buttons &
                                              kSecondaryMouseButton) !=
                                          0) {
                                        if (_secondaryPointer !=
                                            event.pointer) {
                                          _secondaryPointer = event.pointer;
                                          _secondaryOrigin = event.position;
                                          _secondaryHitItem = null;
                                          _secondaryHitWasTile = false;
                                        }
                                        return;
                                      }
                                      if (event.kind ==
                                              PointerDeviceKind.touch ||
                                          event.kind ==
                                              PointerDeviceKind.stylus) {
                                        _touchHoldTimer?.cancel();
                                        _touchHoldPointer = event.pointer;
                                        _touchHoldGlobalOrigin = event.position;
                                        _touchHoldLocalOrigin =
                                            event.localPosition;
                                        _touchHoldItem = _lastTouchDownItem;
                                        _lastTouchDownItem = null;
                                        _touchHoldTimer = Timer(
                                          const Duration(milliseconds: 320),
                                          () {
                                            if (!mounted ||
                                                _touchHoldPointer !=
                                                    event.pointer) {
                                              return;
                                            }
                                            final holdItem = _touchHoldItem;
                                            if (holdItem != null) {
                                              final key =
                                                  widget.itemKey(holdItem);
                                              if (!widget.selectedKeys
                                                  .contains(key)) {
                                                widget.onSelectionChanged
                                                    ?.call(<Object>{key});
                                                _anchorKey = key;
                                              }
                                              setState(() {
                                                _touchDragReady = true;
                                                _touchDragTriggered = false;
                                                _suppressNextCanvasTap = true;
                                                _suppressNextItemTap = true;
                                              });
                                              _focusedKey = key;
                                              HapticFeedback.mediumImpact();
                                              return;
                                            }
                                            setState(() {
                                              _touchMarqueeActive = true;
                                              _marqueePointer = event.pointer;
                                              _marqueeOrigin =
                                                  _touchHoldLocalOrigin;
                                              _marqueeStart =
                                                  _touchHoldLocalOrigin;
                                              _marqueeCurrent =
                                                  _touchHoldLocalOrigin;
                                              _marqueeDidDrag = false;
                                              _suppressNextCanvasTap = true;
                                              _suppressNextItemTap = true;
                                            });
                                            if (holdItem != null) {
                                              final key =
                                                  widget.itemKey(holdItem);
                                              if (!widget.selectedKeys
                                                  .contains(key)) {
                                                widget.onSelectionChanged
                                                    ?.call({key});
                                              }
                                              _focusedKey = key;
                                            }
                                            HapticFeedback.selectionClick();
                                          },
                                        );
                                        return;
                                      }
                                      if (!widget.enableRubberBand ||
                                          widget.onSelectionChanged == null ||
                                          (event.kind !=
                                                  PointerDeviceKind.mouse &&
                                              event.kind !=
                                                  PointerDeviceKind.trackpad) ||
                                          (event.buttons &
                                                  kPrimaryMouseButton) ==
                                              0) {
                                        return;
                                      }
                                      for (int i = firstIndex;
                                          i < lastIndex;
                                          i++) {
                                        if (_itemSelectionRect(i, metrics)
                                            .contains(event.localPosition)) {
                                          return;
                                        }
                                      }
                                      _marqueePointer = event.pointer;
                                      _marqueeOrigin = event.localPosition;
                                      _marqueeDidDrag = false;
                                    },
                                    onPointerMove: (event) {
                                      if (event.pointer == _touchHoldPointer &&
                                          _touchDragReady) {
                                        if (!_touchDragTriggered &&
                                            _touchHoldGlobalOrigin != null &&
                                            (event.position -
                                                        _touchHoldGlobalOrigin!)
                                                    .distance >=
                                                8.0) {
                                          final dragItem = _touchHoldItem;
                                          if (widget.onItemDragStart != null) {
                                            _touchDragTriggered = true;
                                            setState(() {
                                              _touchDragReady = false;
                                            });
                                            if (dragItem != null) {
                                              widget.onItemDragStart!(
                                                  dragItem, event.position);
                                            }
                                          }
                                        }
                                        return;
                                      }
                                      if (event.pointer == _touchHoldPointer &&
                                          !_touchMarqueeActive &&
                                          !_touchDragReady &&
                                          _touchHoldGlobalOrigin != null &&
                                          (event.position -
                                                      _touchHoldGlobalOrigin!)
                                                  .distance >
                                              10.0) {
                                        _touchHoldTimer?.cancel();
                                        _touchHoldPointer = null;
                                        _touchHoldGlobalOrigin = null;
                                        _touchHoldLocalOrigin = null;
                                        _touchHoldItem = null;
                                        return;
                                      }
                                      if (event.pointer != _marqueePointer ||
                                          _marqueeOrigin == null) {
                                        return;
                                      }
                                      if (!_marqueeDidDrag) {
                                        final threshold =
                                            _touchMarqueeActive ? 8.0 : 6.0;
                                        if ((event.localPosition -
                                                    _marqueeOrigin!)
                                                .distance <
                                            threshold) {
                                          return;
                                        }
                                        _marqueeDidDrag = true;
                                        _marqueeStart = _marqueeOrigin;
                                      }
                                      final double currentOffset =
                                          _scrollController.hasClients
                                              ? _scrollController.offset
                                              : 0.0;
                                      final viewportBox = _viewportKey
                                          .currentContext
                                          ?.findRenderObject() as RenderBox?;
                                      final Offset viewportPos =
                                          (viewportBox != null &&
                                                  viewportBox.hasSize &&
                                                  viewportBox.attached)
                                              ? viewportBox
                                                  .globalToLocal(event.position)
                                              : Offset(
                                                  event.localPosition.dx,
                                                  event.localPosition.dy -
                                                      currentOffset,
                                                );
                                      final Offset canvasPos = Offset(
                                        viewportPos.dx
                                            .clamp(0.0, viewportWidth),
                                        (viewportPos.dy + currentOffset)
                                            .clamp(0.0, canvasHeight),
                                      );
                                      setState(() {
                                        _marqueeCurrent = canvasPos;
                                      });
                                      _updateMarqueeSelection(metrics);

                                      final double viewportY = viewportPos.dy;
                                      _lastMarqueeViewportPos = viewportPos;
                                      _lastMetrics = metrics;
                                      const double edgeZone = 64.0;
                                      const double baseStep = 10.0;
                                      final double bottomTrigger = math.max(
                                        edgeZone,
                                        viewportHeight -
                                            bottomInset -
                                            edgeZone,
                                      );
                                      if (viewportY < edgeZone) {
                                        _autoScrollVelocity = -baseStep *
                                            ((edgeZone - viewportY) / edgeZone)
                                                .clamp(0.2, 2.0);
                                        _ensureAutoScrollTimer();
                                      } else if (viewportY > bottomTrigger) {
                                        _autoScrollVelocity = baseStep *
                                            ((viewportY - bottomTrigger) /
                                                    edgeZone)
                                                .clamp(0.2, 2.0);
                                        _ensureAutoScrollTimer();
                                      } else {
                                        _stopAutoScroll();
                                      }
                                    },
                                    onPointerUp: (event) {
                                      if (event.pointer == _secondaryPointer) {
                                        final origin = _secondaryOrigin;
                                        final hitItem = _secondaryHitItem;
                                        final wasTile = _secondaryHitWasTile;
                                        _secondaryPointer = null;
                                        _secondaryOrigin = null;
                                        _secondaryHitItem = null;
                                        _secondaryHitWasTile = false;
                                        if (origin != null &&
                                            (event.position - origin)
                                                    .distance <=
                                                24.0) {
                                          if (wasTile &&
                                              hitItem != null &&
                                              widget.itemContextMenuBuilder !=
                                                  null) {
                                            final key = widget.itemKey(hitItem);
                                            if (!widget.selectedKeys
                                                .contains(key)) {
                                              widget.onSelectionChanged
                                                  ?.call({key});
                                            }
                                            _focusedKey = key;
                                            _openContextMenu(
                                              context: context,
                                              globalPosition: event.position,
                                              builder: (popoverContext,
                                                      handle) =>
                                                  widget
                                                      .itemContextMenuBuilder!(
                                                popoverContext,
                                                hitItem,
                                                handle,
                                              ),
                                            );
                                          } else if (!wasTile &&
                                              widget.backgroundContextMenuBuilder !=
                                                  null) {
                                            _openContextMenu(
                                              context: context,
                                              globalPosition: event.position,
                                              builder: widget
                                                  .backgroundContextMenuBuilder!,
                                            );
                                          }
                                        }
                                        return;
                                      }
                                      if (event.pointer == _touchHoldPointer) {
                                        _touchHoldTimer?.cancel();
                                        final wasActive = _touchMarqueeActive;
                                        final didDrag = _marqueeDidDrag;
                                        final wasDragReady = _touchDragReady;
                                        final didTouchDrag =
                                            _touchDragTriggered;
                                        final holdItem = _touchHoldItem;
                                        _touchHoldPointer = null;
                                        _touchHoldGlobalOrigin = null;
                                        _touchHoldLocalOrigin = null;
                                        _touchHoldItem = null;
                                        _touchDragTriggered = false;
                                        _stopAutoScroll();
                                        _marqueePointer = null;
                                        _marqueeOrigin = null;
                                        if (_touchMarqueeActive ||
                                            _touchDragReady ||
                                            _marqueeStart != null) {
                                          setState(() {
                                            _touchMarqueeActive = false;
                                            _touchDragReady = false;
                                            _marqueeStart = null;
                                            _marqueeCurrent = null;
                                          });
                                        }
                                        if ((wasActive && !didDrag) ||
                                            (wasDragReady && !didTouchDrag)) {
                                          if (holdItem != null &&
                                              widget.itemContextMenuBuilder !=
                                                  null) {
                                            _openContextMenu(
                                              context: context,
                                              globalPosition: event.position,
                                              builder: (popoverContext,
                                                      handle) =>
                                                  widget
                                                      .itemContextMenuBuilder!(
                                                popoverContext,
                                                holdItem,
                                                handle,
                                              ),
                                            );
                                          } else if (holdItem == null &&
                                              widget.backgroundContextMenuBuilder !=
                                                  null) {
                                            _openContextMenu(
                                              context: context,
                                              globalPosition: event.position,
                                              builder: widget
                                                  .backgroundContextMenuBuilder!,
                                            );
                                          }
                                        }
                                        return;
                                      }
                                      if (event.pointer != _marqueePointer) {
                                        return;
                                      }
                                      _stopAutoScroll();
                                      if (_marqueeDidDrag) {
                                        _suppressNextCanvasTap = true;
                                        _marqueeDidDrag = false;
                                      }
                                      _marqueePointer = null;
                                      _marqueeOrigin = null;
                                      _lastMarqueeViewportPos = null;
                                      if (_marqueeStart != null) {
                                        setState(() {
                                          _marqueeStart = null;
                                          _marqueeCurrent = null;
                                        });
                                      }
                                    },
                                    onPointerCancel: (event) {
                                      if (event.pointer == _secondaryPointer) {
                                        _secondaryPointer = null;
                                        _secondaryOrigin = null;
                                        _secondaryHitItem = null;
                                        _secondaryHitWasTile = false;
                                      }
                                      if (event.pointer == _touchHoldPointer) {
                                        _touchHoldTimer?.cancel();
                                        _touchHoldPointer = null;
                                        _touchHoldGlobalOrigin = null;
                                        _touchHoldLocalOrigin = null;
                                        _touchHoldItem = null;
                                        _touchDragTriggered = false;
                                        _suppressNextCanvasTap = false;
                                        if (_touchDragReady) {
                                          setState(() {
                                            _touchDragReady = false;
                                          });
                                        }
                                      }
                                      if (event.pointer != _marqueePointer) {
                                        return;
                                      }
                                      _stopAutoScroll();
                                      _marqueePointer = null;
                                      _marqueeOrigin = null;
                                      _lastMarqueeViewportPos = null;
                                      _marqueeDidDrag = false;
                                      if (_touchMarqueeActive ||
                                          _marqueeStart != null) {
                                        setState(() {
                                          _touchMarqueeActive = false;
                                          _marqueeStart = null;
                                          _marqueeCurrent = null;
                                        });
                                      }
                                    },
                                    child: SizedBox(
                                      width: viewportWidth,
                                      height: canvasHeight,
                                      child: Stack(
                                        key: _contentStackKey,
                                        children: [
                                          for (int i = firstIndex;
                                              i < lastIndex;
                                              i++)
                                            _buildPositionedTile(
                                              context: context,
                                              item: widget.items[i],
                                              index: i,
                                              rect: _rectForIndex(i, metrics),
                                              visibleColumns: visibleColumns,
                                            ),
                                          if (_marqueeStart != null &&
                                              _marqueeCurrent != null)
                                            Positioned.fromRect(
                                              rect: Rect.fromPoints(
                                                _marqueeStart!,
                                                _marqueeCurrent!,
                                              ),
                                              child: IgnorePointer(
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: AdwColors
                                                        .colorMixTransparent(
                                                      theme.colors
                                                          .windowForeground,
                                                      theme.colors.isDark
                                                          ? 0.10
                                                          : 0.08,
                                                    ),
                                                    border: Border.all(
                                                      color: AdwColors
                                                          .colorMixTransparent(
                                                        theme.colors
                                                            .windowForeground,
                                                        theme.colors.isDark
                                                            ? 0.45
                                                            : 0.35,
                                                      ),
                                                      width: 1.0,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6.0),
                                                  ),
                                                ),
                                              ),
                                            ),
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
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPositionedTile({
    required BuildContext context,
    required T item,
    required int index,
    required Rect rect,
    required List<AdwItemViewColumn<T>> visibleColumns,
  }) {
    final key = widget.itemKey(item);
    final selected = widget.selectedKeys.contains(key);

    return Positioned(
      key: ValueKey<Object>(key),
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: _AdwItemTile<T>(
        cardKey: _tileCardKeys.putIfAbsent(key, GlobalKey.new),
        item: item,
        mode: widget.mode,
        zoomLevel: widget.zoomLevel,
        selected: selected,
        isDropTarget:
            (widget.dropTargetKey ?? widget.controller?.dropTargetKey) == key,
        isKeyboardFocused: _showKeyboardFocus && _focusedKey == key,
        title: widget.titleBuilder(item),
        subtitle: widget.subtitleBuilder?.call(item),
        showGridSubtitle: widget.showGridSubtitle,
        preserveFileExtension: widget.preserveFileExtension,
        gridMaxLines: widget.gridMaxLines,
        selectionColor: widget.selectionColor,
        iconBuilder: widget.iconBuilder,
        visibleColumns: visibleColumns,
        onTap: () => _handleItemTap(item, index),
        onDoubleTap: widget.singleClickActivate
            ? null
            : () => _handleItemDoubleTap(item),
        onSecondaryPointerDown: widget.itemContextMenuBuilder != null
            ? (pointer, globalPos) {
                _secondaryPointer = pointer;
                _secondaryOrigin = globalPos;
                _secondaryHitItem = item;
                _secondaryHitWasTile = true;
              }
            : null,
        onTouchPointerDown: () {
          _lastTouchDownItem = item;
        },
        shouldSuppressTap: () =>
            _touchMarqueeActive || _touchDragReady || _touchDragTriggered,
        onDragStart: widget.onItemDragStart != null
            ? (globalPos) => widget.onItemDragStart!(item, globalPos)
            : null,
      ),
    );
  }
}

class _ItemLayoutMetrics {
  final int columnCount;
  final double trackWidth;
  final double cellWidth;
  final double cellHeight;
  final double verticalSpacing;
  final double totalHeight;

  const _ItemLayoutMetrics({
    required this.columnCount,
    required this.trackWidth,
    required this.cellWidth,
    required this.cellHeight,
    required this.verticalSpacing,
    required this.totalHeight,
  });
}

class _AdwItemTile<T> extends StatefulWidget {
  final GlobalKey cardKey;
  final T item;
  final AdwItemViewMode mode;
  final AdwItemZoomLevel zoomLevel;
  final bool selected;
  final bool isDropTarget;
  final bool isKeyboardFocused;
  final String title;
  final String? subtitle;
  final bool showGridSubtitle;
  final bool preserveFileExtension;
  final int gridMaxLines;
  final Color? selectionColor;
  final Widget Function(BuildContext context, T item, double iconSize)
      iconBuilder;
  final List<AdwItemViewColumn<T>> visibleColumns;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final void Function(int pointer, Offset globalPosition)?
      onSecondaryPointerDown;
  final VoidCallback? onTouchPointerDown;
  final bool Function()? shouldSuppressTap;
  final ValueChanged<Offset>? onDragStart;

  const _AdwItemTile({
    required this.cardKey,
    required this.item,
    required this.mode,
    required this.zoomLevel,
    required this.selected,
    this.isDropTarget = false,
    required this.isKeyboardFocused,
    required this.title,
    required this.subtitle,
    required this.showGridSubtitle,
    required this.preserveFileExtension,
    required this.gridMaxLines,
    this.selectionColor,
    required this.iconBuilder,
    required this.visibleColumns,
    required this.onTap,
    required this.onDoubleTap,
    this.onSecondaryPointerDown,
    this.onTouchPointerDown,
    this.shouldSuppressTap,
    this.onDragStart,
  });

  @override
  State<_AdwItemTile<T>> createState() => _AdwItemTileState<T>();
}

class _AdwItemTileState<T> extends State<_AdwItemTile<T>> {
  bool _hovered = false;
  int? _dragPointer;
  Offset? _dragOrigin;
  bool _dragTriggered = false;
  bool _suppressNextTap = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final Color bgColor;
    if (widget.selected) {
      bgColor = widget.selectionColor ??
          AdwColors.colorMixTransparent(
            theme.colors.windowForeground,
            _hovered
                ? (theme.colors.isDark ? 0.18 : 0.14)
                : (theme.colors.isDark ? 0.14 : 0.10),
          );
    } else if (_hovered) {
      bgColor = theme.colors.viewHoverColor;
    } else {
      bgColor = const Color(0x00000000);
    }

    final Border? border;
    if (widget.isDropTarget) {
      border = Border.all(
        color: theme.colors.isDark
            ? const Color(0xFFFFFFFF)
            : theme.colors.windowForeground,
        width: 2.0,
      );
    } else if (widget.isKeyboardFocused) {
      border = Border.all(
        color: AdwColors.colorMixTransparent(
          theme.colors.windowForeground,
          theme.colors.isDark ? 0.50 : 0.45,
        ),
        width: 2.0,
      );
    } else if (widget.selected && theme.colors.isHighContrast) {
      border = Border.all(color: theme.colors.borderColor, width: 1.5);
    } else {
      border = null;
    }

    final double radius = widget.mode == AdwItemViewMode.grid ? 12.0 : 8.0;

    final tile = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _suppressNextTap = false;
          if ((event.buttons & kSecondaryMouseButton) != 0) {
            widget.onSecondaryPointerDown?.call(event.pointer, event.position);
          } else if (event.kind == PointerDeviceKind.touch ||
              event.kind == PointerDeviceKind.stylus) {
            widget.onTouchPointerDown?.call();
          } else if (widget.onDragStart != null &&
              (event.kind == PointerDeviceKind.mouse ||
                  event.kind == PointerDeviceKind.trackpad) &&
              (event.buttons & kPrimaryMouseButton) != 0) {
            _dragPointer = event.pointer;
            _dragOrigin = event.position;
            _dragTriggered = false;
          }
        },
        onPointerMove: (event) {
          if (event.pointer == _dragPointer &&
              !_dragTriggered &&
              _dragOrigin != null &&
              (event.position - _dragOrigin!).distance >= 8.0) {
            _dragTriggered = true;
            widget.onDragStart!(event.position);
          }
        },
        onPointerUp: (event) {
          if (event.pointer == _dragPointer) {
            _suppressNextTap = _dragTriggered;
            _dragPointer = null;
            _dragOrigin = null;
            _dragTriggered = false;
          }
        },
        onPointerCancel: (event) {
          if (event.pointer == _dragPointer) {
            _dragPointer = null;
            _dragOrigin = null;
            _dragTriggered = false;
            _suppressNextTap = false;
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_suppressNextTap ||
                (widget.shouldSuppressTap?.call() ?? false)) {
              _suppressNextTap = false;
              return;
            }
            widget.onTap();
          },
          onDoubleTap: widget.onDoubleTap,
          child: AnimatedContainer(
            key: widget.cardKey,
            width: double.infinity,
            duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
            curve: AdwCurves.standard,
            padding: widget.mode == AdwItemViewMode.grid
                ? const EdgeInsets.fromLTRB(6.0, 8.0, 6.0, 8.0)
                : const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(radius),
            ),
            foregroundDecoration: border != null
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    border: border,
                  )
                : null,
            child: widget.mode == AdwItemViewMode.grid
                ? _buildGridContent(context, theme)
                : _buildListContent(context, theme),
          ),
        ),
      ),
    );

    if (widget.mode == AdwItemViewMode.grid) {
      return Align(
        alignment: Alignment.topCenter,
        child: tile,
      );
    }
    return tile;
  }

  Widget _buildGridContent(BuildContext context, AdwThemeData theme) {
    final iconSize = widget.zoomLevel.gridIconSize;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: iconSize,
          height: iconSize,
          child: Center(
            child: widget.iconBuilder(context, widget.item, iconSize),
          ),
        ),
        const SizedBox(height: 6.0),
        _AdwFilenameLabel(
          text: widget.title,
          maxLines: widget.gridMaxLines,
          textAlign: TextAlign.center,
          preserveExtension: widget.preserveFileExtension,
          style: theme.typography.body.copyWith(
            fontWeight: widget.selected ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
        if (widget.showGridSubtitle &&
            widget.subtitle != null &&
            widget.subtitle!.isNotEmpty) ...[
          const SizedBox(height: 2.0),
          Text(
            widget.subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.typography.caption.copyWith(
              color: theme.colors.secondaryForeground,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildListContent(BuildContext context, AdwThemeData theme) {
    final iconSize = widget.zoomLevel.listIconSize;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showColumns = constraints.maxWidth >= 220.0;
        return Row(
          children: [
            AnimatedContainer(
              duration: AdwCurves.resolve(context, AdwCurves.normalDuration),
              curve: AdwCurves.standard,
              width: iconSize,
              height: iconSize,
              alignment: Alignment.center,
              child: widget.iconBuilder(context, widget.item, iconSize),
            ),
            const SizedBox(width: 10.0),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AdwFilenameLabel(
                    text: widget.title,
                    maxLines: 1,
                    textAlign: TextAlign.start,
                    preserveExtension: widget.preserveFileExtension,
                    style: theme.typography.body.copyWith(
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  if ((!showColumns || widget.visibleColumns.isEmpty) &&
                      widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty)
                    Text(
                      widget.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.caption.copyWith(
                        color: theme.colors.secondaryForeground,
                      ),
                    ),
                ],
              ),
            ),
            if (showColumns)
              for (final column in widget.visibleColumns)
                SizedBox(
                  width: column.width,
                  child: Align(
                    alignment: column.alignment,
                    child: DefaultTextStyle(
                      style: theme.typography.body.copyWith(
                        color: theme.colors.secondaryForeground,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: column.cellBuilder(context, widget.item),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _AdwListColumnHeader<T> extends StatelessWidget {
  final String nameLabel;
  final List<AdwItemViewColumn<T>> columns;
  final List<AdwItemViewColumn<T>> allColumns;
  final EdgeInsets padding;
  final int? sortColumnIndex;
  final bool sortAscending;
  final void Function(int columnIndex, bool ascending)? onSortChanged;

  const _AdwListColumnHeader({
    required this.nameLabel,
    required this.columns,
    required this.allColumns,
    required this.padding,
    required this.sortColumnIndex,
    required this.sortAscending,
    required this.onSortChanged,
  });

  void _toggleSort(int colIndex) {
    if (onSortChanged == null) return;
    final bool nextAscending =
        sortColumnIndex == colIndex ? !sortAscending : true;
    onSortChanged!(colIndex, nextAscending);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return Container(
      height: 34.0,
      padding: padding,
      decoration: theme.colors.isHighContrast
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: theme.colors.dividerColor,
                  width: 1.0,
                ),
              ),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: _HeaderCell(
              label: nameLabel,
              alignment: Alignment.centerLeft,
              isSorted: sortColumnIndex == 0,
              ascending: sortAscending,
              onTap: onSortChanged != null ? () => _toggleSort(0) : null,
            ),
          ),
          for (final col in columns)
            SizedBox(
              width: col.width,
              child: _HeaderCell(
                label: col.label,
                alignment: col.alignment,
                isSorted: sortColumnIndex == allColumns.indexOf(col) + 1,
                ascending: sortAscending,
                onTap: (col.sortable && onSortChanged != null)
                    ? () => _toggleSort(allColumns.indexOf(col) + 1)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatefulWidget {
  final String label;
  final Alignment alignment;
  final bool isSorted;
  final bool ascending;
  final VoidCallback? onTap;

  const _HeaderCell({
    required this.label,
    required this.alignment,
    required this.isSorted,
    required this.ascending,
    this.onTap,
  });

  @override
  State<_HeaderCell> createState() => _HeaderCellState();
}

class _HeaderCellState extends State<_HeaderCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (widget.label.isEmpty && widget.onTap == null) {
      return const SizedBox.shrink();
    }
    final theme = AdwTheme.of(context);
    final color = theme.colors.secondaryForeground;

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          alignment: widget.alignment,
          padding: const EdgeInsets.symmetric(horizontal: 6.0),
          decoration: BoxDecoration(
            color: _hovered && widget.onTap != null
                ? theme.colors.viewHoverColor
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(AdwMetrics.buttonRadius / 2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.typography.captionHeading.copyWith(
                  color: color,
                ),
              ),
              if (widget.isSorted) ...[
                const SizedBox(width: 4.0),
                CustomPaint(
                  size: const Size(8, 8),
                  painter: _SortArrowPainter(
                    color: color,
                    ascending: widget.ascending,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SortArrowPainter extends CustomPainter {
  final Color color;
  final bool ascending;

  const _SortArrowPainter({required this.color, required this.ascending});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final path = Path();
    if (ascending) {
      path
        ..moveTo(1.5, size.height * 0.65)
        ..lineTo(size.width * 0.5, size.height * 0.25)
        ..lineTo(size.width - 1.5, size.height * 0.65);
    } else {
      path
        ..moveTo(1.5, size.height * 0.35)
        ..lineTo(size.width * 0.5, size.height * 0.75)
        ..lineTo(size.width - 1.5, size.height * 0.35);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SortArrowPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.ascending != ascending;
}

class _AdwFilenameLabel extends StatelessWidget {
  final String text;
  final TextStyle style;
  final int maxLines;
  final TextAlign textAlign;
  final bool preserveExtension;

  const _AdwFilenameLabel({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.textAlign,
    required this.preserveExtension,
  });

  static const List<String> _compoundExtensions = [
    '.tar.gz',
    '.tar.xz',
    '.tar.bz2',
    '.tar.zst',
    '.tar.lz',
    '.tar.lzma',
  ];

  static (String stem, String ext) _splitFileExtension(String filename) {
    final lower = filename.toLowerCase();
    for (final compound in _compoundExtensions) {
      if (lower.endsWith(compound) && filename.length > compound.length + 1) {
        final splitAt = filename.length - compound.length;
        return (filename.substring(0, splitAt), filename.substring(splitAt));
      }
    }
    final lastDot = filename.lastIndexOf('.');
    if (lastDot > 0 && filename.length - lastDot <= 12) {
      final ext = filename.substring(lastDot);
      if (!ext.contains(' ') && !ext.contains('\t')) {
        return (filename.substring(0, lastDot), ext);
      }
    }
    return (filename, '');
  }

  static bool _fits({
    required String candidate,
    required TextStyle style,
    required int maxLines,
    required double maxWidth,
    required TextDirection textDirection,
    required TextScaler textScaler,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: candidate, style: style),
      maxLines: maxLines,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);
    return !painter.didExceedMaxLines;
  }

  static String _insertCharWrapOpportunities(
    String input,
    TextStyle style,
    double maxWidth,
    TextDirection textDirection,
    TextScaler textScaler,
  ) {
    if (input.isEmpty || maxWidth <= 0) return input;
    final buffer = StringBuffer();
    final tokenBuffer = StringBuffer();

    void flushToken() {
      if (tokenBuffer.isEmpty) return;
      final token = tokenBuffer.toString();
      tokenBuffer.clear();
      if (_fits(
        candidate: token,
        style: style,
        maxLines: 1,
        maxWidth: maxWidth,
        textDirection: textDirection,
        textScaler: textScaler,
      )) {
        buffer.write(token);
      } else {
        final runes = token.runes.toList(growable: false);
        for (int i = 0; i < runes.length; i++) {
          if (i > 0) buffer.write('\u200B');
          buffer.writeCharCode(runes[i]);
        }
      }
    }

    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      if (ch == ' ' || ch == '\t' || ch == '\n') {
        flushToken();
        buffer.write(ch);
      } else {
        tokenBuffer.write(ch);
      }
    }
    flushToken();
    return buffer.toString();
  }

  String _formatForWidth({
    required double maxWidth,
    required TextDirection textDirection,
    required TextScaler textScaler,
  }) {
    if (text.isEmpty || maxWidth <= 0) return text;

    final wrappedFull = _insertCharWrapOpportunities(
      text,
      style,
      maxWidth,
      textDirection,
      textScaler,
    );
    if (_fits(
      candidate: wrappedFull,
      style: style,
      maxLines: maxLines,
      maxWidth: maxWidth,
      textDirection: textDirection,
      textScaler: textScaler,
    )) {
      return wrappedFull;
    }

    final (stem, ext) =
        preserveExtension ? _splitFileExtension(text) : (text, '');

    if (ext.isNotEmpty) {
      final stemRunes = stem.runes.toList(growable: false);
      final String tail = stemRunes.length > 8
          ? String.fromCharCodes(stemRunes.sublist(stemRunes.length - 3))
          : '';
      final int maxHead = stemRunes.length - tail.length;

      int low = 0;
      int high = maxHead;
      String? best;

      while (low <= high) {
        final mid = (low + high) >> 1;
        final head = String.fromCharCodes(stemRunes.sublist(0, mid));
        final rawCandidate = '$head…$tail$ext';
        final wrappedCandidate = _insertCharWrapOpportunities(
          rawCandidate,
          style,
          maxWidth,
          textDirection,
          textScaler,
        );
        if (_fits(
          candidate: wrappedCandidate,
          style: style,
          maxLines: maxLines,
          maxWidth: maxWidth,
          textDirection: textDirection,
          textScaler: textScaler,
        )) {
          best = wrappedCandidate;
          low = mid + 1;
        } else {
          high = mid - 1;
        }
      }

      if (best != null) return best;

      // Retry without stem tail if tight.
      low = 0;
      high = stemRunes.length;
      while (low <= high) {
        final mid = (low + high) >> 1;
        final head = String.fromCharCodes(stemRunes.sublist(0, mid));
        final rawCandidate = '$head…$ext';
        final wrappedCandidate = _insertCharWrapOpportunities(
          rawCandidate,
          style,
          maxWidth,
          textDirection,
          textScaler,
        );
        if (_fits(
          candidate: wrappedCandidate,
          style: style,
          maxLines: maxLines,
          maxWidth: maxWidth,
          textDirection: textDirection,
          textScaler: textScaler,
        )) {
          best = wrappedCandidate;
          low = mid + 1;
        } else {
          high = mid - 1;
        }
      }

      if (best != null) return best;
      return '…$ext';
    }

    // Extensionless file or folder: binary-search maximum fitting prefix + '…'.
    final runes = text.runes.toList(growable: false);
    int low = 0;
    int high = runes.length;
    String best = '…';
    while (low <= high) {
      final mid = (low + high) >> 1;
      final rawCandidate = '${String.fromCharCodes(runes.sublist(0, mid))}…';
      final wrappedCandidate = _insertCharWrapOpportunities(
        rawCandidate,
        style,
        maxWidth,
        textDirection,
        textScaler,
      );
      if (_fits(
        candidate: wrappedCandidate,
        style: style,
        maxLines: maxLines,
        maxWidth: maxWidth,
        textDirection: textDirection,
        textScaler: textScaler,
      )) {
        best = wrappedCandidate;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite || maxWidth <= 0) {
          return Text(
            text,
            maxLines: maxLines,
            textAlign: textAlign,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
        }

        final display = _formatForWidth(
          maxWidth: maxWidth,
          textDirection: textDirection,
          textScaler: textScaler,
        );

        return Text(
          display,
          maxLines: maxLines,
          textAlign: textAlign,
          softWrap: maxLines > 1,
          overflow: TextOverflow.clip,
          style: style,
        );
      },
    );
  }
}
