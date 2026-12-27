part of 'adw_tab_view.dart';

/// Horizontal tab bar widget (`AdwTabBar`) paired with an [AdwTabViewController].
///
/// Follows upstream Libadwaita CSS (`tabbar`, `tabbox`, `tab`):
/// - Pinned tabs compact on the left, unpinned tabs expanding to fill space.
/// - `tabbar tabbox { padding-top: 6px; padding-bottom: 6px; min-height: 34px; }`
/// - `tabbar tab { min-height: 26px; padding: 4px; border-radius: 9px; }`
/// - Middle-click to close, drag horizontally to reorder, drag vertically out
///   of the bar to detach into a new window (`controller.onCreateWindow`).
///
/// See also:
///
/// * [AdwTabView], which renders the selected tab's content.
/// * [AdwTabOverview], the grid overview of all open tabs.
///
/// {@category Navigation}
class AdwTabBar extends StatefulWidget {
  /// Controller synchronized with the paired [AdwTabView].
  final AdwTabViewController controller;

  /// Optional widget placed before the tab strip.
  final Widget? startActionWidget;

  /// Optional widget placed after the tab strip (e.g. a new-tab button).
  final Widget? endActionWidget;

  /// Whether to hide the tab bar automatically when only one unpinned tab is
  /// open. Defaults to `true`.
  final bool autohide;

  /// Whether tabs expand equally to fill available width. Defaults to `true`.
  final bool expandTabs;

  /// Whether close buttons appear on the leading edge of each tab. Defaults to `false`.
  final bool inverted;

  /// Whether to render using inline flat header styling. Defaults to `true`.
  final bool isInline;

  /// Optional callback invoked when a tab is right-clicked.
  final AdwTabContextMenuCallback? onContextMenu;

  /// Creates a Libadwaita interactive tab bar.
  const AdwTabBar({
    super.key,
    required this.controller,
    this.startActionWidget,
    this.endActionWidget,
    this.autohide = true,
    this.expandTabs = true,
    this.inverted = false,
    this.isInline = true,
    this.onContextMenu,
  });

  @override
  State<AdwTabBar> createState() => _AdwTabBarState();
}

class _AdwTabBarState extends State<AdwTabBar> {
  AdwTabPage? _hoveredPage;
  AdwTabPage? _draggingPage;
  double _dragAccumulatedDx = 0.0;
  double _dragStartGlobalY = 0.0;
  bool _detachedDuringDrag = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final duration = AdwCurves.resolve(context, AdwCurves.normalDuration);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final pinned = widget.controller.pinnedPages;
        final unpinned = widget.controller.unpinnedPages;
        final total = pinned.length + unpinned.length;
        final shouldShow = !widget.autohide || total > 1 || pinned.isNotEmpty;
        final isSingleTab = total == 1 && pinned.isEmpty;

