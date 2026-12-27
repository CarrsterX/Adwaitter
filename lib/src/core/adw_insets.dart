import 'package:flutter/widgets.dart';

/// Bottom system inset (navigation bar / gesture pill) for the current
/// [MediaQuery], robust to ancestors that consumed `padding` but kept
/// `viewPadding` (and vice-versa). Excludes the virtual keyboard.
double adwBottomSystemInset(BuildContext context) {
  final paddingBottom = MediaQuery.maybePaddingOf(context)?.bottom ?? 0.0;
  final viewPaddingBottom =
      MediaQuery.maybeViewPaddingOf(context)?.bottom ?? 0.0;
  final inset =
      paddingBottom > viewPaddingBottom ? paddingBottom : viewPaddingBottom;
  final keyboard = MediaQuery.maybeViewInsetsOf(context)?.bottom ?? 0.0;
  // Smoothly reduce the reserved navbar inset as the virtual keyboard slides
  // over it, reaching 0.0 once the keyboard fully covers the navbar area.
  final remaining = inset - keyboard;
  return remaining > 0.0 ? remaining : 0.0;
}

/// Marks the bottom system inset as consumed (padding and viewPadding) so
/// descendants such as [AdwToolbarView] do not reserve it again.
///
/// {@category Core}
class AdwBottomInsetConsumer extends StatelessWidget {
  final Widget child;
  final bool enabled;

  const AdwBottomInsetConsumer({
    super.key,
    required this.child,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.maybeOf(context);
    if (data == null) {
      return child;
    }
    // Always keep the MediaQuery wrapper mounted so toggling the virtual
    // keyboard (which changes padding.bottom / viewPadding.bottom) never
    // changes tree depth and remounts descendant StatefulWidgets or drops focus.
    return MediaQuery(
      data: enabled
          ? data.copyWith(
              padding: data.padding.copyWith(bottom: 0.0),
              viewPadding: data.viewPadding.copyWith(bottom: 0.0),
            )
          : data,
      child: child,
    );
  }
}
