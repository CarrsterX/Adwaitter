import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../core/adw_scrollbar.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../containers/adw_status_page.dart';
import '../controls/adw_button.dart';
import '../controls/adw_search_bar.dart';
import '../layout/adw_header_bar.dart';
import '../layout/adw_toolbar_view.dart';

/// Represents a single tab page managed by an [AdwTabViewController].
class AdwTabPage extends ChangeNotifier {
  String _title;
  String? _tooltip;
  Widget? _icon;
  bool _loading;
  Widget? _indicatorIcon;
  String? _indicatorTooltip;
  bool _indicatorActivates;
  bool _pinned;
  bool _needsAttention;
  Color? _thumbnailColor;
  Object? userData;
  final Widget child;
  final Key pageKey;

  AdwTabPage({
    Key? key,
    required String title,
    String? tooltip,
    Widget? icon,
    bool loading = false,
    Widget? indicatorIcon,
    String? indicatorTooltip,
    bool indicatorActivates = true,
    bool pinned = false,
    bool needsAttention = false,
    Color? thumbnailColor,
    this.userData,
    required this.child,
  })  : pageKey = key ?? UniqueKey(),
        _title = title,
        _tooltip = tooltip,
        _icon = icon,
        _loading = loading,
        _indicatorIcon = indicatorIcon,
        _indicatorTooltip = indicatorTooltip,
        _indicatorActivates = indicatorActivates,
        _pinned = pinned,
        _needsAttention = needsAttention,
        _thumbnailColor = thumbnailColor;

  String get title => _title;
  set title(String value) {
    if (_title == value) return;
    _title = value;
    notifyListeners();
  }

  String? get tooltip => _tooltip;
  set tooltip(String? value) {
    if (_tooltip == value) return;
    _tooltip = value;
    notifyListeners();
  }

  Widget? get icon => _icon;
  set icon(Widget? value) {
    if (_icon == value) return;
    _icon = value;
    notifyListeners();
  }

  bool get loading => _loading;
  set loading(bool value) {
    if (_loading == value) return;
    _loading = value;
    notifyListeners();
  }

  Widget? get indicatorIcon => _indicatorIcon;
  set indicatorIcon(Widget? value) {
    if (_indicatorIcon == value) return;
    _indicatorIcon = value;
    notifyListeners();
  }

  String? get indicatorTooltip => _indicatorTooltip;
  set indicatorTooltip(String? value) {
    if (_indicatorTooltip == value) return;
    _indicatorTooltip = value;
    notifyListeners();
  }

  bool get indicatorActivates => _indicatorActivates;
  set indicatorActivates(bool value) {
    if (_indicatorActivates == value) return;
    _indicatorActivates = value;
    notifyListeners();
  }

  bool get pinned => _pinned;
  set pinned(bool value) {
    if (_pinned == value) return;
    _pinned = value;
    notifyListeners();
  }

  bool get needsAttention => _needsAttention;
  set needsAttention(bool value) {
    if (_needsAttention == value) return;
    _needsAttention = value;
    notifyListeners();
  }

  Color? get thumbnailColor => _thumbnailColor;
  set thumbnailColor(Color? value) {
    if (_thumbnailColor == value) return;
    _thumbnailColor = value;
    notifyListeners();
  }
}

/// Controller for [AdwTabView], [AdwTabBar], [AdwTabButton], and [AdwTabOverview].
class AdwTabViewController extends ChangeNotifier {
  final List<AdwTabPage> _pages = <AdwTabPage>[];
  AdwTabPage? _selectedPage;

  /// Optional callback invoked when the last page is closed or detached.
  final GlobalKey _viewKey = GlobalKey();

  VoidCallback? onEmpty;

  /// Optional callback invoked when a tab's indicator button is clicked.
  void Function(AdwTabPage page)? onIndicatorActivated;

  /// Optional callback invoked when a tab is dragged out of the bar to create a new window.
  AdwTabViewController? Function(AdwTabPage page)? onCreateWindow;

  /// Optional intercept callback invoked before closing [page].
  /// Returning `false` cancels the default close.
  bool Function(AdwTabPage page)? onClosePage;

  AdwTabViewController({
    List<AdwTabPage>? initialPages,
    this.onEmpty,
    this.onIndicatorActivated,
    this.onCreateWindow,
    this.onClosePage,
  }) {
    if (initialPages != null && initialPages.isNotEmpty) {
      for (final page in initialPages) {
        page.addListener(_onPageMutated);
        _pages.add(page);
      }
      _sortPinnedFirst();
      _selectedPage = _pages.first;
    }
  }

  @override
  void dispose() {
    for (final page in _pages) {
      page.removeListener(_onPageMutated);
    }
    super.dispose();
  }

  void _onPageMutated() {
    // Clear needsAttention if the selected page requests it? No, keep until selected or toggled
    notifyListeners();
  }

  List<AdwTabPage> get pages => List<AdwTabPage>.unmodifiable(_pages);

  List<AdwTabPage> get pinnedPages =>
      _pages.where((p) => p.pinned).toList(growable: false);

  List<AdwTabPage> get unpinnedPages =>
      _pages.where((p) => !p.pinned).toList(growable: false);

  int get nPages => _pages.length;

  int get nPinnedPages => _pages.where((p) => p.pinned).length;

  bool get anyNeedsAttention =>
      _pages.any((p) => p.needsAttention && p != _selectedPage);

  AdwTabPage? get selectedPage => _selectedPage;

  int get selectedIndex =>
      _selectedPage == null ? -1 : _pages.indexOf(_selectedPage!);

  void _sortPinnedFirst() {
    final pinned = _pages.where((p) => p.pinned).toList();
    final unpinned = _pages.where((p) => !p.pinned).toList();
    _pages
      ..clear()
      ..addAll(pinned)
      ..addAll(unpinned);
  }

  AdwTabPage addPage(AdwTabPage page, {bool select = true}) {
    page.addListener(_onPageMutated);
    if (page.pinned) {
      _pages.insert(nPinnedPages, page);
    } else {
      _pages.add(page);
    }
    if (select || _selectedPage == null) {
      _selectedPage = page;
    }
    notifyListeners();
    return page;
  }

  AdwTabPage insertPage(AdwTabPage page, int index, {bool select = true}) {
    page.addListener(_onPageMutated);
    final int minIdx = page.pinned ? 0 : nPinnedPages;
    final int maxIdx = page.pinned ? nPinnedPages : _pages.length;
    final int targetIdx = index.clamp(minIdx, maxIdx);
    _pages.insert(targetIdx, page);
    if (select || _selectedPage == null) {
      _selectedPage = page;
    }
    notifyListeners();
    return page;
  }

  void selectPage(AdwTabPage page) {
    if (!_pages.contains(page)) return;
    if (_selectedPage == page && !page.needsAttention) return;
    _selectedPage = page;
    if (page.needsAttention) {
      page.needsAttention = false;
    }
    notifyListeners();
  }

