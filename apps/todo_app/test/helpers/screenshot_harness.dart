import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

bool _sdkFontsLoaded = false;

/// Configuration for a single headless Flutter PNG screenshot capture.
///
/// Defaults to a `390x844` logical viewport at `2.0x` device pixel ratio on
/// [TargetPlatform.android] so loaded SDK `Roboto` and `MaterialIcons` fonts
/// render crisply without headless test-font tofu boxes.
@immutable
final class const ScreenshotSpec({
  /// Output PNG filename written inside the caller's target directory.
  required final String fileName,

  /// Logical viewport dimensions in density-independent pixels.
  final Size logicalSize = const Size(390, 844),

  /// Device pixel ratio multiplier (`2.0` produces crisp Retina-density PNGs).
  final double devicePixelRatio = 2.0,

  /// Accessibility text scale factor applied via `MediaQuery`.
  final double textScaleFactor = 1.0,

  /// Simulated safe-area insets in logical pixels.
  final EdgeInsets viewPadding = const EdgeInsets.only(top: 24, bottom: 16),

  /// Target platform override (defaults to Android so `Roboto` renders cleanly).
  final TargetPlatform platform = TargetPlatform.android,

  /// Active Material [ThemeMode] (`light` or `dark`).
  final ThemeMode themeMode = ThemeMode.light,
}) {
  /// Creates a [ScreenshotSpec] capture configuration.
  this;
}

/// Loads real `Roboto` and `MaterialIcons` fonts from the local Flutter SDK
/// cache so headless widget screenshots render real typography and icons
/// instead of Flutter's blocky `Ahem` test font.
///
/// Returns `true` when SDK fonts were found and loaded (or already loaded).
Future<bool> loadFlutterSdkTestFonts() async {
  if (_sdkFontsLoaded) {
    return true;
  }

  final Directory? fontsDir = _locateMaterialFontsDirectory();
  if (fontsDir == null) {
    return false;
  }

  final FontLoader robotoLoader = FontLoader('Roboto');
  const List<String> robotoFiles = <String>[
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Light.ttf',
    'Roboto-Italic.ttf',
  ];
  bool addedRoboto = false;
  for (final String name in robotoFiles) {
    final File file = File('${fontsDir.path}${Platform.pathSeparator}$name');
    if (!file.existsSync()) {
      continue;
    }
    final Uint8List bytes = file.readAsBytesSync();
    robotoLoader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    addedRoboto = true;
  }
  if (addedRoboto) {
    await robotoLoader.load();
  }

  final File iconsFile = File(
    '${fontsDir.path}${Platform.pathSeparator}MaterialIcons-Regular.otf',
  );
  if (iconsFile.existsSync()) {
    final FontLoader iconsLoader = FontLoader('MaterialIcons');
    final Uint8List bytes = iconsFile.readAsBytesSync();
    iconsLoader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await iconsLoader.load();
  }

  _sdkFontsLoaded = addedRoboto;
  return _sdkFontsLoaded;
}

/// Renders [buildApp] headlessly under [spec] and saves a crisp PNG file to
/// [outputDirectory] (for example, a conversation artifact folder).
///
/// Temporarily enables real shadows (`debugDisableShadows = false`) and applies
/// [spec.platform] inside `try / finally` so sibling tests remain unaffected.
Future<File> captureWidgetScreenshot({
  required WidgetTester tester,
  required Widget Function(ThemeMode themeMode) buildApp,
  required Directory outputDirectory,
  required ScreenshotSpec spec,
  bool settleAnimations = true,
  Future<void> Function(WidgetTester tester)? beforeCapture,
}) async {
  await loadFlutterSdkTestFonts();

  final bool previousDisableShadows = debugDisableShadows;
  final TargetPlatform? previousPlatform = debugDefaultTargetPlatformOverride;
  final GlobalKey boundaryKey = GlobalKey();
  final double dpr = spec.devicePixelRatio;

  try {
    // Flutter test bindings set `debugDisableShadows = true` by default, which
    // paints harsh black diagnostic boxes instead of Material shadows.
    debugDisableShadows = false;
    debugDefaultTargetPlatformOverride = spec.platform;

    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = Size(
      spec.logicalSize.width * dpr,
      spec.logicalSize.height * dpr,
    );
    tester.view.viewPadding = FakeViewPadding(
      left: spec.viewPadding.left * dpr,
      top: spec.viewPadding.top * dpr,
      right: spec.viewPadding.right * dpr,
      bottom: spec.viewPadding.bottom * dpr,
    );
    tester.view.padding = tester.view.viewPadding;
    tester.view.viewInsets = FakeViewPadding.zero;
    tester.platformDispatcher.textScaleFactorTestValue = spec.textScaleFactor;

    await tester.pumpWidget(
      RepaintBoundary(key: boundaryKey, child: buildApp(spec.themeMode)),
    );
    if (settleAnimations) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 250));
    }

    if (beforeCapture != null) {
      await beforeCapture(tester);
      if (settleAnimations) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    final File? savedFile = await tester.runAsync<File>(() async {
      final BuildContext? boundaryContext = boundaryKey.currentContext;
      if (boundaryContext == null) {
        throw StateError('Screenshot RepaintBoundary is not mounted.');
      }
      final RenderObject? renderObject = boundaryContext.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        throw StateError('Expected RenderRepaintBoundary for capture.');
      }

      final ui.Image image = await renderObject.toImage(pixelRatio: dpr);
      try {
        final ByteData? pngData = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (pngData == null) {
          throw StateError('Failed to encode captured screenshot as PNG.');
        }

        if (!outputDirectory.existsSync()) {
          outputDirectory.createSync(recursive: true);
        }
        final File outFile = File(
          '${outputDirectory.path}${Platform.pathSeparator}${spec.fileName}',
        );
        outFile.writeAsBytesSync(pngData.buffer.asUint8List());
        return outFile;
      } finally {
        image.dispose();
      }
    });

    if (savedFile == null) {
      throw StateError('Screenshot capture returned null.');
    }
    return savedFile;
  } finally {
    debugDisableShadows = previousDisableShadows;
    debugDefaultTargetPlatformOverride = previousPlatform;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetViewPadding();
    tester.view.resetPadding();
    tester.view.resetViewInsets();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  }
}

Directory? _locateMaterialFontsDirectory() {
  final String sep = Platform.pathSeparator;
  final String suffix = 'bin${sep}cache${sep}artifacts${sep}material_fonts';

  final String? envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    final Directory candidate = Directory('$envRoot$sep$suffix');
    if (candidate.existsSync()) {
      return candidate;
    }
  }

  // Walk upward from `Platform.resolvedExecutable` (e.g., `flutter_tester` or
  // `dart` inside the SDK cache) to locate `<flutter_sdk>/bin/cache/...`.
  Directory current = File(Platform.resolvedExecutable).parent;
  for (int depth = 0; depth < 12; depth++) {
    final Directory candidate = Directory('${current.path}$sep$suffix');
    if (candidate.existsSync()) {
      return candidate;
    }
    final Directory parent = current.parent;
    if (parent.path == current.path) {
      break;
    }
    current = parent;
  }

  return null;
}
