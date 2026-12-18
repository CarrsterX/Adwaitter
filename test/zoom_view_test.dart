import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'ZoomView Test',
    home: AdwWindow(child: child),
  );
}

void main() {
  testWidgets('AdwZoomView standalone double-tap and wheel zoom work', (
    tester,
  ) async {
    final zoomController = AdwZoomController();
    addTearDown(zoomController.dispose);

    await tester.binding.setSurfaceSize(const Size(800, 600));
    await tester.pumpWidget(
      _wrapApp(
        AdwZoomView(
          controller: zoomController,
          contentSize: const Size(200, 120),
          child: const SizedBox(width: 200, height: 120),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(zoomController.zoomPercent, 100);

    // Double-tap zooms to 2.0x
    final center = tester.getCenter(find.byType(AdwZoomView));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(zoomController.zoomPercent, 200);

    // Double-tap again resets to 1.0x
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(zoomController.zoomPercent, 100);

    // PointerScaleEvent zooms in
    tester.binding.handlePointerEvent(
      PointerScaleEvent(position: center, scale: 1.5),
    );
    await tester.pumpAndSettle();
    expect(zoomController.zoomPercent, 150);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'AdwZoomView inside AdwCarousel.builder respects allowLongSwipes: false',
      (
    tester,
  ) async {
    final carouselController = AdwCarouselController();
    final zoomControllers = List.generate(3, (_) => AdwZoomController());
    addTearDown(() {
      carouselController.dispose();
      for (final c in zoomControllers) {
        c.dispose();
      }
    });

    await tester.binding.setSurfaceSize(const Size(800, 600));
    await tester.pumpWidget(
      _wrapApp(
        AdwCarousel.builder(
          controller: carouselController,
          allowLongSwipes: false,
          allowScrollWheel: false,
          allowDirectDrag: false,
          itemCount: 3,
          itemBuilder: (context, index) => AdwZoomView(
            controller: zoomControllers[index],
            contentSize: const Size(200, 120),
            child: SizedBox(
              width: 200,
              height: 120,
              child: Text('Page $index'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(carouselController.currentPage, 0);

    // Fast fling across the viewport must clamp to ±1 page (page 0 -> page 1, never page 2)
    await tester.fling(find.byType(AdwCarousel), const Offset(-600, 0), 3000);
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);

    // Zoom page 1 to 5.0x (1000 > 800, maxPanX = 100) -> small drag pans without switching
    zoomControllers[1].setZoom(5.0);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(AdwCarousel), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);
    expect(zoomControllers[1].offset.dx, closeTo(-40.0, 5.0));

    // Gesture 1 from center on zoomed page (maxPanX = 100):
    // pans to the right edge (-100) and stops statically without switching pages.
    await tester.drag(find.byType(AdwCarousel), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);
    expect(zoomControllers[1].offset.dx, closeTo(-100.0, 0.5));

    // Gesture from right edge pushing RIGHT (+40) pans the image back, not carousel.
    await tester.drag(find.byType(AdwCarousel), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);
    expect(zoomControllers[1].offset.dx, greaterThan(-100.0));

    // Return to right edge, then a second gesture pushing LEFT advances to page 2.
    await tester.drag(find.byType(AdwCarousel), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);
    await tester.drag(find.byType(AdwCarousel), const Offset(-450, 0));
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 2);

    // Touchpad PointerScrollEvent on zoomed page (maxPanX > 0, maxPanY == 0)
    // pans the image FIRST without switching pages or accidentally zooming.
    carouselController.jumpToPage(1);
    await tester.pumpAndSettle();
    zoomControllers[1].setOffset(Offset.zero);
    final center = tester.getCenter(find.byType(AdwCarousel));
    tester.binding.handlePointerEvent(
      PointerScrollEvent(
        position: center,
        kind: PointerDeviceKind.trackpad,
        scrollDelta: const Offset(40, 0),
      ),
    );
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);
    expect(zoomControllers[1].offset.dx, closeTo(-40.0, 0.5));
    expect(zoomControllers[1].zoomPercent, 500);

    // Touchpad PointerPanZoomUpdateEvent with scale != 1.0 zooms without
    // triggering page switch even if panDelta is non-zero.
    tester.binding.handlePointerEvent(
      PointerPanZoomStartEvent(pointer: 20, position: center),
    );
    tester.binding.handlePointerEvent(
      PointerPanZoomUpdateEvent(
        pointer: 20,
        position: center,
        scale: 0.5,
        pan: const Offset(-200, 0),
        panDelta: const Offset(-200, 0),
      ),
    );
    tester.binding.handlePointerEvent(
      PointerPanZoomEndEvent(pointer: 20, position: center),
    );
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);
    expect(zoomControllers[1].zoomPercent, 250);

    // Rapid consecutive touchpad PointerScrollEvents (simulating momentum/inertia
    // across page boundaries) with allowLongSwipes: false advance strictly 1 page.
    carouselController.jumpToPage(0);
    await tester.pumpAndSettle();
    zoomControllers[0].resetZoom();
    await tester.pumpAndSettle();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 160)));
    for (var i = 0; i < 4; i++) {
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: center,
          kind: PointerDeviceKind.trackpad,
          scrollDelta: const Offset(64, 0),
        ),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    expect(carouselController.currentPage, 1);

    await tester.binding.setSurfaceSize(null);
  });
}
