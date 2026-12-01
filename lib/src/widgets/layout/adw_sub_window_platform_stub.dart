// ignore_for_file: invalid_use_of_internal_member, invalid_use_of_protected_member, implementation_imports

import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';

bool get isLinuxHost => false;

bool get isWindowsHost => false;

void ensureDesktopWindowingOwner(WidgetsBinding binding) {}

void ensureLinuxWindowingOwner(WidgetsBinding binding) {}

bool registerLinuxRootWindowHandles(
  WidgetsBinding binding, {
  required int windowHandle,
  required int viewHandle,
  int? implicitViewId,
}) =>
    false;

WindowController? createLinuxSubWindow({
  required WidgetsBinding binding,
  required WindowControllerDelegate delegate,
  required Size size,
  required BoxConstraints? constraints,
  required String title,
  required int? parentViewId,
  String initialPosition = 'centerOnParent',
  Offset? position,
}) =>
    null;

WindowController? createWindowsSubWindow({
  required WidgetsBinding binding,
  required WindowControllerDelegate delegate,
  required Size size,
  required BoxConstraints? constraints,
  required String title,
  required int? parentViewId,
  String initialPosition = 'centerOnParent',
  Offset? position,
}) =>
    null;

void configureLinuxPopupWindow(PopupWindowController popupController) {}
