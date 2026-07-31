import 'dart:typed_data';
import 'package:camera/camera.dart';

/// Convert a camera frame (YUV_420_888 planes) into a single NV21 byte array
/// for MLKit's `InputImage.fromBytes`. Y plane is kept whole; U and V planes
/// are interleaved as VU pairs at quarter resolution (the Android NV21 layout).
///
/// Returns the NV21 bytes plus the frame's width/height, or null if the frame
/// is in an unexpected layout.
({Uint8List bytes, int width, int height})? cameraImageToNv21(CameraImage image) {
  final plane = image.planes;
  if (plane.length != 3) return null;

  final y = plane[0];
  final u = plane[1];
  final v = plane[2];

  final width = image.width;
  final height = image.height;
  final uvWidth = (width / 2).ceil();
  final uvHeight = (height / 2).ceil();

  final yuv = Uint8List(width * height + 2 * uvWidth * uvHeight);
  int offset = 0;

  for (int i = 0; i < height; i++) {
    final row = y.bytes;
    final start = i * y.bytesPerRow;
    final end = start + width;
    yuv.setRange(offset, offset + (end - start), row, start);
    offset += (end - start);
  }

  for (int i = 0; i < uvHeight; i++) {
    final uStart = i * u.bytesPerRow;
    final vStart = i * v.bytesPerRow;
    for (int j = 0; j < uvWidth; j++) {
      yuv[offset] = v.bytes[vStart + j];
      yuv[offset + 1] = u.bytes[uStart + j];
      offset += 2;
    }
  }

  return (bytes: yuv, width: width, height: height);
}
