import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_scrollbar.dart';
import '../controls/adw_text_selection.dart';
import '../../theme/adw_theme.dart';

/// Immutable text match range inside [AdwSourceEditingController].
///
/// {@category Display}
class AdwTextMatch {
  final int start;
  final int end;

  const AdwTextMatch({
    required this.start,
    required this.end,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdwTextMatch && start == other.start && end == other.end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// 1-based cursor line and column position inside [AdwSourceView].
///
/// {@category Display}
class AdwTextCursorPosition {
  final int line;
  final int column;

  const AdwTextCursorPosition({
    required this.line,
    required this.column,
  });

  /// Computes 1-based line and column from [text] and [selection].
  static AdwTextCursorPosition fromTextSelection(
    String text,
    TextSelection selection,
  ) {
    final offset =
        selection.isValid ? selection.extentOffset.clamp(0, text.length) : 0;
    int line = 1;
    int lastNewline = -1;
    for (int i = 0; i < offset; i++) {
      if (text.codeUnitAt(i) == 0x0A) {
        line++;
        lastNewline = i;
      }
    }
    final column = offset - lastNewline;
    return AdwTextCursorPosition(line: line, column: column);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdwTextCursorPosition &&
          line == other.line &&
          column == other.column;

  @override
  int get hashCode => Object.hash(line, column);
}

/// Editing controller for [AdwSourceView] supporting search match highlights
/// and an optional custom [syntaxHighlighter].
///
/// {@category Display}
class AdwSourceEditingController extends TextEditingController {
  List<AdwTextMatch> _searchMatches = const [];
  int _activeMatchIndex = -1;

  /// Optional syntax highlighter callback.
  TextSpan Function(BuildContext context, String text, TextStyle baseStyle)?
      syntaxHighlighter;

  AdwSourceEditingController({
    super.text,
    this.syntaxHighlighter,
  });

  List<AdwTextMatch> get searchMatches => _searchMatches;
  int get activeMatchIndex => _activeMatchIndex;

  /// Updates highlighted search matches and notifies listeners.
  void setSearchMatches(
    List<AdwTextMatch> matches, {
    int activeIndex = -1,
  }) {
    _searchMatches = List<AdwTextMatch>.unmodifiable(matches);
    _activeMatchIndex =
        matches.isEmpty ? -1 : activeIndex.clamp(-1, matches.length - 1);
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    final theme = AdwTheme.of(context);
    final bool hasComposing = withComposing &&
        value.composing.isValid &&
        !value.composing.isCollapsed;

    if (_searchMatches.isEmpty && !hasComposing) {
      if (syntaxHighlighter != null) {
        return syntaxHighlighter!(context, text, baseStyle);
      }
      return super.buildTextSpan(
        context: context,
        style: baseStyle,
        withComposing: false,
      );
    }

    final TextSpan rootSpan = syntaxHighlighter != null
        ? syntaxHighlighter!(context, text, baseStyle)
        : TextSpan(style: baseStyle, text: text);

    final overlays = <_SourceSpanOverlay>[];
    if (_searchMatches.isNotEmpty) {
      final matchColor = theme.colors.searchMatchHighlightColor;
      final activeColor = theme.colors.accentColor.withValues(alpha: 0.42);
      int cursor = 0;
      for (int i = 0; i < _searchMatches.length; i++) {
        final m = _searchMatches[i];
        final start = m.start.clamp(0, text.length);
        final end = m.end.clamp(start, text.length);
        if (start < cursor || start == end) continue;
        overlays.add(
          _SourceSpanOverlay(
            start: start,
            end: end,
            backgroundColor: i == _activeMatchIndex ? activeColor : matchColor,
          ),
        );
        cursor = end;
      }
    }
    if (hasComposing) {
      final compStart = value.composing.start.clamp(0, text.length);
      final compEnd = value.composing.end.clamp(compStart, text.length);
      if (compEnd > compStart) {
        overlays.add(
          _SourceSpanOverlay(
            start: compStart,
            end: compEnd,
            underline: true,
          ),
        );
      }
    }

    if (overlays.isEmpty) {
      return rootSpan;
    }

    final leaves = <_SourceSpanLeaf>[];
    void collect(InlineSpan span, TextStyle? inherited) {
      if (span is TextSpan) {
        final effectiveStyle =
            inherited == null ? span.style : inherited.merge(span.style);
        if (span.text != null && span.text!.isNotEmpty) {
          leaves.add(
            _SourceSpanLeaf(
              text: span.text!,
              style: effectiveStyle,
              recognizer: span.recognizer,
            ),
          );
        }
        final spanChildren = span.children;
        if (spanChildren != null) {
          for (final child in spanChildren) {
            collect(child, effectiveStyle);
          }
        }
      }
    }

    collect(rootSpan, null);
    if (leaves.isEmpty) {
      return rootSpan;
    }

    final children = <InlineSpan>[];
    int offset = 0;
    for (final leaf in leaves) {
      final leafStart = offset;
      final leafEnd = offset + leaf.text.length;
      offset = leafEnd;

      final cuts = <int>{leafStart, leafEnd};
      for (final ov in overlays) {
        if (ov.end <= leafStart || ov.start >= leafEnd) continue;
        if (ov.start > leafStart) cuts.add(ov.start);
        if (ov.end < leafEnd) cuts.add(ov.end);
      }
      final sortedCuts = cuts.toList()..sort();

      for (int i = 0; i < sortedCuts.length - 1; i++) {
        final segStart = sortedCuts[i];
        final segEnd = sortedCuts[i + 1];
        if (segEnd <= segStart) continue;
        final segText =
            leaf.text.substring(segStart - leafStart, segEnd - leafStart);
        Color? bg;
        bool underline = false;
        for (final ov in overlays) {
          if (segStart >= ov.start && segEnd <= ov.end) {
            if (ov.backgroundColor != null) bg = ov.backgroundColor;
            if (ov.underline) underline = true;
          }
        }
        TextStyle? segStyle = leaf.style;
        if (bg != null || underline) {
          segStyle = (segStyle ?? baseStyle).copyWith(
            backgroundColor: bg,
            decoration: underline ? TextDecoration.underline : null,
          );
        }
        children.add(
          TextSpan(
            text: segText,
            style: segStyle,
            recognizer: leaf.recognizer,
          ),
        );
      }
    }

    return TextSpan(style: rootSpan.style ?? baseStyle, children: children);
  }
}

class _SourceSpanOverlay {
  final int start;
  final int end;
  final Color? backgroundColor;
  final bool underline;

  const _SourceSpanOverlay({
    required this.start,
    required this.end,
    this.backgroundColor,
    this.underline = false,
  });
}

class _SourceSpanLeaf {
  final String text;
  final TextStyle? style;
  final dynamic recognizer;

  const _SourceSpanLeaf({
    required this.text,
    required this.style,
    required this.recognizer,
  });
}

/// Pure-Dart Libadwaita multiline source/text editor (`GtkSourceView` equivalent).
///
/// Features synchronized line numbers, current-line highlight, optional right
/// margin guide, Tab/Shift+Tab indentation, word wrap toggle, and search match
/// highlighting via [AdwSourceEditingController].
///
/// **Use cases:** Code editors, configuration/JSON/YAML editors, note-taking
/// apps, script runners, or as the core editing surface inside
/// `AdwTextEditorView`.
///
/// ```dart
/// final controller = AdwSourceEditingController(text: 'void main() {}');
/// AdwSourceView(
///   controller: controller,
///   showLineNumbers: true,
///   highlightCurrentLine: true,
/// )
/// ```
///
/// {@category Display}
class AdwSourceView extends StatefulWidget {
  final AdwSourceEditingController? controller;
  final FocusNode? focusNode;
  final UndoHistoryController? undoController;
  final ScrollController? scrollController;
  final double fontSize;
  final bool useMonospaceFont;
  final bool showLineNumbers;
  final bool highlightCurrentLine;
  final bool wordWrap;
  final bool showRightMargin;
  final int rightMarginColumn;
  final bool insertSpacesInsteadOfTabs;
  final int tabWidth;
  final bool readOnly;
  final bool autofocus;
  final EdgeInsetsGeometry padding;
  final ValueChanged<String>? onChanged;
  final ValueChanged<AdwTextCursorPosition>? onCursorPositionChanged;

  const AdwSourceView({
    super.key,
    this.controller,
    this.focusNode,
    this.undoController,
    this.scrollController,
    this.fontSize = 14.0,
    this.useMonospaceFont = true,
    this.showLineNumbers = true,
    this.highlightCurrentLine = true,
    this.wordWrap = true,
    this.showRightMargin = false,
    this.rightMarginColumn = 80,
    this.insertSpacesInsteadOfTabs = true,
    this.tabWidth = 2,
    this.readOnly = false,
    this.autofocus = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
    this.onChanged,
    this.onCursorPositionChanged,
  });

  @override
  State<AdwSourceView> createState() => _AdwSourceViewState();
}

class _AdwSourceViewState extends State<AdwSourceView> {
  AdwSourceEditingController? _internalController;
  FocusNode? _internalFocusNode;
  UndoHistoryController? _internalUndoController;
  ScrollController? _internalScrollController;
  AdwTextCursorPosition _cursorPosition =
      const AdwTextCursorPosition(line: 1, column: 1);

  AdwSourceEditingController get _controller =>
      widget.controller ??
      (_internalController ??= AdwSourceEditingController());

  FocusNode get _focusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  UndoHistoryController get _undoController =>
      widget.undoController ??
      (_internalUndoController ??= UndoHistoryController());

  ScrollController get _scrollController =>
      widget.scrollController ??
      (_internalScrollController ??= ScrollController());

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
    _cursorPosition = AdwTextCursorPosition.fromTextSelection(
      _controller.text,
      _controller.selection,
    );
  }

  @override
  void didUpdateWidget(covariant AdwSourceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _internalController)
          ?.removeListener(_onControllerChanged);
      _controller.addListener(_onControllerChanged);
      _cursorPosition = AdwTextCursorPosition.fromTextSelection(
        _controller.text,
        _controller.selection,
      );
    }
  }

  @override
  void dispose() {
    (widget.controller ?? _internalController)
        ?.removeListener(_onControllerChanged);
    _internalController?.dispose();
    _internalFocusNode?.dispose();
    _internalUndoController?.dispose();
    _internalScrollController?.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final nextPos = AdwTextCursorPosition.fromTextSelection(
      _controller.text,
      _controller.selection,
    );
    if (nextPos != _cursorPosition) {
      setState(() {
        _cursorPosition = nextPos;
      });
      widget.onCursorPositionChanged?.call(nextPos);
    } else if (mounted) {
      setState(() {});
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (widget.readOnly) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed || hw.isAltPressed || hw.isMetaPressed) {
      return KeyEventResult.ignored;
    }

    final value = _controller.value;
    // Let active IME composition (IBus/Fcitx/CJK) handle Tab for candidate selection.
    if (value.composing.isValid && !value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final selection = value.selection;
    if (!selection.isValid) return KeyEventResult.ignored;

    final isShift = hw.isShiftPressed;
    final text = value.text;

    if (isShift) {
      final lineStart = selection.start <= 0
          ? 0
          : text.lastIndexOf('\n', selection.start - 1) + 1;
      int removeCount = 0;
      if (lineStart < text.length && text[lineStart] == '\t') {
        removeCount = 1;
      } else {
        while (removeCount < widget.tabWidth &&
            lineStart + removeCount < text.length &&
            text[lineStart + removeCount] == ' ') {
          removeCount++;
        }
      }
      if (removeCount > 0) {
        final nextText =
            text.replaceRange(lineStart, lineStart + removeCount, '');
        final nextStart = math.max(lineStart, selection.start - removeCount);
        final nextEnd = math.max(lineStart, selection.end - removeCount);
        _controller.value = TextEditingValue(
          text: nextText,
          selection:
              TextSelection(baseOffset: nextStart, extentOffset: nextEnd),
        );
        widget.onChanged?.call(nextText);
      }
      return KeyEventResult.handled;
    }

    final indent =
        widget.insertSpacesInsteadOfTabs ? ' ' * widget.tabWidth : '\t';
    final nextText = text.replaceRange(selection.start, selection.end, indent);
    final nextOffset = selection.start + indent.length;
    _controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    widget.onChanged?.call(nextText);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final baseStyle = (widget.useMonospaceFont
            ? theme.typography.code
            : theme.typography.body)
        .copyWith(
      fontSize: widget.fontSize,
      height: 1.5,
      color: theme.colors.windowForeground,
    );

    final lines = _controller.text.split('\n');
    final lineCount = math.max(1, lines.length);
    final lineDigits = lineCount.toString().length;
    final gutterWidth =
        math.max(36.0, lineDigits * (widget.fontSize * 0.65) + 20.0);
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final resolvedPadding = widget.padding.resolve(textDirection);

    final editorCore = Stack(
      children: [
        if (widget.showRightMargin)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _RightMarginPainter(
                  column: widget.rightMarginColumn,
                  charWidth: widget.fontSize * 0.6,
                  leftInset: resolvedPadding.left,
                  color: theme.colors.borderColor,
                ),
              ),
            ),
          ),
        Padding(
          padding: resolvedPadding,
          child: AdwEditableText(
            controller: _controller,
            focusNode: _focusNode,
            undoController: _undoController,
            style: baseStyle,
            cursorColor: theme.colors.accentColor,
            backgroundCursorColor: theme.colors.windowBackground,
            selectionColor: theme.colors.accentColor.withValues(alpha: 0.28),
            maxLines: null,
            minLines: null,
            readOnly: widget.readOnly,
            autofocus: widget.autofocus,
            onChanged: widget.onChanged,
          ),
        ),
      ],
    );

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleKeyEvent,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (!_focusNode.hasFocus) {
            _focusNode.requestFocus();
          }
        },
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: theme.colors.viewBackground,
          child: LayoutBuilder(
            builder: (context, viewportConstraints) {
              final double maxViewportWidth =
                  viewportConstraints.maxWidth.isFinite
                      ? viewportConstraints.maxWidth
                      : 600.0;
              final double minViewportHeight =
                  viewportConstraints.maxHeight.isFinite
                      ? viewportConstraints.maxHeight
                      : 0.0;
              final availableEditorWidth = math.max(
                100.0,
                maxViewportWidth - (widget.showLineNumbers ? gutterWidth : 0.0),
              );
              double contentWidth = availableEditorWidth;
              List<double>? wrappedLineHeights;
              if (!widget.wordWrap) {
                String longest = '';
                for (final line in lines) {
                  if (line.length > longest.length) {
                    longest = line;
                  }
                }
                final tp = TextPainter(
                  text: TextSpan(text: longest, style: baseStyle),
                  textDirection: textDirection,
                  textScaler: textScaler,
                  maxLines: 1,
                );
                late final double measuredWidth;
                try {
                  tp.layout();
                  measuredWidth = tp.width;
                } finally {
                  tp.dispose();
                }
                contentWidth = math.max(
                  availableEditorWidth,
                  measuredWidth + resolvedPadding.horizontal + 96.0,
                );
              } else if (widget.showLineNumbers) {
                // EditableText reserves cursorWidth + caretGap (~3px) from its layout width.
                final double wrapWidth = math.max(
                  1.0,
                  availableEditorWidth - resolvedPadding.horizontal - 3.0,
                );
                final tp = TextPainter(
                  textDirection: textDirection,
                  textScaler: textScaler,
                );
                try {
                  wrappedLineHeights = List<double>.generate(lineCount, (i) {
                    final lineText = i < lines.length ? lines[i] : '';
                    tp.text = TextSpan(
                      text: lineText.isEmpty ? ' ' : lineText,
                      style: baseStyle,
                    );
                    tp.layout(maxWidth: wrapWidth);
                    return tp.height;
                  });
                } finally {
                  tp.dispose();
                }
              }

              final editorArea = widget.wordWrap
                  ? editorCore
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: contentWidth,
                        child: editorCore,
                      ),
                    );

              return AdwScrollbar(
                controller: _scrollController,
                axisDirection: AxisDirection.down,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: minViewportHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.showLineNumbers)
                            Container(
                              width: gutterWidth,
                              padding: EdgeInsets.only(
                                top: resolvedPadding.top,
                                bottom: resolvedPadding.bottom,
                                right: 10.0,
                                left: 6.0,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colors.windowBackground
                                    .withValues(alpha: 0.45),
                                border: Border(
                                  right: BorderSide(
                                    color: theme.colors.borderColor,
                                    width: 1.0,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children:
                                    List<Widget>.generate(lineCount, (index) {
                                  final lineNumber = index + 1;
                                  final isCurrent =
                                      widget.highlightCurrentLine &&
                                          lineNumber == _cursorPosition.line;
                                  final label = Text(
                                    '$lineNumber',
                                    style: baseStyle.copyWith(
                                      color: isCurrent
                                          ? theme.colors.windowForeground
                                          : theme.colors.secondaryForeground,
                                      fontWeight: isCurrent
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                    ),
                                  );
                                  if (wrappedLineHeights != null) {
                                    return SizedBox(
                                      height: wrappedLineHeights[index],
                                      child: Align(
                                        alignment: AlignmentDirectional.topEnd,
                                        child: label,
                                      ),
                                    );
                                  }
                                  return label;
                                }),
                              ),
                            ),
                          Expanded(child: editorArea),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RightMarginPainter extends CustomPainter {
  final int column;
  final double charWidth;
  final double leftInset;
  final Color color;

  const _RightMarginPainter({
    required this.column,
    required this.charWidth,
    required this.leftInset,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final x = leftInset + (column * charWidth);
    if (x <= 0 || x >= size.width) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
  }

  @override
  bool shouldRepaint(covariant _RightMarginPainter oldDelegate) {
    return column != oldDelegate.column ||
        charWidth != oldDelegate.charWidth ||
        leftInset != oldDelegate.leftInset ||
        color != oldDelegate.color;
  }
}
