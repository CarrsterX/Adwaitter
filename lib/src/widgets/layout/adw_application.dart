import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemNavigator, SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../core/adw_scroll_behavior.dart';
import '../../l10n/adw_localizations.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_desktop_settings.dart';
import '../../theme/adw_style_manager.dart';
import '../../theme/adw_theme.dart';
import '../navigation/adw_navigation_transition.dart';
import '../navigation/adw_navigation_view.dart';
import 'adw_sub_window.dart';
import 'adw_window.dart';

/// Root application widget for applications built with Libadwaitter.
///
/// Sets up the widget tree, navigation, dual theme switching (light/dark),
/// brightness observer, desktop environment animation settings sync,
/// transversal [AdwScrollBehavior], and Adwaita typography without depending
/// on `material.dart`.
///
/// ```dart
/// const AdwApplication(
///   title: 'My Adwaita App',
///   home: AdwWindow(
///     headerBar: AdwHeaderBar(
///       titleWidget: AdwWindowTitle(title: 'My Adwaita App'),
///     ),
///     child: Center(child: Text('Hello')),
///   ),
/// )
/// ```
///
/// See also:
///
/// * [AdwWindow], the standard root window placed in [home].
/// * [AdwStyleManager], for runtime light/dark and accent control.
///
/// {@category Layout}
class AdwApplication extends StatefulWidget {
  /// Application title shown by the OS task switcher and browser tab.
  final String title;

  /// Default route widget displayed when the application starts.
  final Widget? home;

  /// Top-level named route table.
  final Map<String, WidgetBuilder> routes;

  /// Name of the initial route to display when [home] is omitted.
  final String? initialRoute;

  /// Route generator callback invoked for named routes not found in [routes].
  final RouteFactory? onGenerateRoute;

  /// Optional wrapper inserted above the navigator (e.g. for [AdwToastOverlay]).
  final TransitionBuilder? builder;

  /// Optional light [AdwThemeData] override.
  final AdwThemeData? theme;

  /// Optional dark [AdwThemeData] override.
  final AdwThemeData? darkTheme;

  /// Active color scheme preference (`system`, `light`, or `dark`).
  /// Defaults to [AdwThemeMode.system].
  final AdwThemeMode themeMode;

  /// Optional initial GNOME accent color override.
  final AdwAccentColor? accentColor;

  /// Optional high-contrast override.
  ///
  /// When `null` (default), follows the host system's high-contrast setting.
  final bool? highContrast;

  /// Optional custom [ScrollBehavior]. Defaults to [AdwScrollBehavior].
  final ScrollBehavior? scrollBehavior;

  /// Initial locale for this app's [Localizations] widget.
  ///
  /// When `null`, Flutter automatically resolves the locale from the operating
  /// system using [supportedLocales] and [localeResolutionCallback].
  final Locale? locale;

  /// The delegates for this app's [Localizations] widget.
  ///
  /// [AdwLocalizationsDelegate] and [DefaultWidgetsLocalizations.delegate] are
  /// always appended automatically so Libadwaitter widgets remain localized
  /// even when custom delegates are provided.
  final Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates;

  /// Callback used to select the app's locale when the system locale list
  /// changes.
  final LocaleListResolutionCallback? localeListResolutionCallback;

  /// Callback used to select the app's locale when the system locale changes.
  final LocaleResolutionCallback? localeResolutionCallback;

  /// The list of locales that this app has been localized for.
  ///
  /// Defaults to `[Locale('en', 'US')]`.
  final Iterable<Locale> supportedLocales;

  /// Whether to enable experimental native desktop multi-window and popup
  /// windowing on Linux and Windows.
  ///
  /// When `null` (default), leaves [AdwSubWindowManager.nativeWindowingEnabled]
  /// unchanged (which defaults to `false`, using in-app route and overlay
  /// fallbacks like Android, iOS, macOS, and Web).
  final bool? enableNativeWindowing;

  /// Creates the root Libadwaitter application widget.
  const AdwApplication({
    super.key,
    this.title = '',
    this.home,
    this.routes = const <String, WidgetBuilder>{},
    this.initialRoute,
    this.onGenerateRoute,
    this.builder,
    this.theme,
    this.darkTheme,
    this.themeMode = AdwThemeMode.system,
    this.accentColor,
    this.highContrast,
    this.scrollBehavior,
    this.locale,
    this.localizationsDelegates,
    this.localeListResolutionCallback,
    this.localeResolutionCallback,
    this.supportedLocales = const <Locale>[Locale('en', 'US')],
    this.enableNativeWindowing,
  });

