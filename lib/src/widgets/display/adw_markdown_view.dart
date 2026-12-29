import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/adw_localizations.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_theme.dart';
import '../../theme/adw_typography.dart';
import '../controls/adw_text_selection.dart';

/// Parsed ATX heading entry from a Markdown document.
///
/// {@category Display}
@immutable
class AdwMarkdownHeading {
  final String id;
  final String title;
  final int level;
  final int blockIndex;

  const AdwMarkdownHeading({
    required this.id,
    required this.title,
    required this.level,
    required this.blockIndex,
  });

  @override
  bool operator ==(Object other) {
    return other is AdwMarkdownHeading &&
        other.id == id &&
        other.title == title &&
        other.level == level &&
        other.blockIndex == blockIndex;
  }

  @override
  int get hashCode => Object.hash(id, title, level, blockIndex);
}

/// Parses ATX headings (`#`..`######`) from [source], generating unique
/// lowercase hyphenated slugs and ignoring lines inside fenced code blocks.
List<AdwMarkdownHeading> parseAdwMarkdownHeadings(String source) {
  final blocks = _parseMarkdownBlocks(source);
  final headings = <AdwMarkdownHeading>[];
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i];
    if (block is _HeadingBlock) {
      headings.add(
        AdwMarkdownHeading(
          id: block.id,
          title: block.title,
          level: block.level,
          blockIndex: i,
        ),
      );
    }
  }
  return headings;
}

/// Visual styling for [AdwMarkdownView], derived from [AdwThemeData].
///
/// {@category Display}
@immutable
class AdwMarkdownStyle {
  final TextStyle h1;
  final TextStyle h2;
  final TextStyle h3;
  final TextStyle h4;
  final TextStyle h5;
  final TextStyle h6;
  final TextStyle body;
  final TextStyle codeInline;
  final TextStyle codeBlock;
  final TextStyle caption;
  final TextStyle tableHeader;
  final Color linkColor;
  final Color codeBackground;
  final Color codeBorderColor;
  final Color blockquoteBorderColor;
  final Color blockquoteBackground;
  final Color dividerColor;
  final Color tableBorderColor;
  final Color tableHeaderBackground;
  final Color highlightBackground;
  final Color highlightForeground;
  final Color noteColor;
  final Color tipColor;
  final Color importantColor;
  final Color warningColor;
  final Color cautionColor;
  final double blockSpacing;

  const AdwMarkdownStyle({
    required this.h1,
    required this.h2,
    required this.h3,
    required this.h4,
    required this.h5,
    required this.h6,
    required this.body,
    required this.codeInline,
    required this.codeBlock,
    required this.caption,
    required this.tableHeader,
    required this.linkColor,
    required this.codeBackground,
    required this.codeBorderColor,
    required this.blockquoteBorderColor,
    required this.blockquoteBackground,
    required this.dividerColor,
    required this.tableBorderColor,
    required this.tableHeaderBackground,
    required this.highlightBackground,
    required this.highlightForeground,
    required this.noteColor,
    required this.tipColor,
    required this.importantColor,
    required this.warningColor,
    required this.cautionColor,
    this.blockSpacing = 14.0,
  });

  factory AdwMarkdownStyle.fromTheme(
    AdwThemeData theme, {
    double textScale = 1.0,
  }) {
    final colors = theme.colors;
    final typo = theme.typography;
    final scale = textScale.clamp(0.5, 3.0);

    TextStyle scaleStyle(TextStyle base, {double? height}) {
      final size = (base.fontSize ?? 15.0) * scale;
      return base.copyWith(fontSize: size, height: height ?? base.height);
    }

    return AdwMarkdownStyle(
      h1: scaleStyle(typo.title1, height: 1.25),
      h2: scaleStyle(typo.title2, height: 1.3),
      h3: scaleStyle(typo.title3, height: 1.3),
      h4: scaleStyle(typo.title4, height: 1.35),
      h5: scaleStyle(typo.heading, height: 1.35),
      h6: scaleStyle(typo.captionHeading, height: 1.4),
      body: scaleStyle(typo.body, height: 1.55),
      codeInline: scaleStyle(
        typo.code.copyWith(fontFamily: AdwTypography.monoFamily),
        height: 1.4,
      ),
      codeBlock: scaleStyle(
        typo.code.copyWith(fontFamily: AdwTypography.monoFamily),
        height: 1.5,
      ),
      caption: scaleStyle(typo.caption, height: 1.4),
      tableHeader: scaleStyle(typo.heading, height: 1.35),
      linkColor: colors.accentColor,
      codeBackground: colors.cardBackground,
      codeBorderColor: colors.borderColor,
      blockquoteBorderColor: colors.accentColor.withValues(alpha: 0.55),
      blockquoteBackground: colors.cardBackground.withValues(alpha: 0.65),
      dividerColor: colors.borderColor,
      tableBorderColor: colors.borderColor,
      tableHeaderBackground: colors.cardBackground,
      highlightBackground: colors.accentColor.withValues(alpha: 0.28),
      highlightForeground: colors.windowForeground,
      noteColor: colors.accentColor,
      tipColor: colors.successColor,
      importantColor: colors.accentColor,
      warningColor: colors.warningColor,
      cautionColor: colors.destructiveColor,
    );
  }

