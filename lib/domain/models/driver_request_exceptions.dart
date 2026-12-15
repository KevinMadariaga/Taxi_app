import 'package:taxi_app/utils/app_exception.dart';

/// El conductor intentó aceptar sin membresía vigente. Tipo propio porque la
/// pantalla ofrece activarla.
class MembershipInactiveException extends AppException {
  const MembershipInactiveException()
    : super('La necesitas para aceptar viajes.');
}

/// La solicitud salió de "buscando" antes de que el conductor respondiera.
class RequestUnavailableException extends AppException {
  const RequestUnavailableException()
    : super('Otro conductor la tomó o el pasajero la canceló.');
}