  @override
  State<AdwApplication> createState() => _AdwApplicationState();
}

class _AdwApplicationState extends State<AdwApplication>
    with WidgetsBindingObserver {
  final ValueNotifier<BorderRadius> _windowBorderRadius =
      ValueNotifier<BorderRadius>(BorderRadius.zero);
  AppLifecycleState? _appLifecycleState;
  FocusNode? _lastAutoScrolledFocus;
  late List<LocalizationsDelegate<dynamic>> _cachedLocalizationsDelegates;

  List<LocalizationsDelegate<dynamic>> _buildLocalizationsDelegates() {
    return <LocalizationsDelegate<dynamic>>[
      if (widget.localizationsDelegates != null)
        ...widget.localizationsDelegates!,
      const AdwLocalizationsDelegate(),
      DefaultWidgetsLocalizations.delegate,
    ];
  }

  @override
  void initState() {
    super.initState();
    _cachedLocalizationsDelegates = _buildLocalizationsDelegates();
    _appLifecycleState = WidgetsBinding.instance.lifecycleState;
    if (widget.enableNativeWindowing != null) {
      AdwSubWindowManager.nativeWindowingEnabled =
          widget.enableNativeWindowing!;
    }
    AdwSubWindowManager.ensureInitialized();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onGlobalFocusChanged);
    AdwDesktopSettings.initialize();
    AdwStyleManager.initialize();
    AdwStyleManager.instance.addListener(_onStyleChanged);
    AdwDesktopSettings.contrastLevel.addListener(_onStyleChanged);
    AdwDesktopSettings.highTextContrast.addListener(_onStyleChanged);
  }

  @override
  void didUpdateWidget(covariant AdwApplication oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.localizationsDelegates != oldWidget.localizationsDelegates) {
      _cachedLocalizationsDelegates = _buildLocalizationsDelegates();
    }
    if (widget.enableNativeWindowing != oldWidget.enableNativeWindowing &&
        widget.enableNativeWindowing != null) {
      AdwSubWindowManager.nativeWindowingEnabled =
          widget.enableNativeWindowing!;
      if (widget.enableNativeWindowing!) {
        AdwSubWindowManager.ensureInitialized();
      }
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onGlobalFocusChanged);
    _windowBorderRadius.dispose();
    AdwDesktopSettings.contrastLevel.removeListener(_onStyleChanged);
    AdwDesktopSettings.highTextContrast.removeListener(_onStyleChanged);
    AdwStyleManager.instance.removeListener(_onStyleChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onGlobalFocusChanged() {
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
      return;
    }
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null || primary == _lastAutoScrolledFocus) return;
    _lastAutoScrolledFocus = primary;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = primary.context;
      if (ctx == null || !ctx.mounted) return;
      final scrollable = Scrollable.maybeOf(ctx);
      if (scrollable == null) return;
      final itemBox = ctx.findRenderObject();
      final viewportBox = scrollable.context.findRenderObject();
      if (itemBox is! RenderBox ||
          viewportBox is! RenderBox ||
          !itemBox.attached ||
          !viewportBox.attached ||
          !itemBox.hasSize ||
          !viewportBox.hasSize) {
        return;
      }
      final topLeft = itemBox.localToGlobal(Offset.zero, ancestor: viewportBox);
      final bottomRight = itemBox.localToGlobal(
        itemBox.size.bottomRight(Offset.zero),
        ancestor: viewportBox,
      );
      const double margin = 12.0;
      ScrollPositionAlignmentPolicy? policy;
      final axisDirection = scrollable.axisDirection;
      final axis = axisDirectionToAxis(axisDirection);
      final isReversed = axisDirection == AxisDirection.up ||
          axisDirection == AxisDirection.left;
      if (axis == Axis.vertical) {
        if (topLeft.dy < margin) {
          policy = isReversed
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.keepVisibleAtStart;
        } else if (bottomRight.dy > viewportBox.size.height - margin) {
          policy = isReversed
              ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
              : ScrollPositionAlignmentPolicy.keepVisibleAtEnd;
        }
      } else {
        if (topLeft.dx < margin) {
          policy = isReversed
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.keepVisibleAtStart;
        } else if (bottomRight.dx > viewportBox.size.width - margin) {
          policy = isReversed
              ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
              : ScrollPositionAlignmentPolicy.keepVisibleAtEnd;
        }
      }
      if (policy != null) {
        Scrollable.ensureVisible(
          ctx,
          alignmentPolicy: policy,
          duration: AdwCurves.resolve(ctx, AdwCurves.shortDuration),
          curve: AdwCurves.standard,
        );
      }
    });
  }

  void _onStyleChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appLifecycleState = state;
    if (state == AppLifecycleState.resumed) {
      AdwStyleManager.instance.refreshSystemAppearance();
    }
  }

  @override
  void didChangePlatformBrightness() {
    AdwStyleManager.instance.handlePlatformBrightnessChanged();
    setState(() {});
  }

  Color? _lastNativeBackground;

  /// Keeps the native host window background equal to the Adwaita window
  /// background so no white frame is exposed while the surface is resized
  /// (virtual keyboard, popovers with search, etc.).
  void _syncNativeWindowBackground(Color color) {
    if (_lastNativeBackground == color) return;
    _lastNativeBackground = color;
    AdwStyleManager.syncNativeWindowBackground(color).catchError((_) {});
  }

  bool _hasAnyPoppableNavigator() {
    final navContext = AdwSubWindowManager.instance.navigatorKey.currentContext;
    if (navContext == null) return false;
    bool found = false;
    void visit(Element element) {
      if (found) return;
      if (element is StatefulElement && element.state is NavigatorState) {
        final navState = element.state as NavigatorState;
        final adwObserver = navState.widget.observers
            .whereType<AdwNavigationViewObserver>()
            .firstOrNull;
        final bool canPop = adwObserver != null
            ? adwObserver.controller.canPop
            : navState.canPop();
        if (canPop) {
          found = true;
          return;
        }
      }
      element.visitChildren(visit);
    }

    navContext.visitChildElements(visit);
    return found;
  }

  bool _handleNavigationNotification(NavigationNotification notification) {
    switch (_appLifecycleState) {
      case null:
      case AppLifecycleState.detached:
        return true;
      case AppLifecycleState.inactive:
      case AppLifecycleState.resumed:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        final bool effectiveCanHandlePop =
            notification.canHandlePop || _hasAnyPoppableNavigator();
        SystemNavigator.setFrameworkHandlesBack(effectiveCanHandlePop);
        return true;
    }
  }

  bool _isDarkMode(BuildContext context) {
    switch (widget.themeMode) {
      case AdwThemeMode.dark:
        return true;
      case AdwThemeMode.light:
        return false;
      case AdwThemeMode.system:
        return AdwStyleManager.instance.isDark;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveAccent =
        widget.accentColor ?? AdwStyleManager.instance.accentColor;
    final Color? effectiveCustomAccent = widget.accentColor == null
        ? AdwStyleManager.instance.resolvedCustomAccentColor
        : null;

    return WidgetsApp(
      navigatorKey: AdwSubWindowManager.instance.navigatorKey,
      title: widget.title,
      color: effectiveCustomAccent ?? effectiveAccent.color,
      debugShowCheckedModeBanner: false,
      locale: widget.locale,
      localizationsDelegates: _cachedLocalizationsDelegates,
      localeListResolutionCallback: widget.localeListResolutionCallback,
      localeResolutionCallback: widget.localeResolutionCallback,
      supportedLocales: widget.supportedLocales,
      onNavigationNotification: _handleNavigationNotification,
      routes: widget.routes,
      initialRoute: widget.initialRoute,
      onGenerateRoute: widget.onGenerateRoute,
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) {
        return AdwNavigationPageRoute<T>(
          settings: settings,
          builder: builder,
        );
      },
      home: widget.home,
      builder: (context, child) {
        final isDark = _isDarkMode(context);
        final baseTheme = isDark
            ? (widget.darkTheme ??
                AdwThemeData.dark(
                  accent: effectiveAccent,
                  accentColorOverride: effectiveCustomAccent,
                ))
            : (widget.theme ??
                AdwThemeData.light(
                  accent: effectiveAccent,
                  accentColorOverride: effectiveCustomAccent,
                ));
        final androidContrast = AdwDesktopSettings.contrastLevel.value;
        final androidHighText = AdwDesktopSettings.highTextContrast.value;
        final effectiveContrast = widget.highContrast != null
            ? (widget.highContrast! ? 1.0 : 0.0)
            : (AdwStyleManager.instance.highContrast ? 1.0 : androidContrast);
        final effectiveHighText =
            widget.highContrast == false ? false : androidHighText;
        final defaultTheme = (effectiveContrast >= 0.25 || effectiveHighText)
            ? baseTheme.withHighContrast(
                level: effectiveContrast,
                highTextContrast: effectiveHighText,
              )
            : baseTheme;
        _syncNativeWindowBackground(defaultTheme.colors.windowBackground);

        final clippedNavigator = ValueListenableBuilder<BorderRadius>(
          valueListenable: _windowBorderRadius,
          builder: (context, radius, navChild) {
            return _AdwWindowShadowFrame(
              radius: radius,
              child: navChild ?? const SizedBox.shrink(),
            );
          },
          child: child ?? const SizedBox.shrink(),
        );

        final content = DefaultTextStyle(
          style: defaultTheme.typography.body,
          child: clippedNavigator,
        );

        return ValueListenableBuilder<AdwAnimationSettings>(
          valueListenable: AdwDesktopSettings.animationSettings,
          builder: (context, animSettings, _) {
            return ValueListenableBuilder<double>(
              valueListenable: AdwDesktopSettings.textScalingFactor,
              builder: (context, textScale, _) {
                final Widget inner = widget.builder != null
                    ? widget.builder!(context, content)
                    : content;
                final MediaQueryData? mq = MediaQuery.maybeOf(context);
                final bool disableAnims = !animSettings.enableAnimations;
                final Widget scaledInner = mq != null
                    ? MediaQuery(
                        data: mq.copyWith(
                          textScaler: textScale != 1.0
                              ? TextScaler.linear(textScale)
                              : mq.textScaler,
                          disableAnimations:
                              disableAnims || mq.disableAnimations,
                        ),
                        child: inner,
                      )
                    : inner;
                final overlayStyle = defaultTheme.colors.isDark
                    ? SystemUiOverlayStyle.light.copyWith(
                        statusBarColor: const Color(0x00000000),
                        systemNavigationBarColor: const Color(0x00000000),
                        systemNavigationBarIconBrightness: Brightness.light,
                        systemNavigationBarContrastEnforced: false,
                      )
                    : SystemUiOverlayStyle.dark.copyWith(
                        statusBarColor: const Color(0x00000000),
                        systemNavigationBarColor: const Color(0x00000000),
                        systemNavigationBarIconBrightness: Brightness.dark,
                        systemNavigationBarContrastEnforced: false,
                      );
                final themedChild = AnnotatedRegion<SystemUiOverlayStyle>(
                  value: overlayStyle,
                  child: AdwTheme(
                    data: defaultTheme,
                    child: IconTheme(
                      data: IconThemeData(
                        color: defaultTheme.colors.windowForeground,
                        size: 16.0,
                      ),
                      child: AdwAnimationScope(
                        settings: animSettings,
                        child: AdwWindowShapeScope(
                          borderRadiusNotifier: _windowBorderRadius,
                          child: ScrollConfiguration(
                            behavior: widget.scrollBehavior ??
                                const AdwScrollBehavior(),
                            child: scaledInner,
                          ),
                        ),
                      ),
                    ),
                  ),
                );

                return ListenableBuilder(
                  listenable: AdwSubWindowManager.instance,
                  builder: (context, appSubtree) {
                    final handles = AdwSubWindowManager.instance.windows
                        .where((handle) => handle.isNativeWindowReady);
                    final popups =
                        adwInternalPopups(AdwSubWindowManager.instance)
                            .where((entry) => entry.handle.isReady);
                    final subViews = <Widget>[
                      ...handles.map((handle) {
                        return adwInternalBuildWindowView(
                          handle: handle,
                          child: _AdwSubWindowHost(
                            handle: handle,
                            theme: defaultTheme,
                            animSettings: animSettings,
                            textScale: textScale,
                            accentColor:
                                effectiveCustomAccent ?? effectiveAccent.color,
                            locale: widget.locale,
                            localizationsDelegates:
                                _cachedLocalizationsDelegates,
                            localeListResolutionCallback:
                                widget.localeListResolutionCallback,
                            localeResolutionCallback:
                                widget.localeResolutionCallback,
                            supportedLocales: widget.supportedLocales,
                            scrollBehavior: widget.scrollBehavior ??
                                const AdwScrollBehavior(),
                          ),
                        );
                      }),
                      ...popups.map((entry) {
                        return adwInternalBuildPopupView(
                          entry: entry,
                          child: _AdwPopupWindowHost(
                            entry: entry,
                            theme: defaultTheme,
                            animSettings: animSettings,
                            textScale: textScale,
                            textDirection: Directionality.maybeOf(context) ??
                                TextDirection.ltr,
                            scrollBehavior: widget.scrollBehavior ??
                                const AdwScrollBehavior(),
                          ),
                        );
                      }),
                    ];

                    return ViewAnchor(
                      view: subViews.isEmpty
                          ? null
                          : ViewCollection(views: subViews),
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (_) =>
                            AdwSubWindowManager.instance.dismissAllPopups(),
                        child: appSubtree!,
                      ),
                    );
                  },
                  child: themedChild,
                );
              },
            );
          },
        );
      },
    );
  }
}

