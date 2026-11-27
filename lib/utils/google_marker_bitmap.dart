import 'dart:ui' as ui;
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;

/// Render sharper web images independently of the map's marker implementation.
/// Explicit display dimensions keep 3x images at their original on-screen size.
Future<gmaps.BytesMapBitmap> renderWebMapMarker(
  ui.Picture picture, {
  required double logicalSize,
  double pixelRatio = 3,
}) async {
  assert(logicalSize > 0 && pixelRatio > 0);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(pixelRatio);
  canvas.drawPicture(picture);
  final scaledPicture = recorder.endRecording();
  ui.Image? image;
  try {
    final pixels = (logicalSize * pixelRatio).ceil();
    image = await scaledPicture.toImage(pixels, pixels);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return gmaps.BitmapDescriptor.bytes(
      data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      width: logicalSize,
      height: logicalSize,
    );
  } finally {
    image?.dispose();
    scaledPicture.dispose();
    picture.dispose();
  }
}
