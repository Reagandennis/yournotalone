// Renders the design gallery, light and dark, to PNGs for looking at
// without a device. Not a test: the name keeps it out of flutter test's
// default run. Run with:
//   flutter test test/preview_design_gallery.dart
// The pictures land in build/design_gallery/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/gallery_screen.dart';

Future<void> _fonts() async {
  final poppins = FontLoader('Poppins');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    poppins.addFont(rootBundle.load('assets/fonts/Poppins-$weight.ttf'));
  }
  await poppins.load();
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer))))
      .load();
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('gallery, ${brightness.name}', (tester) async {
      await tester.runAsync(_fonts);
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(786, 9000);
      addTearDown(tester.view.reset);

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: buildAppTheme(brightness),
            debugShowCheckedModeBanner: false,
            home: const GalleryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final out = Directory('build/design_gallery')
          ..createSync(recursive: true);
        File(
          '${out.path}/gallery_${brightness.name}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    });
  }
}
