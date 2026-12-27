import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapApp(Widget child, {AdwThemeData? theme}) {
  return AdwApplication(
    theme: theme ?? AdwThemeData.light(),
    home: child,
  );
}

void main() {
  group('Audit Critical Fixes (ADW-C2..C15)', () {
    test(
        'ADW-C2: AdwTerminalController resize in alt-screen resizes saved main screen',
        () {
      final ctrl = AdwTerminalController(cols: 40, rows: 12);
      ctrl.write('hello world\r\nline2');
      // Enter alt-screen
      ctrl.write('\x1b[?1049h');
      ctrl.write('vim buffer');
      // Shrink and expand while in alt-screen
      ctrl.resize(20, 6);
      ctrl.resize(60, 18);
      // Exit alt-screen and write across new bounds
      ctrl.write('\x1b[?1049l');
      ctrl.write('\x1b[18;60HX');
      expect(ctrl.cols, 60);
      expect(ctrl.rows, 18);
      expect(ctrl.lineAt(ctrl.totalLines - 1).length, 60);
      ctrl.dispose();
    });

    test(
        'ADW-C3: AdwTerminalController selectWordAt handles shorter scrollback lines',
        () {
      final ctrl = AdwTerminalController(cols: 10, rows: 2);
      ctrl.write('short\r\nline2\r\nline3\r\nline4');
      // Widen terminal so scrollback line 0 has length 10 while _cols is 40
      ctrl.resize(40, 2);
      expect(() => ctrl.selectWordAt(0, 35), returnsNormally);
      expect(ctrl.hasSelection, isTrue);
      ctrl.dispose();
    });

    testWidgets(
        'ADW-C5: AdwNavigationSplitView collapse->expand does not throw disposed error',
        (tester) async {
      double width = 400;
      late StateSetter setOuterState;
      await tester.pumpWidget(
        _wrapApp(
          StatefulBuilder(
            builder: (context, setState) {
              setOuterState = setState;
              return Center(
                child: SizedBox(
                  width: width,
                  height: 600,
                  child: const AdwNavigationSplitView(
                    breakpoint: 540,
                    sidebar: AdwToolbarView(
                      topBar: AdwHeaderBar(title: Text('Sidebar')),
                      content: Center(child: Text('Menu')),
                    ),
                    content: AdwToolbarView(
                      topBar: AdwHeaderBar(title: Text('Content')),
                      content: Center(child: Text('Body')),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      setOuterState(() => width = 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'ADW-C6: AdwTabOverview opens cleanly with GlobalKey inside tab child',
        (tester) async {
      final childKey = GlobalKey();
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'NavigatorTab',
            child: AdwNavigationView(
              key: childKey,
              initialPage: const AdwNavigationPage(
                title: 'Root',
                child: Center(child: Text('UniqueRoot')),
              ),
            ),
          ),
        ],
      );
      bool open = false;
      await tester.pumpWidget(
        _wrapApp(
          StatefulBuilder(
            builder: (context, setState) => AdwTabOverview(
              controller: controller,
              open: open,
              onOpenChanged: (v) => setState(() => open = v),
              child: Column(
                children: [
                  AdwButton(
                    onPressed: () => setState(() => open = true),
                    child: const Text('Open'),
                  ),
                  Expanded(child: AdwTabView(controller: controller)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('NavigatorTab'), findsOneWidget);

      controller.dispose();
    });

    testWidgets(
        'ADW-C7: AdwNavigationView preserves stack on non-page route pop and respects canPop: false',
        (tester) async {
      final navCtrl = AdwNavigationViewController();
      late BuildContext pageCtx;
      await tester.pumpWidget(
        _wrapApp(
          AdwNavigationView(
            controller: navCtrl,
            initialPage: const AdwNavigationPage(
              tag: 'root',
              title: 'Root',
              child: Center(child: Text('RootPage')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      navCtrl.push(
        AdwNavigationPage(
          tag: 'locked',
          title: 'Locked',
          canPop: false,
          child: Builder(
            builder: (context) {
              pageCtx = context;
              return const Center(child: Text('LockedPage'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(navCtrl.navigationStack.length, 2);

      // Push and pop a raw modal route on the inner Navigator
      Navigator.of(pageCtx).push(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, __, ___) => const Center(child: Text('Overlay')),
        ),
      );
      await tester.pumpAndSettle();
      Navigator.of(pageCtx).pop();
      await tester.pumpAndSettle();

      // Stack must still have 2 pages (non-page route pop did not corrupt _stack)
      expect(navCtrl.navigationStack.length, 2);
      expect(navCtrl.visiblePage?.tag, 'locked');

      // PopScope must block parent pop when top page has canPop: false
      final popScope = tester.widget<PopScope>(
        find
            .descendant(
              of: find.byType(AdwNavigationView),
              matching: find.byType(PopScope),
            )
            .first,
      );
      expect(popScope.canPop, isFalse);

      navCtrl.dispose();
    });

    testWidgets(
        'ADW-C8: AdwEntryRow does not dispose external controller when swapped to null',
        (tester) async {
      final externalA = TextEditingController(text: 'Alpha');
      final externalB = TextEditingController(text: 'Beta');
      TextEditingController? active = externalA;
      late StateSetter setOuterState;

      await tester.pumpWidget(
        _wrapApp(
          StatefulBuilder(
            builder: (context, setState) {
              setOuterState = setState;
              return Center(
                child: AdwEntryRow(
                  title: const Text('Name'),
                  controller: active,
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // External A -> null
      setOuterState(() => active = null);
      await tester.pumpAndSettle();
      // externalA must still be alive
      expect(() => externalA.text = 'StillAlive', returnsNormally);

      // null -> External B
      setOuterState(() => active = externalB);
      await tester.pumpAndSettle();

      // Unmount widget
      await tester.pumpWidget(_wrapApp(const SizedBox.shrink()));
      await tester.pumpAndSettle();
      expect(() => externalA.text = 'StillAlive2', returnsNormally);
      expect(() => externalB.text = 'StillAliveB', returnsNormally);

      externalA.dispose();
      externalB.dispose();
    });

    testWidgets(
        'ADW-C9: AdwDialog(canClose: false) blocks Escape and hides close button; bottomSheet honors barrierDismissible: false',
        (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => Column(
              children: [
                AdwButton(
                  onPressed: () {
                    showAdwDialog<void>(
                      context: context,
                      barrierDismissible: true,
                      builder: (_) => const AdwDialog(
                        canClose: false,
                        title: 'Locked',
                        child: AdwToolbarView(
                          topBar: AdwHeaderBar(title: Text('Locked')),
                          content: Center(child: Text('CannotClose')),
                        ),
                      ),
                    );
                  },
                  child: const Text('OpenLocked'),
                ),
                AdwButton(
                  onPressed: () {
                    showAdwDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => const AdwDialog(
                        presentationMode: AdwDialogPresentationMode.bottomSheet,
                        contentHeight: 240,
                        title: 'Sheet',
                        child: Center(child: Text('SheetBody')),
                      ),
                    );
                  },
                  child: const Text('OpenSheet'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenLocked'));
      await tester.pumpAndSettle();
      expect(find.text('CannotClose'), findsOneWidget);
      expect(find.byType(AdwWindowControlButton), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('CannotClose'), findsOneWidget);

      // Force pop via Navigator.pop to test bottomSheet barrierDismissible: false
      Navigator.of(tester.element(find.text('CannotClose'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenSheet'));
      await tester.pumpAndSettle();
      expect(find.text('SheetBody'), findsOneWidget);

      // Tap scrim area near top of screen
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('SheetBody'), findsOneWidget);
    });

    testWidgets(
        'ADW-C10: AdwBottomSheet ignores predictive back while modal dialog is on top',
        (tester) async {
      bool sheetOpen = true;
      await tester.pumpWidget(
        _wrapApp(
          StatefulBuilder(
            builder: (context, setState) => AdwBottomSheet(
              open: sheetOpen,
              onOpenChanged: (v) => setState(() => sheetOpen = v),
              sheet: Builder(
                builder: (sheetCtx) => Center(
                  child: AdwButton(
                    onPressed: () {
                      showAdwDialog<void>(
                        context: sheetCtx,
                        builder: (_) => const AdwDialog(
                          title: 'TopModal',
                          child: Center(child: Text('TopModalBody')),
                        ),
                      );
                    },
                    child: const Text('LaunchModal'),
                  ),
                ),
              ),
              content: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('LaunchModal'));
      await tester.pumpAndSettle();
      expect(find.text('TopModalBody'), findsOneWidget);

      // Dispatch Android predictive back gesture — bottom sheet behind modal must ignore it
      const codec = StandardMethodCodec();
      final startData = codec.encodeMethodCall(
        const MethodCall('startBackGesture', <String, dynamic>{
          'touchOffset': <double>[0.0, 200.0],
          'progress': 0.0,
          'swipeEdge': 0,
        }),
      );
      final response = await tester.binding.defaultBinaryMessenger
          .handlePlatformMessage('flutter/backgesture', startData, (_) {});
      // Bottom sheet must remain open
      expect(sheetOpen, isTrue);
      // Clean up gesture if dialog route accepted it
      if (response != null) {
        final cancelData = codec.encodeMethodCall(
          const MethodCall('cancelBackGesture'),
        );
        await tester.binding.defaultBinaryMessenger
            .handlePlatformMessage('flutter/backgesture', cancelData, (_) {});
        await tester.pumpAndSettle();
      }
      expect(sheetOpen, isTrue);
    });

    testWidgets(
        'ADW-C11: AdwPopoverMenuItem & Divider use OSD foreground/border in Light theme',
        (tester) async {
      final lightTheme = AdwThemeData.light();
      await tester.pumpWidget(
        _wrapApp(
          theme: lightTheme,
          Center(
            child: AdwPopoverSurface(
              isOsd: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AdwPopoverMenuItem(
                    label: 'OSD Item',
                    onTap: () {},
                  ),
                  const AdwPopoverDivider(),
                  AdwPopoverRadioItem(
                    label: 'OSD Radio',
                    selected: true,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final itemText = tester.widget<Text>(find.text('OSD Item'));
      expect(itemText.style?.color, lightTheme.colors.osdForeground);
      final radioText = tester.widget<Text>(find.text('OSD Radio'));
      expect(radioText.style?.color, lightTheme.colors.osdForeground);
    });

    testWidgets(
        'ADW-C12: AdwToastOverlay resets hover state for subsequent toasts',
        (tester) async {
      late BuildContext innerContext;
      await tester.pumpWidget(
        _wrapApp(
          AdwToastOverlay(
            child: Builder(
              builder: (context) {
                innerContext = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final overlay = AdwToastOverlay.of(innerContext);
      overlay.addToast(
        const AdwToast(
          title: Text('Toast 1'),
          timeout: Duration(milliseconds: 200),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Hover toast 1, then manually dismiss it while pointer stays there
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.text('Toast 1')));
      await tester.pump();

      overlay.dismissAll();
      await tester.pumpAndSettle();
      expect(find.text('Toast 1'), findsNothing);

      // Show toast 2 — hover state must have been reset so toast 2 auto-dismisses
      overlay.addToast(
        const AdwToast(
          title: Text('Toast 2'),
          timeout: Duration(milliseconds: 200),
        ),
      );
      await tester.pump();
      expect(find.text('Toast 2'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Toast 2'), findsNothing);
      await gesture.removePointer();
    });

    testWidgets(
        'ADW-C13: Unicode expansion characters (İ) do not crash search highlight',
        (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          const Column(
            children: [
              SizedBox(
                height: 150,
                child: AdwSearchResultsView(
                  query: 'bul',
                  results: [
                    AdwSearchResult(title: '\u0130stanbul city'),
                  ],
                ),
              ),
              Expanded(
                child: AdwMarkdownView(
                  data: '\u0130stanbul is a city',
                  searchQuery: 'city',
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    test(
        'ADW-C14: AdwTabViewController prevents duplicates, atomic setPagePinned, honors onClosePage/onEmpty',
        () {
      final p1 = AdwTabPage(title: 'One', child: const SizedBox.shrink());
      final p2 = AdwTabPage(title: 'Two', child: const SizedBox.shrink());
      final p3 = AdwTabPage(title: 'Three', child: const SizedBox.shrink());
      bool emptyCalled = false;
      final ctrl = AdwTabViewController(
        initialPages: [p1, p1, p2],
        onClosePage: (p) => p != p2,
        onEmpty: () => emptyCalled = true,
      );
      expect(ctrl.nPages, 2);

      // Duplicate add/insert ignored
      ctrl.addPage(p1);
      ctrl.insertPage(p2, 0);
      expect(ctrl.nPages, 2);

      // setPagePinned must never emit an intermediate notification with selectedIndex == -1
      ctrl.selectPage(p1);
      final observedSelectedIndices = <int>[];
      ctrl.addListener(() => observedSelectedIndices.add(ctrl.selectedIndex));
      ctrl.setPagePinned(p1, true);
      expect(observedSelectedIndices, isNotEmpty);
      expect(observedSelectedIndices.every((i) => i >= 0), isTrue);

      // closeOtherPages respects onClosePage and membership
      ctrl.addPage(p3);
      ctrl.closeOtherPages(p1);
      // p2 is protected by onClosePage, p3 was closed
      expect(ctrl.pages, [p1, p2]);

      ctrl.setPagePinned(p1, false);
      ctrl.onClosePage = null;
      ctrl.closePage(p1);
      ctrl.closePage(p2);
      expect(emptyCalled, isTrue);

      ctrl.dispose();
      p1.dispose();
      p2.dispose();
      p3.dispose();
    });

    testWidgets(
        'ADW-C15: AdwTabBar drag-to-reorder works across multiple steps and respects RTL',
        (tester) async {
      final p1 = AdwTabPage(title: 'Tab 1', child: const SizedBox.shrink());
      final p2 = AdwTabPage(title: 'Tab 2', child: const SizedBox.shrink());
      final p3 = AdwTabPage(title: 'Tab 3', child: const SizedBox.shrink());
      final ctrl = AdwTabViewController(initialPages: [p1, p2, p3]);

      await tester.pumpWidget(
        _wrapApp(
          SizedBox(
            width: 600,
            child: AdwTabBar(controller: ctrl),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Drag Tab 1 across two tabs to the right in LTR
      final start = tester.getCenter(find.text('Tab 1'));
      final drag = await tester.startGesture(start);
      await drag.moveBy(const Offset(24, 0));
      await tester.pump();
      await drag.moveBy(const Offset(180, 0));
      await tester.pump();
      await drag.moveBy(const Offset(180, 0));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();

      expect(
          ctrl.pages.map((p) => p.title).toList(), ['Tab 2', 'Tab 3', 'Tab 1']);

      // Verify RTL inverts drag direction (dragging left increases index)
      await tester.pumpWidget(
        _wrapApp(
          Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox(
              width: 600,
              child: AdwTabBar(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rtlStart = tester.getCenter(find.text('Tab 2'));
      final rtlDrag = await tester.startGesture(rtlStart);
      await rtlDrag.moveBy(const Offset(-24, 0));
      await tester.pump();
      await rtlDrag.moveBy(const Offset(-180, 0));
      await tester.pump();
      await rtlDrag.cancel();
      await tester.pumpAndSettle();

      expect(
          ctrl.pages.map((p) => p.title).toList(), ['Tab 3', 'Tab 2', 'Tab 1']);

      ctrl.dispose();
      p1.dispose();
      p2.dispose();
      p3.dispose();
    });
  });
}
