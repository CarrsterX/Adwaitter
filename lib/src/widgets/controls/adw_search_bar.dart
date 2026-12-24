import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_text_selection.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../navigation/adw_sidebar.dart';
import '../navigation/adw_sidebar_item.dart';

/// A single search result item rendered by [AdwSearchBar] when
/// [AdwSearchBar.showResults] is enabled.
@immutable
class AdwSearchResult {
  final String title;
  final String? subtitle;
  final bool isSelected;
  final VoidCallback? onTap;

  const AdwSearchResult({
    required this.title,
    this.subtitle,
    this.isSelected = false,
    this.onTap,
  });
}

/// Reusable Libadwaita / GTK4 revealable search bar (`GtkSearchBar`).
///
/// Slides down smoothly via an internal revealer when [revealed] is `true`,
/// includes a magnifying glass prefix, placeholder text, clear button, and
/// Escape-to-close handling.
///
/// ```dart
/// AdwSearchBar(
///   revealed: isSearching,
///   onChanged: (query) {},
///   onClose: () {},
/// )
/// ```
///
/// See also:
///
/// * [AdwEntry], for standalone non-collapsible text fields.
/// * [AdwToolbarView], where search bars are typically placed in `topBars`.
///
/// {@category Controls}
class AdwSearchBar extends StatefulWidget {
  /// Whether the search bar is currently expanded and visible.
  final bool revealed;

  /// Optional controller for reading or clearing the search query.
  final TextEditingController? controller;

  /// Optional focus node receiving focus automatically when [revealed] turns `true`.
  final FocusNode? focusNode;

  /// Hint text shown when the search field is empty. Defaults to
  /// `AdwLocalizations.of(context).searchPlaceholder`.
  final String? placeholder;

  /// Maximum width of the centered search entry. Defaults to `400.0`.
  final double maxWidth;

  /// Outer padding around the search entry inside the revealer.
  final EdgeInsetsGeometry padding;

  /// Called whenever the search query changes.
  final ValueChanged<String>? onChanged;

  /// Called when the user presses Escape to dismiss the search bar.
  final VoidCallback? onClose;

  /// Optional trailing widget rendered inside the search entry row (e.g., match count).
  final Widget? trailing;

  /// Optional body widget displayed below the search bar.
  ///
  /// When non-null and [showResults] is `true`, [AdwSearchBar] replaces this
  /// body with search results while [revealed] is `true` and the query is
  /// non-empty.
  final Widget? child;

  /// Whether to replace [child] with search results when [revealed] is `true`
  /// and the search query is non-empty. Defaults to `false`.
  final bool showResults;

  /// Results rendered when [showResults] is `true` and [resultsBuilder] is null.
  final List<AdwSearchResult>? results;

  /// Optional custom builder for the results view when [showResults] is `true`.
  final WidgetBuilder? resultsBuilder;

  /// Section title shown above [results]. Defaults to `'Search Results'`.
  final String resultsTitle;

  /// Message shown when [results] is empty and a query is entered.
  /// Defaults to `'No results found'`.
  final String emptyResultsText;

  /// Message shown when [showResults] is `true` and the query is empty.
  /// Defaults to `'Type to search'`.
  final String emptyQueryText;

  /// Creates a collapsible Libadwaita search bar.
  const AdwSearchBar({
    super.key,
    required this.revealed,
    this.controller,
    this.focusNode,
    this.placeholder,
    this.maxWidth = 400.0,
    this.padding = const EdgeInsets.fromLTRB(12, 4, 12, 8),
    this.onChanged,
    this.onClose,
    this.trailing,
    this.child,
    this.showResults = false,
    this.results,
    this.resultsBuilder,
    this.resultsTitle = 'Search Results',
    this.emptyResultsText = 'No results found',
    this.emptyQueryText = 'Type to search',
  });

  @override
  State<AdwSearchBar> createState() => _AdwSearchBarState();
}