class _AdwSubWindowHost extends StatefulWidget {
  final AdwSubWindowHandle handle;
  final AdwThemeData theme;
  final AdwAnimationSettings animSettings;
  final double textScale;
  final Color accentColor;
  final Locale? locale;
  final Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates;
  final LocaleListResolutionCallback? localeListResolutionCallback;
  final LocaleResolutionCallback? localeResolutionCallback;
  final Iterable<Locale> supportedLocales;
  final ScrollBehavior scrollBehavior;

  const _AdwSubWindowHost({
    required this.handle,
    required this.theme,
    required this.animSettings,
    required this.textScale,
    required this.accentColor,
    required this.locale,
    required this.localizationsDelegates,
    required this.localeListResolutionCallback,
    required this.localeResolutionCallback,
    required this.supportedLocales,
    required this.scrollBehavior,
  });

  @override
  State<_AdwSubWindowHost> createState() => _AdwSubWindowHostState();
}

class _AdwSubWindowHostState extends State<_AdwSubWindowHost> {
  final FocusScopeNode _windowFocusScope = FocusScopeNode(
    debugLabel: 'AdwSubWindow',
  );

  @override
  void initState() {
    super.initState();
    widget.handle.adwController.activeListenable?.addListener(_onActiveChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.handle.isClosed) {
        _windowFocusScope.requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _AdwSubWindowHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.handle != widget.handle) {
      oldWidget.handle.adwController.activeListenable
          ?.removeListener(_onActiveChanged);
      widget.handle.adwController.activeListenable
          ?.addListener(_onActiveChanged);
    }
  }