  AdwMarkdownStyle copyWith({
    TextStyle? h1,
    TextStyle? h2,
    TextStyle? h3,
    TextStyle? h4,
    TextStyle? h5,
    TextStyle? h6,
    TextStyle? body,
    TextStyle? codeInline,
    TextStyle? codeBlock,
    TextStyle? caption,
    TextStyle? tableHeader,
    Color? linkColor,
    Color? codeBackground,
    Color? codeBorderColor,
    Color? blockquoteBorderColor,
    Color? blockquoteBackground,
    Color? dividerColor,
    Color? tableBorderColor,
    Color? tableHeaderBackground,
    Color? highlightBackground,
    Color? highlightForeground,
    Color? noteColor,
    Color? tipColor,
    Color? importantColor,
    Color? warningColor,
    Color? cautionColor,
    double? blockSpacing,
  }) {
    return AdwMarkdownStyle(
      h1: h1 ?? this.h1,
      h2: h2 ?? this.h2,
      h3: h3 ?? this.h3,
      h4: h4 ?? this.h4,
      h5: h5 ?? this.h5,
      h6: h6 ?? this.h6,
      body: body ?? this.body,
      codeInline: codeInline ?? this.codeInline,
      codeBlock: codeBlock ?? this.codeBlock,
      caption: caption ?? this.caption,
      tableHeader: tableHeader ?? this.tableHeader,
      linkColor: linkColor ?? this.linkColor,
      codeBackground: codeBackground ?? this.codeBackground,
      codeBorderColor: codeBorderColor ?? this.codeBorderColor,
      blockquoteBorderColor:
          blockquoteBorderColor ?? this.blockquoteBorderColor,
      blockquoteBackground: blockquoteBackground ?? this.blockquoteBackground,
      dividerColor: dividerColor ?? this.dividerColor,
      tableBorderColor: tableBorderColor ?? this.tableBorderColor,
      tableHeaderBackground:
          tableHeaderBackground ?? this.tableHeaderBackground,
      highlightBackground: highlightBackground ?? this.highlightBackground,
      highlightForeground: highlightForeground ?? this.highlightForeground,
      noteColor: noteColor ?? this.noteColor,
      tipColor: tipColor ?? this.tipColor,
      importantColor: importantColor ?? this.importantColor,
      warningColor: warningColor ?? this.warningColor,
      cautionColor: cautionColor ?? this.cautionColor,
      blockSpacing: blockSpacing ?? this.blockSpacing,
    );
  }
}

/// Pure-Flutter Adwaita-styled Markdown renderer (`AdwMarkdownView`).
///
/// Supports ATX headings (H1–H6), paragraphs, inline formatting (`**bold**`,
/// `*italic*`, `***both***`, `~~strike~~`, `` `code` ``, `[links](href)`),
/// fenced code blocks with copy button, blockquotes, GitHub-style alerts
/// (`[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]`, `[!CAUTION]`),
/// ordered/unordered/task lists, pipe tables, horizontal rules, and
/// case-insensitive [searchQuery] highlighting.
///
/// **Use cases:** Documentation viewers, release notes, README previews,
/// help pages, or as the Markdown engine inside higher-level document readers
/// such as `AdwDocumentView`.
///
/// ```dart
/// AdwMarkdownView(
///   data: '# Release Notes\n\n- Pure Flutter Adwaita renderer',
///   onTapLink: (href, title) => debugPrint('Open $href'),
/// )
/// ```
///
/// {@category Display}
class AdwMarkdownView extends StatefulWidget {
  final String data;
  final AdwMarkdownStyle? style;
  final double textScale;
  final bool selectable;
  final String? searchQuery;
  final void Function(String href, String title)? onTapLink;
  final void Function(String code, String? language)? onCopyCode;
  final Widget? copyIcon;
  final Widget? copiedIcon;
  final bool showCodeCopyButton;
  final Map<String, GlobalKey>? headingKeys;
  final EdgeInsetsGeometry padding;

