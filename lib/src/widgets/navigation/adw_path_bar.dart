import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_text_selection.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';

/// Display mode for [AdwPathBar].
///
/// {@category Navigation}
enum AdwPathBarMode {
  /// Clickable breadcrumb segments (Nautilus-style) that switch into an
  /// editable location entry when clicked in empty space or triggered via
  /// [AdwPathBarController.beginEditing].
  breadcrumbs,

  /// Always-editable location / URL entry (Epiphany-style).
  locationEntry,
}

/// Active interactive state of an [AdwPathBar].
///
/// {@category Navigation}
enum AdwPathBarActiveMode {
  /// Default state: shows breadcrumbs (in [AdwPathBarMode.breadcrumbs]) or
  /// unfocused location entry (in [AdwPathBarMode.locationEntry]).
  idle,

  /// Editing a path or URL in the location entry.
  locationEditing,

  /// Inline search / filter input (Nautilus-style).
  search,
}

/// Immutable breadcrumb segment displayed inside [AdwPathBar].
///
/// {@category Navigation}
@immutable
class AdwPathSegment {
  /// Display label for this segment (e.g. `'Documents'`, `'Home'`).
  final String label;

  /// Full path or URI value represented by this segment.
  final String value;

  /// Optional leading icon widget (e.g. a home or drive icon).
  final Widget? icon;

  /// Whether this segment represents the root / home anchor.
  final bool isRoot;

