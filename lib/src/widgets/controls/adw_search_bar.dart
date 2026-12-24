import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import 'adw_search_entry.dart';

/// Reusable Libadwaita / GTK4 revealable search bar (`GtkSearchBar`).
///
/// Slides down smoothly via an internal revealer when [revealed] is `true`,
/// includes a magnifying glass prefix, placeholder text, clear button, and
/// Escape-to-close handling.
///
/// Pair with [AdwSearchResultsView] in a navigation container when displaying
/// live sidebar search results beneath the bar.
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
/// * [AdwSearchEntry], the standalone search input atom inside this bar.
/// * [AdwEntry], for standalone non-collapsible text fields.
/// * [AdwToolbarView], where search bars are typically placed in `topBars`.
/// * [AdwSearchResultsView], for rendering matching search results in a sidebar.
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
  });

  @override
  State<AdwSearchBar> createState() => _AdwSearchBarState();
}

class _AdwSearchBarState extends State<AdwSearchBar> {
  FocusNode? _internalFocusNode;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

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
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return ClipRect(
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
                        child: AdwSearchEntry(
                          controller: widget.controller,
                          focusNode: _focusNode,
                          placeholder: widget.placeholder,
                          placeholderStyle: theme.typography.body.copyWith(
                            color: theme.colors.secondaryForeground,
                            height: 1.0,
                          ),
                          textStyle: theme.typography.body.copyWith(
                            height: 1.0,
                            leadingDistribution: TextLeadingDistribution.even,
                          ),
                          cursorColor: theme.colors.accentColor,
                          backgroundCursorColor: theme.colors.dividerColor,
                          showBorder: false,
                          compensateFocusBorderPadding: false,
                          backgroundColor: theme.colors.windowForeground
                              .withValues(alpha: 0.08),
                          borderRadius: AdwMetrics.entryRadius,
                          focusedBorderColor:
                              theme.colors.accentColor.withValues(alpha: 0.50),
                          leadingSize: 14.0,
                          trailing: widget.trailing,
                          onChanged: widget.onChanged,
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
}
