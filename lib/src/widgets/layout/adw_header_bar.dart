import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../core/adw_glyphs.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_desktop_settings.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';
import '../controls/adw_button.dart';
import '../navigation/adw_navigation_view.dart';
import '../overlays/adw_bottom_sheet.dart';
import '../overlays/adw_dialog.dart';
import 'adw_window.dart';
import 'adw_window_controls.dart';
import 'adw_window_title.dart';

/// Official Libadwaita header bar widget (`AdwHeaderBar`).
///
/// Features an optically centered title, [start]/[end] action slots, automatic
/// back button inside [AdwNavigationView], native window controls, and a
/// background drag area for desktop CSD window movement.
///
/// ```dart
/// AdwHeaderBar(
///   titleWidget: const AdwWindowTitle(
///     title: 'Documents',
///     subtitle: 'Recent files',
///   ),
///   end: AdwButton.flat(
///     onPressed: () {},
///     child: const Icon(AdwIcons.open_menu_symbolic, size: 16),
///   ),
/// )
/// ```
///
/// See also:
///
/// * [AdwWindowTitle], for standard title + subtitle header content.
/// * [AdwToolbarView], which hosts top/bottom header bars with scroll shades.
/// * [AdwWindowControls], for standalone minimize/maximize/close buttons.
///
/// {@category Layout}
class AdwHeaderBar extends StatelessWidget {
  /// Default internal padding matching upstream Libadwaita (`6px 7px`).
  static const EdgeInsets defaultPadding =
      EdgeInsets.fromLTRB(7.0, 6.0, 7.0, 6.0);

  /// Optional title widget when [titleWidget] is not provided.
  final Widget? title;

  /// Optional subtitle widget displayed below [title].
  final Widget? subtitle;

  /// Custom center widget (commonly [AdwWindowTitle] or [AdwViewSwitcher]).
  final Widget? titleWidget;

  /// Optional leading action widget(s) packed on the start side.
  final Widget? start;

  /// Optional trailing action widget(s) packed on the end side.
  final Widget? end;

  /// Whether to show native CSD window control buttons. Defaults to `true`.
  final bool showWindowControls;

  /// Whether to show window controls on the start edge (per desktop layout).
  /// Defaults to `true`.
  final bool showStartWindowControls;

  /// Whether to show window controls on the end edge (per desktop layout).
  /// Defaults to `true`.
  final bool showEndWindowControls;

  /// Whether to automatically display a back button when inside a poppable
  /// [AdwNavigationView]. Defaults to `true`.
  final bool showBackButton;

  /// Whether to display the center title area. Defaults to `true`.
  final bool showTitle;

  /// Optional custom widget replacing the default [AdwWindowControls].
  final Widget? windowControls;

  /// Internal padding around header bar children. Defaults to [defaultPadding].
  final EdgeInsetsGeometry padding;

  /// Whether the header bar uses flat transparent styling (`true`) or a raised
  /// header bar surface with bottom shade (`false`). Defaults to `true`.
  final bool isFlat;

