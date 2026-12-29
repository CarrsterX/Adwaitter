import 'package:flutter/widgets.dart';

/// A named layout definition for [AdwMultiLayoutView] (`AdwLayout`).
///
/// {@category Layout}
class AdwLayout {
  /// Unique name identifying this layout (matched by [AdwMultiLayoutView.layoutName]).
  final String name;

  /// Widget tree containing [AdwLayoutSlot] placeholders for this layout.
  final Widget content;

  /// Creates a named layout definition.
  const AdwLayout({
    required this.name,
    required this.content,
  });
}

/// Placeholder slot inside an [AdwLayout] that renders the child widget
/// registered under [id] in the enclosing [AdwMultiLayoutView] (`AdwLayoutSlot`).
///
/// {@category Layout}
class AdwLayoutSlot extends StatelessWidget {
  /// Key matching an entry in [AdwMultiLayoutView.children].
  final String id;

  /// Creates a named slot placeholder inside an [AdwLayout].
  const AdwLayoutSlot({
    super.key,
    required this.id,
  });

  @override
  Widget build(BuildContext context) {
    final scope = _AdwMultiLayoutScope.maybeOf(context);
    final child = scope?.children[id];
    if (child == null) return const SizedBox.shrink();
    final slotKey = scope?.slotKeys[id];
    return KeyedSubtree(key: slotKey, child: child);
  }
}

/// Container that switches between multiple [AdwLayout] definitions while
/// reusing named slot [children] across layouts (`AdwMultiLayoutView`).
///
/// ```dart
/// AdwMultiLayoutView(
///   layoutName: isWide ? 'wide' : 'compact',
///   children: const {'main': Text('Shared Child')},
///   layouts: const [
///     AdwLayout(name: 'wide', content: Row(children: [AdwLayoutSlot(id: 'main')])),
///     AdwLayout(name: 'compact', content: Column(children: [AdwLayoutSlot(id: 'main')])),
///   ],
/// )
/// ```
///
/// See also:
///
/// * [AdwBreakpointBin], for driving [layoutName] from viewport breakpoints.
///
/// {@category Layout}
class AdwMultiLayoutView extends StatefulWidget {
  /// Available named layout definitions.
  final List<AdwLayout> layouts;

  /// Active layout name matching one of [layouts]. Falls back to the first
  /// layout when `null` or unmatched.
  final String? layoutName;

  /// Shared child widgets indexed by slot ID and rendered via [AdwLayoutSlot].
  final Map<String, Widget> children;

  /// Creates a multi-layout container.
  const AdwMultiLayoutView({
    super.key,
    required this.layouts,
    this.layoutName,
    this.children = const <String, Widget>{},
  });

  @override
  State<AdwMultiLayoutView> createState() => _AdwMultiLayoutViewState();
}

class _AdwMultiLayoutViewState extends State<AdwMultiLayoutView> {
  final Map<String, GlobalKey> _slotKeys = <String, GlobalKey>{};

  void _syncSlotKeys() {
    _slotKeys.removeWhere((id, _) => !widget.children.containsKey(id));
    for (final id in widget.children.keys) {
      _slotKeys.putIfAbsent(id, GlobalKey.new);
    }
  }

  @override
  void initState() {
    super.initState();
    _syncSlotKeys();
  }

  @override
  void didUpdateWidget(covariant AdwMultiLayoutView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSlotKeys();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.layouts.isEmpty) {
      return const SizedBox.shrink();
    }

    AdwLayout activeLayout = widget.layouts.first;
    if (widget.layoutName != null) {
      for (final layout in widget.layouts) {
        if (layout.name == widget.layoutName) {
          activeLayout = layout;
          break;
        }
      }
    }

    return _AdwMultiLayoutScope(
      children: widget.children,
      slotKeys: Map<String, GlobalKey>.unmodifiable(_slotKeys),
      child: activeLayout.content,
    );
  }
}

class _AdwMultiLayoutScope extends InheritedWidget {
  final Map<String, Widget> children;
  final Map<String, GlobalKey> slotKeys;

  const _AdwMultiLayoutScope({
    required this.children,
    required this.slotKeys,
    required super.child,
  });

  static _AdwMultiLayoutScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_AdwMultiLayoutScope>();
  }

  @override
  bool updateShouldNotify(_AdwMultiLayoutScope oldWidget) {
    return children != oldWidget.children || slotKeys != oldWidget.slotKeys;
  }
}
