import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Layout widgets', () {
    testWidgets('AdwClamp respects maximumSize and minimumSize',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const AdwApplication(
          home: AdwWindow(
            child: Center(
              child: AdwClamp(
                maximumSize: 500,
                minimumSize: 280,
                child: SizedBox(
                  key: ValueKey('clamped'),
                  width: double.infinity,
                  height: 40,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final size = tester.getSize(find.byKey(const ValueKey('clamped')));
      expect(size.width, 500);
    });

    testWidgets('AdwBreakpointBin switches breakpoint on width change',
        (WidgetTester tester) async {
      String? activeBreakpoint;

      Widget buildApp() {
        return AdwApplication(
          home: AdwWindow(
            child: AdwBreakpointBin(
              breakpoints: const [
                AdwBreakpoint(name: 'compact', maxWidth: 500),
              ],
              builder: (context, breakpoint, constraints) {
                activeBreakpoint = breakpoint?.name ?? 'wide';
                return Text('Mode: $activeBreakpoint');
              },
            ),
          ),
        );
      }

      await tester.binding.setSurfaceSize(const Size(800, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();
      expect(find.text('Mode: wide'), findsOneWidget);

      await tester.binding.setSurfaceSize(const Size(400, 600));
      await tester.pumpAndSettle();
      expect(find.text('Mode: compact'), findsOneWidget);
    });

    testWidgets('AdwMultiLayoutView swaps active layout by name',
        (WidgetTester tester) async {
      String layoutName = 'row';

      await tester.pumpWidget(
        AdwApplication(
          home: StatefulBuilder(
            builder: (context, setState) {
              return AdwWindow(
                child: Column(
                  children: [
                    AdwButton(
                      onPressed: () => setState(() => layoutName = 'column'),
                      child: const Text('Switch Layout'),
                    ),
                    Expanded(
                      child: AdwMultiLayoutView(
                        layoutName: layoutName,
                        children: const {
                          'a': Text('Slot A'),
                          'b': Text('Slot B'),
                        },
                        layouts: const [
                          AdwLayout(
                            name: 'row',
                            content: Row(
                              key: ValueKey('row-layout'),
                              children: [
                                AdwLayoutSlot(id: 'a'),
                                AdwLayoutSlot(id: 'b'),
                              ],
                            ),
                          ),
                          AdwLayout(
                            name: 'column',
                            content: Column(
                              key: ValueKey('col-layout'),
                              children: [
                                AdwLayoutSlot(id: 'a'),
                                AdwLayoutSlot(id: 'b'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('row-layout')), findsOneWidget);
      expect(find.text('Slot A'), findsOneWidget);
      expect(find.text('Slot B'), findsOneWidget);

      await tester.tap(find.text('Switch Layout'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('col-layout')), findsOneWidget);
    });

    testWidgets('AdwWrapBox lays out all children',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const AdwApplication(
          home: AdwWindow(
            child: AdwWrapBox(
              childSpacing: 8,
              lineSpacing: 8,
              children: [
                Text('Tag 1'),
                Text('Tag 2'),
                Text('Tag 3'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tag 1'), findsOneWidget);
      expect(find.text('Tag 2'), findsOneWidget);
      expect(find.text('Tag 3'), findsOneWidget);
    });
  });

  group('Navigation widgets', () {
    testWidgets('AdwNavigationView pushes and pops pages',
        (WidgetTester tester) async {
      final controller = AdwNavigationViewController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: AdwNavigationView(
              controller: controller,
              initialPage: AdwNavigationPage(
                title: 'Home',
                child: AdwToolbarView(
                  topBar: const AdwHeaderBar(
                    title: Text('Home'),
                    showWindowControls: false,
                  ),
                  content: Center(
                    child: AdwButton(
                      onPressed: () {
                        controller.push(
                          const AdwNavigationPage(
                            title: 'Details',
                            child: AdwToolbarView(
                              topBar: AdwHeaderBar(
                                title: Text('Details'),
                                showWindowControls: false,
                              ),
                              content: Center(child: Text('Detail Body')),
                            ),
                          ),
                        );
                      },
                      child: const Text('Open Details'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open Details'), findsOneWidget);

      await tester.tap(find.text('Open Details'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Body'), findsOneWidget);
      expect(controller.canPop, isTrue);

      controller.pop();
      await tester.pumpAndSettle();
      expect(find.text('Open Details'), findsOneWidget);
      expect(controller.canPop, isFalse);
    });

    testWidgets('AdwTabView and AdwTabBar add, switch, and close tabs',
        (WidgetTester tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
              title: 'Tab 1', child: const Center(child: Text('Body 1'))),
          AdwTabPage(
              title: 'Tab 2', child: const Center(child: Text('Body 2'))),
        ],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: AdwToolbarView(
              topBar: AdwTabBar(controller: controller, autohide: false),
              content: AdwTabView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Body 1'), findsOneWidget);

      await tester.tap(find.text('Tab 2'));
      await tester.pumpAndSettle();
      expect(controller.selectedIndex, 1);
      expect(find.text('Body 2'), findsOneWidget);

      controller.addPage(
        AdwTabPage(title: 'Tab 3', child: const Center(child: Text('Body 3'))),
      );
      await tester.pumpAndSettle();
      expect(controller.pages.length, 3);

      controller.closePage(controller.pages.last);
      await tester.pumpAndSettle();
      expect(controller.pages.length, 2);
    });

    testWidgets('AdwViewSwitcher switches currentIndex on tap',
        (WidgetTester tester) async {
      int index = 0;

      await tester.pumpWidget(
        AdwApplication(
          home: StatefulBuilder(
            builder: (context, setState) {
              return AdwWindow(
                child: Center(
                  child: AdwViewSwitcher(
                    currentIndex: index,
                    onIndexChanged: (i) => setState(() => index = i),
                    items: const [
                      AdwViewSwitcherItem(title: 'Overview'),
                      AdwViewSwitcherItem(title: 'Settings'),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(index, 1);
    });

    testWidgets('AdwOverlaySplitView toggles sidebar visibility',
        (WidgetTester tester) async {
      bool showSidebar = true;

      await tester.binding.setSurfaceSize(const Size(1000, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        AdwApplication(
          home: StatefulBuilder(
            builder: (context, setState) {
              return AdwWindow(
                child: AdwOverlaySplitView(
                  showSidebar: showSidebar,
                  onShowSidebarChanged: (v) => setState(() => showSidebar = v),
                  sidebar: const Center(child: Text('Sidebar Pane')),
                  content: Center(
                    child: AdwButton(
                      onPressed: () =>
                          setState(() => showSidebar = !showSidebar),
                      child: const Text('Toggle Sidebar'),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sidebar Pane'), findsOneWidget);

      await tester.tap(find.text('Toggle Sidebar'));
      await tester.pumpAndSettle();
      expect(showSidebar, isFalse);
    });

    testWidgets(
      'AdwOverlaySplitView does not block content pointer input after collapsing or closing overlay',
      (WidgetTester tester) async {
        bool showSidebar = true;
        int contentTaps = 0;
        addTearDown(() => tester.binding.setSurfaceSize(null));

        Widget buildApp() {
          return AdwApplication(
            home: AdwWindow(
              child: StatefulBuilder(
                builder: (context, setState) {
                  return AdwOverlaySplitView(
                    showSidebar: showSidebar,
                    collapseBreakpoint: 600.0,
                    onShowSidebarChanged: (value) {
                      setState(() => showSidebar = value);
                    },
                    sidebar: const Center(child: Text('Sidebar Pane')),
                    content: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AdwButton.pill(
                            onPressed: () {
                              setState(() => showSidebar = !showSidebar);
                            },
                            child: const Text('Toggle Overlay'),
                          ),
                          const SizedBox(height: 12),
                          AdwButton.pill(
                            onPressed: () => contentTaps++,
                            child: const Text('Content Action'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        }

        // Start wide with sidebar open.
        await tester.binding.setSurfaceSize(const Size(900, 600));
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();
        expect(find.text('Sidebar Pane'), findsOneWidget);

        // Resize narrow -> sidebar collapses and animates to 0.
        await tester.binding.setSurfaceSize(const Size(500, 600));
        await tester.pumpAndSettle();
        expect(showSidebar, isFalse);

        // Content must remain clickable (no leftover scrim blocking pointer).
        await tester.tap(find.text('Content Action'));
        await tester.pumpAndSettle();
        expect(contentTaps, 1);

        // Open overlay sidebar, then close it, then tap content again.
        await tester.tap(find.text('Toggle Overlay'));
        await tester.pumpAndSettle();
        expect(showSidebar, isTrue);
        expect(find.text('Sidebar Pane'), findsOneWidget);

        await tester.tapAt(const Offset(450, 300));
        await tester.pumpAndSettle();
        expect(showSidebar, isFalse);

        await tester.tap(find.text('Content Action'));
        await tester.pumpAndSettle();
        expect(contentTaps, 2);
      },
    );

    testWidgets(
      'AdwOverlaySplitView supports Android predictive back gesture to close overlay sidebar',
      (WidgetTester tester) async {
        bool showSidebar = false;
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(400, 700));

        await tester.pumpWidget(
          AdwApplication(
            home: AdwWindow(
              child: StatefulBuilder(
                builder: (context, setState) {
                  return AdwOverlaySplitView(
                    showSidebar: showSidebar,
                    collapsed: true,
                    onShowSidebarChanged: (value) {
                      setState(() => showSidebar = value);
                    },
                    sidebar: const Center(child: Text('Sidebar Pane')),
                    content: Center(
                      child: AdwButton.pill(
                        onPressed: () => setState(() => showSidebar = true),
                        child: const Text('Open Overlay'),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Overlay'));
        await tester.pumpAndSettle();
        expect(showSidebar, isTrue);

        final observer = tester.state(
          find.byType(AdwOverlaySplitView),
        ) as WidgetsBindingObserver;

        // Cancel predictive back -> keeps sidebar open.
        final startedCancel = observer.handleStartBackGesture(
          PredictiveBackEvent.fromMap(const <String, dynamic>{
            'touchOffset': <double>[10.0, 200.0],
            'progress': 0.0,
            'swipeEdge': 0,
          }),
        );
        expect(startedCancel, isTrue);
        observer.handleUpdateBackGestureProgress(
          PredictiveBackEvent.fromMap(const <String, dynamic>{
            'touchOffset': <double>[80.0, 200.0],
            'progress': 0.5,
            'swipeEdge': 0,
          }),
        );
        await tester.pump();
        observer.handleCancelBackGesture();
        await tester.pumpAndSettle();
        expect(showSidebar, isTrue);

        // Commit predictive back -> closes overlay sidebar.
        final startedCommit = observer.handleStartBackGesture(
          PredictiveBackEvent.fromMap(const <String, dynamic>{
            'touchOffset': <double>[10.0, 200.0],
            'progress': 0.0,
            'swipeEdge': 0,
          }),
        );
        expect(startedCommit, isTrue);
        observer.handleUpdateBackGestureProgress(
          PredictiveBackEvent.fromMap(const <String, dynamic>{
            'touchOffset': <double>[120.0, 200.0],
            'progress': 0.6,
            'swipeEdge': 0,
          }),
        );
        await tester.pump();
        observer.handleCommitBackGesture();
        await tester.pumpAndSettle();
        expect(showSidebar, isFalse);
      },
    );

    testWidgets(
      'AdwWindow delegates safe area to AdwOverlaySplitView on Android for edge-to-edge',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(top: 32.0),
            ),
            child: AdwApplication(
              home: AdwWindow(
                child: AdwOverlaySplitView(
                  showSidebar: true,
                  collapsed: true,
                  sidebar: Text('Sidebar Edge'),
                  content: Text('Content Edge'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final splitRect = tester.getRect(find.byType(AdwOverlaySplitView));
        expect(splitRect.top, 0.0);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'AdwOverlaySplitView supports bottom collapsed mode (flush and elevated)',
      (WidgetTester tester) async {
        bool showSidebar = true;
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(400, 700));

        // 1. Flush bottom mode with matchContentBackground + autoHideOnCollapse: false
        await tester.pumpWidget(
          AdwApplication(
            home: AdwWindow(
              child: AdwOverlaySplitView(
                collapsed: true,
                collapsedMode: AdwSplitViewCollapsedMode.bottom,
                elevatedSidebar: false,
                matchContentBackground: true,
                autoHideOnCollapse: false,
                showSidebar: showSidebar,
                sidebar: ListView(
                  children: const [
                    SizedBox(height: 600, child: Text('Scrollable Bottom')),
                  ],
                ),
                content: const Center(child: Text('Main Stage')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final contentRect = tester.getRect(find.text('Main Stage'));
        final bottomRect = tester.getRect(find.text('Scrollable Bottom'));
        expect(bottomRect.top, greaterThan(contentRect.bottom));

        // 2. Elevated bottom mode overlays content and scrim dismisses
        await tester.pumpWidget(
          AdwApplication(
            home: AdwWindow(
              child: StatefulBuilder(
                builder: (context, setState) {
                  return AdwOverlaySplitView(
                    collapsed: true,
                    collapsedMode: AdwSplitViewCollapsedMode.bottom,
                    elevatedSidebar: true,
                    autoHideOnCollapse: false,
                    showSidebar: showSidebar,
                    onShowSidebarChanged: (v) =>
                        setState(() => showSidebar = v),
                    sidebar: const Center(child: Text('Elevated Bottom')),
                    content: const Center(child: Text('Main Stage')),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Elevated Bottom'), findsOneWidget);

        // Tap scrim in top area to dismiss
        await tester.tapAt(const Offset(200, 80));
        await tester.pumpAndSettle();
        expect(showSidebar, isFalse);
      },
    );

    testWidgets(
      'AdwOverlaySplitView omits sidebar drop shadow when not collapsed',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        Container? findSidebarContainer() {
          final containers = tester.widgetList<Container>(
            find.ancestor(
              of: find.text('Sidebar Pane'),
              matching: find.byType(Container),
            ),
          );
          for (final c in containers) {
            if (c.decoration is BoxDecoration) return c;
          }
          return null;
        }

        // Non-collapsed: no boxShadow even when elevatedSidebar is true
        await tester.pumpWidget(
          const AdwApplication(
            home: AdwWindow(
              child: AdwOverlaySplitView(
                collapsed: false,
                showSidebar: true,
                elevatedSidebar: true,
                sidebar: Center(child: Text('Sidebar Pane')),
                content: Center(child: Text('Content Pane')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final nonCollapsedDeco =
            findSidebarContainer()?.decoration as BoxDecoration?;
        expect(nonCollapsedDeco, isNotNull);
        expect(nonCollapsedDeco!.boxShadow, isNull);

        // Collapsed: boxShadow is present when elevatedSidebar is true
        await tester.pumpWidget(
          const AdwApplication(
            home: AdwWindow(
              child: AdwOverlaySplitView(
                collapsed: true,
                showSidebar: true,
                autoHideOnCollapse: false,
                elevatedSidebar: true,
                sidebar: Center(child: Text('Sidebar Pane')),
                content: Center(child: Text('Content Pane')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final collapsedDeco =
            findSidebarContainer()?.decoration as BoxDecoration?;
        expect(collapsedDeco, isNotNull);
        expect(collapsedDeco!.boxShadow, isNotEmpty);
      },
    );

    testWidgets(
        'AdwSidebar omits dividers before titled sections by default and supports overrides',
        (WidgetTester tester) async {
      Finder dividerFinder() => find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.constraints?.minHeight == 1.0 &&
                w.constraints?.maxHeight == 1.0,
          );

      await tester.pumpWidget(
        const AdwApplication(
          home: AdwWindow(
            child: AdwSidebar(
              sections: [
                AdwSidebarSection(
                  items: [AdwSidebarItem(title: Text('Welcome'))],
                ),
                AdwSidebarSection(
                  title: 'Navigation',
                  items: [AdwSidebarItem(title: Text('Split Views'))],
                ),
                AdwSidebarSection(
                  title: 'Controls',
                  items: [AdwSidebarItem(title: Text('Buttons'))],
                ),
              ],
            ),
          ),
        ),
      );

      expect(dividerFinder(), findsNothing);
      final titleText = tester.widget<Text>(find.text('Navigation'));
      expect(titleText.style?.color, isNotNull);

      await tester.pumpWidget(
        const AdwApplication(
          home: AdwWindow(
            child: AdwSidebar(
              showSectionDividers: true,
              sections: [
                AdwSidebarSection(
                  items: [AdwSidebarItem(title: Text('Welcome'))],
                ),
                AdwSidebarSection(
                  title: 'Navigation',
                  items: [AdwSidebarItem(title: Text('Split Views'))],
                ),
                AdwSidebarSection(
                  title: 'Controls',
                  showDivider: false,
                  items: [AdwSidebarItem(title: Text('Buttons'))],
                ),
              ],
            ),
          ),
        ),
      );

      expect(dividerFinder(), findsOneWidget);
    });

    testWidgets(
      'AdwBottomSheet on Android lets AdwOverlaySplitView bottom panel extend behind navbar',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(bottom: 48.0),
              viewPadding: EdgeInsets.only(bottom: 48.0),
            ),
            child: AdwApplication(
              home: AdwWindow(
                child: AdwBottomSheet(
                  initialOpen: true,
                  content: SizedBox.shrink(),
                  sheet: AdwOverlaySplitView(
                    collapsed: true,
                    collapsedMode: AdwSplitViewCollapsedMode.bottom,
                    autoHideOnCollapse: false,
                    showSidebar: true,
                    sidebar: Align(
                      alignment: Alignment.bottomCenter,
                      child: Text('Bottom Queue'),
                    ),
                    content: Center(child: Text('Player Stage')),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final sidebarRect = tester.getRect(find.text('Bottom Queue'));
        expect(sidebarRect.bottom, lessThanOrEqualTo(800.0 - 48.0));

        final containerFinder = find.ancestor(
          of: find.text('Bottom Queue'),
          matching: find.byType(Container),
        );
        final sheetBottom = tester.getRect(containerFinder.first).bottom;
        expect(sheetBottom, closeTo(800.0, 0.5));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'AdwDialog bottom-sheet mode on Android lets raised bottomBar extend behind navbar, floating dialog consumes inset',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        double? observedDialogInset;
        double? observedBottomInset;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(bottom: 48.0),
              viewPadding: EdgeInsets.only(bottom: 48.0),
            ),
            child: AdwApplication(
              home: AdwWindow(
                child: Builder(
                  builder: (context) => AdwButton(
                    onPressed: () {
                      showAdwDialog<void>(
                        context: context,
                        builder: (_) => AdwDialog(
                          child: Builder(
                            builder: (dialogInner) {
                              observedDialogInset =
                                  adwBottomSystemInset(dialogInner);
                              return AdwToolbarView(
                                bottomBarStyle: AdwToolbarStyle.raised,
                                bottomBar: const SizedBox(
                                  height: 40.0,
                                  child:
                                      Center(child: Text('Dialog Bottom Bar')),
                                ),
                                content: Builder(
                                  builder: (inner) {
                                    observedBottomInset =
                                        adwBottomSystemInset(inner);
                                    return const SizedBox.shrink();
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Dialog'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        expect(find.text('Dialog Bottom Bar'), findsOneWidget);
        expect(observedDialogInset, 48.0);
        // Bottom bar consumes the bottom inset so content does not double-pad.
        expect(observedBottomInset, 0.0);
        final barRect = tester.getRect(find.text('Dialog Bottom Bar'));
        expect(barRect.bottom, lessThanOrEqualTo(800.0 - 48.0));

        // Close and test floating dialog on wide screen
        Navigator.of(tester.element(find.text('Dialog Bottom Bar'))).pop();
        await tester.pumpAndSettle();

        await tester.binding.setSurfaceSize(const Size(900, 800));
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(900, 800),
              padding: EdgeInsets.only(bottom: 48.0),
              viewPadding: EdgeInsets.only(bottom: 48.0),
            ),
            child: AdwApplication(
              home: AdwWindow(
                child: Builder(
                  builder: (context) => AdwButton(
                    onPressed: () {
                      showAdwDialog<void>(
                        context: context,
                        builder: (_) => AdwDialog(
                          child: Builder(
                            builder: (inner) {
                              observedBottomInset = adwBottomSystemInset(inner);
                              return const Text('Floating Dialog');
                            },
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Floating'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Floating'));
        await tester.pumpAndSettle();
        expect(find.text('Floating Dialog'), findsOneWidget);
        expect(observedBottomInset, 0.0);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'AdwToolbarView with AdwHeaderBar(isFlat: false) on Android colors status bar',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(top: 32.0),
              viewPadding: EdgeInsets.only(top: 32.0),
            ),
            child: AdwApplication(
              home: AdwWindow(
                delegateSafeAreaToChild: true,
                child: AdwToolbarView(
                  topBar: AdwHeaderBar(
                    isFlat: false,
                    titleWidget: AdwWindowTitle(title: 'Raised Header'),
                  ),
                  content: SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final coloredBoxFinder = find.ancestor(
          of: find.byType(AdwHeaderBar),
          matching: find.byType(ColoredBox),
        );
        expect(coloredBoxFinder, findsWidgets);
        final topRect = tester.getRect(coloredBoxFinder.first);
        expect(topRect.top, 0.0);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'AdwNavigationView with AdwCarousel pops on left-to-right swipe at page 0 on Android 3-button nav',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final navController = AdwNavigationViewController();
        final carouselController = AdwCarouselController();
        addTearDown(() {
          navController.dispose();
          carouselController.dispose();
        });

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 800),
              systemGestureInsets: EdgeInsets.zero,
            ),
            child: AdwApplication(
              home: AdwWindow(
                child: AdwNavigationView(
                  controller: navController,
                  initialPage: AdwNavigationPage(
                    tag: 'root',
                    title: 'Root',
                    child: Center(
                      child: AdwButton(
                        onPressed: () {
                          navController.push(
                            AdwNavigationPage(
                              tag: 'carousel',
                              title: 'Carousel',
                              child: AdwCarousel(
                                controller: carouselController,
                                children: const [
                                  Center(child: Text('Slide 0')),
                                  Center(child: Text('Slide 1')),
                                ],
                              ),
                            ),
                          );
                        },
                        child: const Text('Push Carousel'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Push Carousel'));
        await tester.pumpAndSettle();
        expect(find.text('Slide 0'), findsOneWidget);

        // Move to Slide 1 first, then swipe left-to-right: should return to Slide 0 without popping.
        await tester.fling(
            find.byType(AdwCarousel), const Offset(-260, 0), 800);
        await tester.pumpAndSettle();
        expect(carouselController.currentPage, 1);

        await tester.fling(find.byType(AdwCarousel), const Offset(260, 0), 800);
        await tester.pumpAndSettle();
        expect(carouselController.currentPage, 0);
        expect(find.text('Slide 0'), findsOneWidget);

        // Now at Slide 0, swipe left-to-right: should yield to AdwNavigationView and pop.
        await tester.fling(find.byType(AdwCarousel), const Offset(260, 0), 800);
        await tester.pumpAndSettle();
        expect(find.text('Push Carousel'), findsOneWidget);
        expect(find.text('Slide 0'), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'AdwBottomSheet with AdwOverlaySplitView bottom sidebar closes sidebar first on vertical drag',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        bool sheetOpen = true;
        bool sidebarOpen = true;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(400, 800)),
            child: AdwApplication(
              home: AdwWindow(
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return AdwBottomSheet(
                      open: sheetOpen,
                      onOpenChanged: (v) => setState(() => sheetOpen = v),
                      content: const Center(child: Text('Main Content')),
                      sheet: AdwOverlaySplitView(
                        collapsed: true,
                        collapsedMode: AdwSplitViewCollapsedMode.bottom,
                        elevatedSidebar: true,
                        enableHideGesture: true,
                        autoHideOnCollapse: false,
                        showSidebar: sidebarOpen,
                        onShowSidebarChanged: (v) =>
                            setState(() => sidebarOpen = v),
                        sidebar:
                            const Center(child: Text('Inner Bottom Sidebar')),
                        content: const Center(child: Text('Sheet Body')),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(sheetOpen, isTrue);
        expect(sidebarOpen, isTrue);

        // First vertical drag down on the inner bottom sidebar closes the sidebar, not the sheet.
        await tester.fling(
          find.text('Inner Bottom Sidebar'),
          const Offset(0, 220),
          900,
        );
        await tester.pumpAndSettle();

        expect(sidebarOpen, isFalse);
        expect(sheetOpen, isTrue);

        // Second vertical drag down on the sheet body closes the bottom sheet.
        await tester.fling(find.text('Sheet Body'), const Offset(0, 250), 900);
        await tester.pumpAndSettle();

        expect(sheetOpen, isFalse);
      },
    );

    testWidgets(
      'AdwNavigationSplitView rapid pop and push does not duplicate content GlobalKey',
      (tester) async {
        final selected = ValueNotifier<String>('Page A');
        addTearDown(selected.dispose);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(400, 800)),
            child: AdwApplication(
              home: AdwWindow(
                child: AdwNavigationSplitView(
                  collapsed: true,
                  showContent: false,
                  sidebar: Builder(
                    builder: (context) => Column(
                      children: [
                        AdwButton(
                          onPressed: () {
                            selected.value = 'Page A';
                            AdwNavigationSplitViewScope.maybeOf(context)
                                ?.showContentPage();
                          },
                          child: const Text('Open A'),
                        ),
                        AdwButton(
                          onPressed: () {
                            selected.value = 'Page B';
                            AdwNavigationSplitViewScope.maybeOf(context)
                                ?.showContentPage();
                          },
                          child: const Text('Open B'),
                        ),
                      ],
                    ),
                  ),
                  content: Builder(
                    builder: (context) => ValueListenableBuilder<String>(
                      valueListenable: selected,
                      builder: (context, page, _) => Column(
                        children: [
                          Text(page),
                          AdwButton(
                            onPressed: () =>
                                AdwNavigationSplitViewScope.maybeOf(context)
                                    ?.showSidebarPage(),
                            child: const Text('Back'),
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
        await tester.pumpAndSettle();

        // Open Page A
        await tester.tap(find.text('Open A'));
        await tester.pumpAndSettle();
        expect(find.text('Page A'), findsOneWidget);

        // Start popping Page A, and before the exit transition completes, push Page B
        await tester.tap(find.text('Back'));
        await tester.pump(const Duration(milliseconds: 50));

        // Programmatically push Page B while Page A route is still animating out
        final sidebarContext = tester.element(find.text('Open B'));
        selected.value = 'Page B';
        AdwNavigationSplitViewScope.maybeOf(sidebarContext)?.showContentPage();
        await tester.pumpAndSettle();

        expect(find.text('Page B'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'rapid second predictive back gesture during in-flight pop flushes departing page cleanly',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final navController = AdwNavigationViewController();
        addTearDown(navController.dispose);

        await tester.pumpWidget(
          AdwApplication(
            home: AdwWindow(
              child: AdwNavigationView(
                controller: navController,
                initialPage: const AdwNavigationPage(
                  tag: 'root',
                  title: 'Root',
                  child: Center(child: Text('RootPage')),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        navController.push(
          const AdwNavigationPage(
            tag: 'b',
            title: 'Page B',
            child: Center(child: Text('PageB')),
          ),
        );
        await tester.pumpAndSettle();

        navController.push(
          const AdwNavigationPage(
            tag: 'c',
            title: 'Page C',
            child: Center(child: Text('PageC')),
          ),
        );
        await tester.pumpAndSettle();
        expect(navController.navigationStack.length, 3);

        // Start & commit predictive back gesture #1 on Page C.
        final messenger = tester.binding.defaultBinaryMessenger;
        const codec = StandardMethodCodec();
        Future<void> sendBackGesture(String method, [Object? args]) async {
          await messenger.handlePlatformMessage(
            SystemChannels.backGesture.name,
            codec.encodeMethodCall(MethodCall(method, args)),
            (_) {},
          );
        }

        await sendBackGesture('startBackGesture', <String, Object?>{
          'touchOffset': <double>[12.0, 300.0],
          'progress': 0.1,
          'swipeEdge': 0,
        });
        await tester.pump();
        await sendBackGesture('updateBackGestureProgress', <String, Object?>{
          'touchOffset': <double>[220.0, 300.0],
          'progress': 0.65,
          'swipeEdge': 0,
        });
        await tester.pump();
        await sendBackGesture('commitBackGesture');
        // Advance only partially into the exit spring so Page C is still animating out.
        await tester.pump(const Duration(milliseconds: 40));

        // Trigger predictive back gesture #2 while Page C's exit animation is still running.
        await sendBackGesture('startBackGesture', <String, Object?>{
          'touchOffset': <double>[12.0, 300.0],
          'progress': 0.1,
          'swipeEdge': 0,
        });
        await tester.pump();
        await sendBackGesture('commitBackGesture');
        await tester.pumpAndSettle();

        // Page C must never stay stuck as the visible top route.
        expect(find.text('PageC'), findsNothing);
        expect(navController.navigationStack.length, lessThanOrEqualTo(2));
        expect(navController.navigationStack.last.tag, isNot('c'));
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });
}
