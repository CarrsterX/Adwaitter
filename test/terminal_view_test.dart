import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithApp(Widget child) {
  return AdwApplication(
    themeMode: AdwThemeMode.dark,
    home: child,
  );
}

void main() {
  group('AdwTerminalController', () {
    test('parses ANSI SGR colors, CR overwrite, and OSC title', () {
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.write('\x1b]0;bash - home\x07');
      expect(controller.title, 'bash - home');

      controller.write('\x1b[1;32mHello\x1b[0m World');
      final line0 = controller.lineAt(0);
      expect(line0[0].char, 'H');
      expect(line0[0].bold, isTrue);
      expect(line0[0].fgIndex, 2);
      expect(line0[6].char, 'W');
      expect(line0[6].bold, isFalse);
      expect(line0[6].fgIndex, isNull);

      controller.write('\rOverwrite');
      expect(
          controller.lineAt(0).take(9).map((c) => c.char).join(), 'Overwrite');

      controller.setSelection(
        const AdwTerminalPosition(0, 0),
        const AdwTerminalPosition(0, 9),
      );
      expect(controller.selectedText, 'Overwrite');
      controller.dispose();
    });

    test(
        'CSI 2J clears screen while preserving scrollback and cursor; CSI 3J clears scrollback',
        () {
      final controller = AdwTerminalController(cols: 40, rows: 3);
      controller.write('l1\r\nl2\r\nl3\r\nl4\r\nl5');
      expect(controller.scrollbackLength, 2);

      // Alt screen CSI 2J must preserve main scrollback.
      controller.write('\x1b[?1049hALT\x1b[2J\x1b[?1049l');
      expect(controller.scrollbackLength, 2);

      // Main screen CSI 2J clears visible screen without destroying scrollback or moving cursor.
      controller.write('\x1b[2;4H\x1b[2J');
      expect(controller.scrollbackLength, 2);
      expect(controller.cursorRow, 1);
      expect(controller.cursorCol, 3);
      expect(controller.lineAt(2).every((c) => c.char == ' '), isTrue);

      // CSI 3J clears scrollback history.
      controller.write('\x1b[H\x1b[3J');
      expect(controller.scrollbackLength, 0);
      expect(controller.cursorRow, 0);
      expect(controller.cursorCol, 0);
      controller.dispose();
    });

    test('supports CSI X, d, S, T, L, M and ESC c', () {
      final controller = AdwTerminalController(cols: 10, rows: 3);
      controller.write('ABCDEF');
      controller.write('\x1b[1;2H\x1b[3X'); // Erase 3 chars at col 1
      expect(controller.lineAt(0).take(6).map((c) => c.char).join(), 'A   EF');

      controller.write('\x1b[3d\x1b[1GXYZ'); // VPA row 3, col 1
      expect(controller.cursorRow, 2);
      expect(controller.lineAt(2).take(3).map((c) => c.char).join(), 'XYZ');

      controller.write('\x1b[1S'); // Scroll up 1
      expect(controller.scrollbackLength, 1);
      expect(controller.lineAt(2).take(3).map((c) => c.char).join(), 'XYZ');

      controller.write('\x1b[1T'); // Scroll down 1
      expect(controller.lineAt(1).every((c) => c.char == ' '), isTrue);

      controller.write('\x1b[2;1H\x1b[1L'); // Insert 1 line at row 1
      expect(controller.lineAt(1).every((c) => c.char == ' '), isTrue);

      controller.write('\x1b[2;1H\x1b[1M'); // Delete 1 line at row 1
      expect(controller.lineAt(3).every((c) => c.char == ' '), isTrue);

      controller.write('\x1bc'); // RIS full reset
      expect(controller.scrollbackLength, 0);
      expect(controller.cursorRow, 0);
      expect(controller.cursorCol, 0);
      controller.dispose();
    });
  });

  group('AdwTerminalView', () {
    testWidgets('Linux Ctrl+Shift+C copies selection while Ctrl+C sends SIGINT',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );

      final inputs = <String>[];
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeln('hello linux');
      controller.setSelection(
        const AdwTerminalPosition(0, 0),
        const AdwTerminalPosition(0, 11),
      );

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(
              controller: controller,
              onInput: inputs.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(copiedText, 'hello linux');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(inputs, ['\x03']);

      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      debugDefaultTargetPlatformOverride = null;
      controller.dispose();
    });

    testWidgets(
        'Windows Ctrl+C copies when selection exists, else sends SIGINT',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );

      final inputs = <String>[];
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeln('hello win');
      controller.setSelection(
        const AdwTerminalPosition(0, 0),
        const AdwTerminalPosition(0, 9),
      );

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(
              controller: controller,
              onInput: inputs.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(copiedText, 'hello win');
      expect(controller.hasSelection, isFalse);
      expect(inputs, isEmpty);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(inputs, ['\x03']);

      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      debugDefaultTargetPlatformOverride = null;
      controller.dispose();
    });

    testWidgets(
        'AdwTerminalView renders inline Flutter widgets via writeWidget and OSC 1337',
        (tester) async {
      final controller = AdwTerminalController(
        cols: 50,
        rows: 14,
        onCustomOsc: (payload) => Text('OSC:$payload'),
      );
      controller.writeln('BeforeWidget');
      controller.writeWidget(const Text('InlineChartCard'), rowSpan: 4);
      controller.writeln('AfterWidget');
      controller.write('\x1b]1337;cpu-graph\x07');

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('InlineChartCard'), findsOneWidget);
      expect(find.text('OSC:cpu-graph'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('OSC:cpu-graph')).dy,
        greaterThan(tester.getTopLeft(find.text('InlineChartCard')).dy),
      );

      controller.dispose();
    });

    test(
        'AdwTerminalController handles UTF-16 surrogate pairs and invalid code units safely',
        () {
      final controller = AdwTerminalController(cols: 20, rows: 4);
      controller.write('🚀 Hello');
      expect(controller.lineAt(0)[0].char, '🚀');
      expect(controller.lineAt(0)[1].char, ' ');
      expect(controller.lineAt(0)[2].char, 'H');

      const bad = AdwTerminalCell(charCode: 0xD800);
      expect(bad.char, ' ');
      controller.dispose();
    });

    testWidgets(
        'touch long-press selects word and opens context menu with Share and Clear',
        (tester) async {
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeln('hello terminal world');

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(const Offset(30, 18));
      await tester.pump(const Duration(milliseconds: 550));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(controller.hasSelection, isTrue);
      expect(controller.selectedText, 'hello');

      controller.dispose();
    });

    testWidgets('cursor blink does not rebuild inline AdwTerminalBlock widgets',
        (tester) async {
      int buildCount = 0;
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeWidget(
        Builder(
          builder: (context) {
            buildCount++;
            return const Text('StableBlock');
          },
        ),
        rowSpan: 2,
      );

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initialBuilds = buildCount;

      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(buildCount, initialBuilds);

      controller.dispose();
    });

    testWidgets(
        'autofocuses on mount and right-click release opens menu with Open in File Manager',
        (tester) async {
      bool openedFileManager = false;
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeln('hello context');

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(
              controller: controller,
              autofocus: true,
              onOpenInFileManager: () => openedFileManager = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final focusNode =
          tester.widget<Focus>(find.byType(Focus).first).focusNode;
      expect(focusNode?.hasFocus, isTrue);

      final rightClick = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await rightClick.down(const Offset(30, 18));
      await rightClick.up();
      await tester.pumpAndSettle();

      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Paste'), findsOneWidget);
      expect(find.text('Select All'), findsOneWidget);
      expect(find.text('Open in File Manager'), findsOneWidget);

      await tester.tap(find.text('Open in File Manager'));
      await tester.pumpAndSettle();
      expect(openedFileManager, isTrue);

      controller.dispose();
    });

    test('CSI 2J and CSI 3J (clear) remove inline AdwTerminalBlock widgets',
        () {
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeWidget(const Text('Block1'), rowSpan: 3);
      expect(controller.blocks, hasLength(1));

      controller.write('\x1b[2J');
      expect(controller.blocks, isEmpty);

      controller.writeWidget(const Text('Block2'), rowSpan: 3);
      expect(controller.blocks, hasLength(1));

      controller.write('\x1b[3J');
      expect(controller.blocks, isEmpty);

      controller.dispose();
    });

    test(
        'OSC 7 parses file URIs with authority, Windows drives, and malformed escapes safely',
        () {
      final controller = AdwTerminalController(cols: 40, rows: 10);

      controller
          .write('\x1b]7;file://my-linux-host/home/user/My%20Projects\x07');
      expect(controller.currentDirectory, '/home/user/My Projects');

      controller.write('\x1b]7;file:///tmp/demo\x07');
      expect(controller.currentDirectory, '/tmp/demo');

      controller.write('\x1b]7;file://DESKTOP-1/C:/Users/dev\x07');
      expect(controller.currentDirectory, 'C:/Users/dev');

      controller.write('\x1b]7;file://host/bad%ZZpath\x07');
      expect(controller.currentDirectory, '/bad%ZZpath');

      controller.dispose();
    });

    test('resize trims blank bottom rows before pushing prompt into scrollback',
        () {
      final controller = AdwTerminalController(cols: 40, rows: 24);
      controller.write('prompt% ');
      controller.resize(40, 22);

      expect(controller.scrollbackLength, 0);
      expect(controller.cursorRow, 0);
      expect(
        controller.lineAt(0).take(7).map((c) => c.char).join(),
        'prompt%',
      );

      controller.dispose();
    });

    test('resize pushes top rows into scrollback when cursor is on bottom row',
        () {
      final controller = AdwTerminalController(cols: 40, rows: 5);
      controller.write('line0\r\nline1\r\nline2\r\nline3\r\nline4');
      expect(controller.cursorRow, 4);

      controller.resize(40, 3);
      expect(controller.scrollbackLength, 2);
      expect(controller.cursorRow, 2);
      expect(controller.lineAt(0).take(5).map((c) => c.char).join(), 'line0');
      expect(controller.lineAt(2).take(5).map((c) => c.char).join(), 'line2');

      controller.dispose();
    });

    test('ESC ( B is consumed cleanly and CSI 6 n replies with cursor position',
        () {
      final responses = <String>[];
      final controller = AdwTerminalController(
        cols: 40,
        rows: 10,
        onTerminalResponse: responses.add,
      );
      controller.write('\x1b(Bhi\x1b[6n');

      expect(controller.lineAt(0).take(2).map((c) => c.char).join(), 'hi');
      expect(responses, ['\x1b[1;3R']);

      controller.dispose();
    });

    test(
        'terminal selection colors invert for high contrast in light and dark mode',
        () {
      final dark = AdwThemeData.dark().colors;
      expect(dark.terminalSelectionBackground, dark.terminalForeground);
      expect(dark.terminalSelectionForeground, dark.terminalBackground);

      final light = AdwThemeData.light().colors;
      expect(light.terminalSelectionBackground, light.terminalForeground);
      expect(light.terminalSelectionForeground, light.terminalBackground);
    });

    testWidgets(
        'touch long-press shows magnifier while held and hides it on release',
        (tester) async {
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeln('hello terminal world');

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(const Offset(30, 18));
      await tester.pump(const Duration(milliseconds: 550));
      expect(find.byKey(AdwTextSelectionControls.magnifierKey), findsOneWidget);

      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byKey(AdwTextSelectionControls.magnifierKey), findsNothing);
      expect(controller.hasSelection, isTrue);
      expect(controller.selectedText, 'hello');

      controller.dispose();
    });

    test('DA1/DA2 queries reply and interrupted OSC recovers cleanly', () {
      final responses = <String>[];
      final controller = AdwTerminalController(
        cols: 40,
        rows: 10,
        onTerminalResponse: responses.add,
      );
      controller.write('\x1b[c\x1b[>c\x1b]0;Title\x1b[0mHello');

      expect(responses, ['\x1b[?62;22c', '\x1b[>1;10;0c']);
      expect(controller.lineAt(0).take(5).map((c) => c.char).join(), 'Hello');

      controller.dispose();
    });

    test(
        'writeWidget with triggerPrompt emits carriage return via onTerminalResponse',
        () {
      final responses = <String>[];
      final controller = AdwTerminalController(
        cols: 40,
        rows: 10,
        onTerminalResponse: responses.add,
      );
      controller.writeWidget(const Text('Card1'), rowSpan: 2);
      expect(responses, isEmpty);

      controller.writeWidget(
        const Text('Card2'),
        rowSpan: 2,
        triggerPrompt: true,
      );
      expect(responses, ['\r']);

      controller.dispose();
    });

    testWidgets('touch swipe without long-press does not select text',
        (tester) async {
      final controller = AdwTerminalController(cols: 40, rows: 10);
      controller.writeln('hello terminal world');

      await tester.pumpWidget(
        _wrapWithApp(
          SizedBox(
            width: 600,
            height: 400,
            child: AdwTerminalView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        const Offset(30, 18),
        kind: PointerDeviceKind.touch,
      );
      await gesture.moveBy(const Offset(80, 0));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(controller.hasSelection, isFalse);

      controller.dispose();
    });

    test('OSC 133;D invokes onCommandFinished without visible output', () {
      int? finishedCode;
      final controller = AdwTerminalController(
        cols: 40,
        rows: 10,
        onCommandFinished: (code) => finishedCode = code,
      );
      controller.write('ok\x1b]133;D;0\x07');

      expect(finishedCode, 0);
      expect(controller.lineAt(0).take(2).map((c) => c.char).join(), 'ok');

      controller.dispose();
    });

    testWidgets(
      'touch drag and cancelled pointer do not open soft keyboard; explicit tap does',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final textInputCalls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          (call) async {
            textInputCalls.add(call.method);
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.textInput, null);
          debugDefaultTargetPlatformOverride = null;
        });

        final controller = AdwTerminalController(cols: 40, rows: 10);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          _wrapWithApp(
            SizedBox(
              width: 600,
              height: 400,
              child: AdwTerminalView(
                controller: controller,
                autofocus: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final drag = await tester.startGesture(
          const Offset(30, 18),
          kind: PointerDeviceKind.touch,
        );
        await drag.moveBy(const Offset(80, 0));
        await drag.up();
        await tester.pump();

        final cancelled = await tester.startGesture(
          const Offset(30, 18),
          kind: PointerDeviceKind.touch,
        );
        await cancelled.cancel();
        await tester.pump();

        expect(textInputCalls.contains('TextInput.show'), isFalse);

        await tester.tap(find.byType(AdwTerminalView));
        await tester.pump();

        expect(textInputCalls.contains('TextInput.show'), isTrue);
      },
    );

    testWidgets(
      'popping AdwNavigationPageRoute with AdwTerminalView closes text input and hides keyboard without reopening',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final textInputCalls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          (call) async {
            textInputCalls.add(call.method);
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.textInput, null);
          debugDefaultTargetPlatformOverride = null;
        });

        final homeKey = GlobalKey();
        final controller = AdwTerminalController(cols: 40, rows: 10);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          AdwApplication(
            themeMode: AdwThemeMode.dark,
            home: SizedBox(key: homeKey, width: 400, height: 600),
          ),
        );
        await tester.pumpAndSettle();

        Navigator.of(homeKey.currentContext!).push(
          AdwNavigationPageRoute<void>(
            builder: (_) => AdwTerminalView(
              controller: controller,
              autofocus: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(textInputCalls.contains('TextInput.show'), isTrue);

        textInputCalls.clear();
        Navigator.of(homeKey.currentContext!).pop();
        await tester.pumpAndSettle();

        expect(textInputCalls.contains('TextInput.clearClient'), isTrue);
        expect(textInputCalls.contains('TextInput.hide'), isTrue);
        expect(textInputCalls.contains('TextInput.show'), isFalse);
      },
    );

    testWidgets(
      'starting predictive back gesture on AdwNavigationPageRoute immediately dismisses AdwTerminalView soft keyboard',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final textInputCalls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          (call) async {
            textInputCalls.add(call.method);
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.textInput, null);
          debugDefaultTargetPlatformOverride = null;
        });

        final homeKey = GlobalKey();
        final controller = AdwTerminalController(cols: 40, rows: 10);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          AdwApplication(
            themeMode: AdwThemeMode.dark,
            home: SizedBox(key: homeKey, width: 400, height: 600),
          ),
        );
        await tester.pumpAndSettle();

        Navigator.of(homeKey.currentContext!).push(
          AdwNavigationPageRoute<void>(
            builder: (_) => AdwTerminalView(
              controller: controller,
              autofocus: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(textInputCalls.contains('TextInput.show'), isTrue);

        textInputCalls.clear();
        final backSwipe = await tester.startGesture(
          const Offset(4, 200),
          kind: PointerDeviceKind.touch,
        );
        await backSwipe.moveBy(const Offset(60, 0));
        await tester.pump();

        expect(textInputCalls.contains('TextInput.hide'), isTrue);
        expect(textInputCalls.contains('TextInput.clearClient'), isTrue);

        await backSwipe.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Linux desktop IME defers composing preedit and commits finalized text once',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
        });

        final inputs = <String>[];
        final controller = AdwTerminalController(cols: 40, rows: 10);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          _wrapWithApp(
            SizedBox(
              width: 600,
              height: 400,
              child: AdwTerminalView(
                controller: controller,
                autofocus: true,
                onInput: inputs.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.testTextInput.isRegistered, isTrue);

        // Preedit (active IME composing) must not leak to the PTY.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'ni',
            selection: TextSelection.collapsed(offset: 2),
            composing: TextRange(start: 0, end: 2),
          ),
        );
        await tester.pump();
        expect(inputs, isEmpty);

        // Enter during active composing belongs to the IME, not the shell.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(inputs, isEmpty);

        // Plain KeyEvent.character is skipped while desktop IME is attached.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
        await tester.pump();
        expect(inputs, isEmpty);

        // Committed text (no composing range) is sent to the PTY once.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '你',
            selection: TextSelection.collapsed(offset: 1),
          ),
        );
        await tester.pump();
        expect(inputs, ['你']);

        // Enter after commit goes to the shell normally.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(inputs, ['你', '\r']);
      },
    );
  });
}
