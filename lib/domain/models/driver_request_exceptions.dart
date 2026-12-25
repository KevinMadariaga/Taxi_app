import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// La solicitud salió de "buscando" antes de que el conductor respondiera.
class RequestUnavailableException extends AppException {
  const RequestUnavailableException()
    : super('Otro conductor la tomó o el pasajero la canceló.');
}

/// Lado del cliente: la contraoferta ya no se puede aceptar (el conductor la
/// retiró o ya no puede tomar viajes). No se dice por qué.
class OfferUnavailableException extends AppException {
  const OfferUnavailableException()
    : super(
        'Esa oferta ya no está disponible. Elige otra o espera más ofertas.',
      );
}

/// No le alcanza el saldo para esta carrera (spec 001 RF-19). [required]:
/// $2.000 o la comisión de la carrera, si es mayor.
class InsufficientBalanceException extends AppException {
  const InsufficientBalanceException(this.required)
    : super('Recarga saldo para aceptar nuevas solicitudes');

  final int required;
}

/// El cliente cambió el valor mientras el conductor la miraba (RF-55): no se
/// asignó y se le muestra [newFare] para que decida de nuevo.
class FareChangedException extends AppException {
  const FareChangedException(this.newFare)
    : super('El valor de la solicitud cambió.');

  final double newFare;
}

/// El servidor no aceptó ni envió nada porque la identidad no está validada
/// (002 RF-48). [state] es el que mandó el servidor; `null` si no lo trajo
/// (diálogo genérico).
class IdentityRequiredException extends AppException {
  const IdentityRequiredException(this.state)
    : super('Valida tu identidad para aceptar solicitudes');

  final IdentityState? state;
}

/// Con la exigencia de tarjeta encendida, el vehículo en uso no tiene su
/// tarjeta de propiedad aprobada con la placa del perfil (004 RF-19, D-21).
class CardRequiredException extends AppException {
  const CardRequiredException()
    : super(
        'Sube la tarjeta de propiedad de tu vehículo para aceptar solicitudes',
      );
}

/// No puede aceptar por algo que no es el saldo ni la identidad: pausa,
/// cuenta deshabilitada u otra carrera activa. El mensaje viene del servidor.
class DriverNotAllowedException extends AppException {
  const DriverNotAllowedException(super.message);
}
