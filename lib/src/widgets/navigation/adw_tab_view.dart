import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../core/adw_insets.dart';
import '../../core/adw_scrollbar.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../containers/adw_status_page.dart';
import '../controls/adw_button.dart';
import '../controls/adw_search_bar.dart';
import '../display/adw_spinner.dart';
import '../layout/adw_header_bar.dart';
import '../layout/adw_toolbar_view.dart';

part 'adw_tab_bar.dart';
part 'adw_tab_overview.dart';
part 'adw_tab_thumbnail.dart';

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
