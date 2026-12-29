import 'package:flutter/widgets.dart';

import '../../l10n/adw_localizations.dart';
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

  /// Section title shown above [results]. Defaults to
  /// `AdwLocalizations.of(context).searchResultsTitle`.
  final String? resultsTitle;

  /// Message shown when [query] is non-empty and [results] is empty. Defaults
  /// to `AdwLocalizations.of(context).emptySearchResultsText`.
  final String? emptyResultsText;

  /// Message shown when [query] is empty and [results] is empty. Defaults to
  /// `AdwLocalizations.of(context).emptySearchQueryText`.
  final String? emptyQueryText;

  /// Creates a sidebar search results view.
  const AdwSearchResultsView({
    super.key,
    required this.query,
    required this.results,
    this.resultsTitle,
    this.emptyResultsText,
    this.emptyQueryText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final l10n = AdwLocalizations.of(context);
    final effectiveResultsTitle = resultsTitle ?? l10n.searchResultsTitle;
    final effectiveEmptyResultsText =
        emptyResultsText ?? l10n.emptySearchResultsText;
    final effectiveEmptyQueryText = emptyQueryText ?? l10n.emptySearchQueryText;
    final trimmedQuery = query.trim();
    final baseStyle = DefaultTextStyle.of(context).style;
    final highlightStyle = baseStyle.copyWith(
      backgroundColor: theme.colors.accentColor.withValues(alpha: 0.28),
      fontWeight: FontWeight.w600,
    );

    return AdwSidebar(
      sections: [
        AdwSidebarSection(
          title: effectiveResultsTitle,
          items: results.isEmpty
              ? [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    child: Text(
                      trimmedQuery.isEmpty
                          ? effectiveEmptyQueryText
                          : effectiveEmptyResultsText,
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
    final matches = RegExp(
      RegExp.escape(query),
      caseSensitive: false,
    ).allMatches(text);
    final spans = <InlineSpan>[];
    var start = 0;

    for (final match in matches) {
      if (match.start > start) {
        spans.add(
          TextSpan(text: text.substring(start, match.start), style: baseStyle),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: highlightStyle,
        ),
      );
      start = match.end;
    }

    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start), style: baseStyle));
    }

    return spans.isEmpty ? [TextSpan(text: text, style: baseStyle)] : spans;
  }
}
