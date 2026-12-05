import 'dart:typed_data';

import 'package:image/image.dart' as img;

const maxPhotoBytes = 300 * 1024;
const maxPhotoSide = 1280;

/// Re-encodes a camera photo for upload: orientation baked in, longest side <= 1280 px,
/// JPEG q80 (lowered only if still over 300 KB). The re-encode drops all EXIF, GPS included.
Uint8List compressForUpload(Uint8List source) {
  final decoded = img.decodeImage(source);
  if (decoded == null) throw const FormatException('not an image');
  var image = img.bakeOrientation(decoded);
  if (image.width > maxPhotoSide || image.height > maxPhotoSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: maxPhotoSide)
        : img.copyResize(image, height: maxPhotoSide);
  }
  image.exif.clear();
  var quality = 80;
  while (true) {
    final out = img.encodeJpg(image, quality: quality);
    if (out.length <= maxPhotoBytes) return out;
    if (quality > 50) {
      quality -= 10;
    } else {
      // Very noisy frames: shrink instead of going blocky.
      image = img.copyResize(image, width: (image.width * 0.8).round());
    }
  }
}
