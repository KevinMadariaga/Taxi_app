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
  Future<File?> cropProfileImage({required String sourcePath}) => _editorRide(
    sourcePath: sourcePath,
    titulo: 'Encuadra tu foto',
    proporcion: const CropAspectRatio(ratioX: 1, ratioY: 1),
    estilo: CropStyle.circle,
    calidad: 92,
  );

  /// Foto del vehículo: mismo editor que la de perfil, en rectángulo 16:9,
  /// que es como se ve en el formulario y en Mis vehículos.
  Future<File?> cropVehicleImage({required String sourcePath}) => _editorRide(
    sourcePath: sourcePath,
    titulo: 'Encuadra tu vehículo',
    proporcion: const CropAspectRatio(ratioX: 16, ratioY: 9),
    estilo: CropStyle.rectangle,
    calidad: 90,
  );

  /// Editor oscuro con los acentos de Ride y la proporción fija.
  Future<File?> _editorRide({
    required String sourcePath,
    required String titulo,
    required CropAspectRatio proporcion,
    required CropStyle estilo,
    required int calidad,
  }) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: calidad,
      aspectRatio: proporcion,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: titulo,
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
          cropStyle: estilo,
          lockAspectRatio: true,
          hideBottomControls: false,
        ),
        IOSUiSettings(
          title: titulo,
          doneButtonTitle: 'Listo',
          cancelButtonTitle: 'Cancelar',
          cropStyle: estilo,
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
          aspectRatioPickerButtonHidden: true,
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
