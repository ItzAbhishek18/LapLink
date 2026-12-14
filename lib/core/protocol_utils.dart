import 'dart:typed_data';

/// Header of a binary screen frame: u8 kind(1=JPEG) | u16 width | u16 height | JPEG bytes
class ScreenFrame {
  final int width;
  final int height;
  final Uint8List jpeg;
  const ScreenFrame(this.width, this.height, this.jpeg);

  static ScreenFrame? parse(Uint8List data) {
    if (data.length < 6 || data[0] != 1) return null;
    final w = (data[1] << 8) | data[2];
    final h = (data[3] << 8) | data[4];
    return ScreenFrame(w, h, Uint8List.sublistView(data, 5));
  }
}

/// Reconnect delay: 1, 2, 4, 8, 16, 30, 30 ... seconds.
int backoffSeconds(int attempt) {
  final s = 1 << (attempt < 5 ? attempt : 5);
  return s > 30 ? 30 : s;
}

/// Maps a touch position inside a BoxFit.contain image to normalised 0..1 coordinates.
/// Returns null when the touch is outside the image.
({double x, double y})? mapToImage({
  required double touchX,
  required double touchY,
  required double boxW,
  required double boxH,
  required int imgW,
  required int imgH,
}) {
  if (imgW <= 0 || imgH <= 0 || boxW <= 0 || boxH <= 0) return null;
  final aspect = imgW / imgH;
  double dispW, dispH;
  if (boxW / boxH > aspect) {
    dispH = boxH;
    dispW = boxH * aspect;
  } else {
    dispW = boxW;
    dispH = boxW / aspect;
  }
  final offX = (boxW - dispW) / 2;
  final offY = (boxH - dispH) / 2;
  final nx = (touchX - offX) / dispW;
  final ny = (touchY - offY) / dispH;
  if (nx < 0 || nx > 1 || ny < 0 || ny > 1) return null;
  return (x: nx, y: ny);
}
