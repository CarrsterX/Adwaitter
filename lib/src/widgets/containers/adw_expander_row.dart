import 'dart:math' as math;
import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import 'adw_preferences_group.dart';
import '../controls/adw_switch.dart';

/// An expandable preference row with collapsible nested children (`AdwExpanderRow`).
///
/// Follows the GNOME Libadwaita Expander Row pattern:
/// * Interactive header displaying [title], [subtitle], [prefix], and optional
///   action [suffix].
/// * Smooth animated chevron rotation indicating expansion state.
/// * Optional enable switch ([showEnableSwitch]) controlling row interactivity
///   and expansion.
/// * Fluid accordion expand/collapse transition with internal 1px hairline
///   dividers.
///
/// ```dart
/// AdwExpanderRow(
///   title: const Text('Advanced Options'),
///   subtitle: const Text('Show extra configuration rows'),
///   children: const [
///     AdwActionRow(title: Text('Sub-option 1')),
///     AdwActionRow(title: Text('Sub-option 2')),
///   ],
/// )
/// ```
///
/// See also:
///
/// * [AdwActionRow], for non-expandable rows.
/// * [AdwPreferencesGroup], the standard container for expander rows.
///
/// {@category Containers}
class AdwExpanderRow extends StatefulWidget {
  /// The primary label displayed on the row header.
  final Widget title;

  /// An optional descriptive subtitle displayed below [title].
  final Widget? subtitle;

  /// An optional widget placed before the title (e.g. symbolic icon).
  final Widget? prefix;

  /// Alias for [prefix] adhering to standard Flutter conventions.
  final Widget? leading;

  /// An optional action widget placed before the switch and expander chevron.
  final Widget? suffix;

  /// Alias for [suffix] adhering to standard Flutter conventions.
  final Widget? trailing;

  /// The list of nested child preference rows revealed when expanded.
  final List<Widget> children;

  /// Explicit controlled expansion state. When non-null, overrides internal state.
  final bool? expanded;

  /// Initial expansion state when [expanded] is omitted.
  final bool initialExpanded;

  /// Whether to display an integrated enable [AdwSwitch] on the header.
  final bool showEnableSwitch;

  /// Whether the row is enabled and interactive.
  final bool enabled;

  /// Whether the user is permitted to toggle the expansion state.
  final bool enableExpansion;

  /// Called when the enabled state changes via the integrated switch.
  final ValueChanged<bool>? onEnabledChanged;

  /// Called when the expansion state changes.
  final ValueChanged<bool>? onExpandedChanged;

  /// Padding applied to the header row.
  final EdgeInsetsGeometry padding;

  /// Creates an expandable Libadwaita preference row.
  const AdwExpanderRow({
    super.key,
    required this.title,
    this.subtitle,
    this.prefix,
    this.leading,
    this.suffix,
    this.trailing,
    this.children = const <Widget>[],
    this.expanded,
    this.initialExpanded = false,
    this.showEnableSwitch = false,
    this.enabled = true,
    this.enableExpansion = true,
    this.onEnabledChanged,
    this.onExpandedChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  Widget? get effectivePrefix => prefix ?? leading;
  Widget? get effectiveSuffix => suffix ?? trailing;

  @override
  State<AdwExpanderRow> createState() => _AdwExpanderRowState();
}

class _AdwExpanderRowState extends State<AdwExpanderRow>
    with SingleTickerProviderStateMixin {
  late bool _isExpanded;
  late bool _isEnabled;
  bool _isHovered = false;
  bool _isFocused = false;
  final FocusNode _rowFocusNode = FocusNode(debugLabel: 'AdwExpanderRow');

  late final AnimationController _animController;
  late final CurvedAnimation _expandAnimation;

  @override
  void initState() {
    super.initState();
    _isEnabled = widget.enabled;
    _isExpanded =
        _isEnabled ? (widget.expanded ?? widget.initialExpanded) : false;

    _animController = AnimationController(
      vsync: this,
      duration: AdwCurves.resolveGlobal(AdwCurves.normalDuration),
      value: _isExpanded ? 1.0 : 0.0,
    );

    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: AdwCurves.standard,
    );
  }

  void _syncExpandAnimation() {
    final duration = AdwCurves.resolve(context, AdwCurves.normalDuration);
    _animController.duration = duration;
    if (_isExpanded) {
      if (duration == Duration.zero) {
        _animController.value = 1.0;
      } else {
        _animController.forward();
      }
    } else {
      if (duration == Duration.zero) {
        _animController.value = 0.0;
      } else {
        _animController.reverse();
      }
    }
  }

  @override
  void didUpdateWidget(covariant AdwExpanderRow oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.enabled != oldWidget.enabled) {
      _isEnabled = widget.enabled;
      if (!_isEnabled && _isExpanded) {
        _isExpanded = false;
        _syncExpandAnimation();
      }
    }

    if (widget.expanded != null) {
      final targetExpanded = _isEnabled ? widget.expanded! : false;
      if (targetExpanded != _isExpanded) {
        _isExpanded = targetExpanded;
        _syncExpandAnimation();
      }
    }
  }

  @override
  void dispose() {
    _rowFocusNode.dispose();
    _expandAnimation.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    if (!_isEnabled || !widget.enableExpansion) return;
    final nextExpanded = !_isExpanded;
    if (widget.expanded == null) {
      setState(() {
        _isExpanded = nextExpanded;
        _syncExpandAnimation();
      });
    }
    widget.onExpandedChanged?.call(nextExpanded);
  }

