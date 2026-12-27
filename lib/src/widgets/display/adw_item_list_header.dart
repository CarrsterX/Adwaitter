part of 'adw_item_view.dart';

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
              alignment: AlignmentDirectional.centerStart,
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
  final AlignmentGeometry alignment;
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
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.captionHeading.copyWith(
                    color: color,
                  ),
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