        return DecoratedBox(
          decoration: widget.isInline || !shouldShow
              ? const BoxDecoration()
              : BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: theme.colors.tabBarShadowColor,
                      blurRadius: 0,
                      spreadRadius: 0,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
          child: ClipRect(
            child: AnimatedAlign(
              duration: duration,
              curve: AdwCurves.standard,
              alignment: Alignment.topCenter,
              heightFactor: shouldShow ? 1.0 : 0.0,
              child: IgnorePointer(
                ignoring: !shouldShow,
                child: ExcludeFocus(
                  excluding: !shouldShow,
                  child: ExcludeSemantics(
                    excluding: !shouldShow,
                    child: Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: 40),
                      decoration: widget.isInline
                          ? null
                          : BoxDecoration(
                              color: theme.colors.headerBarBackground,
                              border: theme.colors.isHighContrast
                                  ? Border(
                                      bottom: BorderSide(
                                        color: theme.colors.borderColor,
                                        width: 1.0,
                                      ),
                                    )
                                  : null,
                            ),
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (widget.startActionWidget != null)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 5),
                              child: widget.startActionWidget!,
                            ),
                          // Pinned tabs box
                          if (pinned.isNotEmpty) ...[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (int i = 0; i < pinned.length; i++) ...[
                                  if (i > 0)
                                    _buildTabSeparator(
                                      theme: theme,
                                      leftPage: pinned[i - 1],
                                      rightPage: pinned[i],
                                    ),
                                  _AdwTabItem(
                                    key: ValueKey<Key>(pinned[i].pageKey),
                                    page: pinned[i],
                                    isSelected:
                                        widget.controller.selectedPage ==
                                            pinned[i],
                                    isSingleTab: false,
                                    inverted: widget.inverted,
                                    onSelect: () =>
                                        widget.controller.selectPage(pinned[i]),
                                    onClose: () =>
                                        widget.controller.closePage(pinned[i]),
                                    onIndicatorTap: () => widget
                                        .controller.onIndicatorActivated
                                        ?.call(pinned[i]),
                                    onHoverChanged: (hovered) => setState(() {
                                      if (hovered) {
                                        _hoveredPage = pinned[i];
                                      } else if (_hoveredPage == pinned[i]) {
                                        _hoveredPage = null;
                                      }
                                    }),
                                    onContextMenu: widget.onContextMenu != null
                                        ? (pos) => widget.onContextMenu!(
                                              context,
                                              pinned[i],
                                              pos,
                                            )
                                        : null,
                                  ),
                                ],
                              ],
                            ),
                            if (unpinned.isNotEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                child: _buildTabSeparator(
                                  theme: theme,
                                  leftPage: pinned.last,
                                  rightPage: unpinned.first,
                                ),
                              ),
                          ],
                          // Unpinned tabs box
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                if (unpinned.isEmpty) {
                                  return const SizedBox(height: 34);
                                }
                                final count = unpinned.length;
                                final double rawTabWidth =
                                    (constraints.maxWidth - (count - 1) * 3.0) /
                                        count;
                                final bool needsScroll = rawTabWidth < 130.0;
                                final double tabWidth = widget.expandTabs
                                    ? rawTabWidth.clamp(130.0, 2000.0)
                                    : rawTabWidth.clamp(130.0, 240.0);

                                final tabRow = Row(
                                  mainAxisSize:
                                      widget.expandTabs && !needsScroll
                                          ? MainAxisSize.max
                                          : MainAxisSize.min,
                                  children: [
                                    for (int i = 0;
                                        i < unpinned.length;
                                        i++) ...[
                                      if (i > 0)
                                        _buildTabSeparator(
                                          theme: theme,
                                          leftPage: unpinned[i - 1],
                                          rightPage: unpinned[i],
                                        ),
                                      if (widget.expandTabs && !needsScroll)
                                        Expanded(
                                          key: ValueKey<Key>(
                                              unpinned[i].pageKey),
                                          child: _buildDraggableUnpinnedTab(
                                            context: context,
                                            page: unpinned[i],
                                            index: i,
                                            tabWidth: tabWidth,
                                            isSingleTab: isSingleTab,
                                          ),
                                        )
                                      else
                                        SizedBox(
                                          key: ValueKey<Key>(
                                              unpinned[i].pageKey),
                                          width: tabWidth,
                                          child: _buildDraggableUnpinnedTab(
                                            context: context,
                                            page: unpinned[i],
                                            index: i,
                                            tabWidth: tabWidth,
                                            isSingleTab: isSingleTab,
                                          ),
                                        ),
                                    ],
                                  ],
                                );

                                if (needsScroll) {
                                  return SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: tabRow,
                                  );
                                }
                                return tabRow;
                              },
                            ),
                          ),
                          if (widget.endActionWidget != null)
                            Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(start: 5),
                              child: widget.endActionWidget!,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabSeparator({
    required AdwThemeData theme,
    required AdwTabPage leftPage,
    required AdwTabPage rightPage,
  }) {
    final selected = widget.controller.selectedPage;
    final bool hidden = selected == leftPage ||
        selected == rightPage ||
        _hoveredPage == leftPage ||
        _hoveredPage == rightPage ||
        _draggingPage == leftPage ||
        _draggingPage == rightPage;
    return AnimatedOpacity(
      duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
      opacity: hidden ? 0.0 : 1.0,
      child: Container(
        width: 1,
        height: 28,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        color: theme.colors.borderColor,
      ),
    );
  }

  Widget _buildDraggableUnpinnedTab({
    required BuildContext context,
    required AdwTabPage page,
    required int index,
    required double tabWidth,
    required bool isSingleTab,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) {
        _draggingPage = page;
        _dragAccumulatedDx = 0.0;
        _dragStartGlobalY = details.globalPosition.dy;
        _detachedDuringDrag = false;
        widget.controller.selectPage(page);
      },
      onPanUpdate: (details) {
        if (_draggingPage != page || _detachedDuringDrag) return;
        final dyFromBar = (details.globalPosition.dy - _dragStartGlobalY).abs();
        if (dyFromBar > 52.0 &&
            widget.controller.nPages > 1 &&
            widget.controller.onCreateWindow != null) {
          _detachedDuringDrag = true;
          final targetController = widget.controller.onCreateWindow!(page);
          if (targetController != null) {
            widget.controller.transferPage(page, targetController);
          }
          return;
        }
        _dragAccumulatedDx += details.delta.dx;
        final step = math.max(80.0, tabWidth * 0.65);
        if (_dragAccumulatedDx.abs() >= step) {
          final isRtl = Directionality.of(context) == TextDirection.rtl;
          final rawDeltaIdx = _dragAccumulatedDx > 0 ? 1 : -1;
          final deltaIdx = isRtl ? -rawDeltaIdx : rawDeltaIdx;
          final currentIdx = widget.controller.pages.indexOf(page);
          if (currentIdx != -1) {
            final moved =
                widget.controller.reorderPage(page, currentIdx + deltaIdx);
            if (moved) {
              _dragAccumulatedDx = 0.0;
            }
          }
        }
      },
      onPanEnd: (_) {
        if (_draggingPage == page) {
          setState(() {
            _draggingPage = null;
            _dragAccumulatedDx = 0.0;
            _detachedDuringDrag = false;
          });
        }
      },
      onPanCancel: () {
        if (_draggingPage == page) {
          setState(() {
            _draggingPage = null;
            _dragAccumulatedDx = 0.0;
            _detachedDuringDrag = false;
          });
        }
      },
      child: _AdwTabItem(
        page: page,
        isSelected: widget.controller.selectedPage == page,
        isSingleTab: isSingleTab,
        inverted: widget.inverted,
        onSelect: () => widget.controller.selectPage(page),
        onClose: () => widget.controller.closePage(page),
        onIndicatorTap: () =>
            widget.controller.onIndicatorActivated?.call(page),
        onHoverChanged: (hovered) => setState(() {
          if (hovered) {
            _hoveredPage = page;
          } else if (_hoveredPage == page) {
            _hoveredPage = null;
          }
        }),
        onContextMenu: widget.onContextMenu != null
            ? (pos) => widget.onContextMenu!(context, page, pos)
            : null,
      ),
    );
  }
}