  void _onActiveChanged() {
    if (mounted &&
        !widget.handle.isClosed &&
        widget.handle.adwController.isActive) {
      _windowFocusScope.requestFocus();
    }
  }

  @override
  void dispose() {
    widget.handle.adwController.activeListenable
        ?.removeListener(_onActiveChanged);
    _windowFocusScope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: widget.handle.title,
      color: widget.accentColor,
      debugShowCheckedModeBanner: false,
      locale: widget.locale,
      localizationsDelegates: widget.localizationsDelegates,
      localeListResolutionCallback: widget.localeListResolutionCallback,
      localeResolutionCallback: widget.localeResolutionCallback,
      supportedLocales: widget.supportedLocales,
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) {
        return AdwNavigationPageRoute<T>(
          settings: settings,
          builder: builder,
        );
      },
      home: FocusScope(
        node: _windowFocusScope,
        autofocus: true,
        child: Builder(
          builder: (innerContext) => AdwBottomInsetConsumer(
            // Secondary/modal windows are not edge-to-edge with the system
            // navbar, so they must not reserve its inset.
            child: AdwWindow(
              controller: widget.handle.adwController,
              child: widget.handle.builder(innerContext, widget.handle),
            ),
          ),
        ),
      ),
      builder: (context, child) {
        final clippedNavigator = ValueListenableBuilder<BorderRadius>(
          valueListenable: widget.handle.borderRadiusNotifier,
          builder: (context, radius, navChild) {
            return _AdwWindowShadowFrame(
              radius: radius,
              child: navChild ?? const SizedBox.shrink(),
            );
          },
          child: child ?? const SizedBox.shrink(),
        );

        final content = DefaultTextStyle(
          style: widget.theme.typography.body,
          child: clippedNavigator,
        );

        final MediaQueryData? mq = MediaQuery.maybeOf(context);
        final bool disableAnims = !widget.animSettings.enableAnimations;
        final Widget scaledContent = mq != null
            ? MediaQuery(
                data: mq.copyWith(
                  textScaler: widget.textScale != 1.0
                      ? TextScaler.linear(widget.textScale)
                      : mq.textScaler,
                  disableAnimations: disableAnims || mq.disableAnimations,
                ),
                child: content,
              )
            : content;

        return AdwTheme(
          data: widget.theme,
          child: IconTheme(
            data: IconThemeData(
              color: widget.theme.colors.windowForeground,
              size: 16.0,
            ),
            child: AdwAnimationScope(
              settings: widget.animSettings,
              child: AdwWindowShapeScope(
                borderRadiusNotifier: widget.handle.borderRadiusNotifier,
                child: ScrollConfiguration(
                  behavior: widget.scrollBehavior,
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) =>
                        AdwSubWindowManager.instance.dismissAllPopups(),
                    child: scaledContent,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AdwPopupWindowHost extends StatelessWidget {
  final AdwPopupWindowEntry entry;
  final AdwThemeData theme;
  final AdwAnimationSettings animSettings;
  final double textScale;
  final TextDirection textDirection;
  final ScrollBehavior scrollBehavior;

  const _AdwPopupWindowHost({
    required this.entry,
    required this.theme,
    required this.animSettings,
    required this.textScale,
    required this.textDirection,
    required this.scrollBehavior,
  });

  @override
  Widget build(BuildContext context) {
    final MediaQueryData? mq = MediaQuery.maybeOf(context);
    final bool disableAnims = !animSettings.enableAnimations;

    Widget popupTree = Directionality(
      textDirection: textDirection,
      child: AdwTheme(
        data: theme,
        child: IconTheme(
          data: IconThemeData(
            color: theme.colors.windowForeground,
            size: 16.0,
          ),
          child: AdwAnimationScope(
            settings: animSettings,
            child: ScrollConfiguration(
              behavior: scrollBehavior,
              child: DefaultTextStyle(
                style: theme.typography.body,
                child: Shortcuts(
                  shortcuts: WidgetsApp.defaultShortcuts,
                  child: DefaultTextEditingShortcuts(
                    child: Actions(
                      actions: WidgetsApp.defaultActions,
                      child: CallbackShortcuts(
                        bindings: <ShortcutActivator, VoidCallback>{
                          const SingleActivator(LogicalKeyboardKey.escape):
                              entry.onDismiss,
                        },
                        child: FocusScope(
                          autofocus: true,
                          child: FocusTraversalGroup(
                            child: entry.child,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (mq != null) {
      popupTree = MediaQuery(
        data: mq.copyWith(
          textScaler:
              textScale != 1.0 ? TextScaler.linear(textScale) : mq.textScaler,
          disableAnimations: disableAnims || mq.disableAnimations,
        ),
        child: popupTree,
      );
    }

    return popupTree;
  }
}

/// Internal scope allowing [AdwWindow] to synchronize its rounded window clip
/// with the root [Navigator] overlay so modal scrims and popovers respect CSD corners.
class AdwWindowShapeScope extends InheritedWidget {
  final ValueNotifier<BorderRadius> borderRadiusNotifier;

  const AdwWindowShapeScope({
    super.key,
    required this.borderRadiusNotifier,
    required super.child,
  });

  static AdwWindowShapeScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwWindowShapeScope>();
  }

  @override
  bool updateShouldNotify(covariant AdwWindowShapeScope oldWidget) {
    return borderRadiusNotifier != oldWidget.borderRadiusNotifier;
  }
}

/// Clips the root window subtree to the active [BorderRadius] and isolates it
/// in a [RepaintBoundary] on Linux, where native GTK3 CSD (`decoration`) paints
/// the drop shadow and communicates exact shadow extents to the compositor.
class _AdwWindowShadowFrame extends StatelessWidget {
  final BorderRadius radius;
  final Widget child;

  const _AdwWindowShadowFrame({
    required this.radius,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    // Keep ClipRRect (and RepaintBoundary on Linux) mounted at a constant tree
    // depth even when radius switches between rounded and BorderRadius.zero on
    // maximize/unmaximize, so descendant state, focus, and toasts are preserved.
    final clipped = ClipRRect(
      borderRadius: radius,
      clipBehavior: radius == BorderRadius.zero ? Clip.none : Clip.antiAlias,
      child: child,
    );

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) {
      return clipped;
    }

    return RepaintBoundary(child: clipped);
  }
}
