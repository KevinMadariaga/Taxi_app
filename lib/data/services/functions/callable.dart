import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Llama a una función invocable y devuelve lo que responde.
typedef CallFunction =
    Future<Object?> Function(String name, Map<String, Object?> data);

const _slow =
    'El servidor tardó en responder. Revisa tu conexión e intenta de nuevo.';

/// Llama a la función invocable [name] y traduce sus errores a un mensaje en
/// español. Los rechazos propios (`failed-precondition`, `invalid-argument`,
/// `permission-denied`) ya traen su mensaje en español desde
/// `functions/index.js`. [mapError] traduce antes que lo de aquí; si devuelve
/// `null`, sigue lo de aquí. [call] `null` = Firebase.
Future<Object?> invokeFunction(
  CallFunction? call,
  String name,
  Map<String, Object?> data, {
  required String fallback,
  Exception? Function(FirebaseFunctionsException e)? mapError,
}) async {
  try {
    return await (call ?? _callFirebase)(
      name,
      data,
    ).timeout(const Duration(seconds: 30));
  } on FirebaseFunctionsException catch (e) {
    throw mapError?.call(e) ??
        switch (e.code) {
          'unavailable' => const NoConnectionException(),
          'deadline-exceeded' => const AppException(_slow),
          'unauthenticated' => const AppException(
            'Tu sesión expiró. Vuelve a iniciar sesión.',
          ),
          'failed-precondition' || 'invalid-argument' || 'permission-denied'
              when (e.message ?? '').trim().isNotEmpty =>
            AppException(e.message!),
          _ => AppException(fallback),
        };
  } on TimeoutException {
    throw const AppException(_slow);
  }
}

Future<Object?> _callFirebase(String name, Map<String, Object?> data) async =>
    (await FirebaseFunctions.instance.httpsCallable(name).call<Object?>(data))
        .data;
