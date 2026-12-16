import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/services/image_cropper_service.dart';
import 'package:taxi_app/core/services/image_processing_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/validators/vehiculo_validator.dart';

/// Lo escrito de un vehículo.
typedef VehicleForm = ({String plate, String model, String color});

/// Qué falta en cada dato; `null` = está bien.
typedef VehicleErrors = ({
  String? photo,
  String? plate,
  String? model,
  String? color,
});

const VehicleErrors noVehicleErrors = (
  photo: null,
  plate: null,
  model: null,
  color: null,
);

/// Revisa todo a la vez para que la persona vea de una lo que falta.
VehicleErrors validateVehicle(
  VehicleForm form, {
  required VehicleType type,
  required bool hasPhoto,
}) {
  final label = type.label.toLowerCase();
  final plate = form.plate.trim();
  return (
    photo: hasPhoto ? null : 'Agrega la foto de tu $label.',
    plate: plate.isEmpty
        ? 'Escribe la placa de tu $label.'
        : plate.length < 5
        ? 'La placa parece incompleta (ej. ABC123).'
        : null,
    model: VehiculoValidator.modelo(form.model, tipo: label),
    color: VehiculoValidator.color(form.color, tipo: label),
  );
}

/// Toma o elige la foto del vehículo, la recorta y la comprime. Sin foto ni
/// problema = la persona canceló.
// ponytail: recorte y compresión siguen en core/services (legacy); pasan a
// data/services al migrar "fotos".
Future<({File? photo, String? problem})> pickVehiclePhoto(
  ImageSource source,
) async {
  try {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1200,
    );
    if (picked == null) return (photo: null, problem: null);
    final cropped = await const ImageCropperService().cropVehicleImage(
      sourcePath: picked.path,
    );
    if (cropped == null) return (photo: null, problem: null);
    final ready = await const ImageProcessingService().compressVehiclePhoto(
      cropped,
    );
    if (await ready.length() > ImageProcessingService.vehicle16x9.maxBytes) {
      return (
        photo: null,
        problem: 'La foto pesa demasiado. Intenta con otra.',
      );
    }
    return (photo: ready, problem: null);
  } catch (e, st) {
    ErrorReporter.report(e, st, reason: 'pick_vehicle_photo');
    return (
      photo: null,
      problem:
          'No se pudo obtener la foto. Revisa los permisos de la app e '
          'intenta de nuevo.',
    );
  }
}