  const AdwMarkdownView({
    super.key,
    required this.data,
    this.style,
    this.textScale = 1.0,
    this.selectable = true,
    this.searchQuery,
    this.onTapLink,
    this.onCopyCode,
    this.copyIcon,
    this.copiedIcon,
    this.showCodeCopyButton = true,
    this.headingKeys,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<AdwMarkdownView> createState() => _AdwMarkdownViewState();
}

class _AdwMarkdownViewState extends State<AdwMarkdownView> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];
  String? _cachedData;
  List<_MarkdownBlock> _cachedBlocks = const <_MarkdownBlock>[];

  List<_MarkdownBlock> _blocksFor(String data) {
    if (_cachedData != data) {
      _cachedData = data;
      _cachedBlocks = _parseMarkdownBlocks(data);
    }
    return _cachedBlocks;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer _createLinkRecognizer(String href, String title) {
    final recognizer = TapGestureRecognizer()
      ..onTap = widget.onTapLink != null
          ? () => widget.onTapLink!(href, title)
          : null;
    _recognizers.add(recognizer);
    return recognizer;
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final theme = AdwTheme.of(context);
    final style = widget.style ??
        AdwMarkdownStyle.fromTheme(theme, textScale: widget.textScale);
    final blocks = _blocksFor(widget.data);
    final query = widget.searchQuery?.trim();
    final effectiveQuery = (query != null && query.isNotEmpty) ? query : null;

    final children = <Widget>[];
    for (var i = 0; i < blocks.length; i++) {
      if (i > 0) {
        children.add(SizedBox(height: style.blockSpacing));
      }
      final block = blocks[i];
      Widget built = _buildBlock(
        context,
        block,
        style: style,
        searchQuery: effectiveQuery,
      );
      if (i > 0 && block is _HeadingBlock) {
        built = Padding(
          padding: EdgeInsets.only(top: block.level <= 2 ? 8 : 4),
          child: built,
        );
      }
      children.add(built);
    }

    Widget content = Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
    if (widget.selectable) {
      content = AdwSelectableRegion(child: content);
    }
    return content;
  }

  Widget _buildBlock(
    BuildContext context,
    _MarkdownBlock block, {
    required AdwMarkdownStyle style,
    required String? searchQuery,
  }) {
    switch (block) {
      case _HeadingBlock():
        final headingStyle = switch (block.level) {
          1 => style.h1,
          2 => style.h2,
          3 => style.h3,
          4 => style.h4,
          5 => style.h5,
          _ => style.h6,
        };
        final key = widget.headingKeys?[block.id];
        final text = Text.rich(
          _buildInlineSpan(
            block.rawText,
            baseStyle: headingStyle,
            style: style,
            searchQuery: searchQuery,
          ),
        );
        if (block.level <= 2) {
          return Container(
            key: key,
            padding: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: style.dividerColor),
              ),
            ),
            child: text,
          );
        }
        return KeyedSubtree(key: key, child: text);

      case _ParagraphBlock():
        return Text.rich(
          _buildInlineSpan(
            block.text,
            baseStyle: style.body,
            style: style,
            searchQuery: searchQuery,
          ),
        );

      case _CodeBlock():
        return _AdwMarkdownCodeBlock(
          code: block.code,
          language: block.language,
          style: style,
          searchQuery: searchQuery,
          showCopyButton: widget.showCodeCopyButton,
          copyIcon: widget.copyIcon,
          copiedIcon: widget.copiedIcon,
          onCopyCode: widget.onCopyCode,
        );

