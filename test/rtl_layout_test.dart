import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AdwApplication and core atoms mirror cleanly in RTL',
      (tester) async {
    await tester.pumpWidget(
      AdwApplication(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AdwWindow(
            child: AdwToolbarView(
              topBar: const AdwHeaderBar(
                title: Text('RTL Demo'),
                start: AdwButton(
                  key: Key('rtl-start'),
                  child: Text('Start'),
                ),
                end: AdwButton(
                  key: Key('rtl-end'),
                  child: Text('End'),
                ),
              ),
              content: SingleChildScrollView(
                child: AdwClamp(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AdwPathBar(
                        segments: const [
                          AdwPathSegment(value: '/home', label: 'Home'),
                          AdwPathSegment(
                              value: '/home/docs', label: 'Documents'),
                        ],
                        onSegmentPressed: (_) {},
                      ),
                      const SizedBox(height: 12),
                      AdwPreferencesGroup(
                        title: const Text('Settings'),
                        children: [
                          AdwActionRow(
                            title: const Text('First Option'),
                            subtitle:
                                const Text('Mirrored layout verification'),
                            suffix: AdwSwitch(
                              value: true,
                              onChanged: (_) {},
                            ),
                          ),
                        ],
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

    expect(tester.takeException(), isNull);

    final startRect = tester.getRect(find.byKey(const Key('rtl-start')));
    final endRect = tester.getRect(find.byKey(const Key('rtl-end')));

    // In RTL, the start widget must be positioned to the right of the end widget.
    expect(startRect.center.dx, greaterThan(endRect.center.dx));
  });
}
