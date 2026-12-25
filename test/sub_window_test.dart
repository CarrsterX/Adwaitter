import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    AdwSubWindowManager.nativeWindowingEnabled = false;
  });

  test('nativeWindowingEnabled defaults to false for stability', () {
    expect(AdwSubWindowManager.nativeWindowingEnabled, isFalse);
    expect(AdwSubWindowManager.isNativeLinuxWindowingSupported, isFalse);
    expect(AdwSubWindowManager.isNativeWindowsWindowingSupported, isFalse);
    expect(AdwSubWindowManager.isNativeDesktopWindowingSupported, isFalse);
  });

  testWidgets(
      'openWindow uses in-app route fallback when native windowing is disabled',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const AdwApplication(
        home: AdwWindow(
          child: Center(child: Text('Primary')),
        ),
      ),
    );

    final handle = AdwSubWindowManager.instance.openWindow(
      title: 'Secondary',
      builder: (context, window) => const Center(child: Text('SecondaryBody')),
    );
    await tester.pumpAndSettle();

    expect(handle.isNativeWindow, isFalse);
    expect(find.text('SecondaryBody'), findsOneWidget);

    handle.close();
    await tester.pumpAndSettle();

    expect(find.text('SecondaryBody'), findsNothing);
    expect(find.text('Primary'), findsOneWidget);
  });

  testWidgets('AdwApplication.enableNativeWindowing updates global opt-in flag',
      (WidgetTester tester) async {
    expect(AdwSubWindowManager.nativeWindowingEnabled, isFalse);

    await tester.pumpWidget(
      const AdwApplication(
        enableNativeWindowing: true,
        home: AdwWindow(child: SizedBox.shrink()),
      ),
    );

    expect(AdwSubWindowManager.nativeWindowingEnabled, isTrue);

    await tester.pumpWidget(
      const AdwApplication(
        enableNativeWindowing: false,
        home: AdwWindow(child: SizedBox.shrink()),
      ),
    );

    expect(AdwSubWindowManager.nativeWindowingEnabled, isFalse);
  });
}
