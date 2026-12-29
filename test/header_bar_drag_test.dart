import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _SpyWindowController implements AdwWindowController {
  int dragCount = 0;
  int maximizeCount = 0;

  @override
  bool get isMaximized => false;

  @override
  bool get isFullscreen => false;

  @override
  bool get isTiled => false;

  @override
  bool get isHidden => false;

  @override
  bool get isActive => true;

  @override
  ValueListenable<bool>? get activeListenable => null;

  @override
  Listenable? get windowStateListenable => null;

  @override
  ValueListenable<bool>? get maximizeButtonHoveredListenable => null;

  @override
  ValueListenable<bool>? get maximizeButtonPressedListenable => null;

  @override
  void setMaximizeButtonRect(Rect? physicalRect, {Object? owner}) {}

  @override
  void close() {}

  @override
  void minimize() {}

  @override
  void maximize() {
    maximizeCount++;
  }

  @override
  void toggleFullscreen() {}

  @override
  void setFullscreen(bool fullscreen) {}

  @override
  void setShadowMargin(int margin) {}

  @override
  void startDragging() {
    dragCount++;
  }

  @override
  void beginResizeDrag(AdwWindowEdge edge) {}

  @override
  void dispose() {}
}

Widget _wrapHeader({
  required _SpyWindowController controller,
  required AdwHeaderBar headerBar,
}) {
  return MediaQuery(
    data: const MediaQueryData(size: Size(800, 600)),
    child: AdwApplication(
      title: 'Test',
      home: AdwWindowScope(
        controller: controller,
        isActive: true,
        isMaximized: false,
        child: Column(
          children: [
            headerBar,
            const Expanded(child: SizedBox.shrink()),
          ],
        ),
      ),
    ),
  );
}

void main() {
  final linuxVariant = TargetPlatformVariant.only(TargetPlatform.linux);

  group('AdwHeaderBar universal window move & double-click', () {
    testWidgets(
        'dragging, holding, and double-clicking AdwWindowTitle moves or maximizes window',
        variant: linuxVariant, (tester) async {
      final spy = _SpyWindowController();
      await tester.pumpWidget(
        _wrapHeader(
          controller: spy,
          headerBar: const AdwHeaderBar(
            showWindowControls: false,
            titleWidget: AdwWindowTitle(title: 'Files'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleCenter = tester.getCenter(find.text('Files'));

      // 1. Drag on titleWidget triggers startDragging.
      final drag = await tester.startGesture(
        titleCenter,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await drag.moveBy(const Offset(10, 0));
      await drag.up();
      await tester.pumpAndSettle();
      expect(spy.dragCount, 1);
      expect(spy.maximizeCount, 0);

      // 2. Press-and-hold (300ms) on titleWidget triggers startDragging.
      final hold = await tester.startGesture(
        titleCenter,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await hold.up();
      await tester.pumpAndSettle();
      expect(spy.dragCount, 2);

      // 3. Double-click on titleWidget triggers maximize.
      await tester.tapAt(titleCenter);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(titleCenter);
      await tester.pumpAndSettle();
      expect(spy.maximizeCount, 1);
    });

    testWidgets(
        'enabled AdwButton taps normally, but dragging or holding it moves window without firing onPressed',
        variant: linuxVariant, (tester) async {
      final spy = _SpyWindowController();
      int pressedCount = 0;

      await tester.pumpWidget(
        _wrapHeader(
          controller: spy,
          headerBar: AdwHeaderBar(
            showWindowControls: false,
            end: AdwButton.flat(
              onPressed: () => pressedCount++,
              child: const Text('Action'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final btnCenter = tester.getCenter(find.text('Action'));

      // 1. Normal tap & double-tap fires onPressed and does NOT maximize.
      await tester.tapAt(btnCenter);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(btnCenter);
      await tester.pumpAndSettle();
      expect(pressedCount, 2);
      expect(spy.maximizeCount, 0);
      expect(spy.dragCount, 0);

      // 2. Dragging >= 12px on enabled button cancels tap and starts window drag.
      final drag = await tester.startGesture(
        btnCenter,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await drag.moveBy(const Offset(14, 0));
      await drag.up();
      await tester.pumpAndSettle();
      expect(spy.dragCount, 1);
      expect(pressedCount, 2);

      // 3. Holding >= 360ms on enabled button cancels tap and starts window drag.
      final hold = await tester.startGesture(
        btnCenter,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await tester.pump(const Duration(milliseconds: 360));
      await hold.up();
      await tester.pumpAndSettle();
      expect(spy.dragCount, 2);
      expect(pressedCount, 2);
    });

    testWidgets(
        'disabled AdwButton in header bar acts as passive drag & double-click area',
        variant: linuxVariant, (tester) async {
      final spy = _SpyWindowController();

      await tester.pumpWidget(
        _wrapHeader(
          controller: spy,
          headerBar: const AdwHeaderBar(
            showWindowControls: false,
            start: AdwButton.flat(
              onPressed: null,
              child: Text('Back'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final backCenter = tester.getCenter(find.text('Back'));

      final drag = await tester.startGesture(
        backCenter,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await drag.moveBy(const Offset(8, 0));
      await drag.up();
      await tester.pumpAndSettle();
      expect(spy.dragCount, 1);

      await tester.tapAt(backCenter);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(backCenter);
      await tester.pumpAndSettle();
      expect(spy.maximizeCount, 1);
    });

    testWidgets(
        'AdwEntry inside header bar does not trigger window drag or maximize',
        variant: linuxVariant, (tester) async {
      final spy = _SpyWindowController();

      await tester.pumpWidget(
        _wrapHeader(
          controller: spy,
          headerBar: const AdwHeaderBar(
            showWindowControls: false,
            titleWidget: SizedBox(
              width: 240,
              child: AdwEntry(placeholder: 'Search'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final entryCenter = tester.getCenter(find.byType(AdwEntry));

      final drag = await tester.startGesture(
        entryCenter,
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryMouseButton,
      );
      await drag.moveBy(const Offset(20, 0));
      await drag.up();
      await tester.pumpAndSettle();
      expect(spy.dragCount, 0);

      await tester.tapAt(entryCenter);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(entryCenter);
      await tester.pumpAndSettle();
      expect(spy.maximizeCount, 0);
    });
  });
}