  /// Creates a breadcrumb segment for [AdwPathBar].
  const AdwPathSegment({
    required this.label,
    required this.value,
    this.icon,
    this.isRoot = false,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdwPathSegment &&
          runtimeType == other.runtimeType &&
          label == other.label &&
          value == other.value &&
          isRoot == other.isRoot;

  @override
  int get hashCode => Object.hash(label, value, isRoot);
}

/// Programmatic controller for [AdwPathBar], enabling page-level shortcuts
/// (such as `Ctrl+L` for location editing or `Ctrl+F` for inline search).
///
/// {@category Navigation}
class AdwPathBarController extends ChangeNotifier {
  AdwPathBarActiveMode _activeMode = AdwPathBarActiveMode.idle;
  String? _pendingInitialText;
  int _requestSeq = 0;
  AdwPathSegment? Function(Offset globalPosition)? _segmentHitTester;
  String? _dropTargetSegmentValue;

  /// Value of the breadcrumb segment currently highlighted as a drop target.
  String? get dropTargetSegmentValue => _dropTargetSegmentValue;

  set dropTargetSegmentValue(String? value) {
    if (_dropTargetSegmentValue == value) return;
    _dropTargetSegmentValue = value;
    notifyListeners();
  }

  /// Returns the breadcrumb [AdwPathSegment] at [globalPosition], or `null`
  /// if no segment contains that point or breadcrumbs are not active.
  AdwPathSegment? segmentAtGlobalPosition(Offset globalPosition) =>
      _segmentHitTester?.call(globalPosition);

  /// Current active mode of [AdwPathBar].
  AdwPathBarActiveMode get activeMode => _activeMode;

  /// Whether [AdwPathBar] is currently in location-editing mode.
  bool get isEditing => _activeMode == AdwPathBarActiveMode.locationEditing;

  /// Whether [AdwPathBar] is currently in inline search mode.
  bool get isSearching => _activeMode == AdwPathBarActiveMode.search;

  String? _consumePendingInitialText() {
    final text = _pendingInitialText;
    _pendingInitialText = null;
    return text;
  }

  int get _requestId => _requestSeq;

  /// Switches [AdwPathBar] into location-editing mode, optionally pre-seeding
  /// the text field with [initialText].
  void beginEditing([String? initialText]) {
    _pendingInitialText = initialText;
    _activeMode = AdwPathBarActiveMode.locationEditing;
    _requestSeq++;
    notifyListeners();
  }

  /// Exits location-editing mode and restores breadcrumb display (when in
  /// [AdwPathBarMode.breadcrumbs]).
  void cancelEditing() {
    if (!isEditing) return;
    _pendingInitialText = null;
    _activeMode = AdwPathBarActiveMode.idle;
    notifyListeners();
  }

  /// Toggles between breadcrumb display and location-editing mode.
  void toggleEditing() {
    if (isEditing) {
      cancelEditing();
    } else {
      beginEditing();
    }
  }

  /// Switches [AdwPathBar] into inline search mode, optionally pre-seeding
  /// the search input with [initialQuery].
  void beginSearch([String? initialQuery]) {
    _pendingInitialText = initialQuery;
    _activeMode = AdwPathBarActiveMode.search;
    _requestSeq++;
    notifyListeners();
  }

  /// Exits inline search mode and restores the previous bar state.
  void cancelSearch() {
    if (!isSearching) return;
    _pendingInitialText = null;
    _activeMode = AdwPathBarActiveMode.idle;
    notifyListeners();
  }

  /// Toggles inline search mode.
  void toggleSearch() {
    if (isSearching) {
      cancelSearch();
    } else {
      beginSearch();
    }
  }

  void _syncModeFromWidget(AdwPathBarActiveMode mode) {
    if (_activeMode == mode) return;
    _activeMode = mode;
    notifyListeners();
  }
}

/// GNOME HIG path & location bar (`NautilusPathBar` / `EphyLocationEntry`).
///
/// Supports clickable breadcrumb segments in [AdwPathBarMode.breadcrumbs] with
/// seamless switching to an editable text entry (via clicking empty space,
/// `Ctrl+L`, or [AdwPathBarController.beginEditing]), as well as always-editable
/// URL/path input in [AdwPathBarMode.locationEntry] with an optional integrated
/// loading [progress] bar.
///
/// ```dart
/// AdwPathBar(
///   segments: [
///     AdwPathSegment(label: 'Home', value: '/home/user', isRoot: true),
///     AdwPathSegment(label: 'Documents', value: '/home/user/Documents'),
///   ],
///   onSegmentPressed: (segment) => openDirectory(segment.value),
///   onLocationSubmitted: (path) => openDirectory(path),
/// )
/// ```
///
/// {@category Navigation}
class AdwPathBar extends StatefulWidget {
  /// Breadcrumb segments shown in [AdwPathBarMode.breadcrumbs].
  final List<AdwPathSegment> segments;

  /// Full path or URI string used when editing or in [AdwPathBarMode.locationEntry].
  ///
  /// Falls back to `segments.last.value` when `null`.
  final String? location;

  /// Display mode of the bar. Defaults to [AdwPathBarMode.breadcrumbs].
  final AdwPathBarMode mode;

  /// Whether clicking empty space or pressing `Ctrl+L` switches from
  /// breadcrumbs into text-editing mode. Defaults to `true`.
  final bool allowLocationEditing;

  /// Optional controller for programmatic `beginEditing()` / `cancelEditing()`.
  final AdwPathBarController? controller;

  /// Called when a breadcrumb segment is clicked.
  final ValueChanged<AdwPathSegment>? onSegmentPressed;

  /// Called when a breadcrumb segment is right-clicked or long-pressed.
  final void Function(AdwPathSegment segment, Offset globalPosition)?
      onSegmentSecondaryTap;

  /// Called when the user submits a typed path or URL.
  final ValueChanged<String>? onLocationSubmitted;

  /// Called whenever the user edits the location text.
  final ValueChanged<String>? onLocationChanged;

  /// Optional leading widget inside the bar (e.g. security padlock or icon).
  final Widget? prefix;

  /// Optional trailing widget inside the bar (e.g. refresh or bookmark button).
  final Widget? suffix;

  /// Placeholder shown when the location entry is empty.
  final String? placeholder;

  /// Optional loading progress (`0.0`..`1.0`) rendered as a subtle accent bar
  /// along the bottom inner edge.
  final double? progress;

  /// Height of the bar in logical pixels. Defaults to `34.0`.
  final double height;

  /// Maximum width of the bar in logical pixels. Defaults to `double.infinity`
  /// so it expands to fill available width (e.g. inside [AdwHeaderBar]); pass a
  /// finite value (e.g. `560.0` or `720.0`) to cap its width.
  final double maxWidth;

  /// Whether to draw `/` separators between breadcrumb segments. Defaults to `true`.
  final bool showSeparators;

  /// Whether to select the entire location text when entering edit mode or
  /// focusing [AdwPathBarMode.locationEntry]. Defaults to `true`.
  final bool selectAllOnFocus;

  /// Whether tapping the active (last) breadcrumb segment switches into
  /// location-editing mode when [allowLocationEditing] is `true`. Defaults to `true`.
  final bool editOnCurrentSegmentTap;

  /// Placeholder shown in inline search mode. Defaults to `'Search…'`.
  final String? searchPlaceholder;

  /// Optional leading widget in inline search mode. Defaults to a magnifying glass.
  final Widget? searchPrefix;

  /// Optional trailing widget in inline search mode. Defaults to a clear/close button.
  final Widget? searchSuffix;

  /// Called whenever the inline search query changes.
  final ValueChanged<String>? onSearchChanged;

  /// Called when the user submits the inline search query.
  final ValueChanged<String>? onSearchSubmitted;

  /// Called when inline search mode is closed.
  final VoidCallback? onSearchClosed;

  /// Whether to show an inline search button on the trailing side when idle.
  /// Defaults to `false`.
  final bool showSearchButton;

  /// Creates a GNOME HIG path / location bar.
  /// Value of the breadcrumb segment currently highlighted as a drop target.
  final String? dropTargetSegmentValue;

  const AdwPathBar({
    super.key,
    this.segments = const [],
    this.location,
    this.mode = AdwPathBarMode.breadcrumbs,
    this.allowLocationEditing = true,
    this.controller,
    this.onSegmentPressed,
    this.onSegmentSecondaryTap,
    this.onLocationSubmitted,
    this.onLocationChanged,
    this.prefix,
    this.suffix,
    this.placeholder,
    this.progress,
    this.height = AdwMetrics.buttonMinHeight,
    this.maxWidth = double.infinity,
    this.showSeparators = true,
    this.selectAllOnFocus = true,
    this.editOnCurrentSegmentTap = true,
    this.searchPlaceholder,
    this.searchPrefix,
    this.searchSuffix,
    this.onSearchChanged,
    this.onSearchSubmitted,
    this.onSearchClosed,
    this.showSearchButton = false,
    this.dropTargetSegmentValue,
  });

  @override
  State<AdwPathBar> createState() => _AdwPathBarState();
}

class _AdwPathBarState extends State<AdwPathBar> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _segmentKeys = <String, GlobalKey>{};

  bool _isEditing = false;
  bool _isSearching = false;
  bool _focused = false;
  bool _hadFocusSinceEditStart = false;
  int _lastHandledRequestId = 0;
  String? _lastDropTargetSegmentValue;

  String get _resolvedLocation =>
      widget.location ??
      (widget.segments.isNotEmpty ? widget.segments.last.value : '');

  bool get _showingEntry =>
      !_isSearching &&
      (widget.mode == AdwPathBarMode.locationEntry || _isEditing);

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
    _searchFocusNode.addListener(_handleSearchFocusChange);
    _textController.addListener(_handleTextChange);
    _searchController.addListener(_handleTextChange);
    widget.controller?.addListener(_handleControllerChange);
    if (widget.controller != null) {
      widget.controller!._segmentHitTester = _hitTestSegment;
    }
    if (widget.mode == AdwPathBarMode.locationEntry) {
      _textController.text = _resolvedLocation;
    }
    _scrollBreadcrumbsToEnd();
  }

