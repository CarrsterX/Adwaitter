import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapApp(Widget child) {
  return AdwApplication(
    title: 'Waveform Test',
    home: AdwWindow(child: child),
  );
}

void main() {
  testWidgets('AdwWaveform renders emulated and custom samples and scrubs', (
    tester,
  ) async {
    double? lastSeek;

    await tester.binding.setSurfaceSize(const Size(400, 200));
    await tester.pumpWidget(
      _wrapApp(
        Center(
          child: SizedBox(
            width: 300,
            child: AdwWaveform(
              progress: 0.25,
              seed: 42,
              onChanged: (v) => lastSeek = v,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdwWaveform), findsOneWidget);

    final center = tester.getCenter(find.byType(AdwWaveform));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(lastSeek, closeTo(0.5, 0.05));

    // Custom samples render cleanly too
    await tester.pumpWidget(
      _wrapApp(
        Center(
          child: SizedBox(
            width: 300,
            child: AdwWaveform(
              samples: const [0.2, 0.8, 0.5, 1.0, 0.4],
              progress: 0.6,
              onChanged: (v) => lastSeek = v,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdwWaveform), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });
}
