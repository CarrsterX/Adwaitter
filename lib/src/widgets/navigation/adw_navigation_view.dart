import 'package:flutter/widgets.dart';

import '../layout/adw_shortcut_scope.dart';
import 'adw_navigation_transition.dart';

/// A page inside an [AdwNavigationView], mirroring GNOME Libadwaita's
/// `AdwNavigationPage`.
///
/// Each page has a [title] (used by [AdwNavigationView] and [AdwHeaderBar]),
/// an optional [tag] for programmatic pop-to-tag navigation, and a [canPop] flag
/// controlling whether back navigation and predictive swipe-back are enabled.
///
/// {@category Navigation}
class AdwNavigationPage extends StatelessWidget {
  /// Optional identifier used by [AdwNavigationViewController.popToTag].
  final String? tag;

  /// Human-readable page title.
  final String title;

  /// Whether this page can be popped via back button or predictive swipe-back.
  final bool canPop;

  /// Called when this page becomes the top visible page.
  final VoidCallback? onShown;

  /// Called when this page is covered or popped.
  final VoidCallback? onHidden;

  /// Called when this page is popped from the navigation stack.
  final VoidCallback? onPopped;

  /// Page body widget.
  final Widget child;

  const AdwNavigationPage({
    super.key,
    this.tag,
    required this.title,
    this.canPop = true,
    this.onShown,
    this.onHidden,
    this.onPopped,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: canPop,
      child: child,
    );
  }
}

/// Inherited scope exposed by [AdwNavigationView] to descendant widgets such as
/// [AdwHeaderBar] and [AdwNavigationPage] children.
///
/// {@category Navigation}
class AdwNavigationViewScope extends InheritedWidget {
  /// Controller managing the enclosing [AdwNavigationView] stack.
  final AdwNavigationViewController controller;

  /// Whether the top page can currently be popped.
  final bool canPop;

  /// Title of the currently visible [AdwNavigationPage], if any.
  final String? visiblePageTitle;

  /// Creates a navigation view scope.
  const AdwNavigationViewScope({
    super.key,
    required this.controller,
    required this.canPop,
    this.visiblePageTitle,
    required super.child,
  });

  /// Returns the nearest [AdwNavigationViewScope], or `null` if absent.
  static AdwNavigationViewScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwNavigationViewScope>();
  }

  /// Returns the nearest [AdwNavigationViewScope], asserting if absent.
  static AdwNavigationViewScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(
      scope != null,
      'No AdwNavigationViewScope found in context. Wrap with AdwNavigationView.',
    );
    return scope!;
  }

  @override
  bool updateShouldNotify(covariant AdwNavigationViewScope oldWidget) {
    return controller != oldWidget.controller ||
        canPop != oldWidget.canPop ||
        visiblePageTitle != oldWidget.visiblePageTitle;
  }
}

/// Controller for managing the navigation stack of an [AdwNavigationView].
///
/// {@category Navigation}
class AdwNavigationViewController extends ChangeNotifier {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final List<AdwNavigationPage> _stack = <AdwNavigationPage>[];
  final Map<Route<dynamic>, AdwNavigationPage> _routePages =
      <Route<dynamic>, AdwNavigationPage>{};
  bool _defaultPopOnSwipe = true;
  bool _defaultAllowMouseDrag = true;

  /// Whether the stack has more than one page and the top page allows popping.
  bool get canPop => _stack.length > 1 && (_stack.last.canPop);

  /// Currently visible top page, if any.
  AdwNavigationPage? get visiblePage => _stack.isEmpty ? null : _stack.last;

  /// Unmodifiable snapshot of the current navigation stack.
  List<AdwNavigationPage> get navigationStack =>
      List<AdwNavigationPage>.unmodifiable(_stack);

  void _attachViewConfig({
    required List<AdwNavigationPage> initialPages,
    required bool popOnSwipe,
    required bool allowMouseDrag,
    bool resetStack = false,
  }) {
    _defaultPopOnSwipe = popOnSwipe;
    _defaultAllowMouseDrag = allowMouseDrag;
    if (resetStack) {
      _routePages.clear();
      _stack
        ..clear()
        ..addAll(initialPages);
    } else if (_stack.isEmpty) {
      _stack.addAll(initialPages);
    }
  }

  void _registerRoute(Route<dynamic> route, AdwNavigationPage page) {
    _routePages[route] = page;
  }

