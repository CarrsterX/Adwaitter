import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'SourceView Test',
    home: child,
  );
}

void main() {
  testWidgets('AdwSourceView renders text and line numbers', (tester) async {
    final controller = AdwSourceEditingController(
      text: 'line one\nline two\nline three',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwSourceView(
          controller: controller,
          showLineNumbers: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('AdwSourceView updates cursor line and column', (tester) async {
    final controller = AdwSourceEditingController(
      text: 'hello\nworld',
    );
    addTearDown(controller.dispose);
    AdwTextCursorPosition? lastPos;

    await tester.pumpWidget(
      _wrapApp(
        AdwSourceView(
          controller: controller,
          onCursorPositionChanged: (pos) => lastPos = pos,
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.selection = const TextSelection.collapsed(offset: 8);
    await tester.pump();

    expect(lastPos, const AdwTextCursorPosition(line: 2, column: 3));
  });

  testWidgets('AdwSourceEditingController highlights search matches',
      (tester) async {
    final controller = AdwSourceEditingController(text: 'foo bar foo');
    addTearDown(controller.dispose);
    controller.setSearchMatches(
      const [
        AdwTextMatch(start: 0, end: 3),
        AdwTextMatch(start: 8, end: 11),
      ],
      activeIndex: 1,
    );

    late TextSpan built;
    await tester.pumpWidget(
      _wrapApp(
        Builder(
          builder: (context) {
            built = controller.buildTextSpan(
              context: context,
              withComposing: false,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(built.children, isNotNull);
    expect(built.children!.length, 3);
  });

  testWidgets('AdwSourceView inserts spaces on Tab key', (tester) async {
    final controller = AdwSourceEditingController(text: 'abc');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwSourceView(
          controller: controller,
          focusNode: focusNode,
          autofocus: true,
          tabWidth: 2,
          insertSpacesInsteadOfTabs: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(controller.text, '  abc');
  });

  testWidgets('AdwSourceView ignores Tab key while IME composing is active',
      (tester) async {
    final controller = AdwSourceEditingController(
      text: 'abc',
    );
    final focusNode = FocusNode();
    bool ancestorReceivedTab = false;
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      _wrapApp(
        Focus(
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.tab) {
              ancestorReceivedTab = true;
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: AdwSourceView(
            controller: controller,
            focusNode: focusNode,
            autofocus: true,
            tabWidth: 2,
            insertSpacesInsteadOfTabs: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.value = const TextEditingValue(
      text: 'abc',
      selection: TextSelection.collapsed(offset: 3),
      composing: TextRange(start: 0, end: 3),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(controller.text, 'abc');
    expect(ancestorReceivedTab, isTrue);
    expect(controller.value.composing, const TextRange(start: 0, end: 3));
  });

  testWidgets('AdwSourceView with wordWrap=false renders without layout errors',
      (tester) async {
    final controller = AdwSourceEditingController(
      text: 'A' * 200,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrapApp(
        AdwSourceView(
          controller: controller,
          wordWrap: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