  @override
  void didUpdateWidget(covariant AdwPathBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._segmentHitTester == _hitTestSegment) {
        oldWidget.controller!._segmentHitTester = null;
      }
      oldWidget.controller?.removeListener(_handleControllerChange);
      widget.controller?.addListener(_handleControllerChange);
      if (widget.controller != null) {
        widget.controller!._segmentHitTester = _hitTestSegment;
      }
    }
    if (widget.mode == AdwPathBarMode.locationEntry &&
        !_focused &&
        _resolvedLocation != _textController.text) {
      _textController.text = _resolvedLocation;
    }
    if (oldWidget.segments != widget.segments) {
      _scrollBreadcrumbsToEnd();
    }
  }

  @override
  void dispose() {
    if (widget.controller?._segmentHitTester == _hitTestSegment) {
      widget.controller!._segmentHitTester = null;
    }
    widget.controller?.removeListener(_handleControllerChange);
    _focusNode.removeListener(_handleFocusChange);
    _searchFocusNode.removeListener(_handleSearchFocusChange);
    _textController.removeListener(_handleTextChange);
    _searchController.removeListener(_handleTextChange);
    _focusNode.dispose();
    _searchFocusNode.dispose();
    _textController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleControllerChange() {
    final controller = widget.controller;
    if (controller == null || !mounted) return;
    if (_lastDropTargetSegmentValue != controller.dropTargetSegmentValue) {
      _lastDropTargetSegmentValue = controller.dropTargetSegmentValue;
      setState(() {});
    }
    switch (controller.activeMode) {
      case AdwPathBarActiveMode.locationEditing:
        if (controller._requestId != _lastHandledRequestId || !_isEditing) {
          _lastHandledRequestId = controller._requestId;
          final initial = controller._consumePendingInitialText();
          _enterEditMode(initialText: initial);
        }
      case AdwPathBarActiveMode.search:
        if (controller._requestId != _lastHandledRequestId || !_isSearching) {
          _lastHandledRequestId = controller._requestId;
          final initial = controller._consumePendingInitialText();
          _enterSearchMode(initialQuery: initial);
        }
      case AdwPathBarActiveMode.idle:
        if (_isEditing) {
          _exitEditMode();
        } else if (_isSearching) {
          _exitSearchMode(notifyClosed: false);
        }
    }
  }

  void _selectAllLocationText() {
    if (!mounted || !_showingEntry) return;
    final len = _textController.text.length;
    _textController.selection = TextSelection(baseOffset: 0, extentOffset: len);
  }

  void _handleFocusChange() {
    if (!mounted) return;
    final hasFocus = _focusNode.hasFocus;
    if (hasFocus) {
      final wasFocused = _focused;
      _hadFocusSinceEditStart = true;
      if (!wasFocused && widget.selectAllOnFocus && _showingEntry) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _focusNode.hasFocus && _showingEntry) {
            _selectAllLocationText();
          }
        });
      }
    } else if (_isEditing &&
        _hadFocusSinceEditStart &&
        widget.mode == AdwPathBarMode.breadcrumbs) {
      _exitEditMode();
      return;
    }
    setState(() => _focused = hasFocus);
  }

  void _handleSearchFocusChange() {
    if (!mounted) return;
    // Keep search mode active even if focus moves to the file list.
    setState(() => _focused = _searchFocusNode.hasFocus);
  }

  void _handleTextChange() {
    if (mounted) {
      setState(() {});
    }
  }

  void _scrollBreadcrumbsToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (maxExtent > 0) {
        _scrollController.animateTo(
          maxExtent,
          duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
          curve: AdwCurves.standard,
        );
      }
    });
  }

  void _enterEditMode({String? initialText}) {
    if (!widget.allowLocationEditing &&
        widget.mode == AdwPathBarMode.breadcrumbs) {
      return;
    }
    if (_isSearching) {
      _searchController.clear();
      _isSearching = false;
    }
    final text = initialText ?? _resolvedLocation;
    _hadFocusSinceEditStart = false;
    _textController.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _isEditing = true);
    widget.controller
        ?._syncModeFromWidget(AdwPathBarActiveMode.locationEditing);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _showingEntry) {
        _focusNode.requestFocus();
        if (widget.selectAllOnFocus) {
          _selectAllLocationText();
        }
      }
    });
  }

  void _exitEditMode() {
    if (!_isEditing) return;
    _hadFocusSinceEditStart = false;
    if (_focusNode.hasFocus) {
      _focusNode.unfocus();
    }
    setState(() {
      _isEditing = false;
      _focused = false;
    });
    widget.controller?._syncModeFromWidget(AdwPathBarActiveMode.idle);
    _scrollBreadcrumbsToEnd();
  }

  void _enterSearchMode({String? initialQuery}) {
    if (_isEditing) {
      _hadFocusSinceEditStart = false;
      if (_focusNode.hasFocus) {
        _focusNode.unfocus();
      }
      _isEditing = false;
    }
    if (initialQuery != null) {
      _searchController.value = TextEditingValue(
        text: initialQuery,
        selection: TextSelection.collapsed(offset: initialQuery.length),
      );
    }
    setState(() => _isSearching = true);
    widget.controller?._syncModeFromWidget(AdwPathBarActiveMode.search);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isSearching) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  void _exitSearchMode({bool notifyClosed = true}) {
    if (!_isSearching) return;
    final hadQuery = _searchController.text.isNotEmpty;
    if (_searchFocusNode.hasFocus) {
      _searchFocusNode.unfocus();
    }
    _searchController.clear();
    setState(() {
      _isSearching = false;
      _focused = false;
    });
    widget.controller?._syncModeFromWidget(AdwPathBarActiveMode.idle);
    if (hadQuery) {
      widget.onSearchChanged?.call('');
    }
    if (notifyClosed) {
      widget.onSearchClosed?.call();
    }
    _scrollBreadcrumbsToEnd();
  }

  void _submitLocation(String value) {
    widget.onLocationSubmitted?.call(value);
    if (widget.mode == AdwPathBarMode.breadcrumbs) {
      _exitEditMode();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final bgColor =
        AdwColors.colorMixTransparent(theme.colors.windowForeground, 0.10);
    final radius = BorderRadius.circular(AdwMetrics.buttonRadius);
    final bool showFocusRing = _focused || _isEditing || _isSearching;
    final double? clampedProgress = widget.progress?.clamp(0.0, 1.0).toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double resolvedWidth = constraints.maxWidth.isFinite
            ? math.min(constraints.maxWidth, widget.maxWidth)
            : (widget.maxWidth.isFinite ? widget.maxWidth : 560.0);

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            if (widget.allowLocationEditing)
              const SingleActivator(LogicalKeyboardKey.keyL, control: true):
                  () => _enterEditMode(),
            if (_isSearching)
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  _exitSearchMode()
            else if (_isEditing && widget.mode == AdwPathBarMode.breadcrumbs)
              const SingleActivator(LogicalKeyboardKey.escape): _exitEditMode,
          },
          child: SizedBox(
            width: resolvedWidth,
            height: widget.height,
            child: ClipRRect(
              borderRadius: radius,
              child: AnimatedContainer(
                duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
                curve: AdwCurves.standard,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: radius,
                  border: showFocusRing
                      ? Border.all(
                          color: theme.colors.focusBorderColor,
                          width: 2.0,
                        )
                      : (theme.colors.isHighContrast
                          ? Border.all(
                              color: theme.colors.borderColor,
                              width: 1.0,
                            )
                          : null),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6.0),
                        child: Row(
                          children: [
                            if (!_isSearching && widget.prefix != null) ...[
                              IconTheme(
                                data: IconThemeData(
                                  color: theme.colors.secondaryForeground,
                                  size: 16.0,
                                ),
                                child: widget.prefix!,
                              ),
                              const SizedBox(width: 4.0),
                            ],
                            Expanded(
                              child: ScrollConfiguration(
                                behavior: ScrollConfiguration.of(context)
                                    .copyWith(scrollbars: false),
                                child: _isSearching
                                    ? _buildSearchEntry(theme)
                                    : (_showingEntry
                                        ? _buildLocationEntry(theme)
                                        : _buildBreadcrumbs(theme)),
                              ),
                            ),
                            if (!_isSearching && widget.showSearchButton) ...[
                              const SizedBox(width: 4.0),
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _enterSearchMode(),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4.0),
                                    child: CustomPaint(
                                      size: const Size(14, 14),
                                      painter: _PathSearchIconPainter(
                                        color: theme.colors.secondaryForeground,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            if (!_isSearching && widget.suffix != null) ...[
                              const SizedBox(width: 4.0),
                              IconTheme(
                                data: IconThemeData(
                                  color: theme.colors.secondaryForeground,
                                  size: 16.0,
                                ),
                                child: widget.suffix!,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (clampedProgress != null && clampedProgress > 0.0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 2.0,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: clampedProgress,
                            child: Container(
                              color: theme.colors.accentColor,
                            ),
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

  AdwPathSegment? _hitTestSegment(Offset globalPosition) {
    if (_showingEntry || _isSearching) return null;
    for (final segment in widget.segments) {
      final key = _segmentKeys[segment.value];
      final renderObject = key?.currentContext?.findRenderObject();
      if (renderObject is RenderBox && renderObject.hasSize) {
        final local = renderObject.globalToLocal(globalPosition);
        if ((Offset.zero & renderObject.size).contains(local)) {
          return segment;
        }
      }
    }
    return null;
  }

  Widget _buildBreadcrumbs(AdwThemeData theme) {
    return MouseRegion(
      cursor: widget.allowLocationEditing
          ? SystemMouseCursors.text
          : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.allowLocationEditing ? () => _enterEditMode() : null,
        child: SingleChildScrollView(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (int i = 0; i < widget.segments.length; i++) ...[
                if (i > 0 && widget.showSeparators)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2.0),
                    child: CustomPaint(
                      size: const Size(8, 14),
                      painter: _PathSeparatorPainter(
                        color: theme.colors.secondaryForeground
                            .withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                _AdwPathSegmentButton(
                  key: _segmentKeys.putIfAbsent(
                    widget.segments[i].value,
                    () => GlobalKey(),
                  ),
                  segment: widget.segments[i],
                  isCurrent: i == widget.segments.length - 1,
                  isDropTarget: (widget.dropTargetSegmentValue ??
                          widget.controller?.dropTargetSegmentValue) ==
                      widget.segments[i].value,
                  onPressed: (i == widget.segments.length - 1 &&
                          widget.allowLocationEditing &&
                          widget.editOnCurrentSegmentTap)
                      ? () => _enterEditMode()
                      : (widget.onSegmentPressed != null
                          ? () => widget.onSegmentPressed!(widget.segments[i])
                          : null),
                  onSecondaryTap: widget.onSegmentSecondaryTap != null
                      ? (pos) =>
                          widget.onSegmentSecondaryTap!(widget.segments[i], pos)
                      : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchEntry(AdwThemeData theme) {
    final textColor = theme.colors.windowForeground;
    return AdwInputBounds(
      child: TextFieldTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _searchFocusNode.requestFocus(),
          child: Row(
            children: [
              widget.searchPrefix ??
                  CustomPaint(
                    size: const Size(15, 15),
                    painter: _PathSearchIconPainter(
                      color: theme.colors.secondaryForeground,
                    ),
                  ),
              const SizedBox(width: 6.0),
              Expanded(
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    if (_searchController.text.isEmpty)
                      Text(
                        widget.searchPlaceholder ?? 'Search…',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.body.copyWith(
                          color: textColor.withValues(alpha: 0.55),
                        ),
                      ),
                    AdwEditableText(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      style: theme.typography.body.copyWith(color: textColor),
                      cursorColor: textColor,
                      backgroundCursorColor: theme.colors.windowBackground,
                      selectionColor:
                          theme.colors.accentColor.withValues(alpha: 0.30),
                      onTapOutside: (_) {
                        if (_searchFocusNode.hasFocus) {
                          _searchFocusNode.unfocus();
                        }
                      },
                      onChanged: widget.onSearchChanged,
                      onSubmitted: widget.onSearchSubmitted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4.0),
              widget.searchSuffix ??
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _exitSearchMode(),
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child: CustomPaint(
                          size: const Size(12, 12),
                          painter: _PathClearIconPainter(
                            color: theme.colors.secondaryForeground,
                          ),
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

  Widget _buildLocationEntry(AdwThemeData theme) {
    final textColor = theme.colors.windowForeground;
    return AdwInputBounds(
      child: TextFieldTapRegion(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _focusNode.requestFocus(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (widget.placeholder != null && _textController.text.isEmpty)
                  Text(
                    widget.placeholder!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.body.copyWith(
                      color: textColor.withValues(alpha: 0.55),
                    ),
                  ),
                AdwEditableText(
                  controller: _textController,
                  focusNode: _focusNode,
                  style: theme.typography.body.copyWith(color: textColor),
                  cursorColor: textColor,
                  backgroundCursorColor: theme.colors.windowBackground,
                  selectionColor:
                      theme.colors.accentColor.withValues(alpha: 0.30),
                  onTapOutside: (_) {
                    if (_focusNode.hasFocus) {
                      _focusNode.unfocus();
                    }
                  },
                  onChanged: widget.onLocationChanged,
                  onSubmitted: _submitLocation,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdwPathSegmentButton extends StatefulWidget {
  final AdwPathSegment segment;
  final bool isCurrent;
  final bool isDropTarget;
  final VoidCallback? onPressed;
  final ValueChanged<Offset>? onSecondaryTap;

  const _AdwPathSegmentButton({
    super.key,
    required this.segment,
    required this.isCurrent,
    this.isDropTarget = false,
    this.onPressed,
    this.onSecondaryTap,
  });

  @override
  State<_AdwPathSegmentButton> createState() => _AdwPathSegmentButtonState();
}

class _AdwPathSegmentButtonState extends State<_AdwPathSegmentButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final Color bgColor;
    if (widget.isDropTarget) {
      bgColor = theme.colors.accentColor.withValues(
        alpha: theme.colors.isDark ? 0.32 : 0.22,
      );
    } else if (_pressed) {
      bgColor = theme.colors.activeColor;
    } else if (_hovered) {
      bgColor = theme.colors.hoverColor;
    } else {
      bgColor = const Color(0x00000000);
    }

    final Color fgColor = widget.isDropTarget
        ? (theme.colors.isDark
            ? const Color(0xFFFFFFFF)
            : theme.colors.windowForeground)
        : (widget.isCurrent
            ? theme.colors.windowForeground
            : theme.colors.secondaryForeground);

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
        onTap: widget.onPressed,
        onSecondaryTapDown: widget.onSecondaryTap != null
            ? (details) => widget.onSecondaryTap!(details.globalPosition)
            : null,
        child: AnimatedContainer(
          duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
          curve: AdwCurves.standard,
          height: 26.0,
          padding: const EdgeInsets.symmetric(horizontal: 7.0),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(6.0),
            border: widget.isDropTarget
                ? Border.all(
                    color: theme.colors.accentColor,
                    width: 1.5,
                  )
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (widget.segment.icon != null) ...[
                IconTheme(
                  data: IconThemeData(color: fgColor, size: 15.0),
                  child: widget.segment.icon!,
                ),
                if (widget.segment.label.isNotEmpty) const SizedBox(width: 5.0),
              ],
              if (widget.segment.label.isNotEmpty)
                Text(
                  widget.segment.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.body.copyWith(
                    color: fgColor,
                    fontWeight:
                        widget.isCurrent ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PathSeparatorPainter extends CustomPainter {
  final Color color;

  const _PathSeparatorPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(size.width * 0.72, size.height * 0.16),
      Offset(size.width * 0.28, size.height * 0.84),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _PathSeparatorPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _PathSearchIconPainter extends CustomPainter {
  final Color color;

  const _PathSearchIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final radius = size.width * 0.32;
    final center = Offset(size.width * 0.42, size.height * 0.42);
    canvas.drawCircle(center, radius, paint);
    canvas.drawLine(
      Offset(center.dx + radius * 0.72, center.dy + radius * 0.72),
      Offset(size.width * 0.88, size.height * 0.88),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _PathSearchIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _PathClearIconPainter extends CustomPainter {
  final Color color;

  const _PathClearIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(size.width * 0.2, size.height * 0.2),
      Offset(size.width * 0.8, size.height * 0.8),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.8, size.height * 0.2),
      Offset(size.width * 0.2, size.height * 0.8),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _PathClearIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
