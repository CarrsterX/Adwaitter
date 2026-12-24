import 'package:flutter/widgets.dart';

import '../../theme/adw_theme.dart';

/// Centered header block (`icon`, `title`, `description`) shared by
/// [AdwStatusPage] and [AdwPreferencesPage].
///
/// {@category Containers}
class AdwPageHeader extends StatelessWidget {
  /// Optional hero icon displayed above [title].
  final Widget? icon;

  /// Optional heading widget (typically a [Text]).
  final Widget? title;

  /// Optional supporting description widget below [title].
  final Widget? description;

  /// Whether content follows this header (controls bottom spacing).
  final bool hasContentAfter;

  /// Uses compact typography and spacing when `true`.
  final bool compact;

  /// Creates a centered Adwaita page header block.
  const AdwPageHeader({
    super.key,
    this.icon,
    this.title,
    this.description,
    this.hasContentAfter = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: buildAdwPageHeader(
        theme: theme,
        icon: icon,
        title: title,
        description: description,
        hasContentAfter: hasContentAfter,
        compact: compact,
      ),
    );
  }
}

/// Builds the centered optional header widgets (`icon`, `title`, `description`)
/// shared between [AdwStatusPage] and [AdwPreferencesPage].
List<Widget> buildAdwPageHeader({
  required AdwThemeData theme,
  Widget? icon,
  Widget? title,
  Widget? description,
  bool hasContentAfter = false,
  bool compact = false,
}) {
  return [
    if (icon != null) ...[
      Center(
        child: IconTheme(
          data: IconThemeData(
            size: compact ? 96.0 : 128.0,
            color: theme.colors.statusIconColor,
          ),
          child: icon,
        ),
      ),
      if (title != null || description != null || hasContentAfter)
        SizedBox(height: compact ? 24.0 : 37.0),
    ],
    if (title != null) ...[
      DefaultTextStyle(
        style: compact ? theme.typography.title2 : theme.typography.title1,
        textAlign: TextAlign.center,
        child: title,
      ),
      if (description != null)
        const SizedBox(height: 12)
      else if (hasContentAfter)
        SizedBox(height: compact ? 24.0 : 38.0),
    ],
    if (description != null) ...[
      DefaultTextStyle(
        style: theme.typography.body,
        textAlign: TextAlign.center,
        child: description,
      ),
      if (hasContentAfter) SizedBox(height: compact ? 24.0 : 38.0),
    ],
  ];
}