  /// Creates a GNOME Libadwaita header bar.
  const AdwHeaderBar({
    super.key,
    this.title,
    this.subtitle,
    this.titleWidget,
    this.start,
    this.end,
    this.showWindowControls = true,
    this.showStartWindowControls = true,
    this.showEndWindowControls = true,
    this.showBackButton = true,
    this.showTitle = true,
    this.windowControls,
    this.padding = defaultPadding,
    this.isFlat = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final windowScope = AdwWindowScope.maybeOf(context);
    final navScope = AdwNavigationViewScope.maybeOf(context);
    final dialogScope = AdwDialogScope.maybeOf(context);
    final bottomSheetScope = AdwBottomSheetScope.maybeOf(context);
    final controller = windowScope?.controller;
    final isWindowActive = windowScope?.isActive ?? true;

    final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final isRtl = textDirection == TextDirection.rtl;

    Widget? effectiveStart = start;
    if (effectiveStart == null &&
        showBackButton &&
        bottomSheetScope == null &&
        (navScope?.canPop ?? false)) {
      effectiveStart = AdwButton.flat(
        width: 34,
        height: 34,
        padding: EdgeInsets.zero,
        onPressed: () => navScope!.controller.pop(),
        child: CustomPaint(
          size: const Size(16, 16),
          painter: AdwChevronPainter(
            direction: isRtl ? AdwGlyphDirection.right : AdwGlyphDirection.left,
            strokeWidth: 2.0,
            color: theme.colors.foreground,
          ),
        ),
      );
    }

    // Resolve effective title content
    final hideTitle = !showTitle || (bottomSheetScope?.hideTitle ?? false);
    Widget? effectiveTitle = hideTitle ? null : titleWidget;
    if (effectiveTitle == null && !hideTitle) {
      if (title == null &&
          subtitle == null &&
          navScope?.visiblePageTitle != null) {
        effectiveTitle = AdwWindowTitle(title: navScope!.visiblePageTitle!);
      } else if (title != null || subtitle != null) {
        effectiveTitle = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (title != null)
              DefaultTextStyle(
                style: theme.typography.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                child: title!,
              ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 1.0),
                child: DefaultTextStyle(
                  style: theme.typography.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  child: subtitle!,
                ),
              ),
          ],
        );
      }
    }

    final resolvedPadding = padding.resolve(textDirection);

    return ValueListenableBuilder<AdwWindowButtonLayout>(
      valueListenable: AdwDesktopSettings.windowButtonLayout,
      builder: (context, layout, _) {
        Widget? startControls;
        Widget? endControls;

        final bool hideWindowControls = kIsWeb ||
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS;

        if (showWindowControls) {
          if (dialogScope != null) {
            if (dialogScope.canClose) {
              final closeOnStart = layout.startButtons.contains('close') &&
                  !layout.endButtons.contains('close');
              if (closeOnStart && showStartWindowControls) {
                startControls = AdwWindowControlButton(
                  type: AdwWindowButtonType.close,
                  onPressed: dialogScope.close,
                );
              } else if (!closeOnStart && showEndWindowControls) {
                endControls = AdwWindowControlButton(
                  type: AdwWindowButtonType.close,
                  onPressed: dialogScope.close,
                );
              }
            }
          } else if (!hideWindowControls) {
            if (windowControls != null) {
              if (showEndWindowControls && layout.endButtons.isNotEmpty) {
                endControls = windowControls;
              } else if (showStartWindowControls &&
                  layout.startButtons.isNotEmpty) {
                startControls = windowControls;
              } else if (showEndWindowControls) {
                endControls = windowControls;
              }
            } else {
              if (showStartWindowControls && layout.startButtons.isNotEmpty) {
                startControls =
                    const AdwWindowControls(side: AdwWindowControlsSide.start);
              }
              if (showEndWindowControls && layout.endButtons.isNotEmpty) {
                endControls =
                    const AdwWindowControls(side: AdwWindowControlsSide.end);
              }
            }
          }
        }

        Widget? startGroup;
        if (startControls != null || effectiveStart != null) {
          startGroup = Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (startControls != null) startControls,
              if (startControls != null && effectiveStart != null)
                const SizedBox(width: AdwMetrics.spacingSmall),
              if (effectiveStart != null) effectiveStart,
            ],
          );
        }

        Widget? endGroup;
        if (end != null || endControls != null) {
          endGroup = Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (end != null) end!,
              if (end != null && endControls != null)
                const SizedBox(width: AdwMetrics.spacingSmall),
              if (endControls != null) endControls,
            ],
          );
        }

        final shade50 = theme.colors.headerBarShadeColor;

        return Container(
          height: AdwMetrics.headerBarHeight,
          decoration: BoxDecoration(
            color: isFlat
                ? const Color(0x00000000)
                : theme.colors.headerBarBackground,
            border: (!isFlat && theme.colors.isHighContrast)
                ? Border(
                    bottom: BorderSide(
                      color: theme.colors.borderColor,
                      width: 1.0,
                    ),
                  )
                : null,
            boxShadow: isFlat
                ? null
                : [
                    BoxShadow(
                      offset: const Offset(0, 1),
                      blurRadius: 0,
                      color: shade50,
                    ),
                    BoxShadow(
                      offset: const Offset(0, 2),
                      blurRadius: 4,
                      color: shade50,
                    ),
                  ],
          ),
          child: () {
            Widget headerContent = AnimatedOpacity(
              opacity: isWindowActive ? 1.0 : 0.55,
              duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
              child: CustomMultiChildLayout(
                delegate: _AdwHeaderBarLayoutDelegate(
                  padding: resolvedPadding,
                  textDirection:
                      Directionality.maybeOf(context) ?? TextDirection.ltr,
                ),
                children: [
                  if (startGroup != null)
                    LayoutId(
                      id: _AdwHeaderBarLayoutDelegate.startId,
                      child: startGroup,
                    ),
                  if (effectiveTitle != null)
                    LayoutId(
                      id: _AdwHeaderBarLayoutDelegate.titleId,
                      child: (titleWidget != null || title != null)
                          ? effectiveTitle
                          : IgnorePointer(child: effectiveTitle),
                    ),
                  if (endGroup != null)
                    LayoutId(
                      id: _AdwHeaderBarLayoutDelegate.endId,
                      child: endGroup,
                    ),
                ],
              ),
            );
            final bool isDesktopWindow = !kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.linux ||
                    defaultTargetPlatform == TargetPlatform.windows ||
                    defaultTargetPlatform == TargetPlatform.macOS);
            if (isDesktopWindow &&
                bottomSheetScope == null &&
                !(dialogScope?.isBottomSheet ?? false)) {
              headerContent = _AdwHeaderBarDragArea(
                onStartDrag: () => controller?.startDragging(),
                onDoubleTap: () => controller?.maximize(),
                child: headerContent,
              );
            }
            return headerContent;
          }(),
        );
      },
    );
  }
}

