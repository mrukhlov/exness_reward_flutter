import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:reward_flutter/utils/google_marker_bitmap.dart';
import 'package:reward_flutter/utils/marker_helper.dart';
import 'package:reward_flutter/utils/clustering_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final ratio in [1.0, 2.0, 3.0]) {
    test(
      'scales rendered pixels without enlarging markers at density $ratio',
      () async {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawRect(
          const ui.Rect.fromLTWH(18, 18, 12, 12),
          ui.Paint()..color = const ui.Color(0xFFFFFFFF),
        );
        final bitmap = await renderWebMapMarker(
          recorder.endRecording(),
          logicalSize: 36,
          pixelRatio: ratio,
        );
        expect(bitmap.width, 36);
        expect(bitmap.height, 36);
        final codec = await ui.instantiateImageCodec(bitmap.byteData);
        final frame = await codec.getNextFrame();
        try {
          expect(frame.image.width, (36 * ratio).ceil());
          expect(frame.image.height, (36 * ratio).ceil());
          final pixels = (await frame.image.toByteData())!;
          final inside =
              ((24 * ratio).toInt() * frame.image.width +
                  (24 * ratio).toInt()) *
              4;
          expect(
            pixels.getUint8(inside + 3),
            255,
            reason: 'The artwork must scale, not just the image dimensions.',
          );
          expect(pixels.getUint8(3), 0);
        } finally {
          frame.image.dispose();
          codec.dispose();
        }
      },
    );
  }

  test(
    'web venue, cluster, and location bitmaps keep their logical sizes',
    () async {
      final descriptors = [
        await createCustomMarkerIcon(category: 'Dining', isSelected: false),
        await createCustomMarkerIcon(category: 'Dining', isSelected: true),
        await ClusteringHelper.createClusterIcon(12),
        await createGoogleUserLocationMarker(),
      ];
      for (var i = 0; i < descriptors.length; i++) {
        final bitmap = descriptors[i] as gmaps.BytesMapBitmap;
        final size = i == 3 ? 18.0 : 36.0;
        expect(bitmap.width, size);
        expect(bitmap.height, size);
        final codec = await ui.instantiateImageCodec(bitmap.byteData);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, size * 3);
        expect(frame.image.height, size * 3);
        frame.image.dispose();
        codec.dispose();
      }
    },
    skip: !kIsWeb,
  );
}
