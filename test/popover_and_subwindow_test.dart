import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/services.dart' show MethodCall, StandardMethodCodec;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AdwComboRow opens AdwPopoverSurface and selects an option',
      (tester) async {
    String selected = 'Horizontal';

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return AdwApplication(
            home: AdwWindow(
              showShadow: false,
              showBorder: false,
              child: Center(
                child: SizedBox(
                  width: 320,
                  child: AdwPreferencesGroup(
                    children: [
                      AdwComboRow<String>(
                        title: const Text('Orientation'),
                        items: const ['Horizontal', 'Vertical'],
                        selectedItem: selected,
                        onSelected: (value) => setState(() => selected = value),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Orientation'));
    await tester.pumpAndSettle();

    expect(find.byType(AdwPopoverSurface), findsOneWidget);
    expect(find.text('Vertical'), findsOneWidget);

    await tester.tap(find.text('Vertical'));
    await tester.pumpAndSettle();

    expect(selected, 'Vertical');
    expect(find.byType(AdwPopoverSurface), findsNothing);
  });

  testWidgets(
      'AdwSubWindowManager.openWindow falls back to an additional screen when non-Linux',
      (tester) async {
    late AdwSubWindowHandle handle;

    await tester.pumpWidget(
      AdwApplication(
        home: Builder(
          builder: (context) {
            return Center(
              child: AdwButton(
                onPressed: () {
                  handle = AdwSubWindowManager.instance.openWindow(
                    title: 'Secondary Screen',
                    builder: (innerContext, win) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Inside Additional Screen'),
                        AdwButton(
                          onPressed: win.close,
                          child: const Text('Close Screen'),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('Open Window'),
              ),
            );
          },
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Window'));
    await tester.pumpAndSettle();

    expect(handle.isNativeWindow, isFalse);
    expect(find.text('Inside Additional Screen'), findsOneWidget);

    await tester.tap(find.text('Close Screen'));
    await tester.pumpAndSettle();

    expect(find.text('Inside Additional Screen'), findsNothing);
    expect(find.text('Open Window'), findsOneWidget);
  });

  testWidgets(
      'AdwDrilldownMenu handles mouse back and Android predictive back inside popover',
      (tester) async {
    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          showShadow: false,
          showBorder: false,
          child: Center(
            child: Builder(
              builder: (context) => AdwButton(
                onPressed: () {
                  showAdwPopover(
                    context: context,
                    anchorRect: const Rect.fromLTWH(100, 100, 40, 32),
                    constraints:
                        const BoxConstraints(minWidth: 220, maxWidth: 260),
                    builder: (_, handle) => AdwPopoverSurface(
                      child: AdwDrilldownMenu(
                        rootItems: [
                          Builder(
                            builder: (menuCtx) => AdwPopoverMenuItem(
                              label: 'More Actions',
                              onTap: () {
                                AdwDrilldownMenuScope.maybeOf(menuCtx)?.push(
                                  'More Actions',
                                  (_) => const AdwPopoverMenuItem(
                                    label: 'Nested Action',
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                child: const Text('Open Menu'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Menu'));
    await tester.pumpAndSettle();

    // Open submenu.
    await tester.tap(find.text('More Actions'));
    await tester.pumpAndSettle();
    expect(find.text('Nested Action'), findsOneWidget);

    // Cancel predictive back keeps submenu open.
    final binding = tester.binding;
    const codec = StandardMethodCodec();
    Future<void> sendBackGesture(String method, [Object? args]) async {
      await binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
    }

    await sendBackGesture('startBackGesture', const <String, dynamic>{
      'touchOffset': <double>[10.0, 100.0],
      'progress': 0.0,
      'swipeEdge': 0,
    });
    await tester.pump();
    await sendBackGesture(
      'updateBackGestureProgress',
      const <String, dynamic>{
        'touchOffset': <double>[90.0, 100.0],
        'progress': 0.4,
        'swipeEdge': 0,
      },
    );
    await tester.pump();
    await sendBackGesture('cancelBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('Nested Action'), findsOneWidget);

    // Commit predictive back pops submenu without closing popover.
    await sendBackGesture('startBackGesture', const <String, dynamic>{
      'touchOffset': <double>[10.0, 100.0],
      'progress': 0.0,
      'swipeEdge': 0,
    });
    await tester.pump();
    await sendBackGesture(
      'updateBackGestureProgress',
      const <String, dynamic>{
        'touchOffset': <double>[160.0, 100.0],
        'progress': 0.8,
        'swipeEdge': 0,
      },
    );
    await tester.pump();
    await sendBackGesture('commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('Nested Action'), findsNothing);
    expect(find.byType(AdwPopoverSurface), findsOneWidget);

    // Re-open submenu and verify mouse back pops submenu first, then popover.
    await tester.tap(find.text('More Actions'));
    await tester.pumpAndSettle();
    expect(find.text('Nested Action'), findsOneWidget);

    final submenuPoint = tester.getCenter(find.text('Nested Action'));
    final mouseBack1 = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await mouseBack1.down(submenuPoint);
    await mouseBack1.up();
    await tester.pumpAndSettle();
    expect(find.text('Nested Action'), findsNothing);
    expect(find.byType(AdwPopoverSurface), findsOneWidget);

    final rootPoint = tester.getCenter(find.text('More Actions'));
    final mouseBack2 = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await mouseBack2.down(rootPoint);
    await mouseBack2.up();
    await tester.pumpAndSettle();
    expect(find.byType(AdwPopoverSurface), findsNothing);
  });

  testWidgets(
      'AdwPreferencesDialog subpages pop on mouse back before closing dialog',
      (tester) async {
    await tester.pumpWidget(
      AdwApplication(
        home: AdwWindow(
          showShadow: false,
          showBorder: false,
          child: Center(
            child: Builder(
              builder: (context) => AdwButton(
                onPressed: () {
                  showAdwPreferencesDialog<void>(
                    context: context,
                    pages: [
                      AdwPreferencesDialogPage(
                        title: 'General',
                        children: [
                          Builder(
                            builder: (pageCtx) => AdwPreferencesGroup(
                              children: [
                                AdwActionRow(
                                  title: const Text('Open Subpage'),
                                  onPressed: () {
                                    AdwPreferencesDialogScope.maybeOf(pageCtx)
                                        ?.pushSubpage(
                                      const AdwNavigationPage(
                                        title: 'Details',
                                        child: Center(
                                          child: Text('Subpage Body'),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
                child: const Text('Open Prefs'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Prefs'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Subpage'));
    await tester.pumpAndSettle();
    expect(find.text('Subpage Body'), findsOneWidget);

    final subpagePoint = tester.getCenter(find.text('Subpage Body'));
    final mouseBack1 = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await mouseBack1.down(subpagePoint);
    await mouseBack1.up();
    await tester.pumpAndSettle();
    expect(find.text('Subpage Body'), findsNothing);
    expect(find.text('Open Subpage'), findsOneWidget);

    final rootPoint = tester.getCenter(find.text('Open Subpage'));
    final mouseBack2 = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await mouseBack2.down(rootPoint);
    await mouseBack2.up();
    await tester.pumpAndSettle();
    expect(find.text('Open Subpage'), findsNothing);
  });
}
