typedef Faq = ({String question, String answer});

const List<Faq> clientFaqs = [
  (
    question: '¿Cómo solicito un viaje?',
    answer:
        'Toca "¿A dónde vamos?", elige tu destino y confirma la solicitud '
        'para empezar a buscar conductor.',
  ),
  (
    question: '¿Cómo cambio mi método de pago?',
    answer:
        'En la confirmación del viaje toca el método de pago y elige entre '
        'las opciones disponibles.',
  ),
  (
    question: '¿Qué hago si no aparece ningún conductor?',
    answer:
        'Revisa tu conexión y que el GPS esté activo. Si pasan unos minutos '
        'puedes subir tu oferta o seguir esperando.',
  ),
  (
    question: '¿Cómo reporto un problema con un viaje?',
    answer:
        'Escríbenos desde Soporte con los detalles del viaje y te '
        'ayudaremos a resolverlo.',
  ),
];

const List<Faq> driverFaqs = [
  (
    question: '¿Cómo activo mi cuenta de conductor?',
    answer:
        'Completa tu registro de conductor. Después valida tu identidad: '
        'cuando un administrador la apruebe, podrás aceptar viajes.',
  ),
  (
    question: '¿Cómo acepto una solicitud de viaje?',
    answer:
        'Cuando llegue una solicitud aparecerá en pantalla. Toca "Aceptar" '
        'para tomar el viaje.',
  ),
  (
    question: '¿Qué hago si no recibo solicitudes?',
    answer:
        'Verifica que estés conectado, que el GPS esté activo y que tengas '
        'internet. Para aceptar solicitudes, tu identidad debe estar validada.',
  ),
  (
    question: '¿Cómo actualizo los datos de mi vehículo?',
    answer:
        'Ve a Cuenta → Datos del conductor → Vehículo para actualizar el '
        'tipo, la foto y la placa.',
  ),
  (
    question: '¿Cómo contacto al administrador?',
    answer:
        'Escribe desde Soporte: el equipo te responde por el chat de la '
        'app.',
  ),
  (
    question: '¿Cómo veo mi historial de viajes?',
    answer:
        'Pasajero: en la pestaña "Actividad". Conductor: en la pestaña '
        '"Viajes" ves tus viajes con tarifa y ganancias.',
  ),
];
