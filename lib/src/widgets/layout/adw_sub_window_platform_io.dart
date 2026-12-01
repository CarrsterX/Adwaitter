// ignore_for_file: invalid_use_of_internal_member, invalid_use_of_protected_member, implementation_imports

import 'dart:ffi' as ffi;
import 'dart:io' show Platform;

import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/src/widgets/_window_linux.dart';
import 'package:flutter/src/widgets/_window_win32.dart';
import 'package:flutter/widgets.dart';

import 'adw_window.dart';

bool get isLinuxHost => Platform.isLinux;

bool get isWindowsHost => Platform.isWindows;

void ensureDesktopWindowingOwner(WidgetsBinding binding) {
  if (Platform.isLinux) {
    if (binding.windowingOwner is! WindowingOwnerLinux) {
      binding.windowingOwner = createDefaultWindowingOwner();
    }
  } else if (Platform.isWindows) {
    if (binding.windowingOwner is! WindowingOwnerWin32) {
      binding.windowingOwner = createDefaultWindowingOwner();
    }
  }
}

void ensureLinuxWindowingOwner(WidgetsBinding binding) {
  ensureDesktopWindowingOwner(binding);
}

bool registerLinuxRootWindowHandles(
  WidgetsBinding binding, {
  required int windowHandle,
  required int viewHandle,
  int? implicitViewId,
}) {
  final owner = binding.windowingOwner;
  if (owner is! WindowingOwnerLinux) return false;
  final winPtr = ffi.Pointer<ffi.Void>.fromAddress(windowHandle);
  final viewPtr = ffi.Pointer<ffi.Void>.fromAddress(viewHandle);
  owner.registrar.register(
    viewId: 0,
    windowHandle: winPtr,
    viewHandle: viewPtr,
  );
  if (implicitViewId != null && implicitViewId != 0) {
    owner.registrar.register(
      viewId: implicitViewId,
      windowHandle: winPtr,
      viewHandle: viewPtr,
    );
  }
  return true;
}

WindowController? createLinuxSubWindow({
  required WidgetsBinding binding,
  required WindowControllerDelegate delegate,
  required Size size,
  required BoxConstraints? constraints,
  required String title,
  required int? parentViewId,
  String initialPosition = 'centerOnParent',
  Offset? position,
}) {
  final owner = binding.windowingOwner as WindowingOwnerLinux;
  final linuxController = WindowControllerLinux(
    owner: owner,
    delegate: delegate,
    size: size,
    constraints: constraints,
    title: title,
    decorated: false,
  );
  owner.registrar.register(
    viewId: linuxController.rootView.viewId,
    windowHandle: linuxController.windowHandle.cast(),
    viewHandle: linuxController.flutterViewHandle.cast(),
  );
  linuxController.setAppPaintable(true);
  linuxController.setBackgroundColor(const Color(0x00000000));
  AdwNativeWindowController.attachSubWindow(
    windowHandle: linuxController.windowHandle.address,
    viewHandle: linuxController.flutterViewHandle.address,
    viewId: linuxController.rootView.viewId,
    parentViewId: parentViewId,
    initialPosition: initialPosition,
    position: position,
  );
  return linuxController;
}

WindowController? createWindowsSubWindow({
  required WidgetsBinding binding,
  required WindowControllerDelegate delegate,
  required Size size,
  required BoxConstraints? constraints,
  required String title,
  required int? parentViewId,
  String initialPosition = 'centerOnParent',
  Offset? position,
}) {
  final owner = binding.windowingOwner;
  if (owner is! WindowingOwnerWin32) return null;
  final winController = WindowControllerWin32(
    owner: owner,
    delegate: delegate,
    size: size,
    constraints: constraints,
    title: title,
    resizable: true,
  );
  AdwNativeWindowController.attachSubWindow(
    windowHandle: winController.windowHandle.address,
    viewHandle: 0,
    viewId: winController.rootView.viewId,
    parentViewId: parentViewId,
    initialPosition: initialPosition,
    position: position,
  );
  return winController;
}

void configureLinuxPopupWindow(PopupWindowController popupController) {
  if (popupController is PopupWindowControllerLinux) {
    popupController.setAppPaintable(true);
    popupController.setBackgroundColor(const Color(0x00000000));
    AdwNativeWindowController.attachPopupWindow(
      windowHandle: popupController.windowHandle.address,
    );
  }
}
