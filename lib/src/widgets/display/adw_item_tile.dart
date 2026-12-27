part of 'adw_item_view.dart';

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
            ? AdwColors.light1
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
            widget.onDragStart?.call(event.position);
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

class _AdwFilenameLabel extends StatefulWidget {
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

  @override
  State<_AdwFilenameLabel> createState() => _AdwFilenameLabelState();
}

class _AdwFilenameLabelState extends State<_AdwFilenameLabel> {
  static const List<String> _compoundExtensions = [
    '.tar.gz',
    '.tar.xz',
    '.tar.bz2',
    '.tar.zst',
    '.tar.lz',
    '.tar.lzma',
  ];

  String? _cachedText;
  TextStyle? _cachedStyle;
  int? _cachedMaxLines;
  bool? _cachedPreserveExtension;
  double? _cachedMaxWidth;
  TextDirection? _cachedTextDirection;
  TextScaler? _cachedTextScaler;
  String? _cachedDisplay;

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
    );
    try {
      painter.layout(maxWidth: maxWidth);
      return !painter.didExceedMaxLines;
    } finally {
      painter.dispose();
    }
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
        final clusters = token.characters.toList(growable: false);
        for (int i = 0; i < clusters.length; i++) {
          if (i > 0) buffer.write('\u200B');
          buffer.write(clusters[i]);
        }
      }
    }

    for (final cluster in input.characters) {
      if (cluster == ' ' || cluster == '\t' || cluster == '\n') {
        flushToken();
        buffer.write(cluster);
      } else {
        tokenBuffer.write(cluster);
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
    final text = widget.text;
    final style = widget.style;
    final maxLines = widget.maxLines;
    final preserveExtension = widget.preserveExtension;
    if (text.isEmpty || maxWidth <= 0) return text;

    if (_cachedDisplay != null &&
        _cachedText == text &&
        _cachedStyle == style &&
        _cachedMaxLines == maxLines &&
        _cachedPreserveExtension == preserveExtension &&
        _cachedMaxWidth == maxWidth &&
        _cachedTextDirection == textDirection &&
        _cachedTextScaler == textScaler) {
      return _cachedDisplay!;
    }

    String cacheAndReturn(String value) {
      _cachedText = text;
      _cachedStyle = style;
      _cachedMaxLines = maxLines;
      _cachedPreserveExtension = preserveExtension;
      _cachedMaxWidth = maxWidth;
      _cachedTextDirection = textDirection;
      _cachedTextScaler = textScaler;
      _cachedDisplay = value;
      return value;
    }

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
      return cacheAndReturn(wrappedFull);
    }

    final (stem, ext) =
        preserveExtension ? _splitFileExtension(text) : (text, '');

    if (ext.isNotEmpty) {
      final stemClusters = stem.characters.toList(growable: false);
      final String tail = stemClusters.length > 8
          ? stemClusters.sublist(stemClusters.length - 3).join()
          : '';
      final int maxHead =
          stemClusters.length - (stemClusters.length > 8 ? 3 : 0);

      int low = 0;
      int high = maxHead;
      String? best;

      while (low <= high) {
        final mid = (low + high) >> 1;
        final head = stemClusters.sublist(0, mid).join();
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

      if (best != null) return cacheAndReturn(best);

      // Retry without stem tail if tight.
      low = 0;
      high = stemClusters.length;
      while (low <= high) {
        final mid = (low + high) >> 1;
        final head = stemClusters.sublist(0, mid).join();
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

      if (best != null) return cacheAndReturn(best);
      return cacheAndReturn('…$ext');
    }

    // Extensionless file or folder: binary-search maximum fitting prefix + '…'.
    final clusters = text.characters.toList(growable: false);
    int low = 0;
    int high = clusters.length;
    String best = '…';
    while (low <= high) {
      final mid = (low + high) >> 1;
      final rawCandidate = '${clusters.sublist(0, mid).join()}…';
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
    return cacheAndReturn(best);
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
            widget.text,
            maxLines: widget.maxLines,
            textAlign: widget.textAlign,
            overflow: TextOverflow.ellipsis,
            style: widget.style,
          );
        }

        final display = _formatForWidth(
          maxWidth: maxWidth,
          textDirection: textDirection,
          textScaler: textScaler,
        );

        return Text(
          display,
          maxLines: widget.maxLines,
          textAlign: widget.textAlign,
          softWrap: widget.maxLines > 1,
          overflow: TextOverflow.clip,
          style: widget.style,
        );
      },
    );
  }
}