class _AdwSearchBarState extends State<AdwSearchBar> {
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
  void didUpdateWidget(covariant AdwSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.revealed && widget.revealed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.revealed) {
          _focusNode.requestFocus();
        }
      });
    } else if (oldWidget.revealed && !widget.revealed) {
      _focusNode.unfocus();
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

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final hasText = _controller.text.isNotEmpty;
    final query = _controller.text.trim();
    final isShowingResults =
        widget.child != null && widget.showResults && widget.revealed;

    final searchBar = ClipRect(
      child: AnimatedAlign(
        duration: AdwCurves.resolve(context, AdwCurves.normalDuration),
        curve: AdwCurves.standard,
        alignment: Alignment.topCenter,
        heightFactor: widget.revealed ? 1.0 : 0.0,
        child: AnimatedOpacity(
          duration: AdwCurves.resolve(context, AdwCurves.normalDuration),
          curve: AdwCurves.standard,
          opacity: widget.revealed ? 1.0 : 0.0,
          child: TickerMode(
            enabled: widget.revealed,
            child: ExcludeFocus(
              excluding: !widget.revealed,
              child: IgnorePointer(
                ignoring: !widget.revealed,
                child: CallbackShortcuts(
                  bindings: {
                    if (widget.revealed && widget.onClose != null)
                      const SingleActivator(LogicalKeyboardKey.escape):
                          widget.onClose!,
                  },
                  child: Padding(
                    padding: widget.padding,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: widget.maxWidth),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _focusNode.requestFocus(),
                          child: AdwInputBounds(
                            child: AnimatedContainer(
                              duration: AdwCurves.resolve(
                                  context, AdwCurves.shortDuration),
                              curve: AdwCurves.standard,
                              height: 34.0,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10.0),
                              decoration: BoxDecoration(
                                color: theme.colors.windowForeground
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(
                                    AdwMetrics.entryRadius),
                                border: _focused
                                    ? Border.all(
                                        color: theme.colors.accentColor
                                            .withValues(alpha: 0.50),
                                        width: 2.0,
                                      )
                                    : null,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  CustomPaint(
                                    size: const Size(14, 14),
                                    painter: _SearchBarLensPainter(
                                      color: theme.colors.secondaryForeground,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Stack(
                                      alignment: Alignment.centerLeft,
                                      children: [
                                        if (!hasText)
                                          Text(
                                            widget.placeholder ??
                                                AdwLocalizations.of(context)
                                                    .searchPlaceholder,
                                            style:
                                                theme.typography.body.copyWith(
                                              color: theme
                                                  .colors.secondaryForeground,
                                              height: 1.0,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        AdwEditableText(
                                          controller: _controller,
                                          focusNode: _focusNode,
                                          onTapOutside: (_) =>
                                              _focusNode.unfocus(),
                                          style: theme.typography.body.copyWith(
                                            height: 1.0,
                                            leadingDistribution:
                                                TextLeadingDistribution.even,
                                          ),
                                          cursorColor: theme.colors.accentColor,
                                          backgroundCursorColor:
                                              theme.colors.dividerColor,
                                          selectionColor: theme
                                              .colors.accentColor
                                              .withValues(alpha: 0.3),
                                          onChanged: widget.onChanged,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (widget.trailing != null) ...[
                                    const SizedBox(width: 6),
                                    widget.trailing!,
                                  ],
                                  if (hasText) ...[
                                    const SizedBox(width: 6),
                                    MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          _controller.clear();
                                          widget.onChanged?.call('');
                                        },
                                        child: SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: Center(
                                            child: CustomPaint(
                                              size: const Size(9, 9),
                                              painter: _SearchBarClearPainter(
                                                color: theme
                                                    .colors.secondaryForeground,
                                              ),
                                            ),
                                          ),
                                        ),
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
          ),
        ),
      ),
    );

    if (widget.child == null) {
      return searchBar;
    }

    final Widget body;
    if (!isShowingResults) {
      body = widget.child!;
    } else if (widget.resultsBuilder != null) {
      body = widget.resultsBuilder!(context);
    } else {
      final results = widget.results ?? const <AdwSearchResult>[];
      final baseStyle = DefaultTextStyle.of(context).style;
      final highlightStyle = baseStyle.copyWith(
        backgroundColor: theme.colors.accentColor.withValues(alpha: 0.28),
        fontWeight: FontWeight.w600,
      );
      body = AdwSidebar(
        sections: [
          AdwSidebarSection(
            title: widget.resultsTitle,
            items: results.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Text(
                        query.isEmpty
                            ? widget.emptyQueryText
                            : widget.emptyResultsText,
                        style: theme.typography.caption.copyWith(
                          color: theme.colors.windowForeground.withValues(
                            alpha: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ]
                : [
                    for (final result in results)
                      AdwSidebarItem(
                        title: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: _buildHighlightSpans(
                                  result.title,
                                  query,
                                  baseStyle: baseStyle,
                                  highlightStyle: highlightStyle,
                                ),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (result.subtitle != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  result.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.typography.caption.copyWith(
                                    color: theme.colors.windowForeground
                                        .withValues(alpha: 0.65),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        isSelected: result.isSelected,
                        onTap: result.onTap,
                      ),
                  ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        searchBar,
        Expanded(child: body),
      ],
    );
  }

  static List<InlineSpan> _buildHighlightSpans(
    String text,
    String query, {
    required TextStyle baseStyle,
    required TextStyle highlightStyle,
  }) {
    if (query.isEmpty || text.isEmpty) {
      return [TextSpan(text: text, style: baseStyle)];
    }
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <InlineSpan>[];
    var start = 0;

    while (true) {
      final index = lowerText.indexOf(lowerQuery, start);
      if (index < 0) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start), style: baseStyle));
        }
        break;
      }
      if (index > start) {
        spans.add(
          TextSpan(text: text.substring(start, index), style: baseStyle),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(index, index + query.length),
          style: highlightStyle,
        ),
      );
      start = index + query.length;
    }

    return spans;
  }
}

class _SearchBarLensPainter extends CustomPainter {
  final Color color;

  const _SearchBarLensPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final center = Offset(size.width * 0.42, size.height * 0.42);
    final radius = size.width * 0.30;
    canvas.drawCircle(center, radius, paint);
    canvas.drawLine(
      Offset(center.dx + radius * 0.72, center.dy + radius * 0.72),
      Offset(size.width * 0.88, size.height * 0.88),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SearchBarLensPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SearchBarClearPainter extends CustomPainter {
  final Color color;

  const _SearchBarClearPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      const Offset(0.5, 0.5),
      Offset(size.width - 0.5, size.height - 0.5),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - 0.5, 0.5),
      Offset(0.5, size.height - 0.5),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SearchBarClearPainter oldDelegate) =>
      oldDelegate.color != color;
}