      case _BlockquoteBlock():
        final accent = switch (block.alertKind) {
          _AlertKind.note => style.noteColor,
          _AlertKind.tip => style.tipColor,
          _AlertKind.important => style.importantColor,
          _AlertKind.warning => style.warningColor,
          _AlertKind.caution => style.cautionColor,
          null => style.blockquoteBorderColor,
        };
        final bg = block.alertKind != null
            ? accent.withValues(alpha: 0.1)
            : style.blockquoteBackground;
        final l10n = AdwLocalizations.of(context);
        final label = switch (block.alertKind) {
          _AlertKind.note => l10n.alertNoteLabel,
          _AlertKind.tip => l10n.alertTipLabel,
          _AlertKind.important => l10n.alertImportantLabel,
          _AlertKind.warning => l10n.alertWarningLabel,
          _AlertKind.caution => l10n.alertCautionLabel,
          null => null,
        };
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: BorderDirectional(
              start: BorderSide(color: accent, width: 3.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null) ...[
                Text(
                  label,
                  style: style.h6.copyWith(color: accent),
                ),
                const SizedBox(height: 4),
              ],
              Text.rich(
                _buildInlineSpan(
                  block.text,
                  baseStyle: style.body,
                  style: style,
                  searchQuery: searchQuery,
                ),
              ),
            ],
          ),
        );

      case _ListBlock():
        final lineHeight =
            (style.body.fontSize ?? 15.0) * (style.body.height ?? 1.55);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < block.items.length; i++)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  start: block.items[i].indent * 16.0,
                  bottom: i == block.items.length - 1 ? 0 : 6,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: block.items[i].ordinal != null ? 28 : 24,
                      height: lineHeight,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _buildListMarker(block.items[i], style),
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        _buildInlineSpan(
                          block.items[i].text,
                          baseStyle: style.body,
                          style: style,
                          searchQuery: searchQuery,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );

      case _TableBlock():
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: style.tableBorderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder.symmetric(
                inside: BorderSide(color: style.tableBorderColor),
              ),
              children: [
                TableRow(
                  decoration: BoxDecoration(color: style.tableHeaderBackground),
                  children: [
                    for (var c = 0; c < block.headers.length; c++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text.rich(
                          _buildInlineSpan(
                            block.headers[c],
                            baseStyle: style.tableHeader,
                            style: style,
                            searchQuery: searchQuery,
                          ),
                          textAlign: c < block.alignments.length
                              ? block.alignments[c]
                              : TextAlign.start,
                        ),
                      ),
                  ],
                ),
                for (final row in block.rows)
                  TableRow(
                    children: [
                      for (var c = 0; c < block.headers.length; c++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Text.rich(
                            _buildInlineSpan(
                              c < row.length ? row[c] : '',
                              baseStyle: style.body,
                              style: style,
                              searchQuery: searchQuery,
                            ),
                            textAlign: c < block.alignments.length
                                ? block.alignments[c]
                                : TextAlign.left,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );

      case _HorizontalRuleBlock():
        return Container(
          height: 1,
          color: style.dividerColor,
        );
    }
  }

  Widget _buildListMarker(_ListItem item, AdwMarkdownStyle style) {
    if (item.checked != null) {
      return Container(
        width: 15,
        height: 15,
        decoration: BoxDecoration(
          color: item.checked! ? style.linkColor : null,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: item.checked! ? style.linkColor : style.codeBorderColor,
            width: 1.5,
          ),
        ),
        child: item.checked!
            ? const Center(
                child: Text(
                  '✓',
                  style: TextStyle(
                    fontSize: 10,
                    height: 1,
                    color: AdwColors.light1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            : null,
      );
    }
    if (item.ordinal != null) {
      return Text('${item.ordinal}.', style: style.body);
    }
    return Text('•', style: style.body);
  }

  TextSpan _buildInlineSpan(
    String text, {
    required TextStyle baseStyle,
    required AdwMarkdownStyle style,
    required String? searchQuery,
  }) {
    final tokens = _tokenizeInline(text);
    final spans = <InlineSpan>[];

    for (final token in tokens) {
      switch (token) {
        case _InlineText():
          spans.addAll(
            _highlightMatches(
              token.text,
              baseStyle: baseStyle,
              style: style,
              searchQuery: searchQuery,
            ),
          );
        case _InlineBold():
          spans.addAll(
            _highlightMatches(
              token.text,
              baseStyle: baseStyle.copyWith(fontWeight: FontWeight.w700),
              style: style,
              searchQuery: searchQuery,
            ),
          );
        case _InlineItalic():
          spans.addAll(
            _highlightMatches(
              token.text,
              baseStyle: baseStyle.copyWith(fontStyle: FontStyle.italic),
              style: style,
              searchQuery: searchQuery,
            ),
          );
        case _InlineBoldItalic():
          spans.addAll(
            _highlightMatches(
              token.text,
              baseStyle: baseStyle.copyWith(
                fontWeight: FontWeight.w700,
                fontStyle: FontStyle.italic,
              ),
              style: style,
              searchQuery: searchQuery,
            ),
          );
        case _InlineStrike():
          spans.addAll(
            _highlightMatches(
              token.text,
              baseStyle: baseStyle.copyWith(
                decoration: TextDecoration.lineThrough,
              ),
              style: style,
              searchQuery: searchQuery,
            ),
          );
        case _InlineCode():
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: style.codeBackground,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: style.codeBorderColor),
                ),
                child: Text.rich(
                  TextSpan(
                    children: _highlightMarkdownMatches(
                      token.code,
                      baseStyle: style.codeInline,
                      style: style,
                      searchQuery: searchQuery,
                    ),
                  ),
                ),
              ),
            ),
          );
        case _InlineLink():
          final recognizer = widget.onTapLink != null
              ? _createLinkRecognizer(token.href, token.label)
              : null;
          spans.addAll(
            _highlightMatches(
              token.label,
              baseStyle: baseStyle.copyWith(
                color: style.linkColor,
                decoration: TextDecoration.underline,
                decorationColor: style.linkColor,
              ),
              style: style,
              searchQuery: searchQuery,
              recognizer: recognizer,
            ),
          );
      }
    }

    return TextSpan(style: baseStyle, children: spans);
  }

  List<InlineSpan> _highlightMatches(
    String text, {
    required TextStyle baseStyle,
    required AdwMarkdownStyle style,
    required String? searchQuery,
    TapGestureRecognizer? recognizer,
  }) =>
      _highlightMarkdownMatches(
        text,
        baseStyle: baseStyle,
        style: style,
        searchQuery: searchQuery,
        recognizer: recognizer,
      );
}

