import 'package:cloud_functions/cloud_functions.dart';

/// Rechazo de una función invocable, como lo lanza `cloud_functions`.
FirebaseFunctionsException functionsError(
  String code, {
  String message = '',
  Object? details,
}) =>
    // ignore: invalid_use_of_protected_member
    FirebaseFunctionsException(code: code, message: message, details: details);
