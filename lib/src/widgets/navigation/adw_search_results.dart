import 'package:flutter/widgets.dart';

import '../../theme/adw_theme.dart';
import 'adw_sidebar.dart';
import 'adw_sidebar_item.dart';

/// A single search result item rendered by [AdwSearchResultsView].
///
/// {@category Navigation}
@immutable
class AdwSearchResult {
  /// Primary title or snippet displayed for this result.
  final String title;

  /// Optional secondary heading or context line shown beneath [title].
  final String? subtitle;

  /// Whether this result row is currently highlighted as selected.
  final bool isSelected;

  /// Called when the user activates this result row.
  final VoidCallback? onTap;

  /// Creates a search result descriptor.
  const AdwSearchResult({
    required this.title,
    this.subtitle,
    this.isSelected = false,
    this.onTap,
  });
}

/// Sidebar-styled search results list built on [AdwSidebar] and
/// [AdwSidebarItem].
///
/// Pairs with [AdwSearchBar] when displaying live query matches with inline
/// substring highlighting.
///
/// {@category Navigation}
class AdwSearchResultsView extends StatelessWidget {
  /// Active search query used to highlight matching substrings in result titles.
  final String query;

  /// Results to display in the sidebar list.
  final List<AdwSearchResult> results;

  /// Section title shown above [results]. Defaults to `'Search Results'`.
  final String resultsTitle;

  /// Message shown when [query] is non-empty and [results] is empty.
  final String emptyResultsText;

  /// Message shown when [query] is empty and [results] is empty.
  final String emptyQueryText;

  /// Creates a sidebar search results view.
  const AdwSearchResultsView({
    super.key,
    required this.query,
    required this.results,
    this.resultsTitle = 'Search Results',
    this.emptyResultsText = 'No results found',
    this.emptyQueryText = 'Type to search',
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final trimmedQuery = query.trim();
    final baseStyle = DefaultTextStyle.of(context).style;
    final highlightStyle = baseStyle.copyWith(
      backgroundColor: theme.colors.accentColor.withValues(alpha: 0.28),
      fontWeight: FontWeight.w600,
    );

    return AdwSidebar(
      sections: [
        AdwSidebarSection(
          title: resultsTitle,
          items: results.isEmpty
              ? [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    child: Text(
                      trimmedQuery.isEmpty ? emptyQueryText : emptyResultsText,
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
                                trimmedQuery,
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
