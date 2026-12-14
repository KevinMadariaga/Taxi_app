import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:taxi_app/core/app_colores.dart';

/// Fondo de la barra del editor de fotos (mismo que `FlipPreviewView`).
const Color _editorBackground = Color(0xFF0E0E10);

class ImageCropperService {
  const ImageCropperService();

  /// Foto de perfil: encuadre cuadrado con guía circular (así se ve en el
  /// perfil). Editor en oscuro con los acentos de Ride, igual que la vista
  /// previa de voltear (`FlipPreviewView`) que va antes.
  Future<File?> cropProfileImage({required String sourcePath}) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 92,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Encuadra tu foto',
          toolbarColor: _editorBackground,
          toolbarWidgetColor: Colors.white,
          backgroundColor: Colors.black,
          statusBarLight: false,
          navBarLight: false,
          activeControlsWidgetColor: AppColores.primary,
          cropFrameColor: AppColores.primary,
          cropFrameStrokeWidth: 4,
          dimmedLayerColor: Colors.black.withValues(alpha: 0.75),
          showCropGrid: false,
          cropStyle: CropStyle.circle,
          lockAspectRatio: true,
          hideBottomControls: false,
        ),
        IOSUiSettings(
          title: 'Encuadra tu foto',
          doneButtonTitle: 'Listo',
          cancelButtonTitle: 'Cancelar',
          cropStyle: CropStyle.circle,
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
          aspectRatioPickerButtonHidden: true,
        ),
      ],
    );

    if (cropped == null) return null;
    return File(cropped.path);
  }

  Future<File?> cropVehicleImage({required String sourcePath}) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 90,
      aspectRatio: const CropAspectRatio(ratioX: 4, ratioY: 3),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Ajustar foto del vehiculo',
          lockAspectRatio: false,
          hideBottomControls: false,
        ),
        IOSUiSettings(
          title: 'Ajustar foto del vehiculo',
          aspectRatioLockEnabled: false,
        ),
      ],
    );

    if (cropped == null) return null;
    return File(cropped.path);
  }

  /// Imagen de un anuncio del carrusel: misma pantalla de recorte que la
  /// foto de perfil, con la proporción fija de la tarjeta (3:2). Sale en
  /// JPEG 95 y a lo sumo 2000 px: la compresión final a WebP la hace la
  /// capa de datos (`optimizarAWebP`) antes de subir.
  Future<File?> cropAnuncioImage({required String sourcePath}) => _recortar(
    sourcePath: sourcePath,
    titulo: 'Recortar anuncio',
    ratioX: 3,
    ratioY: 2,
  );

  /// Imagen de una promoción: cuadrada con guía circular (en la ventana se
  /// ve dentro de un círculo).
  Future<File?> cropPromocionImage({required String sourcePath}) => _recortar(
    sourcePath: sourcePath,
    titulo: 'Recortar imagen',
    ratioX: 1,
    ratioY: 1,
    circular: true,
  );

  Future<File?> _recortar({
    required String sourcePath,
    required String titulo,
    required double ratioX,
    required double ratioY,
    bool circular = false,
  }) async {
    final estilo = circular ? CropStyle.circle : CropStyle.rectangle;
    final cropped = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 95,
      maxWidth: 2000,
      maxHeight: 2000,
      aspectRatio: CropAspectRatio(ratioX: ratioX, ratioY: ratioY),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: titulo,
          lockAspectRatio: true,
          hideBottomControls: false,
          cropStyle: estilo,
        ),
        IOSUiSettings(
          title: titulo,
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
          cropStyle: estilo,
        ),
      ],
    );
    if (cropped == null) return null;
    return File(cropped.path);
  }
}
