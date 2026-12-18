import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'Markdown Test',
    home: AdwWindow(child: child),
  );
}

void main() {
  test('parseAdwMarkdownHeadings extracts unique slugs and skips code blocks',
      () {
    const md = '''
# Intro
Some text
```dart
# Not a heading
```
## Details
## Details
### Sub Section!
''';
    final headings = parseAdwMarkdownHeadings(md);
    expect(headings.length, 4);
    expect(headings[0].id, 'intro');
    expect(headings[0].level, 1);
    expect(headings[1].id, 'details');
    expect(headings[2].id, 'details-1');
    expect(headings[3].id, 'sub-section');
    expect(headings[3].level, 3);
  });

  testWidgets(
      'AdwMarkdownView renders blocks, links, code copy, and search highlights',
      (
    tester,
  ) async {
    String? tappedHref;
    String? copiedCode;
    String? copiedLang;

    const md = '''
# Welcome Guide

Read the **Adwaita** [guidelines](https://gnome.org) and `AdwTheme`.

> [!NOTE]
> Useful tip for developers.

- [x] Done task
- [ ] Pending task

| Name | Role |
| --- | --- |
| Adwaitter | UI |

```dart
void main() {}
```
''';

    await tester.pumpWidget(
      _wrapApp(
        SingleChildScrollView(
          child: AdwMarkdownView(
            data: md,
            searchQuery: 'Adwaita',
            onTapLink: (href, _) => tappedHref = href,
            onCopyCode: (code, lang) {
              copiedCode = code;
              copiedLang = lang;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Welcome Guide', findRichText: true),
        findsOneWidget);
    expect(
        find.textContaining('Useful tip for developers.', findRichText: true),
        findsOneWidget);
    expect(find.text('Done task', findRichText: true), findsOneWidget);
    expect(find.text('Adwaitter', findRichText: true), findsOneWidget);
    expect(find.text('dart'), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(copiedCode, 'void main() {}');
    expect(copiedLang, 'dart');
    expect(find.text('Copied'), findsOneWidget);

    // Tap the link span
    await tester.tapOnText(find.textRange.ofSubstring('guidelines'));
    expect(tappedHref, 'https://gnome.org');

    // Advance past the 2-second copy reset timer
    await tester.pump(const Duration(seconds: 3));
  });
}
