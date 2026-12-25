import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/app_colores.dart';

/// Marcador con el valor de una solicitud: pastilla, tallo y punto. El punto
/// va sobre la recogida: abajo y al centro, o arriba si el valor va [below].
/// Con [avatar], antes del valor va la foto del cliente o sus iniciales.
Future<BitmapDescriptor?> priceTagIcon(
  String label, {
  required Color background,
  required Color foreground,
  required Color stem,
  required double devicePixelRatio,
  bool below = false,
  ({ui.Image? photo, String initials})? avatar,
}) async {
  final text = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: foreground,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  // Aire alrededor para que la sombra no salga cortada.
  const margin = 5.0;
  const dot = 5.0;
  const face = 30.0;
  final lead = avatar == null ? 0.0 : face - 2;
  final pill = Rect.fromLTWH(
    margin,
    below ? 2 * dot + 7 : margin,
    text.width + 24 + lead,
    avatar == null ? text.height + 12 : face + 8,
  );
  final tip = Offset(pill.center.dx, below ? dot : pill.bottom + 7 + dot);
  final size = Size(
    pill.right + margin,
    below ? pill.bottom + margin : tip.dy + dot,
  );

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(devicePixelRatio);
  final shape = RRect.fromRectAndRadius(
    pill,
    Radius.circular(avatar == null ? 16 : pill.height / 2),
  );
  canvas
    ..drawShadow(Path()..addRRect(shape), Colors.black, 3, false)
    ..drawLine(
      Offset(tip.dx, below ? pill.top + 1 : pill.bottom - 1),
      tip,
      Paint()
        ..color = stem
        ..strokeWidth = 3,
    )
    ..drawRRect(shape, Paint()..color = background)
    ..drawCircle(tip, dot, Paint()..color = background)
    ..drawCircle(tip, dot - 1.5, Paint()..color = stem);
  if (avatar != null) {
    _drawFace(
      canvas,
      Rect.fromLTWH(pill.left + 4, pill.top + 4, face, face),
      avatar,
    );
  }
  text.paint(
    canvas,
    Offset(pill.left + 12 + lead, pill.center.dy - text.height / 2),
  );
  text.dispose();

  return _toIcon(recorder, size, devicePixelRatio);
}

void _drawFace(
  Canvas canvas,
  Rect rect,
  ({ui.Image? photo, String initials}) avatar,
) {
  if (avatar.photo case final photo?) {
    // El cuadrado del centro: las fotos no siempre lo son.
    final source = Size(photo.width.toDouble(), photo.height.toDouble());
    canvas
      ..save()
      ..clipPath(Path()..addOval(rect))
      ..drawImageRect(
        photo,
        Rect.fromCenter(
          center: source.center(Offset.zero),
          width: source.shortestSide,
          height: source.shortestSide,
        ),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
    return;
  }
  canvas.drawOval(rect, Paint()..color = AppColores.brand200);
  final initials = TextPainter(
    text: TextSpan(
      text: avatar.initials,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: AppColores.brand900,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  initials
    ..paint(canvas, rect.center - initials.size.center(Offset.zero))
    ..dispose();
}

/// Solicitud sin el valor a la vista: un punto, con aire para poder tocarlo.
Future<BitmapDescriptor?> requestDotIcon({
  required Color color,
  required Color border,
  required double devicePixelRatio,
}) {
  const size = Size.square(36);
  final recorder = ui.PictureRecorder();
  final center = size.center(Offset.zero);
  Canvas(recorder)
    ..scale(devicePixelRatio)
    ..drawCircle(center, 8, Paint()..color = border)
    ..drawCircle(center, 5.5, Paint()..color = color);
  return _toIcon(recorder, size, devicePixelRatio);
}

Future<BitmapDescriptor?> _toIcon(
  ui.PictureRecorder recorder,
  Size size,
  double devicePixelRatio,
) async {
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (size.width * devicePixelRatio).ceil(),
    (size.height * devicePixelRatio).ceil(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return bytes == null
      ? null
      : BitmapDescriptor.bytes(
          bytes.buffer.asUint8List(),
          imagePixelRatio: devicePixelRatio,
        );
}
