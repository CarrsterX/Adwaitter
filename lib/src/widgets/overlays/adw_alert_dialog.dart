import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../../core/adw_insets.dart';
import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_theme.dart';
import '../layout/adw_window.dart';

/// Modern Libadwaita alert dialog (`AdwAlertDialog`).
///
/// Replaces legacy GTK dialogs with a clean, centered layout, rounded corners,
/// and styled response action buttons. Present with [showAdwAlertDialog].
///
/// ```dart
/// showAdwAlertDialog(
///   context: context,
///   builder: (ctx) => AdwAlertDialog(
///     heading: const Text('Save Changes?'),
///     body: const Text('Unsaved changes will be lost.'),
///     actions: [
///       AdwButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
///       AdwButton.destructive(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Discard')),
///     ],
///   ),
/// );
/// ```
///
/// See also:
///
/// * [AdwDialog], for general adaptive content dialogs.
///
/// {@category Overlays}
class AdwAlertDialog extends StatelessWidget {
  /// Optional bold title widget displayed at the top of the alert.
  final Widget? heading;

  /// Optional descriptive body widget displayed below [heading].
  final Widget? body;

  /// Optional extra custom widget placed between [body] and [actions].
  final Widget? content;

  /// Response buttons laid out along the bottom of the dialog.
  final List<Widget> actions;

  /// Optional callback invoked when dragging the dialog surface on desktop.
  final VoidCallback? onStartDrag;

  /// Creates a Libadwaita alert dialog.
  const AdwAlertDialog({
    super.key,
    this.heading,
    this.body,
    this.content,
    this.actions = const <Widget>[],
    this.onStartDrag,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 280,
          maxWidth: 380,
        ),
        child: Container(
          margin: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: theme.colors.dialogBackground,
            borderRadius: BorderRadius.circular(18),
            border: theme.colors.isDark
                ? Border.all(
                    color: theme.colors.alertDialogBorderColor,
                    width: 1,
                  )
                : null,
            boxShadow: theme.colors.alertDialogShadows,
          ),
          clipBehavior: Clip.antiAlias,
          child: AdwBottomInsetConsumer(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onPanStart: (_) => (onStartDrag ??
                            AdwWindowScope.maybeOf(context)
                                ?.controller
                                ?.startDragging)
                        ?.call(),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 32, 22, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (heading != null)
                            DefaultTextStyle(
                              style: theme.typography.title2,
                              textAlign: TextAlign.center,
                              child: heading!,
                            ),
                          if (body != null) ...[
                            const SizedBox(height: 10),
                            DefaultTextStyle(
                              style: theme.typography.body,
                              textAlign: TextAlign.center,
                              child: body!,
                            ),
                          ],
                          if (content != null) ...[
                            const SizedBox(height: 8),
                            content!,
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (actions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (int i = actions.length - 1; i >= 0; i--) ...[
                            if (i < actions.length - 1)
                              const SizedBox(height: 12),
                            actions[i],
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Displays an [AdwAlertDialog] with smooth GNOME transition animation.
Future<T?> showAdwAlertDialog<T>({
  required BuildContext context,
  Widget? heading,
  Widget? body,
  Widget? content,
  List<Widget> actions = const <Widget>[],
  bool barrierDismissible = true,
  bool dismissOnEscape = true,
}) {
  final themeData = AdwTheme.maybeOf(context);
  final parentWindowScope = AdwWindowScope.maybeOf(context);
  final windowController = parentWindowScope?.controller;
  final reduceMotion =
      AdwCurves.resolve(context, AdwCurves.shortDuration) == Duration.zero;
  final previousFocus = FocusManager.instance.primaryFocus;

  final future = Navigator.of(context, rootNavigator: true).push<T>(
    PageRouteBuilder<T>(
      opaque: false,
      barrierDismissible: barrierDismissible,
      barrierColor:
          themeData?.colors.dimmingColor ?? AdwColors.fallbackDimmingLight,
      transitionDuration:
          reduceMotion ? AdwCurves.normalDuration : AdwCurves.mediumDuration,
      reverseTransitionDuration: AdwCurves.normalDuration,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final double bottomInset =
            MediaQuery.viewInsetsOf(dialogContext).bottom;
        Widget dialog = PopScope(
          canPop: barrierDismissible,
          child: CallbackShortcuts(
            bindings: {
              if (dismissOnEscape && barrierDismissible)
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    Navigator.of(dialogContext).maybePop(),
            },
            child: FocusScope(
              autofocus: true,
              child: FocusTraversalGroup(
                child: MediaQuery.removeViewInsets(
                  context: dialogContext,
                  removeBottom: true,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: bottomInset),
                    child: SafeArea(
                      bottom: false,
                      child: Semantics(
                        scopesRoute: true,
                        explicitChildNodes: true,
                        child: AdwAlertDialog(
                          heading: heading,
                          body: body,
                          content: content,
                          actions: actions,
                          onStartDrag: windowController?.startDragging,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        if (AdwTheme.maybeOf(dialogContext) == null && themeData != null) {
          dialog = AdwTheme(data: themeData, child: dialog);
        }
        if (windowController != null) {
          dialog = AdwWindowResizeOverlay(
            controller: windowController,
            enabled: !(parentWindowScope?.isMaximized ?? false),
            child: dialog,
          );
        }
        return dialog;
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final fadeAnimation = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        );
        if (reduceMotion) {
          return FadeTransition(
            opacity: fadeAnimation,
            child: child,
          );
        }
        final scaleAnimation = CurvedAnimation(
          parent: animation,
          curve: AdwCurves.spring,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: fadeAnimation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.85, end: 1.0).animate(scaleAnimation),
            child: child,
          ),
        );
      },
    ),
  );

  return future.whenComplete(() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (previousFocus != null &&
          previousFocus.canRequestFocus &&
          previousFocus.context != null &&
          previousFocus.context!.mounted) {
        previousFocus.requestFocus();
      }
    });
  });
}