/// Zero-delay pointer listener for header bar window dragging and double-tap
/// maximization that bypasses Flutter's gesture arena (avoiding `kPanSlop` and
/// `kDoubleTapTimeout` delays on both mouse and touch input).
class _AdwHeaderBarDragArea extends StatefulWidget {
  final VoidCallback onStartDrag;
  final VoidCallback onDoubleTap;
  final Widget child;

  const _AdwHeaderBarDragArea({
    required this.onStartDrag,
    required this.onDoubleTap,
    required this.child,
  });

  @override
  State<_AdwHeaderBarDragArea> createState() => _AdwHeaderBarDragAreaState();
}

class _AdwHeaderBarDragAreaState extends State<_AdwHeaderBarDragArea> {
  final GlobalKey _listenerKey = GlobalKey();
  int? _activePointer;
  Offset? _downPosition;
  bool _dragStarted = false;
  bool _hitInteractive = false;
  Timer? _holdTimer;
  DateTime? _lastTapUpTime;
  Offset? _lastTapUpPosition;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  ({bool isEditable, bool isInteractive}) _classifyHit(PointerDownEvent event) {
    final hitResult = BoxHitTestResult();
    WidgetsBinding.instance.hitTestInView(
      hitResult,
      event.position,
      event.viewId,
    );
    final selfRenderObject = _listenerKey.currentContext?.findRenderObject();
    bool isInteractive = false;
    for (final entry in hitResult.path) {
      if (entry.target == selfRenderObject) break;
      if (entry.target is RenderEditable) {
        return (isEditable: true, isInteractive: true);
      }
      if (entry.target is RenderPointerListener &&
          (entry.target as RenderPointerListener).onPointerDown != null) {
        isInteractive = true;
      }
    }
    return (isEditable: false, isInteractive: isInteractive);
  }

  void _triggerWindowDrag(int pointer) {
    _holdTimer?.cancel();
    _dragStarted = true;
    if (_hitInteractive) {
      GestureBinding.instance.cancelPointer(pointer);
    }
    widget.onStartDrag();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      key: _listenerKey,
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kPrimaryMouseButton) == 0) {
          return;
        }
        final hit = _classifyHit(event);
        if (hit.isEditable) return;

        _holdTimer?.cancel();
        _activePointer = event.pointer;
        _downPosition = event.position;
        _dragStarted = false;
        _hitInteractive = hit.isInteractive;

        final holdDelay = _hitInteractive
            ? const Duration(milliseconds: 350)
            : const Duration(milliseconds: 280);
        _holdTimer = Timer(holdDelay, () {
          if (!mounted || _activePointer != event.pointer || _dragStarted) {
            return;
          }
          _triggerWindowDrag(event.pointer);
        });
      },
      onPointerMove: (event) {
        if (event.pointer != _activePointer ||
            _dragStarted ||
            _downPosition == null) {
          return;
        }
        final threshold = _hitInteractive ? 10.0 : 3.0;
        if ((event.position - _downPosition!).distance >= threshold) {
          _triggerWindowDrag(event.pointer);
        }
      },
      onPointerUp: (event) {
        if (event.pointer != _activePointer) return;
        _holdTimer?.cancel();
        final wasDragged = _dragStarted;
        final wasInteractive = _hitInteractive;
        _activePointer = null;
        _downPosition = null;
        _dragStarted = false;
        _hitInteractive = false;
        if (wasDragged || wasInteractive) {
          _lastTapUpTime = null;
          _lastTapUpPosition = null;
          return;
        }
        final now = DateTime.now();
        if (_lastTapUpTime != null &&
            _lastTapUpPosition != null &&
            now.difference(_lastTapUpTime!) <=
                const Duration(milliseconds: 300) &&
            (event.position - _lastTapUpPosition!).distance <= 16.0) {
          _lastTapUpTime = null;
          _lastTapUpPosition = null;
          widget.onDoubleTap();
        } else {
          _lastTapUpTime = now;
          _lastTapUpPosition = event.position;
        }
      },
      onPointerCancel: (event) {
        if (event.pointer == _activePointer) {
          _holdTimer?.cancel();
          _activePointer = null;
          _downPosition = null;
          _dragStarted = false;
          _hitInteractive = false;
        }
      },
      child: widget.child,
    );
  }
}