  /// Pushes [page] onto the navigation stack with Libadwaita slide & spring transition.
  Future<T?> push<T>(
    AdwNavigationPage page, {
    @Deprecated(
      'Mouse-drag swipe-back is disabled to avoid interfering with text '
      'selection; trackpad and touch gestures remain active automatically.',
    )
    bool? allowMouseDrag,
  }) async {
    final nav = _navigatorKey.currentState;
    if (nav == null) return null;

    if (_stack.isNotEmpty) {
      _stack.last.onHidden?.call();
    }
    _stack.add(page);
    page.onShown?.call();
    notifyListeners();

    final route = AdwNavigationPageRoute<T>(
      settings: RouteSettings(name: page.tag ?? page.title),
      allowSwipeBack: _defaultPopOnSwipe && page.canPop,
      // ignore: deprecated_member_use_from_same_package
      allowMouseDrag: allowMouseDrag ?? _defaultAllowMouseDrag,
      builder: (context) => AdwNavigationViewScope(
        controller: this,
        canPop: page.canPop,
        visiblePageTitle: page.title,
        child: page,
      ),
    );
    _registerRoute(route, page);
    final result = await nav.push<T>(route);

    return result;
  }

  /// Pops the top page if [canPop] is true.
  Future<bool> pop<T>([T? result]) async {
    final nav = _navigatorKey.currentState;
    if (nav == null || !canPop) return false;
    return nav.maybePop<T>(result);
  }

  /// Pops pages until the page matching [tag] is on top.
  bool popToTag(String tag) {
    final nav = _navigatorKey.currentState;
    if (nav == null) return false;
    final index = _stack.lastIndexWhere((p) => p.tag == tag);
    if (index == -1 || index == _stack.length - 1) return false;
    final targetPage = _stack[index];
    nav.popUntil(
      (route) => identical(_routePages[route], targetPage) || route.isFirst,
    );
    return true;
  }

  void _handleRoutePopped(Route<dynamic> route) {
    final popped = _routePages.remove(route);
    if (popped == null) return;
    final idx = _stack.lastIndexOf(popped);
    if (idx == -1) return;
    final wasTop = idx == _stack.length - 1;
    _stack.removeAt(idx);
    popped.onHidden?.call();
    popped.onPopped?.call();
    if (wasTop && _stack.isNotEmpty) {
      _stack.last.onShown?.call();
    }
    notifyListeners();
  }
}

/// Page-based stack navigation container mirroring GNOME Libadwaita's
/// `AdwNavigationView`.
///
/// Provides native Libadwaita horizontal slide transitions, predictive swipe-back
/// gestures (touch, trackpad, optional mouse drag, and system predictive back),
/// and [AdwNavigationViewScope] for automatic header bar back-button integration.
///
/// ```dart
/// const AdwNavigationView(
///   initialPage: AdwNavigationPage(
///     title: 'Home',
///     child: AdwStatusPage(title: Text('Root Page')),
///   ),
/// )
/// ```
///
/// See also:
///
/// * [AdwNavigationPage], representing each page pushed onto the stack.
/// * [AdwNavigationViewController], for pushing and popping pages.
/// * [AdwNavigationSplitView], which uses [AdwNavigationView] when collapsed.
///
/// {@category Navigation}
class AdwNavigationView extends StatefulWidget {
  /// The root page displayed at the bottom of the navigation stack.
  final AdwNavigationPage initialPage;

  /// Optional pre-populated navigation stack (bottom-to-top) used on initial mount.
  final List<AdwNavigationPage>? initialPages;

  /// Optional external controller; an internal controller is created if omitted.
  final AdwNavigationViewController? controller;

  /// Whether horizontal mouse dragging can trigger predictive back gestures.
  @Deprecated(
    'Mouse-drag swipe-back is disabled to avoid interfering with text '
    'selection; trackpad and touch gestures remain active automatically.',
  )
  final bool allowMouseDrag;

  /// Whether horizontal touch/trackpad swipe-back gestures are enabled.
  final bool popOnSwipe;

  const AdwNavigationView({
    super.key,
    required this.initialPage,
    this.initialPages,
    this.controller,
    @Deprecated(
      'Mouse-drag swipe-back is disabled to avoid interfering with text '
      'selection; trackpad and touch gestures remain active automatically.',
    )
    this.allowMouseDrag = true,
    this.popOnSwipe = true,
  });

  @override
  State<AdwNavigationView> createState() => _AdwNavigationViewState();
}

class _AdwNavigationViewState extends State<AdwNavigationView> {
  late AdwNavigationViewController _controller;
  late AdwNavigationViewObserver _observer;
  bool _ownsController = false;

  List<AdwNavigationPage> get _effectiveInitialPages =>
      (widget.initialPages != null && widget.initialPages!.isNotEmpty)
          ? widget.initialPages!
          : <AdwNavigationPage>[widget.initialPage];

