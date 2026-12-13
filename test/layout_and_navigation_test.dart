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

    testWidgets('AdwWrapBox lays out all children', (WidgetTester tester) async {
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
          AdwTabPage(title: 'Tab 1', child: const Center(child: Text('Body 1'))),
          AdwTabPage(title: 'Tab 2', child: const Center(child: Text('Body 2'))),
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
          MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(top: 32.0),
            ),
            child: const AdwApplication(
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
  });
}