class _AdwTabItem extends StatefulWidget {
  final AdwTabPage page;
  final bool isSelected;
  final bool isSingleTab;
  final bool inverted;
  final VoidCallback onSelect;
  final VoidCallback onClose;
  final VoidCallback? onIndicatorTap;
  final ValueChanged<bool>? onHoverChanged;
  final void Function(Offset globalPosition)? onContextMenu;

  const _AdwTabItem({
    super.key,
    required this.page,
    required this.isSelected,
    required this.isSingleTab,
    required this.inverted,
    required this.onSelect,
    required this.onClose,
    this.onIndicatorTap,
    this.onHoverChanged,
    this.onContextMenu,
  });

  @override
  State<_AdwTabItem> createState() => _AdwTabItemState();
}

class _AdwTabItemState extends State<_AdwTabItem> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final fg = theme.colors.windowForeground;

    return ListenableBuilder(
      listenable: widget.page,
      builder: (context, _) {
        final bool isHighlighted = _isHovered || _isFocused;
        final Color bg;
        if (widget.isSingleTab) {
          bg =
              _isFocused ? fg.withValues(alpha: 0.07) : const Color(0x00000000);
        } else if (_isPressed) {
          bg = fg.withValues(alpha: widget.isSelected ? 0.19 : 0.16);
        } else if (widget.isSelected) {
          bg = fg.withValues(alpha: isHighlighted ? 0.13 : 0.10);
        } else if (isHighlighted) {
          bg = fg.withValues(alpha: 0.07);
        } else {
          bg = const Color(0x00000000);
        }

        final showClose = !widget.page.pinned &&
            (_isHovered || _isFocused || widget.isSelected);

        final tabBody = Listener(
          onPointerDown: (event) {
            if (event.buttons == kMiddleMouseButton && !widget.page.pinned) {
              widget.onClose();
            } else if (event.buttons == kSecondaryMouseButton) {
              widget.onContextMenu?.call(event.position);
            }
          },
          child: Semantics(
            button: true,
            selected: widget.isSelected,
            label: widget.page.title,
            onTap: widget.onSelect,
            child: FocusableActionDetector(
              mouseCursor: SystemMouseCursors.click,
              onShowHoverHighlight: (hovered) {
                if (_isHovered != hovered) {
                  setState(() {
                    _isHovered = hovered;
                    if (!hovered) _isPressed = false;
                  });
                  widget.onHoverChanged?.call(hovered);
                }
              },
              onShowFocusHighlight: (focused) {
                if (_isFocused != focused) {
                  setState(() => _isFocused = focused);
                }
              },
              actions: <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onSelect();
                    return null;
                  },
                ),
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _isPressed = true),
                onTapUp: (_) => setState(() => _isPressed = false),
                onTapCancel: () => setState(() => _isPressed = false),
                onTap: widget.onSelect,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration:
                          AdwCurves.resolve(context, AdwCurves.shortDuration),
                      curve: AdwCurves.standard,
                      constraints: BoxConstraints(
                        minHeight: 34,
                        minWidth: widget.page.pinned ? 36 : 80,
                      ),
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius:
                            BorderRadius.circular(AdwMetrics.buttonRadius),
                        border: (theme.colors.isHighContrast &&
                                (widget.isSelected || _isHovered))
                            ? Border.all(
                                color: theme.colors.borderColor,
                                width: 1.0,
                              )
                            : null,
                      ),
                      foregroundDecoration: _isFocused
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                  AdwMetrics.buttonRadius),
                              border: Border.all(
                                color: theme.colors.focusBorderColor,
                                width: 2.0,
                              ),
                            )
                          : null,
                      child: widget.page.pinned
                          ? _buildPinnedContent(fg)
                          : _buildUnpinnedContent(theme, fg, showClose),
                    ),
                    if (widget.page.needsAttention)
                      Positioned(
                        left: 6,
                        right: 6,
                        bottom: 0,
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            color: theme.colors.accentColor
                                .withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        final tooltip = widget.page.tooltip;
        if (tooltip != null && tooltip.isNotEmpty) {
          return AdwTooltip(message: tooltip, child: tabBody);
        }
        return tabBody;
      },
    );
  }

  Widget _buildPinnedContent(Color fg) {
    Widget content;
    if (widget.page.loading) {
      content = AdwSpinner(size: 14, color: fg);
    } else if (widget.page.indicatorIcon != null) {
      content = _buildIndicatorWidget(fg);
    } else if (widget.page.icon != null) {
      content = IconTheme(
        data: IconThemeData(size: 16, color: fg),
        child: widget.page.icon!,
      );
    } else {
      content = Text(
        widget.page.title.isEmpty ? '•' : widget.page.title.characters.first,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      );
    }
    return SizedBox(
      width: 28,
      height: 24,
      child: Center(child: content),
    );
  }

  Widget _buildUnpinnedContent(
    AdwThemeData theme,
    Color fg,
    bool showClose,
  ) {
    final Widget? leadingIcon;
    if (widget.page.loading) {
      leadingIcon = AdwSpinner(size: 14, color: fg);
    } else if (widget.page.icon != null) {
      leadingIcon = IconTheme(
        data: IconThemeData(size: 16, color: fg),
        child: widget.page.icon!,
      );
    } else {
      leadingIcon = null;
    }

    final Widget? indicator =
        widget.page.indicatorIcon != null ? _buildIndicatorWidget(fg) : null;

    final Widget closeSlot = SizedBox(
      width: 24,
      height: 24,
      child: showClose
          ? _TabCircleIconButton(
              onTap: widget.onClose,
              child: CustomPaint(
                size: const Size(12, 12),
                painter: AdwCloseGlyphPainter(
                  strokeWidth: 1.8,
                  color: fg,
                ),
              ),
            )
          : null,
    );

    final Widget leadingSlot = SizedBox(
      width: 24,
      height: 24,
      child: Center(
        child: widget.inverted
            ? closeSlot
            : (indicator ?? const SizedBox.shrink()),
      ),
    );

    final Widget trailingSlot = SizedBox(
      width: 24,
      height: 24,
      child: Center(
        child: widget.inverted
            ? (indicator ?? const SizedBox.shrink())
            : closeSlot,
      ),
    );

    return Row(
      children: [
        leadingSlot,
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (leadingIcon != null) ...[
                    leadingIcon,
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      widget.page.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.typography.body.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w400,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        trailingSlot,
      ],
    );
  }

  Widget _buildIndicatorWidget(Color fg) {
    final icon = IconTheme(
      data: IconThemeData(size: 16, color: fg),
      child: widget.page.indicatorIcon!,
    );
    final Widget result = !widget.page.indicatorActivates
        ? SizedBox(width: 24, height: 24, child: Center(child: icon))
        : _TabCircleIconButton(
            onTap: widget.onIndicatorTap,
            child: icon,
          );
    final indicatorTooltip = widget.page.indicatorTooltip;
    if (indicatorTooltip != null && indicatorTooltip.isNotEmpty) {
      return AdwTooltip(message: indicatorTooltip, child: result);
    }
    return result;
  }
}