  void _attachController(
    AdwNavigationViewController? external, {
    required bool resetStack,
  }) {
    if (external != null) {
      _controller = external;
      _ownsController = false;
    } else {
      _controller = AdwNavigationViewController();
      _ownsController = true;
    }
    _controller._attachViewConfig(
      initialPages: _effectiveInitialPages,
      popOnSwipe: widget.popOnSwipe,
      // ignore: deprecated_member_use_from_same_package
      allowMouseDrag: widget.allowMouseDrag,
      resetStack: resetStack,
    );
    _controller.addListener(_onStackChanged);
    _observer = AdwNavigationViewObserver(
      controller: _controller,
      onPop: _controller._handleRoutePopped,
      onPopCompleted: _dispatchNavigationNotification,
    );
  }

  @override
  void initState() {
    super.initState();
    _attachController(widget.controller, resetStack: true);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _dispatchNavigationNotification());
  }

  @override
  void didUpdateWidget(covariant AdwNavigationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _controller.removeListener(_onStackChanged);
      if (_ownsController) {
        _controller.dispose();
      }
      _attachController(widget.controller, resetStack: true);
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _dispatchNavigationNotification());
    } else if (widget.popOnSwipe != oldWidget.popOnSwipe ||
        // ignore: deprecated_member_use_from_same_package
        widget.allowMouseDrag != oldWidget.allowMouseDrag) {
      _controller._attachViewConfig(
        initialPages: _effectiveInitialPages,
        popOnSwipe: widget.popOnSwipe,
        // ignore: deprecated_member_use_from_same_package
        allowMouseDrag: widget.allowMouseDrag,
      );
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onStackChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _dispatchNavigationNotification() {
    if (!mounted) return;
    NavigationNotification(canHandlePop: _controller.canPop).dispatch(context);
  }

  void _onStackChanged() {
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _dispatchNavigationNotification());
    }
  }

  Route<dynamic> _buildPageRoute(
    AdwNavigationPage page, {
    required bool isRoot,
  }) {
    final route = AdwNavigationPageRoute<dynamic>(
      settings: RouteSettings(
        name: page.tag ?? page.title,
      ),
      allowSwipeBack: !isRoot && widget.popOnSwipe && page.canPop,
      // ignore: deprecated_member_use_from_same_package
      allowMouseDrag: widget.allowMouseDrag,
      builder: (context) => AdwNavigationViewScope(
        controller: _controller,
        canPop: !isRoot && page.canPop,
        visiblePageTitle: page.title,
        child: page,
      ),
    );
    _controller._registerRoute(route, page);
    return route;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveInitialPages =
        (widget.initialPages != null && widget.initialPages!.isNotEmpty)
            ? widget.initialPages!
            : <AdwNavigationPage>[widget.initialPage];
    // When at the root page (stack length <= 1), AdwNavigationView has nothing
    // to pop internally — allow the enclosing route (e.g. AdwAboutDialog /
    // AdwPreferencesDialog) to handle close buttons, scrim taps, and back
    // gestures even if the root AdwNavigationPage sets canPop: false.
    final allowParentPop = _controller.navigationStack.length <= 1;

    return ClipRect(
      child: PopScope(
        canPop: allowParentPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _controller.canPop) {
            _controller.pop();
          }
        },
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) => adwHandleMouseNavigationEvent(
            event,
            onBack: _controller.canPop ? _controller.pop : null,
          ),
          child: Navigator(
            key: _controller._navigatorKey,
            observers: [_observer],
            onGenerateInitialRoutes: (navigator, initialRoute) {
              return <Route<dynamic>>[
                for (int i = 0; i < effectiveInitialPages.length; i++)
                  _buildPageRoute(
                    effectiveInitialPages[i],
                    isRoot: i == 0,
                  ),
              ];
            },
            onGenerateRoute: (settings) {
              return _buildPageRoute(widget.initialPage, isRoot: true);
            },
          ),
        ),
      ),
    );
  }
}

/// Internal [NavigatorObserver] synchronizing an [AdwNavigationViewController]
/// with Flutter's underlying [Navigator] route stack.
///
/// {@category Navigation}
class AdwNavigationViewObserver extends NavigatorObserver {
  /// Controller notified when routes are popped.
  final AdwNavigationViewController controller;

  /// Callback invoked with the popped [Route].
  final void Function(Route<dynamic> route) onPop;

  /// Optional callback invoked after pop notification completes.
  final VoidCallback? onPopCompleted;

  AdwNavigationViewObserver({
    required this.controller,
    required this.onPop,
    this.onPopCompleted,
  });

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    onPop(route);
    route.popped.whenComplete(() => onPopCompleted?.call());
  }
}