/// Optical center layout delegate implementing official GTK4 / Libadwaita
/// `ADW_CENTERING_POLICY_LOOSE` (`GtkCenterLayout`) allocation:
/// 1. Allocates start and end widgets.
/// 2. Attempts exact optical centering relative to the total header bar width.
/// 3. If a side widget encroaches within the 12px margin, clamps the title
///    smoothly against that side bound without re-centering (no sudden jump).
class _AdwHeaderBarLayoutDelegate extends MultiChildLayoutDelegate {
  static const String startId = 'start';
  static const String endId = 'end';
  static const String titleId = 'title';

  final EdgeInsets padding;
  final TextDirection textDirection;

  _AdwHeaderBarLayoutDelegate({
    required this.padding,
    required this.textDirection,
  });

  @override
  void performLayout(Size size) {
    final bool isRtl = textDirection == TextDirection.rtl;
    final double contentHeight = math.max(0.0, size.height - padding.vertical);

    double startWidth = 0.0;
    if (hasChild(startId)) {
      final startSize = layoutChild(
        startId,
        BoxConstraints(
          maxWidth: math.max(0.0, size.width - padding.horizontal),
          maxHeight: contentHeight,
        ),
      );
      startWidth = startSize.width;
      final double startX =
          isRtl ? size.width - padding.right - startWidth : padding.left;
      positionChild(
        startId,
        Offset(startX, padding.top + (contentHeight - startSize.height) / 2),
      );
    }

    double endWidth = 0.0;
    if (hasChild(endId)) {
      final endSize = layoutChild(
        endId,
        BoxConstraints(
          maxWidth: math.max(0.0, size.width - padding.horizontal - startWidth),
          maxHeight: contentHeight,
        ),
      );
      endWidth = endSize.width;
      final double endX =
          isRtl ? padding.left : size.width - padding.right - endWidth;
      positionChild(
        endId,
        Offset(endX, padding.top + (contentHeight - endSize.height) / 2),
      );
    }

    if (hasChild(titleId)) {
      // Upstream Libadwaita token: minimum 12px side margin around title widget
      const double titleSideMargin = 12.0;

      final double leftGroupWidth = isRtl ? endWidth : startWidth;
      final double rightGroupWidth = isRtl ? startWidth : endWidth;
      final double leftBound = padding.left +
          leftGroupWidth +
          (leftGroupWidth > 0 ? titleSideMargin : 0.0);
      final double rightBound = size.width -
          padding.right -
          rightGroupWidth -
          (rightGroupWidth > 0 ? titleSideMargin : 0.0);
      final double availableWidth = math.max(0.0, rightBound - leftBound);

      // Title widgets (e.g. AdwWindowTitle with subtitle at ~39px or
      // AdwViewSwitcher) span the full header-bar height matching upstream
      // Libadwaita, while respecting asymmetric vertical padding offsets.
      final titleSize = layoutChild(
        titleId,
        BoxConstraints(
          maxWidth: availableWidth,
          maxHeight: size.height,
        ),
      );

      // Desired optical center coordinate, clamped smoothly to available bounds
      // (GTK4 GtkCenterLayout / ADW_CENTERING_POLICY_LOOSE behavior: never
      // re-centers into the asymmetric gap, preventing any sudden title jump).
      final double idealLeft = (size.width - titleSize.width) / 2;
      final double maxLeft = math.max(leftBound, rightBound - titleSize.width);
      final double actualLeft = idealLeft.clamp(leftBound, maxLeft);
      final double actualTop =
          (padding.top + (contentHeight - titleSize.height) / 2)
              .clamp(0.0, math.max(0.0, size.height - titleSize.height))
              .toDouble();

      positionChild(
        titleId,
        Offset(actualLeft, actualTop),
      );
    }
  }

  @override
  bool shouldRelayout(covariant _AdwHeaderBarLayoutDelegate oldDelegate) {
    return oldDelegate.padding != padding ||
        oldDelegate.textDirection != textDirection;
  }
}
