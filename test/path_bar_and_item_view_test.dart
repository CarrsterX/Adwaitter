import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithApp(Widget child, {Size size = const Size(1000, 700)}) {
  return MediaQuery(
    data: MediaQueryData(size: size),
    child: AdwApplication(
      title: 'Test',
      home: AdwWindow(
        child: child,
      ),
    ),
  );
}

void main() {
  group('AdwPathBar', () {
    testWidgets('renders breadcrumbs and triggers onSegmentPressed',
        (tester) async {
      AdwPathSegment? pressed;
      final segments = [
        const AdwPathSegment(
          label: 'Home',
          value: '/home/user',
          isRoot: true,
        ),
        const AdwPathSegment(
          label: 'Documents',
          value: '/home/user/Documents',
        ),
        const AdwPathSegment(
          label: 'Specs',
          value: '/home/user/Documents/Specs',
        ),
      ];

      await tester.pumpWidget(
        _wrapWithApp(
          Center(
            child: AdwPathBar(
              segments: segments,
              onSegmentPressed: (s) => pressed = s,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Documents'), findsOneWidget);
      expect(find.text('Specs'), findsOneWidget);

      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();

      expect(pressed?.value, '/home/user/Documents');
    });

    testWidgets('enters and cancels editing via AdwPathBarController',
        (tester) async {
      final controller = AdwPathBarController();
      String? submitted;

      await tester.pumpWidget(
        _wrapWithApp(
          Center(
            child: AdwPathBar(
              controller: controller,
              location: '/home/user/Documents',
              segments: const [
                AdwPathSegment(
                  label: 'Home',
                  value: '/home/user',
                  isRoot: true,
                ),
                AdwPathSegment(
                  label: 'Documents',
                  value: '/home/user/Documents',
                ),
              ],
              onLocationSubmitted: (value) => submitted = value,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.beginEditing('/etc/xdg');
      await tester.pumpAndSettle();
      expect(controller.isEditing, isTrue);
      expect(find.byType(AdwEditableText), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(submitted, '/etc/xdg');
      expect(controller.isEditing, isFalse);

      controller.beginEditing();
      await tester.pumpAndSettle();
      expect(controller.isEditing, isTrue);
      controller.cancelEditing();
      await tester.pumpAndSettle();
      expect(controller.isEditing, isFalse);
      expect(find.text('Documents'), findsOneWidget);

      controller.dispose();
    });

    testWidgets(
        'fits inside AdwHeaderBar at desktop and mobile widths without overflow',
        (tester) async {
      for (final width in [1000.0, 360.0]) {
        await tester.pumpWidget(
          _wrapWithApp(
            const AdwToolbarView(
              topBar: AdwHeaderBar(
                showWindowControls: false,
                titleWidget: AdwPathBar(
                  mode: AdwPathBarMode.locationEntry,
                  location: 'https://gnome.org',
                  progress: 0.5,
                ),
              ),
              content: SizedBox.expand(),
            ),
            size: Size(width, 700),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
        'selects full location text on beginEditing, current segment tap, and locationEntry focus',
        (tester) async {
      final controller = AdwPathBarController();

      await tester.pumpWidget(
        _wrapWithApp(
          Center(
            child: AdwPathBar(
              controller: controller,
              location: '/home/user/Documents',
              segments: const [
                AdwPathSegment(
                  label: 'Home',
                  value: '/home/user',
                  isRoot: true,
                ),
                AdwPathSegment(
                  label: 'Documents',
                  value: '/home/user/Documents',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tapping current (last) segment enters editing and selects all text.
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      expect(controller.isEditing, isTrue);
      var editable =
          tester.widget<AdwEditableText>(find.byType(AdwEditableText));
      expect(editable.controller.selection.baseOffset, 0);
      expect(
        editable.controller.selection.extentOffset,
        '/home/user/Documents'.length,
      );

      controller.cancelEditing();
      await tester.pumpAndSettle();

      // locationEntry mode selects all text when focused.
      await tester.pumpWidget(
        _wrapWithApp(
          const Center(
            child: AdwPathBar(
              mode: AdwPathBarMode.locationEntry,
              location: 'https://gnome.org',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AdwEditableText));
      await tester.pumpAndSettle();
      editable = tester.widget<AdwEditableText>(find.byType(AdwEditableText));
      expect(editable.controller.selection.baseOffset, 0);
      expect(
        editable.controller.selection.extentOffset,
        'https://gnome.org'.length,
      );

      controller.dispose();
    });

    testWidgets(
        'supports inline search mode that persists on unfocus and restores breadcrumbs on close',
        (tester) async {
      final controller = AdwPathBarController();
      String latestQuery = '';
      bool closedCalled = false;

      await tester.pumpWidget(
        _wrapWithApp(
          Center(
            child: AdwPathBar(
              controller: controller,
              location: '/home/user/Documents',
              segments: const [
                AdwPathSegment(
                  label: 'Home',
                  value: '/home/user',
                  isRoot: true,
                ),
                AdwPathSegment(
                  label: 'Documents',
                  value: '/home/user/Documents',
                ),
              ],
              onSearchChanged: (q) => latestQuery = q,
              onSearchClosed: () => closedCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.beginSearch();
      await tester.pumpAndSettle();
      expect(controller.isSearching, isTrue);
      expect(find.byType(AdwEditableText), findsOneWidget);

      await tester.enterText(find.byType(AdwEditableText), 'notes');
      await tester.pumpAndSettle();
      expect(latestQuery, 'notes');

      // Unfocusing keeps search active.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(controller.isSearching, isTrue);

      // Closing restores breadcrumbs and notifies onSearchClosed.
      controller.cancelSearch();
      await tester.pumpAndSettle();
      expect(controller.isSearching, isFalse);
      expect(find.text('Documents'), findsOneWidget);
      expect(latestQuery, '');
      expect(closedCalled, isFalse);

      // Tapping built-in close button notifies onSearchClosed.
      controller.beginSearch('abc');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(GestureDetector).last);
      await tester.pumpAndSettle();
      expect(controller.isSearching, isFalse);
      expect(closedCalled, isTrue);

      controller.dispose();
    });
  });

  group('AdwItemView', () {
    final items = ['Alpha', 'Beta', 'Gamma', 'Delta'];

    testWidgets('renders grid and switches smoothly to list with column sort',
        (tester) async {
      AdwItemViewMode mode = AdwItemViewMode.grid;
      int? sortedCol;
      bool sortedAsc = true;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            Column(
              children: [
                AdwButton(
                  onPressed: () => setState(() {
                    mode = mode == AdwItemViewMode.grid
                        ? AdwItemViewMode.list
                        : AdwItemViewMode.grid;
                  }),
                  child: const Text('Toggle'),
                ),
                Expanded(
                  child: AdwItemView<String>(
                    items: items,
                    itemKey: (item) => item,
                    titleBuilder: (item) => item,
                    iconBuilder: (context, item, size) =>
                        SizedBox(width: size, height: size),
                    mode: mode,
                    columns: [
                      AdwItemViewColumn<String>(
                        label: 'Size',
                        width: 80,
                        cellBuilder: (context, item) => const Text('1 KB'),
                      ),
                    ],
                    sortColumnIndex: sortedCol,
                    sortAscending: sortedAsc,
                    onSortChanged: (col, asc) => setState(() {
                      sortedCol = col;
                      sortedAsc = asc;
                    }),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Size'), findsNothing);

      await tester.tap(find.text('Toggle'));
      await tester.pumpAndSettle();

      expect(find.text('Name'), findsOneWidget);
      expect(find.text('Size'), findsOneWidget);

      await tester.tap(find.text('Size'));
      await tester.pumpAndSettle();
      expect(sortedCol, 1);
      expect(sortedAsc, isTrue);

      // Sorted column header keeps secondaryForeground color (arrow indicates sort).
      final sizeText = tester.widget<Text>(find.text('Size'));
      final nameText = tester.widget<Text>(find.text('Name'));
      expect(sizeText.style?.color, nameText.style?.color);
    });

    testWidgets('handles selection, activation, zoom levels, and emptyState',
        (tester) async {
      Set<Object> selected = {};
      String? activated;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            AdwItemView<String>(
              items: items,
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (context, item, size) =>
                  SizedBox(width: size, height: size),
              zoomLevel: AdwItemZoomLevel.large,
              selectedKeys: selected,
              singleClickActivate: true,
              onSelectionChanged: (keys) => setState(() => selected = keys),
              onItemActivated: (item) => activated = item,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(selected, {'Beta'});
      expect(activated, 'Beta');
    });

    testWidgets('renders emptyState when items list is empty', (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          AdwItemView<String>(
            items: const [],
            itemKey: (item) => item,
            titleBuilder: (item) => item,
            iconBuilder: (context, item, size) => const SizedBox(),
            emptyState: const Text('Nothing here'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nothing here'), findsOneWidget);
    });

    testWidgets(
        'preserves file extensions and avoids overflow across zoom levels and widths',
        (tester) async {
      final longItems = [
        'Screenshot_20261205_224044_very_long_spaceless_filename_for_testing_grid_wrapping.png',
        'libadwaitter_release_bundle_archive_linux_x86_64_v1_0_0_alpha_19_final.tar.gz',
        '.bashrc',
        'VeryLongExtensionlessFolderNameWithoutAnySpacesAtAllForTesting',
      ];

      for (final zoom in AdwItemZoomLevel.values) {
        for (final width in [360.0, 520.0, 900.0, 1200.0]) {
          await tester.pumpWidget(
            _wrapWithApp(
              AdwItemView<String>(
                items: longItems,
                itemKey: (item) => item,
                titleBuilder: (item) => item,
                iconBuilder: (context, item, size) =>
                    SizedBox(width: size, height: size),
                zoomLevel: zoom,
              ),
              size: Size(width, 700),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final texts = tester
              .widgetList<Text>(find.byType(Text))
              .map((t) => (t.data ?? '').replaceAll('\u200B', ''))
              .toList();

          expect(texts.any((t) => t.endsWith('.png')), isTrue);
          expect(texts.any((t) => t.endsWith('.tar.gz')), isTrue);
          expect(texts.contains('.bashrc'), isTrue);
        }
      }
    });

    testWidgets(
        'preserves extension in list mode and redistributes horizontally on resize without AnimatedPositioned',
        (tester) async {
      final listItems = [
        'Quarterly_Financial_Report_2026_Final_Reviewed_Edition_With_Long_Name.pdf',
        'Notes.txt',
      ];

      for (final width in [1000.0, 640.0, 360.0]) {
        await tester.pumpWidget(
          _wrapWithApp(
            AdwItemView<String>(
              items: listItems,
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (context, item, size) =>
                  SizedBox(width: size, height: size),
              mode: AdwItemViewMode.list,
              columns: [
                AdwItemViewColumn<String>(
                  label: 'Size',
                  width: 80,
                  minViewportWidth: 460,
                  cellBuilder: (context, item) => const Text('1 KB'),
                ),
              ],
            ),
            size: Size(width, 700),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AnimatedPositioned), findsNothing);

        final texts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => (t.data ?? '').replaceAll('\u200B', ''))
            .toList();
        expect(texts.any((t) => t.endsWith('.pdf')), isTrue);
      }
    });

    test('uses 96px grid icon size as native medium default', () {
      expect(AdwItemZoomLevel.medium.gridIconSize, 96.0);
    });

    testWidgets(
        'touch drag does not trigger rubber-band while mouse drag selects items',
        (tester) async {
      Set<Object> selected = {};

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            AdwItemView<String>(
              items: const ['Alpha', 'Beta'],
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (context, item, size) =>
                  SizedBox(width: size, height: size),
              selectedKeys: selected,
              onSelectionChanged: (keys) => setState(() => selected = keys),
            ),
            size: const Size(800, 600),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Touch drag across empty area must not trigger rubber-band selection.
      final touchGesture = await tester.startGesture(
        const Offset(500, 300),
        kind: PointerDeviceKind.touch,
      );
      await touchGesture.moveTo(const Offset(20, 20));
      await touchGesture.up();
      await tester.pumpAndSettle();
      expect(selected, isEmpty);

      // Mouse primary drag from empty space across Alpha must select Alpha.
      final mouseGesture = await tester.startGesture(
        const Offset(500, 300),
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await mouseGesture.moveTo(const Offset(40, 40));
      await mouseGesture.up();
      await tester.pumpAndSettle();
      expect(selected, contains('Alpha'));
    });

    testWidgets(
        'mouse rubber-band drag does not scroll while touch drag scrolls without selecting',
        (tester) async {
      final scrollController = ScrollController();
      final manyItems = List<String>.generate(40, (i) => 'Item $i');
      Set<Object> selected = {};

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            AdwItemView<String>(
              items: manyItems,
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (context, item, size) =>
                  SizedBox(width: size, height: size),
              scrollController: scrollController,
              selectedKeys: selected,
              onSelectionChanged: (keys) => setState(() => selected = keys),
            ),
            size: const Size(800, 400),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mouse drag from empty area between tiles must not scroll.
      final mouseGesture = await tester.startGesture(
        const Offset(790, 350),
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await mouseGesture.moveTo(const Offset(500, 100));
      await mouseGesture.up();
      await tester.pumpAndSettle();
      expect(scrollController.offset, 0.0);

      // Touch drag must scroll and must not select.
      selected = {};
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      expect(scrollController.offset, greaterThan(0.0));
      expect(selected, isEmpty);

      scrollController.dispose();
    });

    testWidgets(
        'mouse rubber-band near bottom edge auto-scrolls and stops on pointerUp',
        (tester) async {
      final scrollController = ScrollController();
      final manyItems = List<String>.generate(40, (i) => 'Item $i');
      Set<Object> selected = {};

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 800,
                height: 400,
                child: AdwItemView<String>(
                  items: manyItems,
                  itemKey: (item) => item,
                  titleBuilder: (item) => item,
                  iconBuilder: (context, item, size) =>
                      SizedBox(width: size, height: size),
                  scrollController: scrollController,
                  selectedKeys: selected,
                  onSelectionChanged: (keys) => setState(() => selected = keys),
                ),
              ),
            ),
            size: const Size(800, 400),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mouseGesture = await tester.startGesture(
        const Offset(790, 100),
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await mouseGesture.moveTo(const Offset(500, 390));
      await tester.pump(const Duration(milliseconds: 120));
      expect(scrollController.offset, greaterThan(0.0));

      await mouseGesture.up();
      await tester.pumpAndSettle();

      scrollController.dispose();
    });

    testWidgets(
        'renders neutral dark-mode selection highlight without overflow',
        (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(800, 600)),
          child: AdwApplication(
            title: 'Dark Test',
            themeMode: AdwThemeMode.dark,
            accentColor: AdwAccentColor.red,
            home: AdwWindow(
              child: AdwItemView<String>(
                items: const ['SelectedItem'],
                itemKey: (item) => item,
                titleBuilder: (item) => item,
                iconBuilder: (context, item, size) =>
                    SizedBox(width: size, height: size),
                selectedKeys: const {'SelectedItem'},
                onSelectionChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'grid highlight box hugs content height per item (1-line vs 3-line)',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          AdwItemView<String>(
            items: const [
              'Short',
              'Adwaitter-1.0.0-alpha-18-linux-x64.AppImage',
            ],
            itemKey: (item) => item,
            titleBuilder: (item) => item,
            iconBuilder: (context, item, size) =>
                SizedBox(width: size, height: size),
          ),
          size: const Size(800, 600),
        ),
      );
      await tester.pumpAndSettle();

      final itemContainers = find.descendant(
        of: find.byType(AdwItemView<String>),
        matching: find.byType(AnimatedContainer),
      );
      final shortBox = tester.getSize(itemContainers.at(0));
      final longBox = tester.getSize(itemContainers.at(1));
      expect(shortBox.height, lessThan(longBox.height));
    });

    testWidgets(
        'supports single Tab-stop focus, arrow-key navigation, Enter activation, and Tab exit',
        (tester) async {
      final items = ['Item0', 'Item1', 'Item2', 'Item3', 'Item4', 'Item5'];
      Set<Object> selected = {};
      String? activated;
      final beforeFocus = FocusNode();
      final afterFocus = FocusNode();

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            Column(
              children: [
                Focus(
                  focusNode: beforeFocus,
                  child: const SizedBox(width: 20, height: 20),
                ),
                Expanded(
                  child: AdwItemView<String>(
                    items: items,
                    itemKey: (item) => item,
                    titleBuilder: (item) => item,
                    iconBuilder: (context, item, size) =>
                        SizedBox(width: size, height: size),
                    selectedKeys: selected,
                    onSelectionChanged: (keys) =>
                        setState(() => selected = keys),
                    onItemActivated: (item) => activated = item,
                  ),
                ),
                Focus(
                  focusNode: afterFocus,
                  child: const SizedBox(width: 20, height: 20),
                ),
              ],
            ),
            size: const Size(520, 600),
          ),
        ),
      );
      await tester.pumpAndSettle();

      beforeFocus.requestFocus();
      await tester.pumpAndSettle();

      // Tab into AdwItemView selects the first item.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(selected, {'Item0'});

      // ArrowRight moves to Item1; Enter activates it.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(selected, {'Item1'});

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(activated, 'Item1');

      // Tab exits AdwItemView directly to afterFocus.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(afterFocus.hasFocus, isTrue);

      beforeFocus.dispose();
      afterFocus.dispose();
    });
  });

  group('AdwTabBottomBar & AdwTabView mobile navbar', () {
    testWidgets(
        'AdwTabBottomBar renders start/end actions, tab count, and callbacks',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(title: 'Home', child: const Text('Home')),
          AdwTabPage(title: 'Downloads', child: const Text('Downloads')),
        ],
      );
      bool overviewTapped = false;
      bool newTabTapped = false;

      await tester.pumpWidget(
        _wrapWithApp(
          Align(
            alignment: Alignment.bottomCenter,
            child: AdwTabBottomBar(
              controller: controller,
              onOverviewPressed: () => overviewTapped = true,
              showNewTabButton: true,
              onNewTabPressed: () => newTabTapped = true,
              startActions: const [Text('Back')],
              endActions: const [Text('View')],
            ),
          ),
          size: const Size(420, 700),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Back'), findsOneWidget);
      expect(find.text('View'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byType(AdwTabButton));
      await tester.pumpAndSettle();
      expect(overviewTapped, isTrue);

      await tester.tap(find.byType(AdwButton).at(0));
      await tester.pumpAndSettle();
      expect(newTabTapped, isTrue);

      controller.dispose();
    });

    testWidgets(
        'AdwTabView shows AdwTabBottomBar on narrow width and hides on desktop',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(400, 700);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(title: 'Tab 1', child: const Center(child: Text('Body'))),
        ],
      );

      await tester.pumpWidget(
        _wrapWithApp(
          AdwTabView(
            controller: controller,
            enableMobileBottomBar: true,
            mobileStartActions: const [Text('Prev')],
          ),
          size: const Size(400, 700),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdwTabBottomBar), findsOneWidget);
      expect(find.text('Prev'), findsOneWidget);

      await tester.pumpWidget(
        _wrapWithApp(
          AdwTabView(
            controller: controller,
            enableMobileBottomBar: true,
            showMobileTabButton: false,
            mobileStartActions: const [Text('Prev')],
          ),
          size: const Size(400, 700),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdwTabBottomBar), findsOneWidget);
      expect(find.byType(AdwTabButton), findsNothing);
      expect(find.text('Prev'), findsOneWidget);

      tester.view.physicalSize = const Size(900, 700);
      await tester.pumpWidget(
        _wrapWithApp(
          AdwTabView(
            controller: controller,
            enableMobileBottomBar: true,
            mobileStartActions: const [Text('Prev')],
          ),
          size: const Size(900, 700),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdwTabBottomBar), findsNothing);

      controller.dispose();
    });

    testWidgets(
        'AdwTabOverview keeps animating foreground opaque and hides selected thumbnail until settled',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(title: 'Home', child: const Center(child: Text('Body'))),
        ],
      );
      bool open = false;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            AdwTabOverview(
              controller: controller,
              open: open,
              onOpenChanged: (v) => setState(() => open = v),
              child: Column(
                children: [
                  AdwButton(
                    onPressed: () => setState(() => open = true),
                    child: const Text('OpenOverview'),
                  ),
                  Expanded(child: AdwTabView(controller: controller)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenOverview'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // Selected thumbnail card must still be hidden (opacity 0.0) mid-transition.
      final opacities = tester.widgetList<Opacity>(find.byType(Opacity));
      expect(opacities.any((o) => o.opacity == 0.0), isTrue);

      await tester.pumpAndSettle();
      final offstage = tester.widget<Offstage>(
        find
            .descendant(
              of: find.byType(AdwTabOverview),
              matching: find.byType(Offstage),
            )
            .first,
      );
      expect(offstage.offstage, isTrue);

      controller.dispose();
    });
  });

  group('AdwAboutDialog extensible sections & subpages', () {
    testWidgets('renders custom sections, copyOnTap, and subpages',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          Builder(
            builder: (context) => Center(
              child: AdwButton(
                onPressed: () {
                  showAdwAboutDialog(
                    context: context,
                    applicationName: 'Downloads',
                    developerName: 'Folder',
                    version: '16 items',
                    contentHeight: 520,
                    sections: const [
                      AdwAboutSection(
                        properties: [
                          AdwAboutProperty(
                            title: 'Location',
                            value: '/home/user/Downloads',
                            copyOnTap: true,
                          ),
                        ],
                      ),
                    ],
                    subpages: [
                      AdwAboutSubpage(
                        title: 'Permissions',
                        builder: (_) =>
                            const Center(child: Text('Read & Write')),
                      ),
                    ],
                  );
                },
                child: const Text('OpenProps'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenProps'));
      await tester.pumpAndSettle();

      expect(find.text('Downloads'), findsWidgets);
      expect(find.text('/home/user/Downloads'), findsOneWidget);
      expect(find.text('Permissions'), findsOneWidget);

      await tester.tap(find.text('Permissions'));
      await tester.pumpAndSettle();
      expect(find.text('Read & Write'), findsOneWidget);
    });

    testWidgets(
        'right-clicking an item opens itemContextMenuBuilder and not backgroundContextMenuBuilder',
        (tester) async {
      Set<Object> selected = {};
      final items = ['Alpha.txt', 'Beta.txt'];

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            SizedBox(
              width: 800,
              height: 600,
              child: AdwItemView<String>(
                items: items,
                itemKey: (s) => s,
                titleBuilder: (s) => s,
                iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
                selectedKeys: selected,
                onSelectionChanged: (next) => setState(() => selected = next),
                itemContextMenuBuilder: (context, item, handle) => [
                  AdwPopoverMenuItem(
                    label: 'Item Action ($item)',
                    onTap: handle.dismiss,
                  ),
                ],
                backgroundContextMenuBuilder: (context, handle) => [
                  AdwPopoverMenuItem(
                    label: 'Background Action',
                    onTap: handle.dismiss,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.down(
        tester.getCenter(find.byKey(const ValueKey<Object>('Alpha.txt'))),
      );
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(selected, {'Alpha.txt'});
      expect(find.text('Item Action (Alpha.txt)'), findsOneWidget);
      expect(find.text('Background Action'), findsNothing);
    });

    testWidgets('right-clicking empty space opens backgroundContextMenuBuilder',
        (tester) async {
      final items = ['Alpha.txt'];

      await tester.pumpWidget(
        _wrapWithApp(
          AdwItemView<String>(
            items: items,
            itemKey: (s) => s,
            titleBuilder: (s) => s,
            iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
            itemContextMenuBuilder: (context, item, handle) => [
              AdwPopoverMenuItem(
                label: 'Item Action ($item)',
                onTap: handle.dismiss,
              ),
            ],
            backgroundContextMenuBuilder: (context, handle) => [
              AdwPopoverMenuItem(
                label: 'Background Action',
                onTap: handle.dismiss,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.down(const Offset(700, 500));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('Background Action'), findsOneWidget);
      expect(find.text('Item Action (Alpha.txt)'), findsNothing);
    });

    testWidgets(
        'primary mouse drag on an item invokes onItemDragStart without activating',
        (tester) async {
      String? draggedItem;
      String? activatedItem;
      final items = ['Alpha.txt', 'Beta.txt'];

      await tester.pumpWidget(
        _wrapWithApp(
          AdwItemView<String>(
            items: items,
            itemKey: (s) => s,
            titleBuilder: (s) => s,
            iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
            singleClickActivate: true,
            onItemActivated: (item) => activatedItem = item,
            onItemDragStart: (item, _) => draggedItem = item,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final start = tester.getCenter(
        find.byKey(const ValueKey<Object>('Alpha.txt')),
      );
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await gesture.down(start);
      await tester.pump();
      await gesture.moveBy(const Offset(24, 12));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(draggedItem, 'Alpha.txt');
      expect(activatedItem, isNull);
    });

    testWidgets(
        'trackpad right-click opens item and background context menus on release',
        (tester) async {
      Set<Object> selected = {};
      final items = ['Alpha.txt', 'Beta.txt'];

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            SizedBox(
              width: 800,
              height: 600,
              child: AdwItemView<String>(
                items: items,
                itemKey: (s) => s,
                titleBuilder: (s) => s,
                iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
                selectedKeys: selected,
                onSelectionChanged: (next) => setState(() => selected = next),
                itemContextMenuBuilder: (context, item, handle) => [
                  AdwPopoverMenuItem(
                    label: 'Item Action ($item)',
                    onTap: handle.dismiss,
                  ),
                ],
                backgroundContextMenuBuilder: (context, handle) => [
                  AdwPopoverMenuItem(
                    label: 'Background Action',
                    onTap: handle.dismiss,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Secondary tap on item (down + up).
      final itemGesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await itemGesture.down(
        tester.getCenter(find.byKey(const ValueKey<Object>('Alpha.txt'))),
      );
      await tester.pump();
      await itemGesture.up();
      await tester.pumpAndSettle();

      expect(selected, {'Alpha.txt'});
      expect(find.text('Item Action (Alpha.txt)'), findsOneWidget);
      expect(find.text('Background Action'), findsNothing);

      // Dismiss popover by tapping outside.
      await tester.tapAt(const Offset(700, 500));
      await tester.pumpAndSettle();

      // Secondary tap on empty space (down + up).
      final bgGesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await bgGesture.down(const Offset(700, 500));
      await tester.pump();
      await bgGesture.up();
      await tester.pumpAndSettle();

      expect(find.text('Background Action'), findsOneWidget);
      expect(find.text('Item Action (Alpha.txt)'), findsNothing);
    });

    testWidgets(
        'trackpad primary drag from empty space selects items without scrolling',
        (tester) async {
      final scrollController = ScrollController();
      const items = ['Item 0', 'Item 1'];
      Set<Object> selected = {};

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            AdwItemView<String>(
              items: items,
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (context, item, size) =>
                  SizedBox(width: size, height: size),
              scrollController: scrollController,
              selectedKeys: selected,
              onSelectionChanged: (keys) => setState(() => selected = keys),
            ),
            size: const Size(800, 400),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final trackpadDrag = await tester.startGesture(
        const Offset(500, 300),
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await trackpadDrag.moveTo(const Offset(40, 40));
      await trackpadDrag.up();
      await tester.pumpAndSettle();

      expect(scrollController.offset, 0.0);
      expect(selected, isNotEmpty);
      scrollController.dispose();
    });

    testWidgets(
        'touch press-and-hold + drag selects items without scrolling, while immediate touch drag scrolls',
        (tester) async {
      final scrollController = ScrollController();
      final manyItems = List<String>.generate(40, (i) => 'Item $i');
      Set<Object> selected = {};

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            AdwItemView<String>(
              items: manyItems,
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (context, item, size) =>
                  SizedBox(width: size, height: size),
              scrollController: scrollController,
              selectedKeys: selected,
              onSelectionChanged: (keys) => setState(() => selected = keys),
            ),
            size: const Size(800, 400),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Press and hold directly on an item for 360ms, then drag: selects
      // that item without scrolling or triggering rubber-band marquee.
      final holdGesture = await tester.startGesture(
        const Offset(500, 300),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 360));
      await holdGesture.moveTo(const Offset(40, 40));
      await tester.pump();
      await holdGesture.up();
      await tester.pumpAndSettle();

      expect(scrollController.offset, 0.0);
      expect(selected, contains('Item 8'));

      // Subsequent immediate touch drag still scrolls normally.
      selected = {};
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      expect(scrollController.offset, greaterThan(0.0));
      expect(selected, isEmpty);

      scrollController.dispose();
    });

    testWidgets(
        'touch stationary press-and-hold opens item and background context menus',
        (tester) async {
      Set<Object> selected = {};
      final items = ['Alpha.txt', 'Beta.txt'];

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            SizedBox(
              width: 800,
              height: 600,
              child: AdwItemView<String>(
                items: items,
                itemKey: (s) => s,
                titleBuilder: (s) => s,
                iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
                selectedKeys: selected,
                onSelectionChanged: (next) => setState(() => selected = next),
                itemContextMenuBuilder: (context, item, handle) => [
                  AdwPopoverMenuItem(
                    label: 'Item Action ($item)',
                    onTap: handle.dismiss,
                  ),
                ],
                backgroundContextMenuBuilder: (context, handle) => [
                  AdwPopoverMenuItem(
                    label: 'Background Action',
                    onTap: handle.dismiss,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Stationary touch hold on item.
      final itemHold = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey<Object>('Alpha.txt'))),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 360));
      await itemHold.up();
      await tester.pumpAndSettle();

      expect(selected, {'Alpha.txt'});
      expect(find.text('Item Action (Alpha.txt)'), findsOneWidget);

      // Dismiss popover.
      await tester.tapAt(const Offset(700, 500));
      await tester.pumpAndSettle();

      // Stationary touch hold on empty space.
      final bgHold = await tester.startGesture(
        const Offset(700, 500),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 360));
      await bgHold.up();
      await tester.pumpAndSettle();

      expect(find.text('Background Action'), findsOneWidget);
    });

    testWidgets('AdwItemViewController returns global rect for rendered item',
        (tester) async {
      final controller = AdwItemViewController();
      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 800,
            height: 600,
            child: AdwItemView<String>(
              controller: controller,
              items: const ['Alpha.txt', 'Beta.txt'],
              itemKey: (s) => s,
              titleBuilder: (s) => s,
              iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rect = controller.itemGlobalRect('Alpha.txt');
      expect(rect, isNotNull);
      expect(rect!.width, greaterThan(0));
      expect(rect.height, greaterThan(0));
      expect(controller.itemGlobalRect('Missing.txt'), isNull);
    });

    testWidgets(
        'AdwDialog shrink-wraps compact content when contentHeight is null',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          Builder(
            builder: (context) => Center(
              child: AdwButton(
                onPressed: () => showAdwDialog<void>(
                  context: context,
                  builder: (_) => const AdwDialog(
                    contentWidth: 420.0,
                    title: 'New Folder',
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                            height: 120, child: Center(child: Text('Body'))),
                      ],
                    ),
                  ),
                ),
                child: const Text('OpenCompact'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenCompact'));
      await tester.pumpAndSettle();

      final sheetSize = tester.getSize(
        find.descendant(
          of: find.byType(AdwDialog),
          matching: find.byType(ClipRRect),
        ),
      );
      expect(sheetSize.width, 420.0);
      expect(sheetSize.height, lessThan(300.0));
    });

    testWidgets(
        'AdwTabOverview respects showThumbnailIcons: false while keeping title',
        (tester) async {
      final controller = AdwTabViewController();
      controller.addPage(
        AdwTabPage(
          title: 'Home',
          icon:
              const SizedBox(key: ValueKey('tab-icon'), width: 14, height: 14),
          child: const Center(child: Text('Body')),
        ),
      );

      await tester.pumpWidget(
        _wrapWithApp(
          AdwTabOverview(
            controller: controller,
            open: true,
            onOpenChanged: (_) {},
            showThumbnailIcons: false,
            child: AdwTabView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-icon')), findsNothing);

      controller.dispose();
    });

    testWidgets(
        'AdwTabOverview preserves child state without recreating subtree across open and close',
        (tester) async {
      final controller = AdwTabViewController();
      int initCount = 0;
      int disposeCount = 0;
      controller.addPage(
        AdwTabPage(
          title: 'Home',
          child: const Center(child: Text('Tab Body')),
        ),
      );

      bool open = false;
      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => AdwTabOverview(
              controller: controller,
              open: open,
              onOpenChanged: (next) => setState(() => open = next),
              child: _LifecycleProbe(
                onInit: () => initCount++,
                onDispose: () => disposeCount++,
                child: Column(
                  children: [
                    AdwButton(
                      onPressed: () => setState(() => open = !open),
                      child: const Text('ToggleOverview'),
                    ),
                    Expanded(child: AdwTabView(controller: controller)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initialInitCount = initCount;
      expect(disposeCount, 0);

      await tester.tap(find.text('ToggleOverview'));
      await tester.pumpAndSettle();
      expect(open, isTrue);
      expect(initCount, initialInitCount);
      expect(disposeCount, 0);

      await tester.tap(find.text('Home').first);
      await tester.pumpAndSettle();
      expect(open, isFalse);
      expect(initCount, initialInitCount);
      expect(disposeCount, 0);

      controller.dispose();
    });

    testWidgets(
        'AdwTabOverview centers 1-tab and 3-column grids and left-aligns partial lower rows',
        (tester) async {
      final controller = AdwTabViewController();
      controller.addPage(
        AdwTabPage(
          title: 'OnlyTab',
          child: const SizedBox.shrink(),
        ),
      );

      await tester.pumpWidget(
        _wrapWithApp(
          size: const Size(1000, 700),
          AdwTabOverview(
            controller: controller,
            open: true,
            onOpenChanged: (_) {},
            child: AdwTabView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final onlyRect = tester.getRect(find.text('OnlyTab'));
      final viewportCenterX =
          tester.getSize(find.byType(AdwTabOverview)).width / 2;
      expect((onlyRect.center.dx - viewportCenterX).abs(), lessThan(4.0));

      controller
          .addPage(AdwTabPage(title: 'Tab 2', child: const SizedBox.shrink()));
      controller
          .addPage(AdwTabPage(title: 'Tab 3', child: const SizedBox.shrink()));
      await tester.pumpAndSettle();

      final r1 = tester.getRect(find.text('OnlyTab'));
      final r2 = tester.getRect(find.text('Tab 2'));
      final r3 = tester.getRect(find.text('Tab 3'));

      expect((r1.top - r2.top).abs(), lessThan(2.0));
      expect(r3.top, greaterThan(r1.bottom));
      expect((r3.center.dx - r1.center.dx).abs(), lessThan(4.0));

      controller.dispose();
    });

    testWidgets(
        'AdwNavigationSplitView preserves content state across desktop and mobile transitions',
        (tester) async {
      int initCount = 0;
      int disposeCount = 0;
      double width = 800.0;

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                AdwButton(
                  onPressed: () =>
                      setState(() => width = width > 600 ? 420.0 : 800.0),
                  child: const Text('ResizeSplit'),
                ),
                Expanded(
                  child: Center(
                    child: SizedBox(
                      width: width,
                      child: AdwNavigationSplitView(
                        breakpoint: 600.0,
                        showContent: true,
                        sidebar: const SizedBox.shrink(),
                        content: _LifecycleProbe(
                          onInit: () => initCount++,
                          onDispose: () => disposeCount++,
                          child: const Center(child: Text('PersistentContent')),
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
      await tester.pumpAndSettle();
      expect(initCount, 1);
      expect(disposeCount, 0);

      // Collapse to mobile (< 600).
      await tester.tap(find.text('ResizeSplit'));
      await tester.pumpAndSettle();
      expect(initCount, 1);
      expect(disposeCount, 0);

      // Expand back to desktop (> 600).
      await tester.tap(find.text('ResizeSplit'));
      await tester.pumpAndSettle();
      expect(initCount, 1);
      expect(disposeCount, 0);
    });

    testWidgets(
        'AdwItemViewController.itemKeyAtGlobalPosition and dropTargetKey work',
        (tester) async {
      final controller = AdwItemViewController();
      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 800,
            height: 600,
            child: AdwItemView<String>(
              controller: controller,
              dropTargetKey: 'Beta.txt',
              items: const ['Alpha.txt', 'Beta.txt'],
              itemKey: (s) => s,
              titleBuilder: (s) => s,
              iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final betaRect = controller.itemGlobalRect('Beta.txt');
      expect(betaRect, isNotNull);
      expect(
        controller.itemKeyAtGlobalPosition(betaRect!.center),
        'Beta.txt',
      );
      expect(
        controller.itemKeyAtGlobalPosition(const Offset(750, 550)),
        isNull,
      );
    });

    testWidgets(
        'AdwTabOverview thumbnail close button renders visible 28x28 circular backdrop',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'Home',
            child: const Center(child: Text('Body')),
          ),
        ],
      );
      final darkTheme = AdwThemeData.dark();

      await tester.pumpWidget(
        _wrapWithApp(
          AdwTheme(
            data: darkTheme,
            child: SizedBox(
              width: 800,
              height: 600,
              child: AdwTabOverview(
                controller: controller,
                open: true,
                onOpenChanged: (_) {},
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final circleContainers = tester.widgetList<Container>(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
              (w.decoration! as BoxDecoration).color ==
                  darkTheme.colors.tabOverviewCloseBackground,
        ),
      );
      expect(circleContainers, isNotEmpty);
      expect(darkTheme.colors.tabOverviewCloseBackground.a, greaterThan(0.7));
      expect(
        darkTheme.colors.tabOverviewCloseBackground,
        isNot(darkTheme.colors.viewBackground),
      );

      final closeButtonSize = tester.getSize(
        find
            .byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
                  (w.decoration! as BoxDecoration).color ==
                      darkTheme.colors.tabOverviewCloseBackground,
            )
            .first,
      );
      expect(closeButtonSize, const Size(28, 28));

      controller.dispose();
    });

    testWidgets(
        'AdwTabOverview animates remaining thumbnails smoothly when closing the last tab',
        (tester) async {
      final pages = [
        AdwTabPage(title: 'Tab 1', child: const SizedBox.shrink()),
        AdwTabPage(title: 'Tab 2', child: const SizedBox.shrink()),
      ];
      final controller = AdwTabViewController(initialPages: pages);

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 800,
            height: 600,
            child: AdwTabOverview(
              controller: controller,
              open: true,
              onOpenChanged: (_) {},
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialTab1 = tester.getRect(find.text('Tab 1'));
      final initialTab2 = tester.getRect(find.text('Tab 2'));
      expect(initialTab1.left, lessThan(initialTab2.left));

      controller.closePage(pages[1]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      final midTab1 = tester.getRect(find.text('Tab 1'));
      await tester.pumpAndSettle();
      final finalTab1 = tester.getRect(find.text('Tab 1'));

      expect(midTab1.center.dx, greaterThan(initialTab1.center.dx));
      expect(midTab1.center.dx, lessThan(finalTab1.center.dx));

      final viewportCenterX =
          tester.getSize(find.byType(AdwTabOverview)).width / 2;
      expect((finalTab1.center.dx - viewportCenterX).abs(), lessThan(4.0));

      controller.dispose();
    });

    testWidgets(
        'AdwTabOverview New Tab morph originates from the new tab grid slot, not fallback center',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(title: 'Tab 1', child: const SizedBox.shrink()),
        ],
      );
      bool open = true;

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 800,
              height: 600,
              child: AdwTabOverview(
                controller: controller,
                open: open,
                enableNewTab: true,
                onCreateTab: () {
                  controller.addPage(
                    AdwTabPage(title: 'Tab 2', child: const SizedBox.shrink()),
                  );
                },
                onOpenChanged: (next) => setState(() => open = next),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('New Tab'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      final viewportCenterX =
          tester.getSize(find.byType(AdwTabOverview)).width / 2;
      final animatingChildRect = tester.getRect(
        find.byKey(const ValueKey<String>('adw_tab_overview_child')),
      );
      expect(animatingChildRect.center.dx, greaterThan(viewportCenterX + 40));

      await tester.pumpAndSettle();
      expect(open, isFalse);

      controller.dispose();
    });

    testWidgets(
        'AdwPathBar expands to available width by default and respects custom maxWidth',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          const Center(
            child: SizedBox(
              width: 760,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AdwPathBar(
                    segments: [
                      AdwPathSegment(
                          label: 'Home', value: '/home', isRoot: true),
                    ],
                  ),
                  SizedBox(height: 8),
                  AdwPathBar(
                    maxWidth: 420.0,
                    segments: [
                      AdwPathSegment(
                          label: 'Home', value: '/home', isRoot: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bars = find.byType(AdwPathBar);
      expect(tester.getSize(bars.at(0)).width, 760.0);
      expect(tester.getSize(bars.at(1)).width, 420.0);

      final dark = AdwThemeData.dark().colors;
      final composited = Color.alphaBlend(
        dark.subtleIconForeground,
        dark.viewBackground,
      );
      expect((composited.r * 255).round(), closeTo(0x48, 1));
      expect((composited.g * 255).round(), closeTo(0x48, 1));
      expect((composited.b * 255).round(), closeTo(0x4B, 1));
    });

    testWidgets(
        'AdwItemView switching grid to list resets scroll and avoids blank top margin',
        (tester) async {
      final items = List.generate(40, (i) => 'Item $i');
      final controller = AdwItemViewController();
      AdwItemViewMode mode = AdwItemViewMode.grid;

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                AdwButton(
                  onPressed: () => setState(() => mode = AdwItemViewMode.list),
                  child: const Text('SwitchToList'),
                ),
                Expanded(
                  child: AdwItemView<String>(
                    controller: controller,
                    items: items,
                    mode: mode,
                    itemKey: (s) => s,
                    titleBuilder: (s) => s,
                    iconBuilder: (_, __, size) =>
                        SizedBox.square(dimension: size),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(controller.scrollOffset, greaterThan(0.0));

      await tester.tap(find.text('SwitchToList'));
      await tester.pumpAndSettle();

      expect(controller.scrollOffset, 0.0);
      expect(find.text('Item 0'), findsOneWidget);
      final itemViewTop =
          tester.getTopLeft(find.byType(AdwItemView<String>)).dy;
      final item0Top = tester.getTopLeft(find.text('Item 0')).dy;
      expect(item0Top - itemViewTop, lessThan(40.0));
    });

    testWidgets(
        'AdwItemViewController.scrollOffset preserves scroll for freshly mounted AdwItemView',
        (tester) async {
      final items = List.generate(40, (i) => 'Item $i');
      final controller = AdwItemViewController();
      bool showClone = false;

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                AdwButton(
                  onPressed: () => setState(() => showClone = true),
                  child: const Text('MountClone'),
                ),
                Expanded(
                  child: AdwItemView<String>(
                    key: ValueKey(showClone ? 'clone' : 'main'),
                    controller: controller,
                    items: items,
                    itemKey: (s) => s,
                    titleBuilder: (s) => s,
                    iconBuilder: (_, __, size) =>
                        SizedBox.square(dimension: size),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -250));
      await tester.pumpAndSettle();
      final savedOffset = controller.scrollOffset;
      expect(savedOffset, greaterThan(100.0));

      await tester.tap(find.text('MountClone'));
      await tester.pumpAndSettle();

      final scrollView = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      expect(scrollView.controller!.offset, closeTo(savedOffset, 1.0));
    });

    testWidgets(
        'AdwTabOverview offsets top header bar by MediaQuery top padding',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(title: 'Home', child: const SizedBox.shrink()),
        ],
      );

      await tester.pumpWidget(
        _wrapWithApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 700),
              padding: EdgeInsets.only(top: 40),
            ),
            child: AdwTabOverview(
              controller: controller,
              open: true,
              onOpenChanged: (_) {},
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final headerTop = tester.getTopLeft(find.text('1 tab')).dy;
      expect(headerTop, greaterThanOrEqualTo(40.0));

      controller.dispose();
    });

    testWidgets(
        'AdwToastOverlay unmounts dismissed toast and does not block bottom taps',
        (tester) async {
      int tapped = 0;

      await tester.pumpWidget(
        _wrapWithApp(
          AdwToastOverlay(
            child: Builder(
              builder: (context) => Stack(
                children: [
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: 24,
                    child: AdwButton(
                      onPressed: () {
                        tapped++;
                        if (tapped == 1) {
                          AdwToastOverlay.maybeOf(context)?.addToast(
                            const AdwToast(
                              title: Text('Saved'),
                              timeout: Duration(milliseconds: 200),
                            ),
                          );
                        }
                      },
                      child: const Text('BottomAction'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('BottomAction'));
      await tester.pump();
      expect(tapped, 1);
      expect(find.text('Saved'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsNothing);

      await tester.tap(find.text('BottomAction'));
      await tester.pump();
      expect(tapped, 2);
    });

    testWidgets(
        'touch press-and-hold on item with singleClickActivate opens context menu without activating item',
        (tester) async {
      final activatedItems = <String>[];

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 500,
            child: AdwItemView<String>(
              items: const ['Alpha', 'Beta'],
              itemKey: (s) => s,
              titleBuilder: (s) => s,
              iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
              singleClickActivate: true,
              onItemActivated: activatedItems.add,
              itemContextMenuBuilder: (context, item, handle) => [
                AdwPopoverMenuItem(
                  label: 'ItemMenu:$item',
                  onTap: handle.dismiss,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final alphaPos = tester.getCenter(find.text('Alpha'));
      final holdGesture = await tester.startGesture(
        alphaPos,
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await holdGesture.up();
      await tester.pumpAndSettle();

      expect(find.text('ItemMenu:Alpha'), findsOneWidget);
      expect(activatedItems, isEmpty);

      await tester.tap(find.text('ItemMenu:Alpha'));
      await tester.pumpAndSettle();
      expect(find.text('ItemMenu:Alpha'), findsNothing);

      final tapGesture = await tester.startGesture(
        alphaPos,
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tapGesture.up();
      await tester.pumpAndSettle();

      expect(activatedItems, ['Alpha']);
    });

    testWidgets(
        'touch press-and-hold + drag on already-selected item invokes onItemDragStart in grid and list modes without clearing selection',
        (tester) async {
      for (final mode in [AdwItemViewMode.grid, AdwItemViewMode.list]) {
        Set<Object> selected = {'Alpha', 'Beta'};
        final draggedItems = <String>[];

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => _wrapWithApp(
              SizedBox(
                width: 600,
                height: 500,
                child: AdwItemView<String>(
                  items: const ['Alpha', 'Beta', 'Gamma'],
                  itemKey: (s) => s,
                  titleBuilder: (s) => s,
                  iconBuilder: (_, __, size) =>
                      SizedBox.square(dimension: size),
                  mode: mode,
                  selectedKeys: selected,
                  onSelectionChanged: (next) => setState(() => selected = next),
                  onItemDragStart: (item, _) => draggedItems.add(item),
                  itemContextMenuBuilder: (context, item, handle) => [
                    AdwPopoverMenuItem(
                      label: 'ItemMenu:$item',
                      onTap: handle.dismiss,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final alphaPos = tester.getCenter(find.text('Alpha'));
        final holdDrag = await tester.startGesture(
          alphaPos,
          kind: PointerDeviceKind.touch,
        );
        await tester.pump(const Duration(milliseconds: 360));
        await holdDrag.moveBy(const Offset(60, 0));
        await tester.pump();
        await holdDrag.up();
        await tester.pumpAndSettle();

        expect(draggedItems, ['Alpha']);
        expect(selected, {'Alpha', 'Beta'});
        expect(find.text('ItemMenu:Alpha'), findsNothing);
      }
    });

    testWidgets(
        'stationary touch press-and-hold on already-selected item opens context menu without starting drag',
        (tester) async {
      Set<Object> selected = {'Alpha'};
      final draggedItems = <String>[];

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _wrapWithApp(
            SizedBox(
              width: 600,
              height: 500,
              child: AdwItemView<String>(
                items: const ['Alpha', 'Beta'],
                itemKey: (s) => s,
                titleBuilder: (s) => s,
                iconBuilder: (_, __, size) => SizedBox.square(dimension: size),
                selectedKeys: selected,
                onSelectionChanged: (next) => setState(() => selected = next),
                onItemDragStart: (item, _) => draggedItems.add(item),
                itemContextMenuBuilder: (context, item, handle) => [
                  AdwPopoverMenuItem(
                    label: 'ItemMenu:$item',
                    onTap: handle.dismiss,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final alphaPos = tester.getCenter(find.text('Alpha'));
      final hold = await tester.startGesture(
        alphaPos,
        kind: PointerDeviceKind.touch,
      );
      await tester.pump(const Duration(milliseconds: 360));
      await hold.up();
      await tester.pumpAndSettle();

      expect(draggedItems, isEmpty);
      expect(find.text('ItemMenu:Alpha'), findsOneWidget);
    });

    testWidgets(
        'AdwTabOverview thumbnail uses exact live body dimensions on portrait mobile without double-mounting child',
        (tester) async {
      Size? liveBodySize;
      int childBuildCount = 0;
      final previewSizes = <Size>[];
      final uniqueKey = GlobalKey();
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'Home',
            thumbnailBuilder: (context) => LayoutBuilder(
              builder: (context, constraints) {
                previewSizes.add(
                  Size(constraints.maxWidth, constraints.maxHeight),
                );
                return const SizedBox.expand();
              },
            ),
            child: LayoutBuilder(
              key: uniqueKey,
              builder: (context, constraints) {
                childBuildCount++;
                liveBodySize =
                    Size(constraints.maxWidth, constraints.maxHeight);
                return const SizedBox.expand();
              },
            ),
          ),
        ],
      );
      bool open = false;

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 400,
              height: 760,
              child: AdwTabOverview(
                controller: controller,
                open: open,
                onOpenChanged: (next) => setState(() => open = next),
                child: Column(
                  children: [
                    AdwButton(
                      onPressed: () => setState(() => open = true),
                      child: const Text('OpenOverview'),
                    ),
                    Expanded(child: AdwTabView(controller: controller)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(liveBodySize, isNotNull);
      final buildsBeforeOpen = childBuildCount;

      await tester.tap(find.text('OpenOverview'));
      await tester.pumpAndSettle();

      expect(childBuildCount, buildsBeforeOpen);
      expect(previewSizes, isNotEmpty);
      expect(previewSizes.last.width, closeTo(liveBodySize!.width, 0.5));
      expect(previewSizes.last.height, closeTo(liveBodySize!.height, 0.5));

      controller.dispose();
    });

    testWidgets(
        'AdwTabOverview supports Android predictive back gesture (progress, cancel, and commit)',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(title: 'Home', child: const SizedBox.shrink()),
        ],
      );
      bool open = true;

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 400,
              height: 700,
              child: AdwTabOverview(
                controller: controller,
                open: open,
                onOpenChanged: (next) => setState(() => open = next),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final binding = TestWidgetsFlutterBinding.instance;
      const StandardMethodCodec codec = StandardMethodCodec();
      Future<void> sendBackGesture(String method,
          [Map<String, dynamic>? args]) {
        return binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
      }

      await sendBackGesture('startBackGesture', <String, dynamic>{
        'touchOffset': <double>[10.0, 200.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      await sendBackGesture('updateBackGestureProgress', <String, dynamic>{
        'touchOffset': <double>[100.0, 200.0],
        'progress': 0.5,
        'swipeEdge': 0,
      });
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('adw_tab_overview_child')),
        findsOneWidget,
      );

      await sendBackGesture('cancelBackGesture');
      await tester.pumpAndSettle();
      expect(open, isTrue);

      await sendBackGesture('startBackGesture', <String, dynamic>{
        'touchOffset': <double>[10.0, 200.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      await sendBackGesture('updateBackGestureProgress', <String, dynamic>{
        'touchOffset': <double>[100.0, 200.0],
        'progress': 0.6,
        'swipeEdge': 0,
      });
      await tester.pump();
      await sendBackGesture('commitBackGesture');
      await tester.pumpAndSettle();
      expect(open, isFalse);

      controller.dispose();
    });
  });
  group('Drag & Drop target highlights', () {
    testWidgets(
        'AdwPathBarController.segmentAtGlobalPosition hits segments and highlights dropTargetSegmentValue with accent color',
        (tester) async {
      final controller = AdwPathBarController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          AdwPathBar(
            controller: controller,
            dropTargetSegmentValue: '/home/user',
            segments: const [
              AdwPathSegment(
                label: 'Home',
                value: '/home/user',
                isRoot: true,
              ),
              AdwPathSegment(
                label: 'Documents',
                value: '/home/user/Documents',
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final homeCenter = tester.getCenter(find.text('Home'));
      final hit = controller.segmentAtGlobalPosition(homeCenter);
      expect(hit?.value, '/home/user');

      final decorated = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .where((c) => c.decoration is BoxDecoration)
          .map((c) => c.decoration! as BoxDecoration)
          .toList();
      expect(
        decorated.any(
          (d) =>
              d.border is Border &&
              (d.border! as Border).top.color == AdwColors.accentBlue,
        ),
        isTrue,
      );
    });

    testWidgets(
        'AdwItemView.dropTargetKey renders neutral/white border without accent tint',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          AdwItemView<String>(
            items: const ['FolderA'],
            itemKey: (item) => item,
            titleBuilder: (item) => item,
            iconBuilder: (_, __, size) => SizedBox(width: size, height: size),
            dropTargetKey: 'FolderA',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final containers =
          tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer));

      expect(
        containers.any(
          (c) =>
              c.decoration is BoxDecoration &&
              (c.decoration! as BoxDecoration).color ==
                  const Color(0x00000000) &&
              c.foregroundDecoration is BoxDecoration &&
              (c.foregroundDecoration! as BoxDecoration).border is Border &&
              ((c.foregroundDecoration! as BoxDecoration).border! as Border)
                      .top
                      .color !=
                  AdwColors.accentBlue &&
              ((c.foregroundDecoration! as BoxDecoration).border! as Border)
                      .top
                      .width ==
                  2.0,
        ),
        isTrue,
      );
    });

    testWidgets(
        'AdwItemViewController.dropTargetKey updates highlight reactively across folders',
        (tester) async {
      final controller = AdwItemViewController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          AdwItemView<String>(
            controller: controller,
            items: const ['FolderA', 'FolderB'],
            itemKey: (item) => item,
            titleBuilder: (item) => item,
            iconBuilder: (_, __, size) => SizedBox(width: size, height: size),
          ),
        ),
      );
      await tester.pumpAndSettle();

      int highlightedCount() => tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .where((c) => c.foregroundDecoration is BoxDecoration)
          .map((c) => c.foregroundDecoration! as BoxDecoration)
          .where((d) =>
              d.border is Border && (d.border! as Border).top.width == 2.0)
          .length;

      expect(highlightedCount(), 0);

      controller.dropTargetKey = 'FolderA';
      await tester.pump();
      expect(highlightedCount(), 1);

      controller.dropTargetKey = 'FolderB';
      await tester.pump();
      expect(highlightedCount(), 1);

      controller.dropTargetKey = null;
      await tester.pump();
      expect(highlightedCount(), 0);
    });

    testWidgets('Marquee selection ignores empty vertical gap below grid card',
        (tester) async {
      Set<Object> selected = const {};
      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => AdwItemView<String>(
              items: const ['FolderA'],
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (_, __, size) => SizedBox(width: size, height: size),
              selectedKeys: selected,
              onSelectionChanged: (keys) => setState(() => selected = keys),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cardBox = tester.getRect(find.text('FolderA'));
      final gapStart = Offset(cardBox.center.dx, cardBox.bottom + 24);
      final gapEnd = Offset(cardBox.center.dx + 40, cardBox.bottom + 36);

      final gesture = await tester.startGesture(
        gapStart,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await gesture.moveTo(gapEnd);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(selected, isEmpty);
    });

    testWidgets(
        'Shift + Arrow extends and shrinks range selection in AdwItemView',
        (tester) async {
      final controller = AdwItemViewController();
      addTearDown(controller.dispose);
      Set<Object> selected = {'A'};

      await tester.pumpWidget(
        _wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) => AdwItemView<String>(
              controller: controller,
              items: const ['A', 'B', 'C', 'D'],
              itemKey: (item) => item,
              titleBuilder: (item) => item,
              iconBuilder: (_, __, size) => SizedBox(width: size, height: size),
              selectedKeys: selected,
              onSelectionChanged: (keys) => setState(() => selected = keys),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.requestFocus();
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(selected, {'A', 'B'});

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(selected, {'A', 'B', 'C'});

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(selected, {'A', 'B'});

      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
    });

    testWidgets(
        'Shift + Arrow in focused AdwPathBar selects text without changing AdwItemView selection',
        (tester) async {
      final pathController = AdwPathBarController();
      addTearDown(pathController.dispose);
      Set<Object> selected = {'A'};

      await tester.pumpWidget(
        _wrapWithApp(
          Column(
            children: [
              AdwPathBar(
                controller: pathController,
                location: '/home/user',
                segments: const [
                  AdwPathSegment(
                      label: 'Home', value: '/home/user', isRoot: true),
                ],
              ),
              Expanded(
                child: StatefulBuilder(
                  builder: (context, setState) => AdwItemView<String>(
                    items: const ['A', 'B', 'C'],
                    itemKey: (item) => item,
                    titleBuilder: (item) => item,
                    iconBuilder: (_, __, size) =>
                        SizedBox(width: size, height: size),
                    selectedKeys: selected,
                    onSelectionChanged: (keys) =>
                        setState(() => selected = keys),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      pathController.beginEditing('/home/user');
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();

      expect(selected, {'A'});
    });

    testWidgets(
        'AdwTabOverview updates card aspect ratio and respects horizontal SafeArea on rotation',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
              title: 'Tab A', child: const ColoredBox(color: AdwColors.blue3)),
          AdwTabPage(
              title: 'Tab B', child: const ColoredBox(color: AdwColors.green3)),
          AdwTabPage(
              title: 'Tab C',
              child: const ColoredBox(color: AdwColors.orange3)),
          AdwTabPage(
              title: 'Tab D',
              child: const ColoredBox(color: AdwColors.purple3)),
        ],
      );
      addTearDown(controller.dispose);

      Widget buildFor(Size size, EdgeInsets padding) => MediaQuery(
            data: MediaQueryData(size: size, padding: padding),
            child: AdwApplication(
              title: 'Test',
              home: AdwWindow(
                child: AdwTabOverview(
                  controller: controller,
                  open: true,
                  onOpenChanged: (_) {},
                  child: Column(
                    children: [
                      const SizedBox(height: 48),
                      Expanded(child: AdwTabView(controller: controller)),
                    ],
                  ),
                ),
              ),
            ),
          );

      // Start in portrait.
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(buildFor(const Size(400, 800), EdgeInsets.zero));
      await tester.pumpAndSettle();

      final portraitRawCard = tester.getSize(
        find.byWidgetPredicate(
          (w) =>
              w is AnimatedPositioned &&
              w.key == ObjectKey(controller.pages[1]),
        ),
      );
      expect(portraitRawCard.height, greaterThan(portraitRawCard.width));

      // Rotate to landscape with horizontal safe-area insets while overview stays open.
      tester.view.physicalSize = const Size(860, 400);
      await tester.pumpWidget(
        buildFor(
          const Size(860, 400),
          const EdgeInsets.symmetric(horizontal: 48),
        ),
      );
      await tester.pumpAndSettle();

      final landscapeCardRect = tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is AnimatedPositioned &&
              w.key == ObjectKey(controller.pages[1]),
        ),
      );
      expect(landscapeCardRect.width, greaterThan(landscapeCardRect.height));
      expect(
        tester
            .getRect(
              find.byWidgetPredicate(
                (w) =>
                    w is AnimatedPositioned &&
                    w.key == ObjectKey(controller.pages[0]),
              ),
            )
            .left,
        greaterThanOrEqualTo(48.0),
      );
      expect(find.text('Tab B'), findsOneWidget);
      final titleRect = tester.getRect(find.text('Tab B'));
      expect(titleRect.bottom, lessThan(400.0));
    });

    testWidgets(
        'AdwTabOverview re-renders inactive tabs live across orientation changes without stale snapshots',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'Active',
            child: const SizedBox.expand(
              child: ColoredBox(color: AdwColors.green3),
            ),
          ),
          AdwTabPage(
            title: 'LandscapeTab',
            child: const SizedBox.expand(
              child: ColoredBox(color: AdwColors.blue3),
            ),
          ),
        ],
      );
      addTearDown(controller.dispose);

      // Capture live tab in landscape, then open overview in portrait.
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      bool open = false;
      await tester.pumpWidget(
        _wrapWithApp(
          size: const Size(800, 360),
          StatefulBuilder(
            builder: (context, setState) => AdwTabOverview(
              controller: controller,
              open: open,
              onOpenChanged: (v) => setState(() => open = v),
              child: Column(
                children: [
                  Expanded(child: AdwTabView(controller: controller)),
                  AdwButton(
                    onPressed: () => setState(() => open = true),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Capture tab 0 in landscape, switch to tab 1, then rotate to portrait and open.
      final captured = controller.capturePageThumbnail(
        controller.pages[0],
        notify: false,
      );
      expect(captured, isTrue);
      expect(
        controller.pages[0].thumbnailSnapshot!.width,
        greaterThan(controller.pages[0].thumbnailSnapshot!.height),
      );
      controller.selectIndex(1);
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpWidget(
        _wrapWithApp(
          size: const Size(400, 800),
          StatefulBuilder(
            builder: (context, setState) => AdwTabOverview(
              controller: controller,
              open: open,
              onOpenChanged: (v) => setState(() => open = v),
              child: Column(
                children: [
                  Expanded(child: AdwTabView(controller: controller)),
                  AdwButton(
                    onPressed: () => setState(() => open = true),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Both tabs must now have fresh portrait snapshots (height > width)
      // rendered cleanly with BoxFit.cover — zero frozen landscape images.
      for (final page in controller.pages) {
        expect(page.thumbnailSnapshot, isNotNull);
        expect(
          page.thumbnailSnapshot!.height,
          greaterThan(page.thumbnailSnapshot!.width),
        );
      }
      final rawImages =
          tester.widgetList<RawImage>(find.byType(RawImage)).toList();
      expect(rawImages, isNotEmpty);
      for (final raw in rawImages) {
        expect(raw.fit, equals(BoxFit.cover));
      }

      // Now rotate BACK to landscape while the overview stays open.
      tester.view.physicalSize = const Size(860, 400);
      await tester.pumpWidget(
        _wrapWithApp(
          size: const Size(860, 400),
          StatefulBuilder(
            builder: (context, setState) => AdwTabOverview(
              controller: controller,
              open: open,
              onOpenChanged: (v) => setState(() => open = v),
              child: Column(
                children: [
                  Expanded(child: AdwTabView(controller: controller)),
                  AdwButton(
                    onPressed: () => setState(() => open = true),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Every tab re-rendered live in landscape (width > height) behind the
      // opaque overview without closing it.
      for (final page in controller.pages) {
        expect(page.thumbnailSnapshot, isNotNull);
        expect(
          page.thumbnailSnapshot!.width,
          greaterThan(page.thumbnailSnapshot!.height),
        );
      }
      final landscapeImages =
          tester.widgetList<RawImage>(find.byType(RawImage)).toList();
      expect(landscapeImages, isNotEmpty);
      for (final raw in landscapeImages) {
        expect(raw.fit, equals(BoxFit.cover));
      }
    });

    testWidgets(
        'AdwTabViewController.capturePageThumbnail skips inactive resized tab without repaint',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'Tab 1',
            child: const SizedBox.expand(
              child: ColoredBox(color: AdwColors.blue3),
            ),
          ),
          AdwTabPage(
            title: 'Tab 2',
            child: const SizedBox.expand(
              child: ColoredBox(color: AdwColors.red3),
            ),
          ),
        ],
      );
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        _wrapWithApp(
          size: const Size(400, 700),
          AdwTabView(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tab 2 (captures Tab 1 at 400x700), then resize to landscape.
      controller.selectIndex(1);
      await tester.pumpAndSettle();
      expect(controller.pages[0].thumbnailSnapshot, isNotNull);

      tester.view.physicalSize = const Size(800, 360);
      await tester.pumpWidget(
        _wrapWithApp(
          size: const Size(800, 360),
          AdwTabView(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Tab 1 was resized inside IndexedStack without being repainted.
      expect(controller.capturePageThumbnail(controller.pages[0]), isFalse);
      // Active Tab 2 was repainted at 800x360 and captures cleanly.
      expect(controller.capturePageThumbnail(controller.pages[1]), isTrue);
    });

    testWidgets(
        'AdwTabOverview measures untransformed body rect accurately after rotating while open',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'Tab 1',
            child: const SizedBox.expand(
              child: ColoredBox(color: AdwColors.blue3),
            ),
          ),
          AdwTabPage(
            title: 'Tab 2',
            child: const SizedBox.expand(
              child: ColoredBox(color: AdwColors.green3),
            ),
          ),
        ],
      );
      addTearDown(controller.dispose);

      Widget buildApp(Size size, bool open, ValueChanged<bool> onChanged) =>
          MediaQuery(
            data: MediaQueryData(size: size),
            child: AdwApplication(
              title: 'Test',
              home: AdwWindow(
                child: AdwTabOverview(
                  controller: controller,
                  open: open,
                  onOpenChanged: onChanged,
                  thumbnailBuilder: (_, page) => ColoredBox(
                      color: AdwColors.blue3, child: Text(page.title)),
                  child: Column(
                    children: [
                      const SizedBox(height: 50),
                      Expanded(
                        child: Row(
                          children: [
                            if (size.width > 600) const SizedBox(width: 200),
                            Expanded(child: AdwTabView(controller: controller)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

      bool open = true;
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        buildApp(const Size(400, 800), open, (v) => open = v),
      );
      await tester.pumpAndSettle();

      // Rotate to landscape (sidebar appears: body left=200, top=50, w=660, h=350).
      tester.view.physicalSize = const Size(860, 400);
      await tester.pumpWidget(
        buildApp(const Size(860, 400), open, (v) => open = v),
      );
      await tester.pumpAndSettle();

      // Close overview and inspect Transform mid-transition.
      await tester.pumpWidget(
        buildApp(const Size(860, 400), false, (v) => open = v),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final transforms = tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byKey(const ValueKey<String>('adw_tab_overview_child')),
              matching: find.byType(Transform),
            ),
          )
          .toList();
      expect(transforms, isNotEmpty);
      final matrix = transforms.first.transform;
      final sx = matrix.storage[0];
      final sy = matrix.storage[5];
      final tx = matrix.storage[12];
      final ty = matrix.storage[13];
      // Translated clip origin (-tx/sx, -ty/sy) must stay strictly within the
      // true untransformed body bounds [0..200] x [0..50], never shifted by
      // the thumbnail card's global topLeft.
      final clipLeft = sx > 0 ? -tx / sx : 0.0;
      final clipTop = sy > 0 ? -ty / sy : 0.0;
      expect(clipLeft, inInclusiveRange(-0.5, 200.5));
      expect(clipTop, inInclusiveRange(-0.5, 50.5));

      await tester.pumpAndSettle();
      expect(
        tester.getRect(
          find.byKey(const ValueKey<String>('adw_tab_overview_child')),
        ),
        equals(const Rect.fromLTWH(0, 0, 860, 400)),
      );
    });

    testWidgets(
        'AdwTabOverview waits for fresh body rect after portrait MediaQuery padding changes before closing',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'Tab 1',
            child: const SizedBox.expand(
              child: ColoredBox(color: AdwColors.blue3),
            ),
          ),
        ],
      );
      addTearDown(controller.dispose);

      Widget buildApp(EdgeInsets padding, bool open) => MediaQuery(
            data: MediaQueryData(size: const Size(400, 800), padding: padding),
            child: AdwApplication(
              title: 'Test',
              home: AdwWindow(
                child: AdwTabOverview(
                  controller: controller,
                  open: open,
                  onOpenChanged: (_) {},
                  thumbnailBuilder: (_, page) => ColoredBox(
                    color: AdwColors.blue3,
                    child: Text(page.title),
                  ),
                  child: Column(
                    children: [
                      SizedBox(height: 48 + padding.top),
                      Expanded(child: AdwTabView(controller: controller)),
                      SizedBox(height: 56 + padding.bottom),
                    ],
                  ),
                ),
              ),
            ),
          );

      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildApp(EdgeInsets.zero, true));
      await tester.pumpAndSettle();

      // Simulate portrait safe-area insets arriving right as the user closes.
      await tester.pumpWidget(
        buildApp(const EdgeInsets.only(top: 40, bottom: 24), false),
      );
      // On the immediate frame, child pre-paints behind the opaque overview
      // (paintChildOnTop == false) so header/bottom bar never flash with stale
      // zero-inset bodyRect bounds.
      final stackFinder = find.descendant(
        of: find.byType(AdwTabOverview),
        matching: find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_AdwTabOverviewStack',
        ),
      );
      expect((tester.renderObject(stackFinder) as dynamic).paintChildOnTop,
          isFalse);

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      final transforms = tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byKey(const ValueKey<String>('adw_tab_overview_child')),
              matching: find.byType(Transform),
            ),
          )
          .toList();
      expect(transforms, isNotEmpty);
      final m = transforms.first.transform;
      final clipTop = m.storage[5] > 0 ? -m.storage[13] / m.storage[5] : 0.0;
      // Must crop out the full 48 + 40 = 88px portrait header bar immediately.
      expect(clipTop, greaterThan(60.0));

      await tester.pumpAndSettle();
      expect(
        tester.getRect(
          find.byKey(const ValueKey<String>('adw_tab_overview_child')),
        ),
        equals(const Rect.fromLTWH(0, 40, 400, 760)),
      );
    });
  });
}

class _LifecycleProbe extends StatefulWidget {
  final VoidCallback onInit;
  final VoidCallback onDispose;
  final Widget child;

  const _LifecycleProbe({
    required this.onInit,
    required this.onDispose,
    required this.child,
  });

  @override
  State<_LifecycleProbe> createState() => _LifecycleProbeState();
}

class _LifecycleProbeState extends State<_LifecycleProbe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