  void _toggleEnabled(bool value) {
    final shouldCollapse = !value && _isExpanded;
    setState(() {
      _isEnabled = value;
      if (shouldCollapse) {
        _isExpanded = false;
        _syncExpandAnimation();
      }
    });
    widget.onEnabledChanged?.call(value);
    if (shouldCollapse) {
      widget.onExpandedChanged?.call(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final prefixWidget = widget.effectivePrefix;
    final suffixWidget = widget.effectiveSuffix;
    final canExpand = _isEnabled && widget.enableExpansion;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Interactive Expander Header Row
        Semantics(
          button: canExpand,
          expanded: _isExpanded,
          enabled: true,
          onTap: canExpand ? _toggleExpanded : null,
          child: FocusableActionDetector(
            focusNode: _rowFocusNode,
            enabled: true,
            mouseCursor:
                canExpand ? SystemMouseCursors.click : SystemMouseCursors.basic,
            onShowHoverHighlight: (hovered) {
              if (_isHovered != hovered) setState(() => _isHovered = hovered);
            },
            onShowFocusHighlight: (focused) {
              final next = focused && _rowFocusNode.hasPrimaryFocus;
              if (_isFocused != next) setState(() => _isFocused = next);
            },
            onFocusChange: (_) {
              final next = _rowFocusNode.hasPrimaryFocus &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional;
              if (_isFocused != next) setState(() => _isFocused = next);
            },
            actions: canExpand
                ? <Type, Action<Intent>>{
                    ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) {
                        _toggleExpanded();
                        return null;
                      },
                    ),
                  }
                : const <Type, Action<Intent>>{},
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _rowFocusNode.requestFocus();
                _toggleExpanded();
              },
              child: AnimatedContainer(
                duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
                curve: AdwCurves.standard,
                constraints:
                    const BoxConstraints(minHeight: AdwMetrics.rowMinHeight),
                color: (_isHovered || _isFocused) && canExpand
                    ? theme.colors.hoverBackground
                    : const Color(0x00000000),
                foregroundDecoration: _isFocused
                    ? BoxDecoration(
                        borderRadius: () {
                          final rowRadius =
                              AdwGroupRowShape.borderRadiusOf(context);
                          return _isExpanded
                              ? BorderRadius.only(
                                  topLeft: rowRadius.topLeft,
                                  topRight: rowRadius.topRight,
                                )
                              : rowRadius;
                        }(),
                        border: Border.all(
                          color: theme.colors.focusBorderColor,
                          width: 2.0,
                        ),
                      )
                    : null,
                padding: widget.padding,
                child: Row(
                  children: [
                    if (prefixWidget != null) ...[
                      IconTheme(
                        data: IconThemeData(
                          color: theme.colors.windowForeground,
                          size: AdwMetrics.iconSizeMedium,
                        ),
                        child: prefixWidget,
                      ),
                      const SizedBox(width: AdwMetrics.spacingMedium),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DefaultTextStyle(
                            style: theme.typography.body.copyWith(
                              color: theme.colors.windowForeground,
                            ),
                            child: widget.title,
                          ),
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: 2),
                            DefaultTextStyle(
                              style: theme.typography.subtitle.copyWith(
                                color: theme.colors.secondaryForeground,
                              ),
                              child: widget.subtitle!,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (suffixWidget != null) ...[
                      const SizedBox(width: AdwMetrics.spacingMedium),
                      suffixWidget,
                    ],
                    if (widget.showEnableSwitch) ...[
                      const SizedBox(width: AdwMetrics.spacingMedium),
                      GestureDetector(
                        // Prevent switch taps from bubbling up to row expansion
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        child: AdwSwitch(
                          value: _isEnabled,
                          onChanged: _toggleEnabled,
                        ),
                      ),
                    ],
                    const SizedBox(width: AdwMetrics.spacingMedium),
                    AnimatedBuilder(
                      animation: _expandAnimation,
                      builder: (context, child) {
                        return Transform.rotate(
                          angle: -_expandAnimation.value * math.pi,
                          child: _ExpanderChevron(
                            color: !canExpand
                                ? theme.colors.expanderChevronColor
                                    .withValues(alpha: 0.3)
                                : (_isExpanded
                                    ? theme.colors.expanderChevronExpandedColor
                                    : theme.colors.expanderChevronColor),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Collapsible nested children container
        ClipRect(
          child: SizeTransition(
            sizeFactor: _expandAnimation,
            alignment: const AlignmentDirectional(-1.0, -1.0),
            child: IgnorePointer(
              ignoring: !_isExpanded,
              child: ExcludeFocus(
                excluding: !_isExpanded,
                child: ExcludeSemantics(
                  excluding: !_isExpanded,
                  child: ColoredBox(
                    color: theme.colors.windowBackground,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (int i = 0; i < widget.children.length; i++) ...[
                          const SizedBox(height: 1),
                          ColoredBox(
                            color: theme.colors.expanderRowSubBackground,
                            child: widget.children[i],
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
      ],
    );
  }
}

/// Native vector chevron painter for [AdwExpanderRow] matching GNOME's pan-down icon.
class _ExpanderChevron extends StatelessWidget {
  final Color color;

  const _ExpanderChevron({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 16,
      child: CustomPaint(
        painter: AdwChevronPainter(
          direction: AdwGlyphDirection.down,
          strokeWidth: 1.8,
          color: color,
        ),
      ),
    );
  }
}
