import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/storage/photo_upload.dart';

void main() {
  final photo = Uint8List(1000);

  Future<ReadyPhoto> run(Future<Uint8List> Function(Uint8List) toWebP) =>
      compressPhoto(photo, shortSide: 720, maxBytes: 300, toWebP: toWebP);

  test('sube el WebP si pesa menos', () async {
    final ready = await run((_) async => Uint8List(280));
    expect(ready.bytes.length, 280);
    expect(ready.contentType, 'image/webp');
  });

  test('si no pesa menos o falla, sube la original en JPEG', () async {
    const jpeg = 'image/jpeg';
    expect(await run((_) async => Uint8List(2000)), (
      bytes: photo,
      contentType: jpeg,
    ));
    expect(await run((_) => throw StateError('x')), (
      bytes: photo,
      contentType: jpeg,
    ));
  });
}