  void selectIndex(int index) {
    if (index < 0 || index >= _pages.length) return;
    selectPage(_pages[index]);
  }

  void selectNextPage() {
    if (_pages.length <= 1) return;
    final nextIdx = (selectedIndex + 1) % _pages.length;
    selectIndex(nextIdx);
  }

  void selectPreviousPage() {
    if (_pages.length <= 1) return;
    final prevIdx = (selectedIndex - 1 + _pages.length) % _pages.length;
    selectIndex(prevIdx);
  }

  void setPagePinned(AdwTabPage page, bool pinned) {
    if (!_pages.contains(page) || page.pinned == pinned) return;
    _pages.remove(page);
    page.pinned = pinned;
    if (pinned) {
      _pages.insert(nPinnedPages, page);
    } else {
      _pages.insert(nPinnedPages, page);
    }
    notifyListeners();
  }

  bool reorderPage(AdwTabPage page, int newIndex) {
    final oldIndex = _pages.indexOf(page);
    if (oldIndex == -1) return false;
    final int minIdx = page.pinned ? 0 : nPinnedPages;
    final int maxIdx = page.pinned ? nPinnedPages - 1 : _pages.length - 1;
    final int clamped = newIndex.clamp(minIdx, maxIdx);
    if (oldIndex == clamped) return false;
    _pages.removeAt(oldIndex);
    _pages.insert(clamped, page);
    notifyListeners();
    return true;
  }

  bool closePage(AdwTabPage page, {bool force = false}) {
    final idx = _pages.indexOf(page);
    if (idx == -1) return false;
    if (!force && onClosePage != null && !onClosePage!(page)) {
      return false;
    }
    page.removeListener(_onPageMutated);
    _pages.removeAt(idx);
    if (_selectedPage == page) {
      if (_pages.isEmpty) {
        _selectedPage = null;
      } else {
        final nextIdx = math.min(idx, _pages.length - 1);
        _selectedPage = _pages[nextIdx];
      }
    }
    notifyListeners();
    if (_pages.isEmpty) {
      onEmpty?.call();
    }
    return true;
  }

  void closeOtherPages(AdwTabPage keepPage) {
    final toClose =
        _pages.where((p) => p != keepPage && !p.pinned).toList(growable: false);
    for (final p in toClose) {
      p.removeListener(_onPageMutated);
      _pages.remove(p);
    }
    if (!_pages.contains(_selectedPage)) {
      _selectedPage = keepPage;
    }
    notifyListeners();
  }

  void closePagesBefore(AdwTabPage referencePage) {
    final refIdx = _pages.indexOf(referencePage);
    if (refIdx <= 0) return;
    final toClose = <AdwTabPage>[];
    for (int i = 0; i < refIdx; i++) {
      if (!_pages[i].pinned) {
        toClose.add(_pages[i]);
      }
    }
    for (final p in toClose) {
      p.removeListener(_onPageMutated);
      _pages.remove(p);
    }
    if (!_pages.contains(_selectedPage)) {
      _selectedPage = referencePage;
    }
    notifyListeners();
  }

  void closePagesAfter(AdwTabPage referencePage) {
    final refIdx = _pages.indexOf(referencePage);
    if (refIdx == -1 || refIdx >= _pages.length - 1) return;
    final toClose = <AdwTabPage>[];
    for (int i = refIdx + 1; i < _pages.length; i++) {
      if (!_pages[i].pinned) {
        toClose.add(_pages[i]);
      }
    }
    for (final p in toClose) {
      p.removeListener(_onPageMutated);
      _pages.remove(p);
    }
    if (!_pages.contains(_selectedPage)) {
      _selectedPage = referencePage;
    }
    notifyListeners();
  }

  /// Transfers [page] from this controller to [targetController] without
  /// losing its widget state.
  void transferPage(
    AdwTabPage page,
    AdwTabViewController targetController, {
    int? position,
  }) {
    if (targetController == this) return;
    final idx = _pages.indexOf(page);
    if (idx == -1) return;
    page.removeListener(_onPageMutated);
    _pages.removeAt(idx);
    if (_selectedPage == page) {
      _selectedPage =
          _pages.isEmpty ? null : _pages[math.min(idx, _pages.length - 1)];
    }
    notifyListeners();

    if (position != null) {
      targetController.insertPage(page, position, select: true);
    } else {
      targetController.addPage(page, select: true);
    }

    if (_pages.isEmpty) {
      onEmpty?.call();
    }
  }
}

/// Callback signature for building or showing a context menu for a tab page.
typedef AdwTabContextMenuCallback = void Function(
  BuildContext context,
  AdwTabPage page,
  Offset globalPosition,
);

/// Dynamic tabbed container widget (`AdwTabView`).
///
/// Displays the active [AdwTabPage] while preserving widget state across tabs
/// and handling standard GNOME keyboard shortcuts (`Ctrl+T`, `Ctrl+N`, `Ctrl+W`,
/// `Ctrl+Tab` / `Ctrl+Page_Down`, `Ctrl+Shift+Tab` / `Ctrl+Page_Up`,
/// `Ctrl+Home`, `Ctrl+End`, `Shift+Ctrl+Page_Up`, `Shift+Ctrl+Page_Down`,
/// `Alt+1..9`, and `Alt+0`).
///
/// ```dart
/// AdwTabView(
///   controller: tabController,
///   onNewTabShortcut: () {},
/// )
/// ```
///
/// See also:
///
/// * [AdwTabBar], the interactive horizontal tab strip.
/// * [AdwTabOverview], the full-window thumbnail grid overview.
/// * [AdwTabButton], the header bar counter button.
/// * [AdwTabViewController], managing open [AdwTabPage] instances.
///
/// {@category Navigation}
class AdwTabView extends StatelessWidget {
  /// Controller holding the open [AdwTabPage] list and active selection.
  final AdwTabViewController controller;

  /// Optional callback invoked when the user presses `Ctrl+T`.
  final VoidCallback? onNewTabShortcut;

  /// Optional callback invoked when the user presses `Ctrl+N`.
  final VoidCallback? onNewWindowShortcut;

  /// Whether to automatically display [AdwTabBottomBar] below the tab content
  /// when the viewport width is at or below [mobileBreakpoint]. Defaults to `false`.
  final bool enableMobileBottomBar;

  /// Viewport width threshold below which [AdwTabBottomBar] is shown when
  /// [enableMobileBottomBar] is `true`. Defaults to `600.0`.
  final double mobileBreakpoint;

  /// Callback invoked when the mobile [AdwTabButton] is pressed.
  final VoidCallback? onOverviewPressed;

  /// Leading action widgets placed on the start side of the mobile [AdwTabBottomBar].
  final List<Widget> mobileStartActions;

  /// Trailing action widgets placed after [AdwTabButton] on the mobile [AdwTabBottomBar].
  final List<Widget> mobileEndActions;

