import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';
import 'adw_popover.dart';

class _AdwDrilldownMenuPage {
  final String? title;
  final WidgetBuilder builder;

  const _AdwDrilldownMenuPage({
    this.title,
    required this.builder,
  });
}

/// Inherited navigation handle provided inside an [AdwDrilldownMenu].
///
/// Call [push] to slide a submenu page into view, or [pop] to return to the
/// previous page.
///
/// {@category Overlays}
class AdwDrilldownMenuScope extends InheritedWidget {
  /// Pushes a submenu page headed by [title] and built with [builder].
  final void Function(String title, WidgetBuilder builder) push;

  /// Pops the current submenu page and returns to the previous level.
  final VoidCallback pop;

  /// Creates an [AdwDrilldownMenuScope].
  const AdwDrilldownMenuScope({
    super.key,
    required this.push,
    required this.pop,
    required super.child,
  });

  /// Returns the nearest enclosing [AdwDrilldownMenuScope], if any.
  static AdwDrilldownMenuScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AdwDrilldownMenuScope>();

  @override
  bool updateShouldNotify(covariant AdwDrilldownMenuScope oldWidget) => false;
}

/// Multi-level sliding popover menu container backed by [AdwDrilldownMenuScope].
///
/// Renders [rootItems] on the initial page and smoothly slides nested submenu
/// pages horizontally inside an [AdwPopoverSurface] while preserving the active
/// page's widget state across animation boundaries.
///
/// {@category Overlays}
class AdwDrilldownMenu extends StatefulWidget {
  /// Menu items displayed on the root level.
  final List<Widget> rootItems;

  /// Optional slide transition duration before [AdwCurves.resolve].
  /// Defaults to [AdwCurves.normalDuration] (`200ms`).
  final Duration transitionDuration;

  /// Creates an [AdwDrilldownMenu].
  const AdwDrilldownMenu({
    super.key,
    required this.rootItems,
    this.transitionDuration = AdwCurves.normalDuration,
  });

  @override
  State<AdwDrilldownMenu> createState() => _AdwDrilldownMenuState();
}

class _AdwDrilldownMenuState extends State<AdwDrilldownMenu>
    with SingleTickerProviderStateMixin {
  final List<_AdwDrilldownMenuPage> _stack = [];
  late final AnimationController _controller;
  late final Animation<double> _progress;
  _AdwDrilldownMenuPage? _outgoing;
  Widget? _outgoingWidget;
  bool _popping = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.transitionDuration,
      value: 1.0,
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted && _outgoing != null) {
        setState(() {
          _outgoing = null;
          _outgoingWidget = null;
        });
      }
    });
    _stack.add(
      _AdwDrilldownMenuPage(
        builder: (_) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.rootItems,
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration =
        AdwCurves.resolve(context, widget.transitionDuration);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _push(String title, WidgetBuilder builder) {
    final prevPage = _stack.last;
    final prevDepth = _stack.length;
    final prevWidget = _buildPage(context, prevPage, prevDepth);
    setState(() {
      _outgoing = prevPage;
      _outgoingWidget = prevWidget;
      _popping = false;
      _stack.add(_AdwDrilldownMenuPage(title: title, builder: builder));
    });
    _controller.forward(from: 0.0);
  }

  void _pop() {
    if (_stack.length <= 1) return;
    final prevPage = _stack.last;
    final prevDepth = _stack.length;
    final prevWidget = _buildPage(context, prevPage, prevDepth);
    setState(() {
      _outgoing = prevPage;
      _outgoingWidget = prevWidget;
      _popping = true;
      _stack.removeLast();
    });
    _controller.forward(from: 0.0);
  }

  Widget _buildPage(
    BuildContext context,
    _AdwDrilldownMenuPage page,
    int depth,
  ) {
    final theme = AdwTheme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return KeyedSubtree(
      key: ValueKey<String>('menu_depth_${depth}_${page.title ?? ''}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (page.title != null)
            AdwPopoverMenuItem(
              label: page.title!,
              leading: SizedBox(
                width: 16,
                height: 16,
                child: CustomPaint(
                  painter: AdwChevronPainter(
                    direction: isRtl
                        ? AdwGlyphDirection.right
                        : AdwGlyphDirection.left,
                    color: theme.colors.secondaryForeground,
                  ),
                ),
              ),
              onTap: _pop,
            ),
          Builder(builder: page.builder),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final dirSign = isRtl ? -1.0 : 1.0;
    final current = _stack.last;
    final currentDepth = _stack.length;
    final outgoingWidget = _outgoingWidget;

    final currentWidget = RepaintBoundary(
      child: _buildPage(context, current, currentDepth),
    );

    // Keep the Stack and child[0] slot stable across animation start/end so
    // the active page's State (e.g. async loaders) is never torn down and
    // re-mounted when the outgoing page clears.
    return AdwDrilldownMenuScope(
      push: _push,
      pop: _pop,
      child: ClipRect(
        child: AnimatedSize(
          duration: AdwCurves.resolve(
            context,
            const Duration(milliseconds: 180),
          ),
          curve: Curves.easeOutCubic,
          alignment: AlignmentDirectional.topStart,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              AnimatedBuilder(
                animation: _progress,
                builder: (context, child) {
                  final inDx = outgoingWidget == null
                      ? 0.0
                      : (_popping
                          ? (_progress.value - 1.0) * dirSign
                          : (1.0 - _progress.value) * dirSign);
                  return FractionalTranslation(
                    translation: Offset(inDx, 0.0),
                    child: child,
                  );
                },
                child: currentWidget,
              ),
              if (outgoingWidget != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder: (context, child) {
                        final t = _progress.value;
                        final outDx = (_popping ? t : -t) * dirSign;
                        return FractionalTranslation(
                          translation: Offset(outDx, 0.0),
                          child: child,
                        );
                      },
                      child: RepaintBoundary(
                        child: outgoingWidget,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
