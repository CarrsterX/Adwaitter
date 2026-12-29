import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../theme/adw_colors.dart';
import '../../theme/adw_curves.dart';
import '../../theme/adw_desktop_settings.dart';
import '../../theme/adw_metrics.dart';
import '../../theme/adw_theme.dart';

/// Libadwaita toggle switch widget (`AdwSwitch`).
///
/// Follows upstream Libadwaita specifications (`46×26px` pill track, `20×20px`
/// circular thumb, optional `I`/`O` status shapes, drag gesture support, and
/// native haptic feedback on Android/iOS).
///
/// ```dart
/// AdwSwitch(
///   value: isEnabled,
///   onChanged: (next) {},
/// )
/// ```
///
/// See also:
///
/// * [AdwSwitchRow], which pairs an [AdwSwitch] with a preference row.
/// * [AdwCheckbox], for multi-select check buttons.
///
/// {@category Controls}
class AdwSwitch extends StatefulWidget {
  /// Whether the switch is currently turned on.
  final bool value;

  /// Called when the user toggles the switch. When `null`, the switch is
  /// rendered disabled.
  final ValueChanged<bool>? onChanged;

  /// Creates a Libadwaita binary toggle switch.
  const AdwSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  State<AdwSwitch> createState() => _AdwSwitchState();
}

