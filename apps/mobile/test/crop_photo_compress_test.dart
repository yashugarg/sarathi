import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sarathi/features/crop/photo_compress.dart';

void main() {
  test('4000x3000 photo with GPS exif -> <= 300 KB jpeg, longest side 1280, no GPS', () {
    final rnd = Random(1);
    final big = img.Image(width: 4000, height: 3000);
    for (final p in big) {
      p.setRgb(rnd.nextInt(256), rnd.nextInt(256), rnd.nextInt(256));
    }
    big.exif.gpsIfd.data[0x0002] = img.IfdValueAscii('22.7196'); // GPSLatitude-ish tag
    final source = Uint8List.fromList(img.encodeJpg(big, quality: 95));
    expect(img.decodeJpg(source)!.exif.gpsIfd.isEmpty, isFalse, reason: 'fixture must carry GPS');

    final out = compressForUpload(source);

    expect(out.length, lessThanOrEqualTo(300 * 1024));
    final back = img.decodeJpg(out)!;
    expect(back.width, lessThanOrEqualTo(1280));
    expect(back.width / back.height, closeTo(4 / 3, 0.01));
    expect(back.exif.gpsIfd.isEmpty, isTrue);
  });
}
