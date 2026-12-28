part of 'adw_tab_view.dart';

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

  /// Label for the floating new-tab pill button. Defaults to
  /// `AdwLocalizations.of(context).newTabLabel`.
  final String? newTabLabel;

  /// Optional builder for the overview header bar title.
  final String Function(int count)? tabCountLabelBuilder;

  /// Whether to display each page's `icon` beside the title underneath its
  /// thumbnail in the overview grid. Defaults to `true`.
  final bool showThumbnailIcons;

  /// Optional builder for rendering custom tab thumbnail previews instead of
  /// live captured snapshots.
  final Widget Function(BuildContext context, AdwTabPage page)?
      thumbnailBuilder;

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
    this.newTabLabel,
    this.tabCountLabelBuilder,
    this.showThumbnailIcons = true,
    this.thumbnailBuilder,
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
  final GlobalKey _childMeasureKey = GlobalKey();
  final Map<AdwTabPage, GlobalKey> _thumbnailKeys = {};
  final ScrollController _scrollController = ScrollController();
  late final AnimationController _transitionController;
  Rect? _cachedTargetRect;
  Rect? _cachedBodyRect;
  Size? _cachedBodyRectViewportSize;
  EdgeInsets? _cachedBodyRectPadding;
  Size? _lastViewportSize;
  EdgeInsets? _lastMediaPadding;
  bool _bodyMeasureScheduled = false;
  bool _refreshingThumbnails = false;
  bool _refreshScheduled = false;
  int _refreshAttempts = 0;
  bool? _lastIsDark;
  int? _lastPageCount;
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
    if (widget.open) {
      _scheduleLiveThumbnailRefresh(resetAttempts: true);
    }
  }

  void _endLiveThumbnailRefresh({bool notify = true}) {
    _refreshingThumbnails = false;
    widget.controller._setRenderAllPagesForCapture(false, notify: notify);
  }

  void _scheduleLiveThumbnailRefresh({bool resetAttempts = false}) {
    if (!widget.controller._hasPagesWithoutThumbnailBuilder(
      hasOverviewBuilder: widget.thumbnailBuilder != null,
    )) {
      _endLiveThumbnailRefresh(notify: false);
      return;
    }
    if (resetAttempts) {
      _refreshAttempts = 0;
    }
    if (_refreshScheduled || !widget.open || _refreshAttempts >= 2) {
      return;
    }
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted || !widget.open) {
        _endLiveThumbnailRefresh();
        return;
      }
      if (!_refreshingThumbnails) {
        _refreshingThumbnails = true;
        widget.controller._setRenderAllPagesForCapture(true);
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _finishLiveThumbnailRefresh();
        });
      } else {
        _finishLiveThumbnailRefresh();
      }
    });
  }

  void _finishLiveThumbnailRefresh() {
    if (!mounted) {
      _endLiveThumbnailRefresh(notify: false);
      return;
    }
    final measuredBody = _measureTabViewBodyRect();
    if (measuredBody != null) {
      _cachedBodyRect = measuredBody;
      _cachedBodyRectViewportSize = _lastViewportSize;
      _cachedBodyRectPadding = _lastMediaPadding;
    }
    if (widget.open) {
      final measuredTarget = _measureSelectedThumbnailRect();
      if (measuredTarget != null) {
        _cachedTargetRect = measuredTarget;
      }
    }
    widget.controller._captureAllPaintedPages();
    final needsRetry =
        widget.open && widget.controller._hasUnpaintedSizedPage();
    if (needsRetry && _refreshAttempts < 2) {
      _refreshAttempts++;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _finishLiveThumbnailRefresh();
      });
      setState(() {});
      return;
    }
    _refreshAttempts = 0;
    _endLiveThumbnailRefresh();
    setState(() {});
  }

  void _scheduleBodyRectMeasure() {
    if (_bodyMeasureScheduled) return;
    _bodyMeasureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bodyMeasureScheduled = false;
      if (!mounted) return;
      final measuredBody = _measureTabViewBodyRect();
      final measuredTarget =
          widget.open ? _measureSelectedThumbnailRect() : _cachedTargetRect;
      final changed = measuredBody != _cachedBodyRect ||
          _lastViewportSize != _cachedBodyRectViewportSize ||
          _lastMediaPadding != _cachedBodyRectPadding ||
          (widget.open && measuredTarget != _cachedTargetRect);
      if (measuredBody != null) {
        _cachedBodyRect = measuredBody;
        _cachedBodyRectViewportSize = _lastViewportSize;
        _cachedBodyRectPadding = _lastMediaPadding;
      }
      if (widget.open && measuredTarget != null) {
        _cachedTargetRect = measuredTarget;
      }
      if (changed) {
        setState(() {});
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
    final childContext = _childMeasureKey.currentContext;
    if (bodyContext == null || childContext == null) return null;
    final bodyBox = bodyContext.findRenderObject() as RenderBox?;
    final childBox = childContext.findRenderObject() as RenderBox?;
    if (bodyBox == null ||
        childBox == null ||
        !bodyBox.hasSize ||
        !childBox.hasSize) {
      return null;
    }
    // Measure relative to the untransformed child root so the resulting rect
    // stays exact even while the overview morph Transform is active.
    final topLeft = bodyBox.localToGlobal(Offset.zero, ancestor: childBox);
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
        final selected = widget.controller.selectedPage;
        final hasFallbackPages =
            widget.controller._hasPagesWithoutThumbnailBuilder(
          hasOverviewBuilder: widget.thumbnailBuilder != null,
        );
        if (hasFallbackPages &&
            selected != null &&
            selected.thumbnailBuilder == null) {
          widget.controller.capturePageThumbnail(selected, notify: false);
        }
        _focusBeforeOpen = FocusManager.instance.primaryFocus;
        _isPredictiveBackActive = false;
        _pendingCloseMeasure = false;
        _cachedBodyRect = _measureTabViewBodyRect();
        _cachedBodyRectViewportSize =
            _cachedBodyRect != null ? _lastViewportSize : null;
        _cachedBodyRectPadding =
            _cachedBodyRect != null ? _lastMediaPadding : null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !widget.open) return;
          _overviewFocusNode.requestFocus();
          _cachedTargetRect = _measureSelectedThumbnailRect();
          _transitionController.forward();
        });
        if (hasFallbackPages) {
          _scheduleLiveThumbnailRefresh(resetAttempts: true);
        }
      } else {
        _endLiveThumbnailRefresh(notify: false);
        _refreshAttempts = 0;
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
        final currentPadding =
            MediaQuery.maybePaddingOf(context) ?? EdgeInsets.zero;
        final measuredBody = _measureTabViewBodyRect();
        final selected = widget.controller.selectedPage;
        final bool bodyFreshNow = measuredBody != null &&
            measuredBody.width > 0 &&
            measuredBody.height > 0 &&
            _cachedBodyRectViewportSize == _lastViewportSize &&
            _cachedBodyRectPadding == currentPadding;
        final bool selectedReadyNow = selected == null ||
            (bodyFreshNow &&
                widget.controller
                    ._isPagePaintedAtSize(selected, measuredBody.size));
        if (measuredBody != null && bodyFreshNow) {
          _cachedBodyRect = measuredBody;
        }
        final measuredRect = _measureSelectedThumbnailRect();
        if (measuredRect != null && bodyFreshNow && selectedReadyNow) {
          _pendingCloseMeasure = false;
          _cachedTargetRect = measuredRect;
          _transitionController.reverse();
        } else {
          _pendingCloseMeasure = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || widget.open) return;
            setState(() {
              _pendingCloseMeasure = false;
              final nextBody = _measureTabViewBodyRect();
              if (nextBody != null) {
                _cachedBodyRect = nextBody;
                _cachedBodyRectViewportSize = _lastViewportSize;
                _cachedBodyRectPadding = _lastMediaPadding;
              }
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
    if (kIsWeb || !mounted || !widget.open || _isPredictiveBackActive) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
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
    _endLiveThumbnailRefresh(notify: false);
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
              final EdgeInsets mediaPadding = MediaQuery.paddingOf(context);
              final bool viewportChanged = _lastViewportSize != fullRect.size ||
                  _lastMediaPadding != mediaPadding;
              final bool isDark = theme.colors.isDark;
              final bool themeChanged =
                  _lastIsDark != null && _lastIsDark != isDark;
              final int pageCount = widget.controller.nPages;
              final bool pageCountChanged =
                  _lastPageCount != null && _lastPageCount != pageCount;
              _lastViewportSize = fullRect.size;
              _lastMediaPadding = mediaPadding;
              _lastIsDark = isDark;
              _lastPageCount = pageCount;
              if (viewportChanged &&
                  (widget.open || _transitionController.value > 0.0)) {
                _scheduleBodyRectMeasure();
              }
              if (widget.open &&
                  (viewportChanged || themeChanged || pageCountChanged)) {
                _scheduleLiveThumbnailRefresh(resetAttempts: true);
              }
              final bool bodyRectFresh = _cachedBodyRect != null &&
                  _cachedBodyRect!.width > 0 &&
                  _cachedBodyRect!.height > 0 &&
                  _cachedBodyRectViewportSize == fullRect.size &&
                  _cachedBodyRectPadding == mediaPadding;
              final double effectiveBodyW = bodyRectFresh
                  ? _cachedBodyRect!.width
                  : (fullRect.width > 0 ? fullRect.width : 480.0);
              final double effectiveBodyH = bodyRectFresh
                  ? _cachedBodyRect!.height
                  : (fullRect.height > 0 ? fullRect.height : 326.4);
              final double effectiveBodyAspect =
                  (effectiveBodyH / effectiveBodyW).clamp(0.35, 1.85);

              return AnimatedBuilder(
                animation: _transitionController,
                builder: (context, _) {
                  final rawT = _transitionController.value;
                  final showOverview = widget.open || rawT > 0.0;
                  final bool hideChildUntilBodyFresh =
                      !widget.open && rawT >= 1.0 && !bodyRectFresh;
                  final bool paintBehindForClose =
                      _pendingCloseMeasure && rawT >= 1.0;
                  final bool refreshBehindOverview =
                      (_refreshingThumbnails && rawT >= 1.0) ||
                          paintBehindForClose;
                  final showChild =
                      (!widget.open && !hideChildUntilBodyFresh) ||
                          rawT < 1.0 ||
                          _refreshingThumbnails ||
                          paintBehindForClose;
                  final bool paintChildOnTop = !refreshBehindOverview;

                  const adwEase = Cubic(0.25, 0.1, 0.25, 1.0);
                  final curvedT = adwEase.transform(rawT);
                  final fallbackRect = Rect.fromCenter(
                    center: fullRect.center,
                    width: fullRect.width * 0.88,
                    height: fullRect.height * 0.88,
                  );
                  final targetRect = _cachedTargetRect ?? fallbackRect;
                  final bodyRect = bodyRectFresh ? _cachedBodyRect! : fullRect;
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

                  return _AdwTabOverviewStack(
                    paintChildOnTop: paintChildOnTop,
                    children: [
                      showOverview
                          ? IgnorePointer(
                              ignoring: !widget.open,
                              child: ColoredBox(
                                color: theme.colors.overviewBackground,
                                child: Opacity(
                                  opacity: curvedT.clamp(0.0, 1.0),
                                  child: ListenableBuilder(
                                    listenable: widget.controller,
                                    builder: (context, _) {
                                      final allPages = widget.controller.pages;
                                      _thumbnailKeys.removeWhere(
                                        (page, _) => !allPages.contains(page),
                                      );
                                      final totalCount = allPages.length;
                                      final query =
                                          _searchQuery.trim().toLowerCase();
                                      final pinned = widget
                                          .controller.pinnedPages
                                          .where((p) =>
                                              query.isEmpty ||
                                              p.title
                                                  .toLowerCase()
                                                  .contains(query))
                                          .toList();
                                      final unpinned = widget
                                          .controller.unpinnedPages
                                          .where((p) =>
                                              query.isEmpty ||
                                              p.title
                                                  .toLowerCase()
                                                  .contains(query))
                                          .toList();

                                      return AdwToolbarView(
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
                                                showEndWindowControls: widget
                                                    .showEndWindowControls,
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
                                                      AdwLocalizations.of(
                                                              context)
                                                          .tabCountLabel(
                                                        totalCount,
                                                      ),
                                                ),
                                                end: widget.secondaryMenu,
                                              ),
                                              AdwSearchBar(
                                                revealed: _searchActive,
                                                controller: _searchController,
                                                focusNode: _searchFocusNode,
                                                placeholder:
                                                    AdwLocalizations.of(context)
                                                        .searchTabsPlaceholder,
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
                                                title: Text(
                                                  AdwLocalizations.of(context)
                                                      .noResultsTitle,
                                                ),
                                                description: Text(
                                                  AdwLocalizations.of(context)
                                                      .noResultsDescription,
                                                ),
                                              )
                                            else
                                              SafeArea(
                                                top: false,
                                                bottom: false,
                                                left: true,
                                                right: true,
                                                child: LayoutBuilder(
                                                  builder: (context,
                                                      scrollConstraints) {
                                                    return AdwScrollbar(
                                                      axisDirection:
                                                          AxisDirection.down,
                                                      controller:
                                                          _scrollController,
                                                      child:
                                                          SingleChildScrollView(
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
                                                                    pinned
                                                                        .length,
                                                                    maxPinnedCols,
                                                                  );
                                                                  final double
                                                                      pinnedGridW =
                                                                      pinnedCols *
                                                                              pinnedCardW +
                                                                          (pinnedCols - 1) *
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
                                                                          (pinnedRows - 1) *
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
                                                                    child:
                                                                        Stack(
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
                                                                              pinned[i],
                                                                            ),
                                                                            duration:
                                                                                reflowDuration,
                                                                            curve:
                                                                                AdwCurves.standard,
                                                                            left:
                                                                                pinnedGridLeft + (i % pinnedCols) * (pinnedCardW + pinnedGap),
                                                                            top:
                                                                                (i ~/ pinnedCols) * (pinnedCardH + pinnedGap),
                                                                            width:
                                                                                pinnedCardW,
                                                                            height:
                                                                                pinnedCardH,
                                                                            child:
                                                                                Opacity(
                                                                              opacity: (hideSelectedThumbnail && widget.controller.selectedPage == pinned[i]) ? 0.0 : 1.0,
                                                                              child: _AdwTabThumbnailCard(
                                                                                thumbnailKey: _thumbnailKeyFor(
                                                                                  pinned[i],
                                                                                ),
                                                                                page: pinned[i],
                                                                                virtualWidth: effectiveBodyW,
                                                                                virtualHeight: effectiveBodyH,
                                                                                previewFit: BoxFit.cover,
                                                                                isSelected: widget.controller.selectedPage == pinned[i],
                                                                                showIcon: widget.showThumbnailIcons,
                                                                                thumbnailBuilder: widget.thumbnailBuilder,
                                                                                onSelect: () {
                                                                                  widget.controller.selectPage(
                                                                                    pinned[i],
                                                                                  );
                                                                                  widget.onOpenChanged(
                                                                                    false,
                                                                                  );
                                                                                },
                                                                                onCloseOrUnpin: () => widget.controller.setPagePinned(
                                                                                  pinned[i],
                                                                                  false,
                                                                                ),
                                                                                onIndicatorTap: () => widget.controller.onIndicatorActivated?.call(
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
                                                                    spacing =
                                                                    16.0;
                                                                final double
                                                                    availW =
                                                                    constraints
                                                                        .maxWidth;
                                                                final int maxCols = availW <
                                                                        520.0
                                                                    ? 2
                                                                    : (availW /
                                                                            280.0)
                                                                        .floor()
                                                                        .clamp(
                                                                            1,
                                                                            4);
                                                                final int cols =
                                                                    unpinned
                                                                            .isEmpty
                                                                        ? 1
                                                                        : math
                                                                            .min(
                                                                            unpinned.length,
                                                                            maxCols,
                                                                          );
                                                                final double
                                                                    bodyAspect =
                                                                    effectiveBodyAspect;
                                                                final double
                                                                    bodyW =
                                                                    effectiveBodyW;
                                                                final double
                                                                    bodyH =
                                                                    effectiveBodyH;
                                                                final double
                                                                    cardWidth =
                                                                    cols == 1
                                                                        ? math
                                                                            .min(
                                                                            availW,
                                                                            math.min(
                                                                              520.0,
                                                                              math.max(
                                                                                240.0,
                                                                                (scrollConstraints.maxHeight - 160.0) / bodyAspect,
                                                                              ),
                                                                            ),
                                                                          )
                                                                        : math
                                                                            .min(
                                                                            360.0,
                                                                            (availW - (cols - 1) * spacing) /
                                                                                cols,
                                                                          );
                                                                final double
                                                                    previewWidth =
                                                                    math.max(
                                                                  1.0,
                                                                  cardWidth -
                                                                      12.0,
                                                                );
                                                                final double
                                                                    cardHeight =
                                                                    previewWidth *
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
                                                                          i < unpinned.length;
                                                                          i++)
                                                                        AnimatedPositioned(
                                                                          key:
                                                                              ObjectKey(
                                                                            unpinned[i],
                                                                          ),
                                                                          duration:
                                                                              reflowDuration,
                                                                          curve:
                                                                              AdwCurves.standard,
                                                                          left: gridLeft +
                                                                              (i % cols) * (cardWidth + spacing),
                                                                          top: (i ~/ cols) *
                                                                              (cardHeight + spacing),
                                                                          width:
                                                                              cardWidth,
                                                                          height:
                                                                              cardHeight,
                                                                          child:
                                                                              Opacity(
                                                                            opacity: (hideSelectedThumbnail && widget.controller.selectedPage == unpinned[i])
                                                                                ? 0.0
                                                                                : 1.0,
                                                                            child:
                                                                                _AdwTabThumbnailCard(
                                                                              thumbnailKey: _thumbnailKeyFor(
                                                                                unpinned[i],
                                                                              ),
                                                                              page: unpinned[i],
                                                                              virtualWidth: bodyW,
                                                                              virtualHeight: bodyH,
                                                                              previewFit: BoxFit.cover,
                                                                              isSelected: widget.controller.selectedPage == unpinned[i],
                                                                              showIcon: widget.showThumbnailIcons,
                                                                              thumbnailBuilder: widget.thumbnailBuilder,
                                                                              onSelect: () {
                                                                                widget.controller.selectPage(
                                                                                  unpinned[i],
                                                                                );
                                                                                widget.onOpenChanged(
                                                                                  false,
                                                                                );
                                                                              },
                                                                              onCloseOrUnpin: () => widget.controller.closePage(
                                                                                unpinned[i],
                                                                              ),
                                                                              onIndicatorTap: () => widget.controller.onIndicatorActivated?.call(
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
                                              ),
                                            if (widget.enableNewTab)
                                              Positioned(
                                                left: 0,
                                                right: 0,
                                                bottom: 18 +
                                                    adwBottomSystemInset(
                                                        context),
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
                                                        widget.onOpenChanged(
                                                            false);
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
                                                              color: theme
                                                                  .colors
                                                                  .accentForeground,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text(
                                                            widget
                                                                    .newTabLabel ??
                                                                AdwLocalizations
                                                                    .of(
                                                                  context,
                                                                ).newTabLabel,
                                                            style: theme
                                                                .typography
                                                                .heading
                                                                .copyWith(
                                                              color: theme
                                                                  .colors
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
                                      );
                                    },
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                      (showOverview && dimAlpha > 0)
                          ? Positioned.fill(
                              child: IgnorePointer(
                                child: ColoredBox(
                                  color: AdwColors.dark5
                                      .withValues(alpha: dimAlpha),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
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
                                            color: AdwColors.dark5.withValues(
                                              alpha: 0.28 *
                                                  curvedT.clamp(0.0, 1.0),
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
                                      child: KeyedSubtree(
                                        key: _childMeasureKey,
                                        child: widget.child,
                                      ),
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

/// Keeps the overview, dim scrim, and live child at fixed widget slots while
/// allowing the child to paint behind the opaque overview during a single-frame
/// live thumbnail refresh without reparenting or recreating its Element tree.
class _AdwTabOverviewStack extends Stack {
  final bool paintChildOnTop;

  const _AdwTabOverviewStack({
    required this.paintChildOnTop,
    required super.children,
  }) : super(fit: StackFit.expand);

  @override
  _RenderAdwTabOverviewStack createRenderObject(BuildContext context) {
    return _RenderAdwTabOverviewStack(
      alignment: alignment,
      textDirection: textDirection ?? Directionality.maybeOf(context),
      fit: fit,
      clipBehavior: clipBehavior,
      paintChildOnTop: paintChildOnTop,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAdwTabOverviewStack renderObject,
  ) {
    renderObject
      ..alignment = alignment
      ..textDirection = textDirection ?? Directionality.maybeOf(context)
      ..fit = fit
      ..clipBehavior = clipBehavior
      ..paintChildOnTop = paintChildOnTop;
  }
}

class _RenderAdwTabOverviewStack extends RenderStack {
  bool _paintChildOnTop;

  _RenderAdwTabOverviewStack({
    super.alignment,
    super.textDirection,
    super.fit,
    super.clipBehavior,
    required bool paintChildOnTop,
  }) : _paintChildOnTop = paintChildOnTop;

  bool get paintChildOnTop => _paintChildOnTop;
  set paintChildOnTop(bool value) {
    if (_paintChildOnTop == value) return;
    _paintChildOnTop = value;
    markNeedsPaint();
  }

  @override
  void paintStack(PaintingContext context, Offset offset) {
    if (_paintChildOnTop || childCount < 2) {
      super.paintStack(context, offset);
      return;
    }
    final liveChild = lastChild!;
    final liveParentData = liveChild.parentData! as StackParentData;
    context.paintChild(liveChild, liveParentData.offset + offset);

    RenderBox? child = firstChild;
    while (child != null && !identical(child, liveChild)) {
      final childParentData = child.parentData! as StackParentData;
      context.paintChild(child, childParentData.offset + offset);
      child = childParentData.nextSibling;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_paintChildOnTop || childCount < 2) {
      return super.hitTestChildren(result, position: position);
    }
    final liveChild = lastChild!;
    RenderBox? child =
        (liveChild.parentData! as StackParentData).previousSibling;
    while (child != null) {
      final childParentData = child.parentData! as StackParentData;
      final isHit = result.addWithPaintOffset(
        offset: childParentData.offset,
        position: position,
        hitTest: (BoxHitTestResult result, Offset transformed) {
          return child!.hitTest(result, position: transformed);
        },
      );
      if (isHit) return true;
      child = childParentData.previousSibling;
    }
    final liveParentData = liveChild.parentData! as StackParentData;
    return result.addWithPaintOffset(
      offset: liveParentData.offset,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) {
        return liveChild.hitTest(result, position: transformed);
      },
    );
  }
}