class _TabCircleIconButton extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  final Color? backgroundColor;
  final double size;

  const _TabCircleIconButton({
    required this.onTap,
    required this.child,
    this.backgroundColor,
    this.size = 24.0,
  });

  @override
  State<_TabCircleIconButton> createState() => _TabCircleIconButtonState();
}

class _TabCircleIconButtonState extends State<_TabCircleIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final fg = AdwTheme.of(context).colors.windowForeground;
    final Color bg;
    if (widget.backgroundColor != null) {
      if (_pressed) {
        bg = Color.alphaBlend(
            fg.withValues(alpha: 0.20), widget.backgroundColor!);
      } else if (_hovered) {
        bg = Color.alphaBlend(
            fg.withValues(alpha: 0.10), widget.backgroundColor!);
      } else {
        bg = widget.backgroundColor!;
      }
    } else {
      if (_pressed) {
        bg = fg.withValues(alpha: 0.19);
      } else if (_hovered) {
        bg = fg.withValues(alpha: 0.10);
      } else {
        bg = const Color(0x00000000);
      }
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Companion header bar button (`AdwTabButton`) displaying the current open
/// tab count inside `adw-tab-counter-symbolic` and an optional attention badge.
///
/// {@category Navigation}
class AdwTabButton extends StatelessWidget {
  /// Controller whose open tab count and attention state are displayed.
  final AdwTabViewController controller;

  /// Callback invoked when the button is pressed (typically opens [AdwTabOverview]).
  /// When `null`, the button is disabled.
  final VoidCallback? onPressed;

  /// Creates a Libadwaita tab counter button.
  const AdwTabButton({
    super.key,
    required this.controller,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final fg = theme.colors.windowForeground;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final count = controller.nPages;
        final isSmall = count >= 10;
        final labelText = count > 99 ? '∞' : '$count';
        final needsAttention = controller.anyNeedsAttention;

        return AdwButton.flat(
          width: 34,
          height: 34,
          padding: EdgeInsets.zero,
          onPressed: onPressed,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(16, 16),
                painter: _TabCounterFramePainter(color: fg),
              ),
              Text(
                labelText,
                style: TextStyle(
                  fontFamily: theme.typography.body.fontFamily,
                  fontSize: isSmall ? 8.0 : 10.5,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  color: fg,
                ),
              ),
              if (needsAttention)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: theme.colors.accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Mobile bottom navigation bar for tabbed Libadwaita applications (`AdwTabBottomBar`).
///
/// Places navigation actions ([startActions]), the [AdwTabButton] counter,
/// optional new-tab action, and trailing controls ([endActions]) in a compact
/// bottom bar with automatic system-navbar safe-area handling.
///
/// {@category Navigation}
class AdwTabBottomBar extends StatelessWidget {
  /// Controller whose open tab count and attention state are displayed.
  final AdwTabViewController controller;

  /// Callback invoked when the [AdwTabButton] is pressed.
  final VoidCallback? onOverviewPressed;

  /// Leading action widgets packed on the start side (e.g. Back/Forward arrows).
  final List<Widget> startActions;

  /// Trailing action widgets packed on the end side (e.g. view-mode split button).
  final List<Widget> endActions;

  /// Optional centered widget between [startActions] and trailing controls.
  final Widget? center;

  /// Whether to show [AdwTabButton]. Defaults to `true`.
  final bool showTabButton;

  /// Whether to show a new-tab button before [AdwTabButton]. Defaults to `false`.
  final bool showNewTabButton;

  /// Callback invoked when the new-tab button is pressed.
  final VoidCallback? onNewTabPressed;

  /// Height of the interactive bar content (excluding bottom system inset).
  /// Defaults to [AdwMetrics.headerBarHeight] (`46.0`).
  final double height;

  /// Horizontal/vertical padding inside the bar.
  final EdgeInsetsGeometry padding;

  /// Whether to draw a 1px top hairline divider. Defaults to `true`.
  final bool showTopBorder;

  /// Whether to pad for the bottom system navigation bar inset. Defaults to `true`.
  final bool respectBottomSafeArea;

  /// Creates a mobile bottom navigation bar for [AdwTabView].
  const AdwTabBottomBar({
    super.key,
    required this.controller,
    this.onOverviewPressed,
    this.startActions = const <Widget>[],
    this.endActions = const <Widget>[],
    this.center,
    this.showTabButton = true,
    this.showNewTabButton = false,
    this.onNewTabPressed,
    this.height = AdwMetrics.headerBarHeight,
    this.padding = const EdgeInsets.symmetric(horizontal: 8.0),
    this.showTopBorder = true,
    this.respectBottomSafeArea = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final double bottomInset =
        respectBottomSafeArea ? adwBottomSystemInset(context) : 0.0;

    return Container(
      decoration: BoxDecoration(
        color: theme.colors.headerBarBackground,
        border: showTopBorder
            ? Border(
                top: BorderSide(
                  color: theme.colors.dividerColor,
                  width: 1.0,
                ),
              )
            : null,
      ),
      child: AdwBottomInsetConsumer(
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: SizedBox(
            height: height,
            child: Padding(
              padding: padding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (int i = 0; i < startActions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4.0),
                    startActions[i],
                  ],
                  if (center != null)
                    Expanded(child: Center(child: center!))
                  else
                    const Spacer(),
                  if (showNewTabButton) ...[
                    AdwButton.flat(
                      width: 34,
                      height: 34,
                      padding: EdgeInsets.zero,
                      onPressed: onNewTabPressed,
                      child: CustomPaint(
                        size: const Size(16, 16),
                        painter: _OverviewTabNewIconPainter(
                          color: theme.colors.windowForeground,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4.0),
                  ],
                  if (showTabButton)
                    AdwTabButton(
                      controller: controller,
                      onPressed: onOverviewPressed,
                    ),
                  for (int i = 0; i < endActions.length; i++) ...[
                    const SizedBox(width: 4.0),
                    endActions[i],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