List<InlineSpan> _highlightMarkdownMatches(
  String text, {
  required TextStyle baseStyle,
  required AdwMarkdownStyle style,
  required String? searchQuery,
  TapGestureRecognizer? recognizer,
}) {
  if (searchQuery == null || searchQuery.isEmpty || text.isEmpty) {
    return [TextSpan(text: text, style: baseStyle, recognizer: recognizer)];
  }

  final matches = RegExp(
    RegExp.escape(searchQuery),
    caseSensitive: false,
  ).allMatches(text);
  final spans = <InlineSpan>[];
  var start = 0;

  for (final match in matches) {
    if (match.start > start) {
      spans.add(
        TextSpan(
          text: text.substring(start, match.start),
          style: baseStyle,
          recognizer: recognizer,
        ),
      );
    }
    spans.add(
      TextSpan(
        text: text.substring(match.start, match.end),
        style: baseStyle.copyWith(
          backgroundColor: style.highlightBackground,
          color: style.highlightForeground,
        ),
        recognizer: recognizer,
      ),
    );
    start = match.end;
  }

  if (start < text.length) {
    spans.add(
      TextSpan(
        text: text.substring(start),
        style: baseStyle,
        recognizer: recognizer,
      ),
    );
  }

  return spans.isEmpty
      ? [TextSpan(text: text, style: baseStyle, recognizer: recognizer)]
      : spans;
}

class _AdwMarkdownCodeBlock extends StatefulWidget {
  final String code;
  final String? language;
  final AdwMarkdownStyle style;
  final String? searchQuery;
  final bool showCopyButton;
  final Widget? copyIcon;
  final Widget? copiedIcon;
  final void Function(String code, String? language)? onCopyCode;

  const _AdwMarkdownCodeBlock({
    required this.code,
    required this.language,
    required this.style,
    required this.searchQuery,
    required this.showCopyButton,
    required this.copyIcon,
    required this.copiedIcon,
    required this.onCopyCode,
  });

  @override
  State<_AdwMarkdownCodeBlock> createState() => _AdwMarkdownCodeBlockState();
}