class _AdwSwitchState extends State<AdwSwitch> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;
  double? _dragProgress;
  bool _hapticTriggeredThisGesture = false;

  bool get _isEnabled => widget.onChanged != null;

  void _triggerHapticLock(bool targetChecked) {
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      HapticFeedback.lightImpact();
    }
  }

  @override
  void didUpdateWidget(covariant AdwSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onChanged != null && widget.onChanged == null) {
      _isHovered = false;
      _isPressed = false;
      _isFocused = false;
      _dragProgress = null;
      _hapticTriggeredThisGesture = false;
    }
    if (oldWidget.value != widget.value) {
      if (_hapticTriggeredThisGesture) {
        _hapticTriggeredThisGesture = false;
      } else if (_isEnabled) {
        _triggerHapticLock(widget.value);
      }
    }
  }

  void _handleTap() {
    if (_isEnabled) {
      _hapticTriggeredThisGesture = true;
      _triggerHapticLock(!widget.value);
      widget.onChanged!(!widget.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final isDark = theme.colors.isDark;
    final effectiveChecked =
        _dragProgress != null ? _dragProgress! >= 0.5 : widget.value;

    // Upstream Libadwaita CSS:
    // switch { border-radius: 14px; padding: 3px; background-color: color-mix(in srgb, currentColor 15%, transparent); }
    // switch:hover { background-color: color-mix(in srgb, currentColor 20%, transparent); }
    // switch:active { background-color: color-mix(in srgb, currentColor 25%, transparent); }
    // switch:checked { background-color: var(--accent-bg-color); }
    // switch > slider { min-width: 20px; min-height: 20px; border-radius: 50%; box-shadow: 0 2px 4px RGB(0 0 6/20%); }
    // switch:checked > slider { background-color: white; }
    // switch > slider: background-color: color-mix(in srgb, white 80%, var(--view-bg-color));

    Color trackColor;
    if (effectiveChecked) {
      trackColor = theme.colors.accentColor;
      if (_isPressed && _isEnabled) {
        trackColor = Color.lerp(trackColor, AdwColors.dark5, 0.15)!;
      } else if (_isHovered && _isEnabled) {
        trackColor = Color.lerp(trackColor, AdwColors.light1, 0.12)!;
      }
    } else {
      final baseOff = theme.colors.switchOffTrackColor;
      if (_isPressed && _isEnabled) {
        trackColor = Color.lerp(
          baseOff,
          isDark ? AdwColors.light1 : AdwColors.dark5,
          0.16,
        )!;
      } else if (_isHovered && _isEnabled) {
        trackColor = theme.colors.switchOffTrackHoverColor;
      } else {
        trackColor = baseOff;
      }
    }

    if (!_isEnabled) {
      trackColor = trackColor.withValues(alpha: trackColor.a * 0.5);
    }

    Color sliderColor;
    if (effectiveChecked ||
        theme.colors.isHighContrast ||
        _isHovered ||
        _isPressed ||
        !isDark) {
      sliderColor = AdwColors.light1;
    } else {
      // 80% white + 20% view-bg-color (#1D1D20)
      sliderColor = theme.colors.switchThumbIdleDarkColor;
    }

    if (!_isEnabled) {
      sliderColor = sliderColor.withValues(alpha: sliderColor.a * 0.7);
    }

    const double switchWidth = AdwMetrics.switchWidth; // 46.0
    const double switchHeight = AdwMetrics.switchHeight; // 26.0
    const double sliderSize = 20.0;
    const double sliderPadding = 3.0;
    const double travelDistance =
        switchWidth - sliderSize - (sliderPadding * 2); // 20.0
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    final double sliderStart = _dragProgress != null
        ? sliderPadding + (_dragProgress! * travelDistance)
        : (widget.value
            ? switchWidth - sliderSize - sliderPadding // 23.0
            : sliderPadding); // 3.0

    const Duration duration = AdwCurves.switchDuration;

    return Semantics(
      toggled: widget.value,
      enabled: _isEnabled,
      onTap: _isEnabled ? _handleTap : null,
      child: FocusableActionDetector(
        enabled: _isEnabled,
        mouseCursor:
            _isEnabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowHoverHighlight: (hovered) {
          if (!_isEnabled) return;
          if (_isHovered != hovered) {
            setState(() {
              _isHovered = hovered;
              if (!hovered && _dragProgress == null) {
                _isPressed = false;
              }
            });
          }
        },
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) {
            setState(() => _isFocused = focused);
          }
        },
        actions: _isEnabled
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    _handleTap();
                    return null;
                  },
                ),
              }
            : const <Type, Action<Intent>>{},
        child: GestureDetector(
          // Exclude PointerDeviceKind.trackpad: native GtkSwitch supports
          // touch swipe and mouse click-and-hold drag, but never two-finger
          // touchpad scroll gestures.
          supportedDevices: const <PointerDeviceKind>{
            PointerDeviceKind.mouse,
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
            PointerDeviceKind.invertedStylus,
          },
          onTapDown: (_) {
            if (_isEnabled) setState(() => _isPressed = true);
          },
          onTapUp: (_) {
            if (_isEnabled) setState(() => _isPressed = false);
          },
          onTapCancel: () {
            if (_isEnabled && _dragProgress == null) {
              setState(() => _isPressed = false);
            }
          },
          onTap: _handleTap,
          onHorizontalDragStart: (_) {
            if (!_isEnabled) return;
            _hapticTriggeredThisGesture = false;
            setState(() {
              _isPressed = true;
              _dragProgress = widget.value ? 1.0 : 0.0;
            });
          },
          onHorizontalDragUpdate: (details) {
            if (!_isEnabled || _dragProgress == null) return;
            final rawDelta = details.primaryDelta ?? 0.0;
            final delta = isRtl ? -rawDelta : rawDelta;
            final double prev = _dragProgress!;
            final double next = (prev + delta / travelDistance).clamp(0.0, 1.0);
            if ((prev < 0.5 && next >= 0.5) || (prev >= 0.5 && next < 0.5)) {
              _hapticTriggeredThisGesture = true;
              _triggerHapticLock(next >= 0.5);
            }
            setState(() {
              _dragProgress = next;
            });
          },
          onHorizontalDragEnd: (details) {
            if (!_isEnabled) {
              if (_dragProgress != null || _isPressed) {
                setState(() {
                  _isPressed = false;
                  _dragProgress = null;
                });
              }
              return;
            }
            final rawVelocity = details.primaryVelocity ?? 0.0;
            final velocity = isRtl ? -rawVelocity : rawVelocity;
            final bool nextValue;
            if (velocity.abs() > 50.0) {
              nextValue = velocity > 0.0;
            } else {
              nextValue = (_dragProgress ?? (widget.value ? 1.0 : 0.0)) >= 0.5;
            }
            setState(() {
              _isPressed = false;
              _dragProgress = null;
            });
            if (nextValue != widget.value) {
              if (!_hapticTriggeredThisGesture) {
                _hapticTriggeredThisGesture = true;
                _triggerHapticLock(nextValue);
              }
              widget.onChanged!(nextValue);
            } else {
              _hapticTriggeredThisGesture = false;
            }
          },
          onHorizontalDragCancel: () {
            if (_isPressed || _dragProgress != null) {
              setState(() {
                _isPressed = false;
                _dragProgress = null;
              });
            }
          },
          child: AnimatedContainer(
            duration: duration,
            curve: AdwCurves.standard,
            width: switchWidth,
            height: switchHeight,
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(switchHeight / 2),
            ),
            foregroundDecoration: _isFocused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(switchHeight / 2),
                    border: Border.all(
                      color: theme.colors.focusBorderColor,
                      width: 2.0,
                    ),
                  )
                : null,
            child: ValueListenableBuilder<bool>(
              valueListenable: AdwDesktopSettings.showStatusShapes,
              builder: (context, showShapes, sliderChild) {
                return Stack(
                  children: [
                    if (showShapes) ...[
                      // ON indicator: centered vertical bar `|` in start half
                      PositionedDirectional(
                        start: 0,
                        top: 0,
                        bottom: 0,
                        width: switchWidth / 2,
                        child: Center(
                          child: AnimatedOpacity(
                            duration: duration,
                            opacity: effectiveChecked ? 1.0 : 0.0,
                            child: Container(
                              width: 2.5,
                              height: 10.0,
                              decoration: BoxDecoration(
                                color: AdwColors.light1,
                                borderRadius: BorderRadius.circular(1.25),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // OFF indicator: centered circle `○` in end half
                      PositionedDirectional(
                        end: 0,
                        top: 0,
                        bottom: 0,
                        width: switchWidth / 2,
                        child: Center(
                          child: AnimatedOpacity(
                            duration: duration,
                            opacity: effectiveChecked ? 0.0 : 1.0,
                            child: Container(
                              width: 10.0,
                              height: 10.0,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: theme.colors.switchShapeOffColor,
                                  width: 2.2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    sliderChild!,
                  ],
                );
              },
              child: AnimatedPositionedDirectional(
                duration: _dragProgress != null ? Duration.zero : duration,
                curve: AdwCurves.standard,
                start: sliderStart,
                top: sliderPadding,
                bottom: sliderPadding,
                width: sliderSize,
                child: Container(
                  width: sliderSize,
                  height: sliderSize,
                  decoration: BoxDecoration(
                    color: sliderColor,
                    shape: BoxShape.circle,
                    boxShadow: theme.colors.switchThumbShadows,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
