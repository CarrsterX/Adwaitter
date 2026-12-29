import 'dart:ui' show CheckedState;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

String _lineText(AdwTerminalController ctrl, int row) =>
    ctrl.lineAt(row).map((c) => c.char).join().trimRight();

class _StatefulCounter extends StatefulWidget {
  const _StatefulCounter();

  @override
  State<_StatefulCounter> createState() => _StatefulCounterState();
}

class _StatefulCounterState extends State<_StatefulCounter> {
  int count = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => count++),
      child: Text('Counter: $count'),
    );
  }
}

void main() {
  group('ADW-H41 & ADW-M20: AdwTerminalController VT100/SGR/bounds', () {
    test('ignores secondary DA (>), <, and = CSI prefixes safely', () {
      final ctrl = AdwTerminalController(cols: 20, rows: 5);
      ctrl.write('A\x1b[>0;10;1cB\x1b[<1uC\x1b[=1cD');
      expect(_lineText(ctrl, 0), 'ABCD');
    });

    test('processes multi-param DEC private modes (CSI ? p1 ; p2 h/l)', () {
      final ctrl = AdwTerminalController(cols: 20, rows: 5);
      ctrl.write('Main');
      ctrl.write('\x1b[?1049;25l');
      expect(ctrl.cursorVisible, isFalse);
      ctrl.write('\x1b[?1049;25h');
      expect(ctrl.cursorVisible, isTrue);
      expect(ctrl.isAltScreen, isTrue);
      ctrl.write('\x1b[?1049l');
      expect(ctrl.isAltScreen, isFalse);
      expect(_lineText(ctrl, 0), 'Main');
    });

    test('CSI 2 J preserves scrollback and cursor position (VT100)', () {
      final ctrl = AdwTerminalController(cols: 10, rows: 2);
      ctrl.write('L0\r\nL1\r\nL2');
      expect(ctrl.scrollbackLength, greaterThan(0));
      final prevScrollback = ctrl.scrollbackLength;
      final prevRow = ctrl.cursorRow;
      final prevCol = ctrl.cursorCol;
      ctrl.write('\x1b[2J');
      expect(ctrl.scrollbackLength, prevScrollback);
      expect(ctrl.cursorRow, prevRow);
      expect(ctrl.cursorCol, prevCol);
    });

    test('parses colon-separated SGR truecolor and underline styles', () {
      final ctrl = AdwTerminalController(cols: 20, rows: 3);
      ctrl.write('\x1b[38:2::255:128:64;4:3mX\x1b[0m');
      final cell = ctrl.lineAt(0)[0];
      expect(cell.char, 'X');
      expect(cell.fgColor, const Color(0xFFFF8040));
      expect(cell.underline, isTrue);
    });

    test('ignores 0x7F DEL and caps runaway CSI/OSC sequences', () {
      final ctrl = AdwTerminalController(cols: 20, rows: 4);
      ctrl.write('A\x7fB');
      expect(_lineText(ctrl, 0), 'AB');

      final hugeCsi = '\x1b[${'1;' * 3000}mOK';
      ctrl.write(hugeCsi);
      final allAfterCsi = List<String>.generate(
        ctrl.totalLines,
        (r) => _lineText(ctrl, r),
      ).join();
      expect(allAfterCsi, contains('OK'));

      final hugeOsc = '\x1b]0;${'x' * 70000}\x07Z';
      ctrl.write(hugeOsc);
      final allAfterOsc = List<String>.generate(
        ctrl.totalLines,
        (r) => _lineText(ctrl, r),
      ).join();
      expect(allAfterOsc, contains('Z'));
    });

    test('pending wrap avoids blank line on exact-width line + CRLF', () {
      final ctrl = AdwTerminalController(cols: 5, rows: 4);
      ctrl.write('12345\r\nABC');
      expect(_lineText(ctrl, 0), '12345');
      expect(_lineText(ctrl, 1), 'ABC');
      expect(ctrl.cursorRow, 1);
    });

    test('clamps selection coordinates when resizing smaller', () {
      final ctrl = AdwTerminalController(cols: 20, rows: 10);
      ctrl.write('Hello world\r\nSecond line');
      ctrl.setSelection(
        const AdwTerminalPosition(0, 2),
        const AdwTerminalPosition(8, 18),
      );
      ctrl.resize(6, 2);
      final selEnd = ctrl.selectionEnd;
      expect(selEnd, isNotNull);
      expect(selEnd!.col, lessThanOrEqualTo(6));
      expect(selEnd.row, lessThan(ctrl.totalLines));
    });
  });

  group('ADW-H42: AdwSourceView editing & span composition', () {
    testWidgets('Shift+Tab at offset 0 does not throw or corrupt text',
        (tester) async {
      final controller = AdwSourceEditingController(text: '  hello\nworld');
      addTearDown(controller.dispose);
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: AdwSourceView(
              controller: controller,
              focusNode: focusNode,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      focusNode.requestFocus();
      controller.selection = const TextSelection.collapsed(offset: 0);
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();

      expect(controller.text, 'hello\nworld');
      expect(controller.selection.baseOffset, 0);
    });

    testWidgets(
        'composes syntaxHighlighter colors with searchMatches & IME composing',
        (tester) async {
      final controller = AdwSourceEditingController(
        text: 'final x = 42;',
        syntaxHighlighter: (context, text, baseStyle) => TextSpan(
          style: baseStyle,
          children: const [
            TextSpan(text: 'final', style: TextStyle(color: AdwColors.blue3)),
            TextSpan(text: ' x = 42;'),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.setSearchMatches(
        const [AdwTextMatch(start: 2, end: 5)],
        activeIndex: 0,
      );
      controller.value = controller.value.copyWith(
        composing: const TextRange(start: 6, end: 7),
      );

      late TextSpan built;
      await tester.pumpWidget(
        AdwApplication(
          home: Builder(
            builder: (context) {
              built = controller.buildTextSpan(
                context: context,
                style: const TextStyle(fontSize: 13),
                withComposing: true,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(built.toPlainText(), 'final x = 42;');
      final spans = built.children!.cast<TextSpan>();
      final highlighted =
          spans.where((s) => s.style?.backgroundColor != null).toList();
      expect(highlighted, isNotEmpty);
      expect(highlighted.first.text, 'nal');
      expect(highlighted.first.style?.color, AdwColors.blue3);
      final underlined = spans
          .where((s) => s.style?.decoration == TextDecoration.underline)
          .toList();
      expect(underlined, isNotEmpty);
      expect(underlined.first.text, 'x');
    });
  });

  group('ADW-H43 & ADW-M20: AdwMarkdownView parsing & selection', () {
    testWidgets(
        'supports selectable, tilde fences, images, balanced-paren URLs, and escaped pipes',
        (tester) async {
      String? tappedUrl;
      const md = '''
> [!NOTE]
> Important info

~~~dart
final needle = 1;
~~~

![Diagram](https://example.com/a.png) and [Wiki](https://en.wikipedia.org/wiki/Foo_(bar))

| Col A | Col B |
| --- | --- |
| a\\|b | c |
''';

      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: SingleChildScrollView(
              child: AdwMarkdownView(
                data: md,
                selectable: true,
                searchQuery: 'needle',
                onTapLink: (_, url) => tappedUrl = url,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdwSelectableRegion), findsOneWidget);
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.textContaining('Diagram'), findsOneWidget);
      expect(find.text('a|b'), findsOneWidget);
      expect(tappedUrl, isNull);
    });
  });

  group('ADW-H44 & ADW-L6: Display meters and spinner edge guards', () {
    testWidgets('handles NaN, Infinity, zero bar pitch, and tiny spinner size',
        (tester) async {
      await tester.pumpWidget(
        const AdwApplication(
          home: AdwWindow(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AdwLevelBar(
                  value: double.nan,
                  minValue: double.negativeInfinity,
                  maxValue: double.infinity,
                ),
                AdwProgressBar(value: double.infinity),
                AdwWaveform(
                  progress: double.nan,
                  samples: [double.nan, double.infinity, -1.0, 0.5],
                  barWidth: 0.0,
                  barGap: 0.0,
                  height: 4.0,
                ),
                AdwSpinner(size: 1.0),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    });
  });

  group('ADW-H46: AdwZoomView preserves external controller limits', () {
    testWidgets('does not overwrite external AdwZoomController min/max zoom',
        (tester) async {
      final controller = AdwZoomController(minZoom: 0.5, maxZoom: 3.0);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: SizedBox(
              width: 300,
              height: 300,
              child: AdwZoomView(
                controller: controller,
                child: const SizedBox(width: 100, height: 100),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.minZoom, 0.5);
      expect(controller.maxZoom, 3.0);
      controller.setZoom(10.0);
      expect(controller.zoom, 3.0);
      controller.setZoom(0.05);
      expect(controller.zoom, 0.5);
    });
  });

  group('ADW-M10, ADW-M11, ADW-M12: Layout containers', () {
    testWidgets('AdwClamp handles infinite maximumSize and maximumMargin',
        (tester) async {
      await tester.pumpWidget(
        const AdwApplication(
          home: SizedBox(
            width: 800,
            height: 200,
            child: Column(
              children: [
                AdwClamp(
                  maximumSize: double.infinity,
                  minimumMargin: 12,
                  child: SizedBox(
                    key: ValueKey('infinite'),
                    width: double.infinity,
                    height: 40,
                  ),
                ),
                AdwClamp(
                  maximumSize: 400,
                  minimumMargin: 12,
                  maximumMargin: 24,
                  child: SizedBox(
                    key: ValueKey('max_margin'),
                    width: double.infinity,
                    height: 40,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('infinite'))).width,
        closeTo(776.0, 0.5),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('max_margin'))).width,
        closeTo(752.0, 0.5),
      );
    });

    testWidgets('AdwWrapBox supports wrapPolicy.natural and justify fill',
        (tester) async {
      await tester.pumpWidget(
        const AdwApplication(
          home: SizedBox(
            width: 240,
            child: AdwWrapBox(
              wrapPolicy: AdwWrapPolicy.natural,
              justify: AdwJustifyMode.fill,
              justifyLastLine: true,
              childSpacing: 8,
              lineSpacing: 8,
              children: [
                SizedBox(width: 100, height: 24, child: Text('One')),
                SizedBox(width: 100, height: 24, child: Text('Two')),
                SizedBox(width: 100, height: 24, child: Text('Three')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Three'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdwMultiLayoutView preserves slot state across layout switch',
        (tester) async {
      var layoutName = 'wide';
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => AdwApplication(
            home: Column(
              children: [
                AdwButton(
                  onPressed: () => setState(
                    () => layoutName = layoutName == 'wide' ? 'narrow' : 'wide',
                  ),
                  child: const Text('Switch'),
                ),
                AdwMultiLayoutView(
                  layoutName: layoutName,
                  layouts: const [
                    AdwLayout(
                      name: 'wide',
                      content: Row(children: [AdwLayoutSlot(id: 'counter')]),
                    ),
                    AdwLayout(
                      name: 'narrow',
                      content: Column(children: [AdwLayoutSlot(id: 'counter')]),
                    ),
                  ],
                  children: const {'counter': _StatefulCounter()},
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('Counter: 0'));
      await tester.pump();
      expect(find.text('Counter: 1'), findsOneWidget);

      await tester.tap(find.text('Switch'));
      await tester.pump();
      expect(find.text('Counter: 1'), findsOneWidget);
    });
  });

  group('ADW-L4, ADW-L5, ADW-L6: Localization, tooltips, semantics', () {
    testWidgets(
        'AdwRadio reports checked semantics in mutually exclusive group',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          AdwApplication(
            home: AdwRadio<int>(
              value: 1,
              groupValue: 1,
              onChanged: (_) {},
            ),
          ),
        );

        final node = tester.getSemantics(find.byType(AdwRadio<int>));
        expect(node.flagsCollection.isChecked, CheckedState.isTrue);
        expect(node.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets('AdwCarousel forwards viewportFraction to internal PageView',
        (tester) async {
      final explicit = AdwCarouselController(viewportFraction: 0.75);
      addTearDown(explicit.dispose);
      expect(explicit.pageController.viewportFraction, closeTo(0.75, 0.001));

      await tester.pumpWidget(
        const AdwApplication(
          home: SizedBox(
            width: 400,
            height: 200,
            child: AdwCarousel(
              viewportFraction: 0.8,
              children: [
                Text('Page 1'),
                Text('Page 2'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.controller?.viewportFraction, closeTo(0.8, 0.001));
    });

    testWidgets('AdwTabPage tooltip wraps tab item with AdwTooltip',
        (tester) async {
      final controller = AdwTabViewController(
        initialPages: [
          AdwTabPage(
            title: 'Home',
            tooltip: 'Main tab tooltip',
            child: const Text('Body'),
          ),
        ],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AdwApplication(
          home: AdwWindow(
            child: Column(
              children: [
                AdwTabBar(controller: controller),
                Expanded(child: AdwTabView(controller: controller)),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tooltips = tester
          .widgetList<AdwTooltip>(find.byType(AdwTooltip))
          .map((t) => t.message)
          .toList();
      expect(tooltips, contains('Main tab tooltip'));
    });

    testWidgets('Spanish locale localizes default UI strings via ARB',
        (tester) async {
      final tabController = AdwTabViewController(
        initialPages: [
          AdwTabPage(title: 'Uno', child: const Text('Tab 1')),
          AdwTabPage(title: 'Dos', child: const Text('Tab 2')),
        ],
      );
      addTearDown(tabController.dispose);

      await tester.pumpWidget(
        AdwApplication(
          locale: const Locale('es'),
          supportedLocales: AdwLocalizations.supportedLocales,
          home: AdwWindow(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdwEntryRow(
                    title: const Text('Nombre'),
                    initialValue: 'hola',
                    showApplyButton: true,
                    onApply: (_) {},
                  ),
                  const SizedBox(
                    height: 120,
                    child: AdwSearchResultsView(
                      query: 'xyz',
                      results: [],
                    ),
                  ),
                  const AdwMarkdownView(
                    data: '> [!NOTE]\n> Hola\n\n```dart\nvar a = 1;\n```',
                  ),
                  SizedBox(
                    height: 120,
                    child: AdwItemView<String>(
                      items: const ['archivo.txt'],
                      mode: AdwItemViewMode.list,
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
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aplicar'), findsOneWidget);
      expect(find.text('Resultados de búsqueda'), findsOneWidget);
      expect(find.text('No se encontraron resultados'), findsOneWidget);
      expect(find.text('Nota'), findsOneWidget);
      expect(find.text('Copiar'), findsOneWidget);
      expect(find.text('Nombre'), findsWidgets);

      const l10nEs = AdwLocalizations(Locale('es'));
      expect(l10nEs.tabCountLabel(1), '1 pestaña');
      expect(l10nEs.tabCountLabel(3), '3 pestañas');
      expect(l10nEs.newTabLabel, 'Nueva pestaña');
      expect(l10nEs.preferencesDialogTitle, 'Preferencias');
      expect(l10nEs.shortcutsDialogTitle, 'Atajos de teclado');
      expect(l10nEs.dismissLabel, 'Descartar');
    });
  });
}