class _AdwMarkdownCodeBlockState extends State<_AdwMarkdownCodeBlock> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    widget.onCopyCode?.call(widget.code, widget.language);
    if (mounted) {
      setState(() => _copied = true);
      _resetTimer?.cancel();
      _resetTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copied = false);
      });
    }
    await Clipboard.setData(ClipboardData(text: widget.code));
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final hasHeader =
        (widget.language != null && widget.language!.isNotEmpty) ||
            widget.showCopyButton;

    return Container(
      decoration: BoxDecoration(
        color: style.codeBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: style.codeBorderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasHeader)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 34),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: style.codeBorderColor),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        widget.language ?? '',
                        style: style.caption,
                      ),
                    ),
                    if (widget.showCopyButton)
                      SelectionContainer.disabled(
                        child: IconTheme(
                          data: IconThemeData(
                            color: style.caption.color,
                            size: 14,
                          ),
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _copy,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_copied && widget.copiedIcon != null)
                                      widget.copiedIcon!
                                    else if (!_copied &&
                                        widget.copyIcon != null)
                                      widget.copyIcon!
                                    else
                                      Text(
                                        _copied
                                            ? AdwLocalizations.of(context)
                                                .copiedLabel
                                            : AdwLocalizations.of(context)
                                                .copyLabel,
                                        style: style.caption,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child:
                (widget.searchQuery != null && widget.searchQuery!.isNotEmpty)
                    ? Text.rich(
                        TextSpan(
                          children: _highlightMarkdownMatches(
                            widget.code,
                            baseStyle: style.codeBlock,
                            style: style,
                            searchQuery: widget.searchQuery,
                          ),
                        ),
                      )
                    : Text(widget.code, style: style.codeBlock),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Block & Inline Markdown Parser
// ---------------------------------------------------------------------------

sealed class _MarkdownBlock {
  const _MarkdownBlock();
}

class _HeadingBlock extends _MarkdownBlock {
  final String id;
  final String title;
  final String rawText;
  final int level;

  const _HeadingBlock({
    required this.id,
    required this.title,
    required this.rawText,
    required this.level,
  });
}

class _ParagraphBlock extends _MarkdownBlock {
  final String text;
  const _ParagraphBlock(this.text);
}

class _CodeBlock extends _MarkdownBlock {
  final String code;
  final String? language;
  const _CodeBlock({required this.code, this.language});
}

enum _AlertKind { note, tip, important, warning, caution }

class _BlockquoteBlock extends _MarkdownBlock {
  final String text;
  final _AlertKind? alertKind;
  const _BlockquoteBlock({required this.text, this.alertKind});
}

class _ListItem {
  final String text;
  final int indent;
  final int? ordinal;
  final bool? checked;

  const _ListItem({
    required this.text,
    this.indent = 0,
    this.ordinal,
    this.checked,
  });
}

class _ListBlock extends _MarkdownBlock {
  final List<_ListItem> items;
  const _ListBlock(this.items);
}

class _TableBlock extends _MarkdownBlock {
  final List<String> headers;
  final List<List<String>> rows;
  final List<TextAlign> alignments;
  const _TableBlock({
    required this.headers,
    required this.rows,
    required this.alignments,
  });
}

class _HorizontalRuleBlock extends _MarkdownBlock {
  const _HorizontalRuleBlock();
}

final RegExp _headingRe = RegExp(r'^(#{1,6})\s+(.*)$');
final RegExp _hrRe = RegExp(r'^(\*{3,}|-{3,}|_{3,})\s*$');
final RegExp _fenceRe = RegExp(r'^(`{3,}|~{3,})(.*)$');
final RegExp _ulRe = RegExp(r'^(\s*)[-*+]\s+(.*)$');
final RegExp _olRe = RegExp(r'^(\s*)(\d+)\.\s+(.*)$');
final RegExp _taskRe = RegExp(r'^\[( |x|X)\]\s+(.*)$');
final RegExp _tableSepRe =
    RegExp(r'^\s*\|?(\s*:?-{2,}:?\s*\|)+\s*:?-{2,}:?\s*\|?\s*$');

String _slugifyHeading(String text, Map<String, int> seen) {
  final stripped = text
      .replaceAll(RegExp(r'[`*_~\[\]()]'), '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
      .replaceAll(RegExp(r'\s+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  final base = stripped.isEmpty ? 'section' : stripped;
  final count = seen[base] ?? 0;
  seen[base] = count + 1;
  return count == 0 ? base : '$base-$count';
}

List<String> _splitTableRow(String line) {
  var trimmed = line.trim();
  if (trimmed.startsWith('|')) trimmed = trimmed.substring(1);
  if (trimmed.endsWith('|') && !trimmed.endsWith(r'\|')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  final cells = <String>[];
  final buf = StringBuffer();
  for (int i = 0; i < trimmed.length; i++) {
    if (trimmed[i] == r'\' && i + 1 < trimmed.length && trimmed[i + 1] == '|') {
      buf.write('|');
      i++;
    } else if (trimmed[i] == '|') {
      cells.add(buf.toString().trim());
      buf.clear();
    } else {
      buf.write(trimmed[i]);
    }
  }
  cells.add(buf.toString().trim());
  return cells;
}

List<_MarkdownBlock> _parseMarkdownBlocks(String source) {
  final normalized = source.replaceAll('\r\n', '\n');
  final lines = normalized.split('\n');
  final blocks = <_MarkdownBlock>[];
  final slugCounts = <String, int>{};

  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    final trimmed = line.trim();

    if (trimmed.isEmpty) {
      i++;
      continue;
    }

    // Fenced code block (``` or ~~~)
    final fenceMatch = _fenceRe.firstMatch(trimmed);
    if (fenceMatch != null) {
      final fenceSeq = fenceMatch.group(1)!;
      final fenceChar = fenceSeq[0];
      final fenceLen = fenceSeq.length;
      final closingRe =
          RegExp('^${RegExp.escape(fenceChar)}{$fenceLen,}\\s*\$');
      final lang = fenceMatch.group(2)?.trim();
      final codeLines = <String>[];
      i++;
      while (i < lines.length && !closingRe.hasMatch(lines[i].trim())) {
        codeLines.add(lines[i]);
        i++;
      }
      if (i < lines.length) i++; // skip closing fence
      blocks.add(
        _CodeBlock(
          code: codeLines.join('\n'),
          language: (lang != null && lang.isNotEmpty) ? lang : null,
        ),
      );
      continue;
    }

    // Horizontal rule
    if (_hrRe.hasMatch(trimmed)) {
      blocks.add(const _HorizontalRuleBlock());
      i++;
      continue;
    }

    // ATX Heading
    final headingMatch = _headingRe.firstMatch(trimmed);
    if (headingMatch != null) {
      final level = headingMatch.group(1)!.length;
      final rawText = headingMatch.group(2)!.trim();
      final plainTitle = rawText.replaceAll(RegExp(r'[`*_~]'), '').trim();
      final id = _slugifyHeading(plainTitle, slugCounts);
      blocks.add(
        _HeadingBlock(
          id: id,
          title: plainTitle,
          rawText: rawText,
          level: level,
        ),
      );
      i++;
      continue;
    }

    // Blockquote / GitHub Alert
    if (trimmed.startsWith('>')) {
      final quoteLines = <String>[];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        final raw = lines[i].trim();
        quoteLines.add(raw.length > 1 ? raw.substring(1).trimLeft() : '');
        i++;
      }
      _AlertKind? alertKind;
      if (quoteLines.isNotEmpty) {
        final first = quoteLines.first.trim();
        switch (first) {
          case '[!NOTE]':
            alertKind = _AlertKind.note;
            quoteLines.removeAt(0);
          case '[!TIP]':
            alertKind = _AlertKind.tip;
            quoteLines.removeAt(0);
          case '[!IMPORTANT]':
            alertKind = _AlertKind.important;
            quoteLines.removeAt(0);
          case '[!WARNING]':
            alertKind = _AlertKind.warning;
            quoteLines.removeAt(0);
          case '[!CAUTION]':
            alertKind = _AlertKind.caution;
            quoteLines.removeAt(0);
        }
      }
      blocks.add(
        _BlockquoteBlock(
          text: quoteLines.join('\n').trim(),
          alertKind: alertKind,
        ),
      );
      continue;
    }

    // Pipe Table
    if (line.contains('|') &&
        i + 1 < lines.length &&
        _tableSepRe.hasMatch(lines[i + 1])) {
      final headers = _splitTableRow(line);
      final alignments = _splitTableRow(lines[i + 1]).map((cell) {
        final left = cell.startsWith(':');
        final right = cell.endsWith(':');
        if (left && right) return TextAlign.center;
        if (right) return TextAlign.right;
        return TextAlign.left;
      }).toList(growable: false);
      i += 2;
      final rows = <List<String>>[];
      while (i < lines.length &&
          lines[i].trim().isNotEmpty &&
          lines[i].contains('|')) {
        final rawCells = _splitTableRow(lines[i]);
        final normalizedRow = List<String>.generate(
          headers.length,
          (c) => c < rawCells.length ? rawCells[c] : '',
          growable: false,
        );
        rows.add(normalizedRow);
        i++;
      }
      blocks.add(
        _TableBlock(headers: headers, rows: rows, alignments: alignments),
      );
      continue;
    }

    // List (unordered, ordered, task)
    if (_ulRe.hasMatch(line) || _olRe.hasMatch(line)) {
      final items = <_ListItem>[];
      while (i < lines.length) {
        final ul = _ulRe.firstMatch(lines[i]);
        if (ul != null) {
          final indent = math.min(4, ul.group(1)!.length ~/ 2);
          var text = ul.group(2)!.trim();
          bool? checked;
          final task = _taskRe.firstMatch(text);
          if (task != null) {
            checked = task.group(1)!.toLowerCase() == 'x';
            text = task.group(2)!.trim();
          }
          items.add(_ListItem(text: text, indent: indent, checked: checked));
          i++;
          continue;
        }
        final ol = _olRe.firstMatch(lines[i]);
        if (ol != null) {
          final indent = math.min(4, ol.group(1)!.length ~/ 2);
          final ordinal = int.tryParse(ol.group(2)!);
          final text = ol.group(3)!.trim();
          items.add(_ListItem(text: text, indent: indent, ordinal: ordinal));
          i++;
          continue;
        }
        break;
      }
      blocks.add(_ListBlock(items));
      continue;
    }

    // Paragraph (collect contiguous non-empty, non-block lines)
    final paraLines = <String>[trimmed];
    i++;
    while (i < lines.length) {
      final next = lines[i];
      final nextTrim = next.trim();
      if (nextTrim.isEmpty ||
          _fenceRe.hasMatch(nextTrim) ||
          _hrRe.hasMatch(nextTrim) ||
          _headingRe.hasMatch(nextTrim) ||
          nextTrim.startsWith('>') ||
          _ulRe.hasMatch(next) ||
          _olRe.hasMatch(next)) {
        break;
      }
      paraLines.add(nextTrim);
      i++;
    }
    blocks.add(_ParagraphBlock(paraLines.join(' ')));
  }

  return blocks;
}

sealed class _InlineToken {
  const _InlineToken();
}

class _InlineText extends _InlineToken {
  final String text;
  const _InlineText(this.text);
}

class _InlineBold extends _InlineToken {
  final String text;
  const _InlineBold(this.text);
}

class _InlineItalic extends _InlineToken {
  final String text;
  const _InlineItalic(this.text);
}

class _InlineBoldItalic extends _InlineToken {
  final String text;
  const _InlineBoldItalic(this.text);
}

class _InlineStrike extends _InlineToken {
  final String text;
  const _InlineStrike(this.text);
}

class _InlineCode extends _InlineToken {
  final String code;
  const _InlineCode(this.code);
}

class _InlineLink extends _InlineToken {
  final String label;
  final String href;
  const _InlineLink(this.label, this.href);
}

final RegExp _inlineRe = RegExp(
  r'`([^`]+)`'
  r'|!\[([^\]]*)\]\('
  r'|\[([^\]]+)\]\('
  r'|\*\*\*([^*]+)\*\*\*'
  r'|\*\*([^*]+)\*\*'
  r'|~~([^~]+)~~'
  r'|\*([^*]+)\*',
);

({String url, int endIndex})? _readBalancedParenUrl(String text, int start) {
  int depth = 1;
  int i = start;
  while (i < text.length) {
    final code = text.codeUnitAt(i);
    if (code == 0x28) {
      depth++;
    } else if (code == 0x29) {
      depth--;
      if (depth == 0) {
        final raw = text.substring(start, i).trim();
        final url = raw.split(RegExp(r'\s+')).first;
        return (url: url, endIndex: i + 1);
      }
    } else if (code == 0x0A) {
      return null;
    }
    i++;
  }
  return null;
}

List<_InlineToken> _tokenizeInline(String text) {
  final tokens = <_InlineToken>[];
  var cursor = 0;

  while (cursor < text.length) {
    final match = _inlineRe.firstMatch(text.substring(cursor));
    if (match == null) {
      tokens.add(_InlineText(text.substring(cursor)));
      break;
    }
    final matchStart = cursor + match.start;
    final matchEnd = cursor + match.end;
    if (matchStart > cursor) {
      tokens.add(_InlineText(text.substring(cursor, matchStart)));
    }
    if (match.group(1) != null) {
      tokens.add(_InlineCode(match.group(1)!));
      cursor = matchEnd;
    } else if (match.group(2) != null) {
      // Image syntax ![alt](url) -> render alt label as clickable link if URL present.
      final parsed = _readBalancedParenUrl(text, matchEnd);
      if (parsed != null && parsed.url.isNotEmpty) {
        final alt = match.group(2)!.trim();
        tokens.add(_InlineLink(alt.isEmpty ? parsed.url : alt, parsed.url));
        cursor = parsed.endIndex;
      } else {
        tokens.add(_InlineText(text.substring(matchStart, matchEnd)));
        cursor = matchEnd;
      }
    } else if (match.group(3) != null) {
      final parsed = _readBalancedParenUrl(text, matchEnd);
      if (parsed != null && parsed.url.isNotEmpty) {
        tokens.add(_InlineLink(match.group(3)!, parsed.url));
        cursor = parsed.endIndex;
      } else {
        tokens.add(_InlineText(text.substring(matchStart, matchEnd)));
        cursor = matchEnd;
      }
    } else if (match.group(4) != null) {
      tokens.add(_InlineBoldItalic(match.group(4)!));
      cursor = matchEnd;
    } else if (match.group(5) != null) {
      tokens.add(_InlineBold(match.group(5)!));
      cursor = matchEnd;
    } else if (match.group(6) != null) {
      tokens.add(_InlineStrike(match.group(6)!));
      cursor = matchEnd;
    } else if (match.group(7) != null) {
      tokens.add(_InlineItalic(match.group(7)!));
      cursor = matchEnd;
    } else {
      cursor = matchEnd;
    }
  }

  return tokens;
}
