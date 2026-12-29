part of 'adw_text_selection.dart';

class _AdwTextSelectionToolbar extends StatefulWidget {
  final TextSelectionToolbarAnchors anchors;
  final List<ContextMenuButtonItem> buttonItems;
  final String selectedText;
  final bool readOnly;
  final bool isEditable;
  final bool isTouchMode;
  final VoidCallback? onPasteRequested;
  final ValueChanged<String>? onReplaceSelectedText;

  const _AdwTextSelectionToolbar({
    required this.anchors,
    required this.buttonItems,
    this.selectedText = '',
    this.readOnly = false,
    this.isEditable = false,
    this.isTouchMode = false,
    this.onPasteRequested,
    this.onReplaceSelectedText,
  });

  @override
  State<_AdwTextSelectionToolbar> createState() =>
      _AdwTextSelectionToolbarState();
}

class _AdwTextSelectionToolbarState extends State<_AdwTextSelectionToolbar> {
  Map<String, String> _labels = const <String, String>{};
  List<ContextMenuButtonItem> _nativeExtraItems = const [];
  Map<String, Uint8List> _nativeActionIcons = const <String, Uint8List>{};
  bool _openingNativePopover = false;
  bool _metadataLoaded = false;

  bool get _useFreeNativePopup =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.linux &&
      AdwSubWindowManager.isNativeLinuxWindowingSupported &&
      AdwSubWindowManager.instance.isRootWindowRegistered;

  @override
  void initState() {
    super.initState();
    if (_useFreeNativePopup) {
      _scheduleNativePopover();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_useFreeNativePopup) {
      if (!_metadataLoaded) {
        _metadataLoaded = true;
        _labels = AdwTextSelectionControls._cachedLocalizedLabels(context);
        _loadNativeMetadata();
      } else {
        _loadNativeMetadata();
      }
    }
  }

