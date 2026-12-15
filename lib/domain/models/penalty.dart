/// Penalización por cancelar con el pasajero a bordo. La decide y la cobra
/// `functions/penalizaciones.js`; aquí solo se avisa. Un test de `functions/`
/// comprueba que estos valores sean los mismos.
const penaltyPercent = 10;

/// Motivos que no se cobran, tal como se guardan en la solicitud.
const clientExemptReasons = {'No me siento seguro', 'Problema con el vehículo'};
const driverExemptReasons = {
  'No me siento seguro',
  'Problema con el vehículo',
  'El cliente pidió cancelar',
};

/// Cuánto suma o resta a un viaje de [fare], redondeado a $100.
int penaltyFor(num fare) => (fare * penaltyPercent / 100 / 100).round() * 100;