  /// Whether to show a new-tab button in the mobile [AdwTabBottomBar].
  final bool showMobileNewTabButton;

  /// Whether to show the [AdwTabButton] counter in the mobile [AdwTabBottomBar].
  /// Defaults to `true`.
  final bool showMobileTabButton;

  /// Creates a dynamic Libadwaita tab view.
  const AdwTabView({
    super.key,
    required this.controller,
    this.onNewTabShortcut,
    this.onNewWindowShortcut,
    this.enableMobileBottomBar = false,
    this.mobileBreakpoint = 600.0,
    this.onOverviewPressed,
    this.mobileStartActions = const <Widget>[],
    this.mobileEndActions = const <Widget>[],
    this.showMobileNewTabButton = false,
    this.showMobileTabButton = true,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final pages = controller.pages;
        final selectedIndex = controller.selectedIndex;
        final isRtl = Directionality.of(context) == TextDirection.rtl;

        return KeyedSubtree(
          key: controller._viewKey,
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              if (onNewTabShortcut != null)
                const SingleActivator(LogicalKeyboardKey.keyT, control: true):
                    onNewTabShortcut!,
              if (onNewWindowShortcut != null)
                const SingleActivator(LogicalKeyboardKey.keyN, control: true):
                    onNewWindowShortcut!,
              const SingleActivator(LogicalKeyboardKey.keyW, control: true):
                  () {
                final current = controller.selectedPage;
                if (current != null && !current.pinned) {
                  controller.closePage(current);
                }
              },
              const SingleActivator(LogicalKeyboardKey.tab, control: true):
                  controller.selectNextPage,
              const SingleActivator(
                LogicalKeyboardKey.pageDown,
                control: true,
              ): controller.selectNextPage,
              const SingleActivator(
                LogicalKeyboardKey.tab,
                control: true,
                shift: true,
              ): controller.selectPreviousPage,
              const SingleActivator(
                LogicalKeyboardKey.pageUp,
                control: true,
              ): controller.selectPreviousPage,
              const SingleActivator(LogicalKeyboardKey.home, control: true):
                  () {
                if (controller.pages.isNotEmpty) {
                  controller.selectIndex(0);
                }
              },
              const SingleActivator(LogicalKeyboardKey.end, control: true): () {
                if (controller.pages.isNotEmpty) {
                  controller.selectIndex(controller.pages.length - 1);
                }
              },
              const SingleActivator(
                LogicalKeyboardKey.pageUp,
                control: true,
                shift: true,
              ): () {
                final current = controller.selectedPage;
                if (current != null) {
                  final delta = isRtl ? 1 : -1;
                  controller.reorderPage(
                    current,
                    controller.selectedIndex + delta,
                  );
                }
              },
              const SingleActivator(
                LogicalKeyboardKey.pageDown,
                control: true,
                shift: true,
              ): () {
                final current = controller.selectedPage;
                if (current != null) {
                  final delta = isRtl ? -1 : 1;
                  controller.reorderPage(
                    current,
                    controller.selectedIndex + delta,
                  );
                }
              },
              for (int i = 0; i < 9; i++)
                SingleActivator(
                  LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
                  alt: true,
                ): () => controller.selectIndex(i),
              const SingleActivator(LogicalKeyboardKey.digit0, alt: true): () =>
                  controller.selectIndex(9),
            },
            child: Focus(
              skipTraversal: true,
              child: Builder(
                builder: (context) {
                  final Widget body = pages.isEmpty
                      ? const SizedBox.expand()
                      : Builder(
                          builder: (context) {
                            final clampedIndex =
                                selectedIndex.clamp(0, pages.length - 1);
                            return IndexedStack(
                              index: clampedIndex,
                              children: [
                                for (int i = 0; i < pages.length; i++)
                                  TickerMode(
                                    enabled: i == clampedIndex,
                                    child: ExcludeFocus(
                                      excluding: i != clampedIndex,
                                      child: KeyedSubtree(
                                        key: pages[i].pageKey,
                                        child: pages[i].child,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        );

                  if (!enableMobileBottomBar) {
                    return body;
                  }

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth > mobileBreakpoint) {
                        return body;
                      }
                      return Column(
                        children: [
                          Expanded(child: body),
                          AdwTabBottomBar(
                            controller: controller,
                            onOverviewPressed: onOverviewPressed,
                            startActions: mobileStartActions,
                            endActions: mobileEndActions,
                            showTabButton: showMobileTabButton,
                            showNewTabButton: showMobileNewTabButton,
                            onNewTabPressed: onNewTabShortcut,
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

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
                              page: pinned[i],
                              isSelected:
                                  widget.controller.selectedPage == pinned[i],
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
                          padding: const EdgeInsets.symmetric(horizontal: 3),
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
                            mainAxisSize: widget.expandTabs && !needsScroll
                                ? MainAxisSize.max
                                : MainAxisSize.min,
                            children: [
                              for (int i = 0; i < unpinned.length; i++) ...[
                                if (i > 0)
                                  _buildTabSeparator(
                                    theme: theme,
                                    leftPage: unpinned[i - 1],
                                    rightPage: unpinned[i],
                                  ),
                                if (widget.expandTabs && !needsScroll)
                                  Expanded(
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
                        padding: const EdgeInsetsDirectional.only(start: 5),
                        child: widget.endActionWidget!,
                      ),
                  ],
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
          final deltaIdx = _dragAccumulatedDx > 0 ? 1 : -1;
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
        setState(() {
          _draggingPage = null;
          _dragAccumulatedDx = 0.0;
        });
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

        return Listener(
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
      },
    );
  }

  Widget _buildPinnedContent(Color fg) {
    Widget content;
    if (widget.page.loading) {
      content = _AdwMiniSpinner(color: fg);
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
      leadingIcon = _AdwMiniSpinner(color: fg);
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
                painter: _TabCloseCrossPainter(color: fg),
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
    if (!widget.page.indicatorActivates) {
      return SizedBox(width: 24, height: 24, child: Center(child: icon));
    }
    return _TabCircleIconButton(
      onTap: widget.onIndicatorTap,
      child: icon,
    );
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
  final VoidCallback onPressed;

  /// Creates a Libadwaita tab counter button.
  const AdwTabButton({
    super.key,
    required this.controller,
    required this.onPressed,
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
                      onPressed: onOverviewPressed ?? () {},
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

/// Full-window responsive grid overview for [AdwTabView] (`AdwTabOverview`).
///
/// Displays live thumbnails of all open [AdwTabPage] tabs with search,
/// drag-to-reorder, pinning, and an optional floating new-tab button.
///
/// {@category Navigation}
class AdwTabOverview extends StatefulWidget {
  /// Controller managing the tabs shown in the overview grid.
  final AdwTabViewController controller;

  /// Whether the overview grid is currently open.
  final bool open;

  /// Called when the user opens or closes the overview.
  final ValueChanged<bool> onOpenChanged;

  /// Whether to show the floating new-tab button. Defaults to `true`.
  final bool enableNewTab;

  /// Callback invoked when the user taps the new-tab button.
  final VoidCallback? onCreateTab;

  /// Optional secondary menu widget placed in the overview header bar.
  final Widget? secondaryMenu;

  /// Optional callback invoked when a tab thumbnail is right-clicked.
  final AdwTabContextMenuCallback? onContextMenu;

  /// Underlying main view (typically containing [AdwTabView]) wrapped by the overview.
  final Widget child;

  /// Whether to show window controls in the overview header bar. Defaults to `true`.
  final bool showWindowControls;

  /// Whether to show start-side window controls in the overview header bar.
  final bool showStartWindowControls;

  /// Whether to show end-side window controls in the overview header bar.
  final bool showEndWindowControls;

  /// Label for the floating new-tab pill button. Defaults to `'New Tab'`.
  final String newTabLabel;

  /// Optional builder for the overview header bar title.
  final String Function(int count)? tabCountLabelBuilder;

  /// Whether to display each page's `icon` beside the title underneath its
  /// thumbnail in the overview grid. Defaults to `true`.
  final bool showThumbnailIcons;

  /// Creates a Libadwaita tab overview overlay.
  const AdwTabOverview({
    super.key,
    required this.controller,
    required this.open,
    required this.onOpenChanged,
    this.enableNewTab = true,
    this.onCreateTab,
    this.secondaryMenu,
    this.onContextMenu,
    required this.child,
    this.showWindowControls = true,
    this.showStartWindowControls = true,
    this.showEndWindowControls = true,
    this.newTabLabel = 'New Tab',
    this.tabCountLabelBuilder,
    this.showThumbnailIcons = true,
  });

  @override
  State<AdwTabOverview> createState() => _AdwTabOverviewState();
}

class _AdwTabOverviewState extends State<AdwTabOverview>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  bool _searchActive = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final FocusNode _overviewFocusNode = FocusNode(debugLabel: 'AdwTabOverview');
  FocusNode? _focusBeforeOpen;
  final GlobalKey _overviewKey = GlobalKey();
  final Map<AdwTabPage, GlobalKey> _thumbnailKeys = {};
  final ScrollController _scrollController = ScrollController();
  late final AnimationController _transitionController;
  Rect? _cachedTargetRect;
  Rect? _cachedBodyRect;
  bool _pendingCloseMeasure = false;
  bool _isPredictiveBackActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _transitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      value: widget.open ? 1.0 : 0.0,
    );
    _transitionController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed ||
          status == AnimationStatus.completed) {
        if (mounted) {
          setState(() {});
        }
      }
    });
  }

  GlobalKey _thumbnailKeyFor(AdwTabPage page) =>
      _thumbnailKeys.putIfAbsent(page, () => GlobalKey());

  Rect? _measureSelectedThumbnailRect() {
    final selected = widget.controller.selectedPage;
    if (selected == null) return null;
    final cardContext = _thumbnailKeys[selected]?.currentContext;
    final overviewContext = _overviewKey.currentContext;
    if (cardContext == null || overviewContext == null) return null;
    final cardBox = cardContext.findRenderObject() as RenderBox?;
    final overviewBox = overviewContext.findRenderObject() as RenderBox?;
    if (cardBox == null ||
        overviewBox == null ||
        !cardBox.hasSize ||
        !overviewBox.hasSize) {
      return null;
    }
    final topLeft = cardBox.localToGlobal(Offset.zero, ancestor: overviewBox);
    return topLeft & cardBox.size;
  }

  Rect? _measureTabViewBodyRect() {
    final bodyContext = widget.controller._viewKey.currentContext;
    final overviewContext = _overviewKey.currentContext;
    if (bodyContext == null || overviewContext == null) return null;
    final bodyBox = bodyContext.findRenderObject() as RenderBox?;
    final overviewBox = overviewContext.findRenderObject() as RenderBox?;
    if (bodyBox == null ||
        overviewBox == null ||
        !bodyBox.hasSize ||
        !overviewBox.hasSize) {
      return null;
    }
    final topLeft = bodyBox.localToGlobal(Offset.zero, ancestor: overviewBox);
    return topLeft & bodyBox.size;
  }

  @override
  void didUpdateWidget(covariant AdwTabOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) {
      final duration = AdwCurves.resolve(
        context,
        const Duration(milliseconds: 400),
      );
      _transitionController.duration = duration;

      if (widget.open) {
        _focusBeforeOpen = FocusManager.instance.primaryFocus;
        _isPredictiveBackActive = false;
        _pendingCloseMeasure = false;
        _cachedBodyRect = _measureTabViewBodyRect();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !widget.open) return;
          _overviewFocusNode.requestFocus();
          _cachedTargetRect = _measureSelectedThumbnailRect();
          _transitionController.forward();
        });
      } else {
        _searchActive = false;
        _searchQuery = '';
        _searchController.clear();
        final prev = _focusBeforeOpen;
        _focusBeforeOpen = null;
        if (prev != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (prev.canRequestFocus &&
                prev.context != null &&
                prev.context!.mounted) {
              prev.requestFocus();
            }
          });
        }
        final measuredRect = _measureSelectedThumbnailRect();
        if (measuredRect != null) {
          _pendingCloseMeasure = false;
          _cachedTargetRect = measuredRect;
          _transitionController.reverse();
        } else {
          _pendingCloseMeasure = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || widget.open) return;
            setState(() {
              _pendingCloseMeasure = false;
              _cachedTargetRect = _measureSelectedThumbnailRect();
            });
            _transitionController.reverse();
          });
        }
      }
    }
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (kIsWeb || !widget.open || _isPredictiveBackActive) return false;
    if (_transitionController.value <= 0.0) return false;
    _isPredictiveBackActive = true;
    _cachedTargetRect = _measureSelectedThumbnailRect() ?? _cachedTargetRect;
    _transitionController.stop();
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_isPredictiveBackActive) return;
    _transitionController.value = (1.0 - backEvent.progress).clamp(0.0, 1.0);
  }

  @override
  void handleCommitBackGesture() {
    if (!_isPredictiveBackActive) return;
    _isPredictiveBackActive = false;
    _searchActive = false;
    _searchQuery = '';
    _searchController.clear();
    widget.onOpenChanged(false);
    _transitionController.reverse();
  }

  @override
  void handleCancelBackGesture() {
    if (!_isPredictiveBackActive) return;
    _isPredictiveBackActive = false;
    _transitionController.forward();
  }

  @override
  Future<bool> didPopRoute() async {
    if (_isPredictiveBackActive) return true;
    return false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _transitionController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _overviewFocusNode.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searchActive = !_searchActive;
      if (_searchActive) {
        _searchFocusNode.requestFocus();
      } else {
        _searchQuery = '';
        _searchController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        if (widget.open)
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_searchActive) {
              _toggleSearch();
            } else {
              _searchActive = false;
              _searchQuery = '';
              _searchController.clear();
              widget.onOpenChanged(false);
            }
          },
      },
      child: Focus(
        focusNode: _overviewFocusNode,
        child: PopScope(
          canPop: !widget.open,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && widget.open) {
              _searchActive = false;
              _searchQuery = '';
              _searchController.clear();
              widget.onOpenChanged(false);
            }
          },
          child: LayoutBuilder(
            key: _overviewKey,
            builder: (context, viewportConstraints) {
              final fullRect = Rect.fromLTWH(
                0,
                0,
                viewportConstraints.maxWidth,
                viewportConstraints.maxHeight,
              );

              return AnimatedBuilder(
                animation: _transitionController,
                builder: (context, _) {
                  final rawT = _transitionController.value;
                  final showOverview = widget.open || rawT > 0.0;
                  final showChild =
                      (!widget.open && !_pendingCloseMeasure) || rawT < 1.0;

                  const adwEase = Cubic(0.25, 0.1, 0.25, 1.0);
                  final curvedT = adwEase.transform(rawT);
                  final fallbackRect = Rect.fromCenter(
                    center: fullRect.center,
                    width: fullRect.width * 0.88,
                    height: fullRect.height * 0.88,
                  );
                  final targetRect = _cachedTargetRect ?? fallbackRect;
                  final bodyRect = _cachedBodyRect ?? fullRect;
                  final currentRect = rawT <= 0.0
                      ? fullRect
                      : (Rect.lerp(fullRect, targetRect, curvedT) ?? fullRect);
                  final clipRect = rawT <= 0.0
                      ? fullRect
                      : (Rect.lerp(fullRect, bodyRect, curvedT) ?? fullRect);
                  final scaleX = clipRect.width > 0
                      ? currentRect.width / clipRect.width
                      : 1.0;
                  final scaleY = clipRect.height > 0
                      ? currentRect.height / clipRect.height
                      : 1.0;
                  final morphRadius = BorderRadius.lerp(
                        BorderRadius.zero,
                        BorderRadius.circular(12),
                        curvedT,
                      ) ??
                      BorderRadius.zero;
                  final dimAlpha = (0.35 * (1.0 - curvedT)).clamp(0.0, 0.35);
                  final bool hideSelectedThumbnail = rawT < 1.0;

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      if (showOverview)
                        IgnorePointer(
                          ignoring: !widget.open,
                          child: ColoredBox(
                            color: theme.colors.overviewBackground,
                            child: Opacity(
                              opacity: curvedT.clamp(0.0, 1.0),
                              child: ListenableBuilder(
                                listenable: widget.controller,
                                builder: (context, _) {
                                  final totalCount =
                                      widget.controller.pages.length;
                                  final query =
                                      _searchQuery.trim().toLowerCase();
                                  final pinned = widget.controller.pinnedPages
                                      .where((p) =>
                                          query.isEmpty ||
                                          p.title.toLowerCase().contains(query))
                                      .toList();
                                  final unpinned = widget
                                      .controller.unpinnedPages
                                      .where((p) =>
                                          query.isEmpty ||
                                          p.title.toLowerCase().contains(query))
                                      .toList();

                                  return CallbackShortcuts(
                                    bindings: <ShortcutActivator, VoidCallback>{
                                      if (widget.open)
                                        const SingleActivator(
                                                LogicalKeyboardKey.escape):
                                            () => widget.onOpenChanged(false),
                                    },
                                    child: AdwToolbarView(
                                      bottomSafeArea: false,
                                      topBar: SafeArea(
                                        top: false,
                                        bottom: false,
                                        left: true,
                                        right: true,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            AdwHeaderBar(
                                              isFlat: true,
                                              showWindowControls:
                                                  widget.showWindowControls,
                                              showStartWindowControls: widget
                                                  .showStartWindowControls,
                                              showEndWindowControls:
                                                  widget.showEndWindowControls,
                                              start: AdwButton.flat(
                                                width: 34,
                                                height: 34,
                                                padding: EdgeInsets.zero,
                                                isChecked: _searchActive,
                                                onPressed: _toggleSearch,
                                                child: CustomPaint(
                                                  size: const Size(16, 16),
                                                  painter:
                                                      _OverviewSearchIconPainter(
                                                    color: theme.colors
                                                        .windowForeground,
                                                  ),
                                                ),
                                              ),
                                              title: Text(
                                                widget.tabCountLabelBuilder
                                                        ?.call(totalCount) ??
                                                    (totalCount == 1
                                                        ? '1 tab'
                                                        : '$totalCount tabs'),
                                              ),
                                              end: widget.secondaryMenu,
                                            ),
                                            AdwSearchBar(
                                              revealed: _searchActive,
                                              controller: _searchController,
                                              focusNode: _searchFocusNode,
                                              placeholder: 'Search tabs',
                                              onChanged: (v) => setState(
                                                  () => _searchQuery = v),
                                              onClose: _toggleSearch,
                                            ),
                                          ],
                                        ),
                                      ),
                                      content: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (_searchActive &&
                                              query.isNotEmpty &&
                                              pinned.isEmpty &&
                                              unpinned.isEmpty)
                                            AdwStatusPage(
                                              icon: CustomPaint(
                                                size: const Size(128, 128),
                                                painter:
                                                    _OverviewSearchIconPainter(
                                                  color: theme
                                                      .colors.statusIconColor,
                                                ),
                                              ),
                                              title: const Text(
                                                  'No Results Found'),
                                              description: const Text(
                                                  'Try a different search'),
                                            )
                                          else
                                            LayoutBuilder(
                                              builder:
                                                  (context, scrollConstraints) {
                                                return AdwScrollbar(
                                                  axisDirection:
                                                      AxisDirection.down,
                                                  controller: _scrollController,
                                                  child: SingleChildScrollView(
                                                    controller:
                                                        _scrollController,
                                                    padding:
                                                        EdgeInsets.fromLTRB(
                                                      18,
                                                      12,
                                                      18,
                                                      84 +
                                                          adwBottomSystemInset(
                                                              context),
                                                    ),
                                                    child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .start,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        if (pinned
                                                            .isNotEmpty) ...[
                                                          LayoutBuilder(
                                                            builder: (context,
                                                                pinnedConstraints) {
                                                              const double
                                                                  pinnedCardW =
                                                                  140.0;
                                                              const double
                                                                  pinnedGap =
                                                                  12.0;
                                                              final int
                                                                  maxPinnedCols =
                                                                  math.max(
                                                                1,
                                                                ((pinnedConstraints.maxWidth +
                                                                            pinnedGap) /
                                                                        (pinnedCardW +
                                                                            pinnedGap))
                                                                    .floor(),
                                                              );
                                                              final int
                                                                  pinnedCols =
                                                                  math.min(
                                                                pinned.length,
                                                                maxPinnedCols,
                                                              );
                                                              final double
                                                                  pinnedGridW =
                                                                  pinnedCols *
                                                                          pinnedCardW +
                                                                      (pinnedCols -
                                                                              1) *
                                                                          pinnedGap;
                                                              const double
                                                                  pinnedCardH =
                                                                  110.0;
                                                              final double
                                                                  pinnedAvailW =
                                                                  pinnedConstraints
                                                                      .maxWidth;
                                                              final int
                                                                  pinnedRows =
                                                                  (pinned.length +
                                                                          pinnedCols -
                                                                          1) ~/
                                                                      pinnedCols;
                                                              final double
                                                                  pinnedTotalH =
                                                                  pinnedRows *
                                                                          pinnedCardH +
                                                                      (pinnedRows -
                                                                              1) *
                                                                          pinnedGap;
                                                              final double
                                                                  pinnedGridLeft =
                                                                  math.max(
                                                                0.0,
                                                                (pinnedAvailW -
                                                                        pinnedGridW) /
                                                                    2.0,
                                                              );
                                                              final Duration
                                                                  reflowDuration =
                                                                  AdwCurves
                                                                      .resolve(
                                                                context,
                                                                const Duration(
                                                                  milliseconds:
                                                                      240,
                                                                ),
                                                              );
                                                              return AnimatedContainer(
                                                                duration:
                                                                    reflowDuration,
                                                                curve: AdwCurves
                                                                    .standard,
                                                                width:
                                                                    pinnedAvailW,
                                                                height:
                                                                    pinnedTotalH,
                                                                child: Stack(
                                                                  clipBehavior:
                                                                      Clip.none,
                                                                  children: [
                                                                    for (int i =
                                                                            0;
                                                                        i < pinned.length;
                                                                        i++)
                                                                      AnimatedPositioned(
                                                                        key:
                                                                            ObjectKey(
                                                                          pinned[
                                                                              i],
                                                                        ),
                                                                        duration:
                                                                            reflowDuration,
                                                                        curve: AdwCurves
                                                                            .standard,
                                                                        left: pinnedGridLeft +
                                                                            (i % pinnedCols) *
                                                                                (pinnedCardW + pinnedGap),
                                                                        top: (i ~/
                                                                                pinnedCols) *
                                                                            (pinnedCardH +
                                                                                pinnedGap),
                                                                        width:
                                                                            pinnedCardW,
                                                                        height:
                                                                            pinnedCardH,
                                                                        child:
                                                                            Opacity(
                                                                          opacity: (hideSelectedThumbnail && widget.controller.selectedPage == pinned[i])
                                                                              ? 0.0
                                                                              : 1.0,
                                                                          child:
                                                                              _AdwTabThumbnailCard(
                                                                            thumbnailKey:
                                                                                _thumbnailKeyFor(
                                                                              pinned[i],
                                                                            ),
                                                                            page:
                                                                                pinned[i],
                                                                            virtualWidth: (_cachedBodyRect != null && _cachedBodyRect!.width > 0)
                                                                                ? _cachedBodyRect!.width
                                                                                : 480.0,
                                                                            virtualHeight: (_cachedBodyRect != null && _cachedBodyRect!.height > 0)
                                                                                ? _cachedBodyRect!.height
                                                                                : 326.4,
                                                                            previewFit:
                                                                                BoxFit.cover,
                                                                            isSelected:
                                                                                widget.controller.selectedPage == pinned[i],
                                                                            showIcon:
                                                                                widget.showThumbnailIcons,
                                                                            onSelect:
                                                                                () {
                                                                              widget.controller.selectPage(
                                                                                pinned[i],
                                                                              );
                                                                              widget.onOpenChanged(
                                                                                false,
                                                                              );
                                                                            },
                                                                            onCloseOrUnpin: () =>
                                                                                widget.controller.setPagePinned(
                                                                              pinned[i],
                                                                              false,
                                                                            ),
                                                                            onIndicatorTap: () =>
                                                                                widget.controller.onIndicatorActivated?.call(
                                                                              pinned[i],
                                                                            ),
                                                                            onContextMenu: widget.onContextMenu != null
                                                                                ? (pos) => widget.onContextMenu!(
                                                                                      context,
                                                                                      pinned[i],
                                                                                      pos,
                                                                                    )
                                                                                : null,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                  ],
                                                                ),
                                                              );
                                                            },
                                                          ),
                                                          const SizedBox(
                                                              height: 20),
                                                        ],
                                                        LayoutBuilder(
                                                          builder: (context,
                                                              constraints) {
                                                            const double
                                                                spacing = 16.0;
                                                            final double
                                                                availW =
                                                                constraints
                                                                    .maxWidth;
                                                            final int maxCols =
                                                                availW < 520.0
                                                                    ? 2
                                                                    : (availW /
                                                                            280.0)
                                                                        .floor()
                                                                        .clamp(
                                                                            1,
                                                                            4);
                                                            final int cols =
                                                                unpinned.isEmpty
                                                                    ? 1
                                                                    : math.min(
                                                                        unpinned
                                                                            .length,
                                                                        maxCols,
                                                                      );
                                                            final double bodyAspect = (_cachedBodyRect !=
                                                                        null &&
                                                                    _cachedBodyRect!
                                                                            .width >
                                                                        0)
                                                                ? (_cachedBodyRect!
                                                                            .height /
                                                                        _cachedBodyRect!
                                                                            .width)
                                                                    .clamp(
                                                                    0.62,
                                                                    1.75,
                                                                  )
                                                                : 0.68;
                                                            final double bodyW =
                                                                (_cachedBodyRect !=
                                                                            null &&
                                                                        _cachedBodyRect!.width >
                                                                            0)
                                                                    ? _cachedBodyRect!
                                                                        .width
                                                                    : 480.0;
                                                            final double bodyH = (_cachedBodyRect !=
                                                                        null &&
                                                                    _cachedBodyRect!
                                                                            .height >
                                                                        0)
                                                                ? _cachedBodyRect!
                                                                    .height
                                                                : bodyW *
                                                                    bodyAspect;
                                                            final double
                                                                cardWidth =
                                                                cols == 1
                                                                    ? math.min(
                                                                        availW,
                                                                        math.min(
                                                                          520.0,
                                                                          math.max(
                                                                            240.0,
                                                                            (scrollConstraints.maxHeight - 160.0) /
                                                                                bodyAspect,
                                                                          ),
                                                                        ),
                                                                      )
                                                                    : math.min(
                                                                        360.0,
                                                                        (availW -
                                                                                (cols - 1) * spacing) /
                                                                            cols,
                                                                      );
                                                            final double
                                                                cardHeight =
                                                                cardWidth *
                                                                        bodyAspect +
                                                                    34.0;
                                                            final double
                                                                gridWidth =
                                                                cols * cardWidth +
                                                                    (cols - 1) *
                                                                        spacing;
                                                            final int rows = unpinned
                                                                    .isEmpty
                                                                ? 0
                                                                : ((unpinned.length +
                                                                        cols -
                                                                        1) ~/
                                                                    cols);
                                                            final double
                                                                totalHeight =
                                                                rows == 0
                                                                    ? 0.0
                                                                    : rows *
                                                                            cardHeight +
                                                                        (rows - 1) *
                                                                            spacing;
                                                            final double
                                                                gridLeft =
                                                                math.max(
                                                              0.0,
                                                              (availW -
                                                                      gridWidth) /
                                                                  2.0,
                                                            );
                                                            final Duration
                                                                reflowDuration =
                                                                AdwCurves
                                                                    .resolve(
                                                              context,
                                                              const Duration(
                                                                milliseconds:
                                                                    240,
                                                              ),
                                                            );

                                                            return AnimatedContainer(
                                                              duration:
                                                                  reflowDuration,
                                                              curve: AdwCurves
                                                                  .standard,
                                                              width: availW,
                                                              height:
                                                                  totalHeight,
                                                              child: Stack(
                                                                clipBehavior:
                                                                    Clip.none,
                                                                children: [
                                                                  for (int i =
                                                                          0;
                                                                      i <
                                                                          unpinned
                                                                              .length;
                                                                      i++)
                                                                    AnimatedPositioned(
                                                                      key:
                                                                          ObjectKey(
                                                                        unpinned[
                                                                            i],
                                                                      ),
                                                                      duration:
                                                                          reflowDuration,
                                                                      curve: AdwCurves
                                                                          .standard,
                                                                      left: gridLeft +
                                                                          (i % cols) *
                                                                              (cardWidth + spacing),
                                                                      top: (i ~/
                                                                              cols) *
                                                                          (cardHeight +
                                                                              spacing),
                                                                      width:
                                                                          cardWidth,
                                                                      height:
                                                                          cardHeight,
                                                                      child:
                                                                          Opacity(
                                                                        opacity: (hideSelectedThumbnail &&
                                                                                widget.controller.selectedPage == unpinned[i])
                                                                            ? 0.0
                                                                            : 1.0,
                                                                        child:
                                                                            _AdwTabThumbnailCard(
                                                                          thumbnailKey:
                                                                              _thumbnailKeyFor(
                                                                            unpinned[i],
                                                                          ),
                                                                          page:
                                                                              unpinned[i],
                                                                          virtualWidth:
                                                                              bodyW,
                                                                          virtualHeight:
                                                                              bodyH,
                                                                          previewFit:
                                                                              BoxFit.fill,
                                                                          isSelected:
                                                                              widget.controller.selectedPage == unpinned[i],
                                                                          showIcon:
                                                                              widget.showThumbnailIcons,
                                                                          onSelect:
                                                                              () {
                                                                            widget.controller.selectPage(
                                                                              unpinned[i],
                                                                            );
                                                                            widget.onOpenChanged(
                                                                              false,
                                                                            );
                                                                          },
                                                                          onCloseOrUnpin: () => widget
                                                                              .controller
                                                                              .closePage(
                                                                            unpinned[i],
                                                                          ),
                                                                          onIndicatorTap: () => widget
                                                                              .controller
                                                                              .onIndicatorActivated
                                                                              ?.call(
                                                                            unpinned[i],
                                                                          ),
                                                                          onContextMenu: widget.onContextMenu != null
                                                                              ? (pos) => widget.onContextMenu!(
                                                                                    context,
                                                                                    unpinned[i],
                                                                                    pos,
                                                                                  )
                                                                              : null,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                ],
                                                              ),
                                                            );
                                                          },
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          if (widget.enableNewTab)
                                            Positioned(
                                              left: 0,
                                              right: 0,
                                              bottom: 18 +
                                                  adwBottomSystemInset(context),
                                              child: Center(
                                                child: DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999),
                                                    boxShadow: theme.colors
                                                        .tabOverviewFabShadows,
                                                  ),
                                                  child: AdwButton.pill(
                                                    style: AdwButtonStyle
                                                        .suggested,
                                                    height: 44,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 24,
                                                      vertical: 12,
                                                    ),
                                                    onPressed: () {
                                                      widget.onCreateTab
                                                          ?.call();
                                                      widget
                                                          .onOpenChanged(false);
                                                    },
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .center,
                                                      children: [
                                                        CustomPaint(
                                                          size: const Size(
                                                              16, 16),
                                                          painter:
                                                              _OverviewTabNewIconPainter(
                                                            color: theme.colors
                                                                .accentForeground,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 8),
                                                        Text(
                                                          widget.newTabLabel,
                                                          style: theme
                                                              .typography
                                                              .heading
                                                              .copyWith(
                                                            color: theme.colors
                                                                .accentForeground,
                                                            height: 1.0,
                                                            leadingDistribution:
                                                                TextLeadingDistribution
                                                                    .even,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      if (showOverview && dimAlpha > 0)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ColoredBox(
                              color: Color.fromRGBO(0, 0, 0, dimAlpha),
                            ),
                          ),
                        ),
                      Positioned.fromRect(
                        key: const ValueKey<String>('adw_tab_overview_child'),
                        rect: currentRect,
                        child: Offstage(
                          offstage: !showChild,
                          child: TickerMode(
                            enabled: showChild,
                            child: IgnorePointer(
                              ignoring: widget.open || rawT > 0.0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: showOverview
                                      ? theme.colors.windowBackground
                                      : null,
                                  borderRadius: morphRadius,
                                  boxShadow: rawT > 0.0
                                      ? [
                                          BoxShadow(
                                            color: Color.fromRGBO(
                                              0,
                                              0,
                                              0,
                                              0.28 * curvedT.clamp(0.0, 1.0),
                                            ),
                                            blurRadius: 18 * curvedT,
                                            offset: Offset(0, 4 * curvedT),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: ClipRRect(
                                  borderRadius: morphRadius,
                                  clipBehavior:
                                      rawT > 0.0 ? Clip.antiAlias : Clip.none,
                                  child: OverflowBox(
                                    alignment: Alignment.topLeft,
                                    minWidth: fullRect.width,
                                    maxWidth: fullRect.width,
                                    minHeight: fullRect.height,
                                    maxHeight: fullRect.height,
                                    child: Transform(
                                      alignment: Alignment.topLeft,
                                      transform: rawT <= 0.0
                                          ? Matrix4.identity()
                                          : (Matrix4.diagonal3Values(
                                              scaleX,
                                              scaleY,
                                              1.0,
                                            )..translateByDouble(
                                              -clipRect.left,
                                              -clipRect.top,
                                              0.0,
                                              1.0,
                                            )),
                                      child: widget.child,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AdwTabThumbnailCard extends StatefulWidget {
  final GlobalKey? thumbnailKey;
  final AdwTabPage page;
  final double virtualWidth;
  final double virtualHeight;
  final BoxFit previewFit;
  final bool isSelected;
  final bool showIcon;
  final VoidCallback onSelect;
  final VoidCallback onCloseOrUnpin;
  final VoidCallback? onIndicatorTap;
  final void Function(Offset globalPosition)? onContextMenu;

  const _AdwTabThumbnailCard({
    this.thumbnailKey,
    required this.page,
    this.virtualWidth = 680.0,
    this.virtualHeight = 462.0,
    this.previewFit = BoxFit.fill,
    required this.isSelected,
    this.showIcon = true,
    required this.onSelect,
    required this.onCloseOrUnpin,
    this.onIndicatorTap,
    this.onContextMenu,
  });

  @override
  State<_AdwTabThumbnailCard> createState() => _AdwTabThumbnailCardState();
}

class _AdwTabThumbnailCardState extends State<_AdwTabThumbnailCard> {
  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final fg = theme.colors.windowForeground;

    return ListenableBuilder(
      listenable: widget.page,
      builder: (context, _) {
        final previewColor =
            widget.page.thumbnailColor ?? theme.colors.windowBackground;
        final closeBg = theme.colors.tabOverviewCloseBackground;

        return Listener(
          onPointerDown: (event) {
            if (event.buttons == kMiddleMouseButton && !widget.page.pinned) {
              widget.onCloseOrUnpin();
            } else if (event.buttons == kSecondaryMouseButton) {
              widget.onContextMenu?.call(event.position);
            }
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: widget.onSelect,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            key: widget.thumbnailKey,
                            decoration: BoxDecoration(
                              color: previewColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: fg.withValues(alpha: 0.08),
                                width: 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: IgnorePointer(
                                child: ExcludeFocus(
                                  child: ExcludeSemantics(
                                    child: FittedBox(
                                      fit: widget.previewFit,
                                      alignment: Alignment.topLeft,
                                      child: RepaintBoundary(
                                        child: SizedBox(
                                          width: widget.virtualWidth,
                                          height: widget.virtualHeight,
                                          child: widget.page.child,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (widget.page.indicatorIcon != null)
                            Positioned(
                              left: 8,
                              top: 8,
                              child: _TabCircleIconButton(
                                size: 28,
                                backgroundColor: closeBg,
                                onTap: widget.page.indicatorActivates
                                    ? widget.onIndicatorTap
                                    : null,
                                child: IconTheme(
                                  data: const IconThemeData(
                                    size: 14,
                                    color: AdwColors.light1,
                                  ),
                                  child: widget.page.indicatorIcon!,
                                ),
                              ),
                            ),
                          Positioned(
                            right: 8,
                            top: 8,
                            child: _TabCircleIconButton(
                              size: 28,
                              backgroundColor: closeBg,
                              onTap: widget.onCloseOrUnpin,
                              child: CustomPaint(
                                size: const Size(12, 12),
                                painter: widget.page.pinned
                                    ? const _TabUnpinPainter(
                                        color: AdwColors.light1,
                                      )
                                    : const _TabCloseCrossPainter(
                                        color: AdwColors.light1,
                                        strokeWidth: 2.0,
                                      ),
                              ),
                            ),
                          ),
                          if (widget.page.needsAttention)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: theme.colors.accentColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.page.loading) ...[
                          _AdwMiniSpinner(color: fg),
                          const SizedBox(width: 6),
                        ] else if (widget.showIcon &&
                            widget.page.icon != null) ...[
                          IconTheme(
                            data: IconThemeData(size: 16, color: fg),
                            child: widget.page.icon!,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            widget.page.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.typography.body.copyWith(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w400,
                              color: fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AdwMiniSpinner extends StatefulWidget {
  final Color color;

  const _AdwMiniSpinner({required this.color});

  @override
  State<_AdwMiniSpinner> createState() => _AdwMiniSpinnerState();
}

class _AdwMiniSpinnerState extends State<_AdwMiniSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: RotationTransition(
        turns: _controller,
        child: CustomPaint(
          size: const Size(14, 14),
          painter: _SpinnerArcPainter(color: widget.color),
        ),
      ),
    );
  }
}

class _SpinnerArcPainter extends CustomPainter {
  final Color color;

  const _SpinnerArcPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final track = Paint()
      ..color = color.withValues(alpha: 0.20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final rect = Offset.zero & size;
    canvas.drawArc(rect.deflate(1.5), 0, math.pi * 2, false, track);
    canvas.drawArc(rect.deflate(1.5), -math.pi / 2, math.pi * 1.2, false, arc);
  }

  @override
  bool shouldRepaint(covariant _SpinnerArcPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _TabCloseCrossPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  const _TabCloseCrossPainter({
    required this.color,
    this.strokeWidth = 1.8,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.22, size.height * 0.22),
      Offset(size.width * 0.78, size.height * 0.78),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.78, size.height * 0.22),
      Offset(size.width * 0.22, size.height * 0.78),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _TabCloseCrossPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

class _TabUnpinPainter extends CustomPainter {
  final Color color;

  const _TabUnpinPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.36),
      size.width * 0.20,
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.5, size.height * 0.56),
      Offset(size.width * 0.5, size.height * 0.86),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _TabUnpinPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _TabCounterFramePainter extends CustomPainter {
  final Color color;

  const _TabCounterFramePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 16.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(1.0 * u, 1.0 * u, 15.0 * u, 15.0 * u),
        Radius.circular(2.94 * u),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _TabCounterFramePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _OverviewSearchIconPainter extends CustomPainter {
  final Color color;

  const _OverviewSearchIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 16.0;
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(
          Rect.fromCircle(center: Offset(6.5 * u, 6.5 * u), radius: 6.5 * u))
      ..addOval(
          Rect.fromCircle(center: Offset(6.5 * u, 6.5 * u), radius: 4.5 * u));
    canvas.drawPath(ring, fillPaint);

    final handlePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * u
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(10.3 * u, 10.3 * u),
      Offset(14.0 * u, 14.0 * u),
      handlePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _OverviewSearchIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _OverviewTabNewIconPainter extends CustomPainter {
  final Color color;

  const _OverviewTabNewIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 16.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, 16 * u, 16 * u),
        Radius.circular(3 * u),
      ))
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(2 * u, 2 * u, 12 * u, 12 * u),
        Radius.circular(1 * u),
      ));
    canvas.drawPath(frame, paint);

    canvas.drawRect(Rect.fromLTWH(7 * u, 4 * u, 2 * u, 8 * u), paint);
    canvas.drawRect(Rect.fromLTWH(4 * u, 7 * u, 8 * u, 2 * u), paint);
  }

  @override
  bool shouldRepaint(covariant _OverviewTabNewIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