  void _scheduleNativePopover() {
    if (_openingNativePopover) return;
    _openingNativePopover = true;
    // Snapshot state so the free native PopupWindow remains completely
    // independent even if GTK focus-out unmounts EditableText's overlay entry.
    final anchor = widget.anchors.primaryAnchor;
    final secondary = widget.anchors.secondaryAnchor;
    final isTouchMode = widget.isTouchMode;
    final isEditable = widget.isEditable;
    final readOnly = widget.readOnly;
    final onPasteRequested = widget.onPasteRequested;
    final itemsSnapshot = List<ContextMenuButtonItem>.of(widget.buttonItems);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingNativePopover = false;
      if (!mounted) return;
      final Rect anchorRect = isTouchMode && secondary != null
          ? Rect.fromLTRB(
              math.min(anchor.dx, secondary.dx) - 2.0,
              math.min(anchor.dy, secondary.dy),
              math.max(anchor.dx, secondary.dx) + 2.0,
              math.max(anchor.dy, secondary.dy),
            )
          : Rect.fromCenter(
              center: anchor,
              width: 2.0,
              height: 2.0,
            );
      final initialLabels =
          AdwTextSelectionControls._cachedLocalizedLabels(context);
      final popupState = ValueNotifier<
          ({
            Map<String, String> labels,
            List<ContextMenuButtonItem> items,
          })>(
        (labels: initialLabels, items: itemsSnapshot),
      );
      bool popupClosed = false;

      final handle = showAdwPopover(
        context: context,
        anchorRect: anchorRect,
        owner: Object(),
        parentAnchor:
            isTouchMode ? AdwPopoverAnchor.bottom : AdwPopoverAnchor.bottomLeft,
        childAnchor:
            isTouchMode ? AdwPopoverAnchor.top : AdwPopoverAnchor.topLeft,
        offset: isTouchMode ? const Offset(0, 6) : const Offset(0, 4),
        constraints: isTouchMode
            ? const BoxConstraints(
                minWidth: 120.0,
                maxWidth: 420.0,
                maxHeight: 96.0,
              )
            : const BoxConstraints(
                minWidth: 168.0,
                maxWidth: 248.0,
                maxHeight: 360.0,
              ),
        onDismiss: () {
          if (!popupClosed) {
            popupClosed = true;
            popupState.dispose();
          }
          ContextMenuController.removeAny();
        },
        builder: (popoverContext, handle) {
          return ValueListenableBuilder<
              ({
                Map<String, String> labels,
                List<ContextMenuButtonItem> items,
              })>(
            valueListenable: popupState,
            builder: (context, data, _) {
              if (isTouchMode) {
                return _buildTouchSelectionPopoverSurface(
                  context,
                  items: data.items,
                  labels: data.labels,
                  arrowSide: AdwPopoverArrowSide.top,
                  onDismissPopup: handle.dismiss,
                );
              }
              return _buildDesktopPopoverMenu(
                context,
                items: data.items,
                labels: data.labels,
                isEditable: isEditable,
                readOnly: readOnly,
                onDismissPopup: handle.dismiss,
              );
            },
          );
        },
      );

      if (!handle.isOpen) {
        if (!popupClosed) {
          popupClosed = true;
          popupState.dispose();
        }
        return;
      }

      AdwTextSelectionControls._ensureLocalizedLabels(context).then((labels) {
        if (!popupClosed && labels.isNotEmpty) {
          popupState.value = (labels: labels, items: popupState.value.items);
        }
      });

      if (onPasteRequested != null &&
          !readOnly &&
          !itemsSnapshot.any((b) => b.type == ContextMenuButtonType.paste)) {
        Clipboard.hasStrings().then((hasClipboard) {
          if (popupClosed || !hasClipboard) return;
          final current = popupState.value;
          if (current.items.any((b) => b.type == ContextMenuButtonType.paste)) {
            return;
          }
          popupState.value = (
            labels: current.labels,
            items: <ContextMenuButtonItem>[
              ...current.items,
              ContextMenuButtonItem(
                type: ContextMenuButtonType.paste,
                label: current.labels['paste'] ?? 'Paste',
                onPressed: onPasteRequested,
              ),
            ],
          );
        }).catchError((_) {});
      }
    });
  }

  Future<void> _loadNativeMetadata() async {
    final labels = await AdwTextSelectionControls._ensureLocalizedLabels(
      context,
    );
    final extra = <ContextMenuButtonItem>[];
    final extraIcons = <String, Uint8List>{};
    if (widget.onPasteRequested != null &&
        !widget.readOnly &&
        !widget.buttonItems.any((b) => b.type == ContextMenuButtonType.paste)) {
      try {
        final hasClipboard = await Clipboard.hasStrings();
        if (hasClipboard) {
          extra.add(
            ContextMenuButtonItem(
              type: ContextMenuButtonType.paste,
              label: labels['paste'] ?? 'Paste',
              onPressed: widget.onPasteRequested,
            ),
          );
        }
      } catch (_) {}
    }
    final hasCustomItems =
        widget.buttonItems.any((b) => b.type == ContextMenuButtonType.custom);
    final delegate = AdwTextSelectionControls.platformDelegate;
    if (delegate != null &&
        delegate.supportsTextActions &&
        (widget.selectedText.isNotEmpty || hasCustomItems)) {
      try {
        final actions = await delegate.getTextActions();
        final existingLabels = widget.buttonItems
            .map((b) => (b.label ?? '').toLowerCase())
            .toSet();
        for (final action in actions) {
          if (action.label.isEmpty ||
              action.packageName.isEmpty ||
              action.className.isEmpty) {
            continue;
          }
          final lowerLabel = action.label.toLowerCase();
          final rawIcon = action.iconBytes;
          if (rawIcon != null && rawIcon.isNotEmpty) {
            extraIcons[lowerLabel] = rawIcon;
          }
          if (widget.selectedText.isEmpty ||
              existingLabels.contains(lowerLabel)) {
            continue;
          }
          existingLabels.add(lowerLabel);
          extra.add(
            ContextMenuButtonItem(
              type: ContextMenuButtonType.custom,
              label: action.label,
              onPressed: () async {
                ContextMenuController.removeAny();
                try {
                  final replaced = await delegate.performTextAction(
                    action,
                    text: widget.selectedText,
                    readOnly: widget.readOnly,
                  );
                  if (replaced != null && replaced.isNotEmpty) {
                    widget.onReplaceSelectedText?.call(replaced);
                  }
                } catch (_) {}
              },
            ),
          );
        }
      } catch (_) {
        // Ignore if delegate does not support getTextActions.
      }
    }
    if (!mounted) return;
    if (labels != _labels || extra.isNotEmpty || extraIcons.isNotEmpty) {
      setState(() {
        _labels = labels;
        _nativeExtraItems = extra;
        _nativeActionIcons = extraIcons;
      });
    }
  }

  static String _labelFor(
    ContextMenuButtonItem item,
    Map<String, String> labels,
  ) {
    if (item.type == ContextMenuButtonType.custom &&
        item.label == 'Insert Emoji') {
      return labels['insertEmoji'] ?? 'Insert Emoji';
    }
    return switch (item.type) {
      ContextMenuButtonType.cut => labels['cut'] ?? item.label ?? 'Cut',
      ContextMenuButtonType.copy => labels['copy'] ?? item.label ?? 'Copy',
      ContextMenuButtonType.paste => labels['paste'] ?? item.label ?? 'Paste',
      ContextMenuButtonType.selectAll =>
        labels['selectAll'] ?? item.label ?? 'Select All',
      ContextMenuButtonType.delete => item.label ?? 'Delete',
      ContextMenuButtonType.lookUp => item.label ?? 'Look Up',
      ContextMenuButtonType.searchWeb => item.label ?? 'Search',
      ContextMenuButtonType.share => labels['share'] ?? item.label ?? 'Share',
      ContextMenuButtonType.liveTextInput => item.label ?? 'Scan Text',
      ContextMenuButtonType.custom => item.label ?? '',
    };
  }

  static ContextMenuButtonItem? _findItem(
    List<ContextMenuButtonItem> items,
    ContextMenuButtonType type,
  ) {
    for (final item in items) {
      if (item.type == type) return item;
    }
    return null;
  }

  static VoidCallback? _wrapAction(
    VoidCallback? onPressed,
    VoidCallback? onDismissPopup,
  ) {
    if (onPressed == null) return null;
    return () {
      onDismissPopup?.call();
      onPressed();
    };
  }

  /// Authentic GTK4 / Libadwaita vertical `GtkPopoverMenu` layout for mouse
  /// right-click (`Cut / Copy / Paste` — divider — `Select All` — divider —
  /// `Insert Emoji` & extra actions).
  static Widget _buildDesktopPopoverMenu(
    BuildContext context, {
    required List<ContextMenuButtonItem> items,
    required Map<String, String> labels,
    required bool isEditable,
    required bool readOnly,
    VoidCallback? onDismissPopup,
  }) {
    final cutItem = _findItem(items, ContextMenuButtonType.cut);
    final copyItem = _findItem(items, ContextMenuButtonType.copy);
    final pasteItem = _findItem(items, ContextMenuButtonType.paste);
    final selectAllItem = _findItem(items, ContextMenuButtonType.selectAll);
    final extraItems = items
        .where(
          (i) =>
              i.type != ContextMenuButtonType.cut &&
              i.type != ContextMenuButtonType.copy &&
              i.type != ContextMenuButtonType.paste &&
              i.type != ContextMenuButtonType.selectAll,
        )
        .toList();

    final rows = <Widget>[];
    if (isEditable && !readOnly) {
      rows.add(
        AdwPopoverMenuItem(
          label: labels['cut'] ?? 'Cut',
          onTap: _wrapAction(cutItem?.onPressed, onDismissPopup),
        ),
      );
      rows.add(
        AdwPopoverMenuItem(
          label: labels['copy'] ?? 'Copy',
          onTap: _wrapAction(copyItem?.onPressed, onDismissPopup),
        ),
      );
      rows.add(
        AdwPopoverMenuItem(
          label: labels['paste'] ?? 'Paste',
          onTap: _wrapAction(pasteItem?.onPressed, onDismissPopup),
        ),
      );
      rows.add(const AdwPopoverDivider());
      rows.add(
        AdwPopoverMenuItem(
          label: labels['selectAll'] ?? 'Select All',
          onTap: _wrapAction(selectAllItem?.onPressed, onDismissPopup),
        ),
      );
    } else {
      if (copyItem != null) {
        rows.add(
          AdwPopoverMenuItem(
            label: _labelFor(copyItem, labels),
            onTap: _wrapAction(copyItem.onPressed, onDismissPopup),
          ),
        );
      }
      if (selectAllItem != null) {
        if (rows.isNotEmpty) rows.add(const AdwPopoverDivider());
        rows.add(
          AdwPopoverMenuItem(
            label: _labelFor(selectAllItem, labels),
            onTap: _wrapAction(selectAllItem.onPressed, onDismissPopup),
          ),
        );
      }
    }

    if (extraItems.isNotEmpty) {
      if (rows.isNotEmpty) rows.add(const AdwPopoverDivider());
      for (final item in extraItems) {
        rows.add(
          AdwPopoverMenuItem(
            label: _labelFor(item, labels),
            onTap: _wrapAction(item.onPressed, onDismissPopup),
          ),
        );
      }
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return TextFieldTapRegion(
      child: AdwPopoverSurface(
        arrowSide: AdwPopoverArrowSide.none,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: 168.0,
            maxWidth: 248.0,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
      ),
    );
  }

  static _AdwTouchIconKind _iconKindFor(ContextMenuButtonItem item) {
    if (item.type == ContextMenuButtonType.custom &&
        item.label == 'Insert Emoji') {
      return _AdwTouchIconKind.insertEmoji;
    }
    switch (item.type) {
      case ContextMenuButtonType.cut:
        return _AdwTouchIconKind.cut;
      case ContextMenuButtonType.copy:
        return _AdwTouchIconKind.copy;
      case ContextMenuButtonType.paste:
        return _AdwTouchIconKind.paste;
      case ContextMenuButtonType.selectAll:
        return _AdwTouchIconKind.selectAll;
      case ContextMenuButtonType.share:
        return _AdwTouchIconKind.share;
      case ContextMenuButtonType.searchWeb:
      case ContextMenuButtonType.lookUp:
        return _AdwTouchIconKind.search;
      case ContextMenuButtonType.delete:
      case ContextMenuButtonType.liveTextInput:
      case ContextMenuButtonType.custom:
        final lower = (item.label ?? '').toLowerCase();
        if (lower.contains('traduc') || lower.contains('translat')) {
          return _AdwTouchIconKind.translate;
        }
        if (lower.contains('leer') ||
            lower.contains('voz') ||
            lower.contains('read') ||
            lower.contains('speak')) {
          return _AdwTouchIconKind.readAloud;
        }
        if (lower.contains('buscar') || lower.contains('search')) {
          return _AdwTouchIconKind.search;
        }
        return _AdwTouchIconKind.externalAction;
    }
  }

  /// Authentic Libadwaita `popover.touch-selection` OSD surface:
  /// dark OSD popover with pointing arrow and a `.linked` bar of symbolic icon
  /// buttons (`Cut`, `Copy`, `Paste`, `Select All`, `Insert Emoji`, `Share`,
  /// and Android `ACTION_PROCESS_TEXT` actions with their native icons),
  /// capped at 5 visible items (`194px`) with smooth horizontal scrolling.
  static Widget _buildTouchSelectionPopoverSurface(
    BuildContext context, {
    required List<ContextMenuButtonItem> items,
    required Map<String, String> labels,
    Map<String, Uint8List> nativeIcons = const <String, Uint8List>{},
    required AdwPopoverArrowSide arrowSide,
    double? arrowOffset,
    VoidCallback? onDismissPopup,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();

    // 5 buttons * 38px + 4 dividers * 1px = 194px visible before scrolling.
    const double maxVisibleBarWidth = 5 * 38.0 + 4 * 1.0;
    final colors = AdwTheme.maybeOf(context)?.colors;
    final surfaceColor = colors?.touchSelectionSurfaceColor ??
        AdwColors.touchSelectionSurfaceColor;
    final scrollbarColor = colors?.touchSelectionScrollbarColor ??
        AdwColors.touchSelectionScrollbarColor;
    final dividerColor = colors?.touchSelectionDividerColor ??
        AdwColors.touchSelectionDividerColor;

    final iconItems = <(ContextMenuButtonItem, _AdwTouchIconKind)>[
      for (final item in items) (item, _iconKindFor(item)),
    ];

    return TextFieldTapRegion(
      child: AdwPopoverSurface(
        isOsd: true,
        arrowSide: arrowSide,
        arrowOffset: arrowOffset,
        padding: const EdgeInsets.all(10.0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxVisibleBarWidth),
          child: SizedBox(
            height: 34.0,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(6.0),
                ),
                child: PrimaryScrollController.none(
                  child: RawScrollbar(
                    interactive: false,
                    padding: EdgeInsets.zero,
                    scrollbarOrientation: ScrollbarOrientation.bottom,
                    thickness: 2.0,
                    radius: const Radius.circular(1.0),
                    thumbColor: scrollbarColor,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (int i = 0; i < iconItems.length; i++) ...[
                              if (i > 0)
                                Container(
                                  width: 1,
                                  height: 34,
                                  color: dividerColor,
                                ),
                              _AdwTouchIconButton(
                                kind: iconItems[i].$2,
                                nativeIconBytes: iconItems[i].$1.type ==
                                            ContextMenuButtonType.custom &&
                                        iconItems[i].$2 !=
                                            _AdwTouchIconKind.readAloud
                                    ? nativeIcons[(iconItems[i].$1.label ?? '')
                                        .toLowerCase()]
                                    : null,
                                semanticLabel:
                                    _labelFor(iconItems[i].$1, labels),
                                onPressed: _wrapAction(
                                  iconItems[i].$1.onPressed,
                                  onDismissPopup,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Positioned `popover.touch-selection` for in-window overlays (Android, iOS,
  /// and headless tests). Always prefers BELOW the selection with an upward
  /// arrow (matching Libadwaita), flipping above only near the bottom edge.
  Widget _buildTouchOverlayToolbar(BuildContext context) {
    final allItems = <ContextMenuButtonItem>[
      ...widget.buttonItems,
      ..._nativeExtraItems,
    ];
    if (allItems.isEmpty) return const SizedBox.shrink();
    final screenSize = MediaQuery.sizeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final visibleBottom = screenSize.height - bottomInset;
    final maxWidth = math.max(180.0, screenSize.width - 16.0);
    final rawAnchorBelow =
        widget.anchors.secondaryAnchor ?? widget.anchors.primaryAnchor;
    // Clear the selection handles below the text baseline without leaving
    // extra empty space below the input.
    const double handleClearance = 14.0;
    const double layoutMargin = 8.0;
    const double layoutGap = 2.0;
    // Exact touch toolbar height: 34px bar + 20px padding + 9px arrow = 63px.
    const double estimatedToolbarHeight = 63.0;
    final anchorBelow = Offset(
      rawAnchorBelow.dx,
      rawAnchorBelow.dy + handleClearance,
    );
    final placeAbove = anchorBelow.dy + layoutGap + estimatedToolbarHeight >
        visibleBottom - layoutMargin;
    final arrowSide =
        placeAbove ? AdwPopoverArrowSide.bottom : AdwPopoverArrowSide.top;

    // Estimate exact toolbar width so the arrow points at the selection anchor
    // even when the popover is clamped near the left/right screen edge.
    const int maxVisibleCount = 5;
    final visibleCount = math.min(allItems.length, maxVisibleCount);
    final estimatedBarWidth =
        visibleCount * 38.0 + math.max(0, visibleCount - 1) * 1.0;
    final estimatedPopoverWidth = math.min(maxWidth, estimatedBarWidth + 20.0);
    final double popoverLeft =
        (widget.anchors.primaryAnchor.dx - estimatedPopoverWidth / 2.0).clamp(
      layoutMargin,
      math.max(layoutMargin,
          screenSize.width - estimatedPopoverWidth - layoutMargin),
    );
    final double arrowOffset =
        (widget.anchors.primaryAnchor.dx - popoverLeft).clamp(
      20.0,
      math.max(20.0, estimatedPopoverWidth - 20.0),
    );

    return CustomSingleChildLayout(
      delegate: _AdwToolbarLayoutDelegate(
        anchorAbove: widget.anchors.primaryAnchor,
        anchorBelow: anchorBelow,
        preferBelow: !placeAbove,
        bottomInset: bottomInset,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: _buildTouchSelectionPopoverSurface(
          context,
          items: allItems,
          labels: _labels,
          nativeIcons: _nativeActionIcons,
          arrowSide: arrowSide,
          arrowOffset: arrowOffset,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_useFreeNativePopup) {
      // Rendered inside a free native GTK PopupWindow via showAdwPopover.
      return const SizedBox.shrink();
    }
    if (!widget.isTouchMode) {
      final allItems = <ContextMenuButtonItem>[
        ...widget.buttonItems,
        ..._nativeExtraItems,
      ];
      return CustomSingleChildLayout(
        delegate: _AdwToolbarLayoutDelegate(
          anchorAbove: widget.anchors.primaryAnchor,
          anchorBelow:
              widget.anchors.secondaryAnchor ?? widget.anchors.primaryAnchor,
        ),
        child: _buildDesktopPopoverMenu(
          context,
          items: allItems,
          labels: _labels,
          isEditable: widget.isEditable,
          readOnly: widget.readOnly,
        ),
      );
    }
    return _buildTouchOverlayToolbar(context);
  }
}

/// Symbolic icon kinds rendered inside Libadwaita's `popover.touch-selection`.
enum _AdwTouchIconKind {
  cut,
  copy,
  paste,
  selectAll,
  insertEmoji,
  share,
  translate,
  readAloud,
  search,
  externalAction,
}

class _AdwTouchIconButton extends StatefulWidget {
  final _AdwTouchIconKind kind;
  final Uint8List? nativeIconBytes;
  final String semanticLabel;
  final VoidCallback? onPressed;

  const _AdwTouchIconButton({
    required this.kind,
    this.nativeIconBytes,
    required this.semanticLabel,
    this.onPressed,
  });

  @override
  State<_AdwTouchIconButton> createState() => _AdwTouchIconButtonState();
}

class _AdwTouchIconButtonState extends State<_AdwTouchIconButton> {
  static const List<double> _kMonochromeMatrix = <double>[
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0,
    0,
    0,
    0.9,
    0,
  ];

  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = AdwTheme.maybeOf(context)?.colors;
    final Color bg;
    if (_pressed) {
      bg = colors?.touchSelectionActiveColor ??
          AdwColors.touchSelectionActiveColor;
    } else if (_hovered) {
      bg = colors?.touchSelectionHoverColor ??
          AdwColors.touchSelectionHoverColor;
    } else {
      bg = const Color(0x00000000);
    }
    final iconColor = colors?.touchSelectionForegroundColor ??
        AdwColors.touchSelectionForegroundColor;

    return Semantics(
      label: widget.semanticLabel,
      button: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) =>
            AdwTextSelectionControls._markToolbarPointerDown(),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            if (mounted) setState(() => _hovered = true);
          },
          onExit: (_) {
            if (mounted) setState(() => _hovered = false);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) {
              if (mounted) setState(() => _pressed = true);
            },
            onTapUp: (_) {
              if (mounted) setState(() => _pressed = false);
            },
            onTapCancel: () {
              if (mounted) setState(() => _pressed = false);
            },
            onTap: widget.onPressed,
            child: Container(
              width: 38,
              height: 34,
              color: bg,
              alignment: Alignment.center,
              child: widget.nativeIconBytes != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(3.5),
                      child: ColorFiltered(
                        colorFilter:
                            const ColorFilter.matrix(_kMonochromeMatrix),
                        child: Image.memory(
                          widget.nativeIconBytes!,
                          width: 16,
                          height: 16,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    )
                  : CustomPaint(
                      size: const Size(16, 16),
                      painter: _AdwTouchSymbolicIconPainter(
                        kind: widget.kind,
                        color: iconColor,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pure-Dart Adwaita 16x16 symbolic icons for `popover.touch-selection`
/// (matching GTK4's `edit-cut-symbolic`, `edit-copy-symbolic`,
/// `edit-paste-symbolic`, `edit-select-all-symbolic`, `face-smile-symbolic`,
/// and `emblem-shared-symbolic`).
class _AdwTouchSymbolicIconPainter extends CustomPainter {
  final _AdwTouchIconKind kind;
  final Color color;

  const _AdwTouchSymbolicIconPainter({
    required this.kind,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (kind) {
      case _AdwTouchIconKind.cut:
        canvas.drawCircle(const Offset(4.5, 12.0), 2.3, stroke);
        canvas.drawCircle(const Offset(11.5, 12.0), 2.3, stroke);
        canvas.drawLine(
            const Offset(6.2, 10.2), const Offset(11.8, 2.5), stroke);
        canvas.drawLine(
            const Offset(9.8, 10.2), const Offset(4.2, 2.5), stroke);
      case _AdwTouchIconKind.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2.0, 2.0, 8.0, 9.5),
            const Radius.circular(1.5),
          ),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(6.0, 5.0, 8.0, 9.5),
            const Radius.circular(1.5),
          ),
          stroke,
        );
      case _AdwTouchIconKind.paste:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.0, 3.2, 10.0, 11.3),
            const Radius.circular(1.8),
          ),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5.5, 1.5, 5.0, 2.8),
            const Radius.circular(1.0),
          ),
          fill,
        );
      case _AdwTouchIconKind.selectAll:
        // Dashed outer border + 2x2 inner grid (exact Adwaita icon).
        for (final x in [1.5, 5.2, 8.8, 12.5]) {
          canvas.drawRect(Rect.fromLTWH(x, 1.5, 2.0, 1.5), fill);
          canvas.drawRect(Rect.fromLTWH(x, 13.0, 2.0, 1.5), fill);
        }
        for (final y in [5.2, 8.8]) {
          canvas.drawRect(Rect.fromLTWH(1.5, y, 1.5, 2.0), fill);
          canvas.drawRect(Rect.fromLTWH(13.0, y, 1.5, 2.0), fill);
        }
        canvas.drawRect(const Rect.fromLTWH(4.8, 4.8, 2.7, 2.7), fill);
        canvas.drawRect(const Rect.fromLTWH(8.5, 4.8, 2.7, 2.7), fill);
        canvas.drawRect(const Rect.fromLTWH(4.8, 8.5, 2.7, 2.7), fill);
        canvas.drawRect(const Rect.fromLTWH(8.5, 8.5, 2.7, 2.7), fill);
      case _AdwTouchIconKind.insertEmoji:
        canvas.drawCircle(const Offset(8.0, 8.0), 6.5, stroke);
        canvas.drawCircle(const Offset(5.7, 6.6), 1.0, fill);
        canvas.drawCircle(const Offset(10.3, 6.6), 1.0, fill);
        final smile = Path()
          ..moveTo(5.2, 9.8)
          ..quadraticBezierTo(8.0, 12.2, 10.8, 9.8);
        canvas.drawPath(smile, stroke);
      case _AdwTouchIconKind.share:
        canvas.drawCircle(const Offset(3.5, 8.0), 2.0, fill);
        canvas.drawCircle(const Offset(12.2, 3.5), 2.0, fill);
        canvas.drawCircle(const Offset(12.2, 12.5), 2.0, fill);
        canvas.drawLine(
            const Offset(5.0, 7.2), const Offset(10.6, 4.3), stroke);
        canvas.drawLine(
            const Offset(5.0, 8.8), const Offset(10.6, 11.7), stroke);
      case _AdwTouchIconKind.translate:
        // Stylized 'A' + globe/script strokes for Translate.
        canvas.drawLine(const Offset(2.0, 4.0), const Offset(8.5, 4.0), stroke);
        canvas.drawLine(const Offset(5.2, 2.2), const Offset(5.2, 4.0), stroke);
        canvas.drawLine(
            const Offset(7.2, 4.0), const Offset(3.2, 10.5), stroke);
        canvas.drawLine(
            const Offset(3.5, 6.2), const Offset(7.5, 10.2), stroke);
        canvas.drawLine(
            const Offset(8.8, 13.5), const Offset(11.3, 7.0), stroke);
        canvas.drawLine(
            const Offset(13.8, 13.5), const Offset(11.3, 7.0), stroke);
        canvas.drawLine(
            const Offset(9.7, 11.5), const Offset(12.9, 11.5), stroke);
      case _AdwTouchIconKind.readAloud:
        // Speaker cone + sound wave arcs.
        final speaker = Path()
          ..moveTo(2.0, 6.2)
          ..lineTo(4.8, 6.2)
          ..lineTo(8.2, 3.2)
          ..lineTo(8.2, 12.8)
          ..lineTo(4.8, 9.8)
          ..lineTo(2.0, 9.8)
          ..close();
        canvas.drawPath(speaker, fill);
        canvas.drawArc(
          const Rect.fromLTWH(8.5, 5.2, 3.2, 5.6),
          -math.pi / 3,
          2 * math.pi / 3,
          false,
          stroke,
        );
        canvas.drawArc(
          const Rect.fromLTWH(9.5, 3.0, 5.0, 10.0),
          -math.pi / 3,
          2 * math.pi / 3,
          false,
          stroke,
        );
      case _AdwTouchIconKind.search:
        canvas.drawCircle(const Offset(7.0, 7.0), 4.5, stroke);
        canvas.drawLine(
            const Offset(10.4, 10.4), const Offset(14.0, 14.0), stroke);
      case _AdwTouchIconKind.externalAction:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2.2, 4.2, 9.6, 9.6),
            const Radius.circular(1.8),
          ),
          stroke,
        );
        canvas.drawLine(
            const Offset(7.8, 8.2), const Offset(13.5, 2.5), stroke);
        canvas.drawLine(
            const Offset(9.8, 2.5), const Offset(13.5, 2.5), stroke);
        canvas.drawLine(
            const Offset(13.5, 2.5), const Offset(13.5, 6.2), stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _AdwTouchSymbolicIconPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}

class _AdwToolbarLayoutDelegate extends SingleChildLayoutDelegate {
  final Offset anchorAbove;
  final Offset anchorBelow;
  final bool preferBelow;
  final double bottomInset;

  const _AdwToolbarLayoutDelegate({
    required this.anchorAbove,
    required this.anchorBelow,
    this.preferBelow = false,
    this.bottomInset = 0.0,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return constraints.loosen();
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const double margin = 8.0;
    const double gap = 2.0;
    final double visibleHeight = math.max(0.0, size.height - bottomInset);
    final double dx = (anchorAbove.dx - childSize.width / 2).clamp(
      margin,
      math.max(margin, size.width - childSize.width - margin),
    );
    double dy;
    if (preferBelow) {
      dy = anchorBelow.dy + gap;
      if (dy + childSize.height > visibleHeight - margin) {
        dy = (anchorAbove.dy - childSize.height - gap).clamp(
          margin,
          math.max(margin, visibleHeight - childSize.height - margin),
        );
      }
    } else {
      dy = anchorAbove.dy - childSize.height - gap;
      if (dy < margin) {
        dy = (anchorBelow.dy + gap).clamp(
          margin,
          math.max(margin, visibleHeight - childSize.height - margin),
        );
      }
    }
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _AdwToolbarLayoutDelegate oldDelegate) {
    return anchorAbove != oldDelegate.anchorAbove ||
        anchorBelow != oldDelegate.anchorBelow ||
        preferBelow != oldDelegate.preferBelow ||
        bottomInset != oldDelegate.bottomInset;
  }
}
