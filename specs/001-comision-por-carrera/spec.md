# 001 — Comisión por carrera con saldo prepago
Estado: aprobada, 2026-12-21

La aprobación del usuario confirmó todas las interpretaciones y propuestas que antes iban marcadas.

Cambio del 2026-12-22 (pedido del usuario): las recargas pasan a $2.000, $5.000, $10.000, $15.000 y
$20.000 (se quita la de $50.000) y "Mi saldo" las muestra en una lista compacta (RF-24, RF-61,
RF-69). El usuario acepta que en la de $2.000 el costo de Wompi sea casi un tercio del pago.

## Problema y objetivo
Hoy el conductor paga una membresía, envía una captura del pago y espera a que un administrador
la revise. Paga por días, trabaje o no, y cada pago necesita una revisión a mano.

Objetivo: que no haya membresía y que Ride cobre solo cuando el conductor trabaja. El conductor
recarga saldo pagando desde la app con Wompi, el saldo se acredita solo cuando el servidor valida el
pago, y de ese saldo se descuenta el 10 % de cada carrera completada, sin que nadie revise
comprobantes. El costo de Wompi lo paga el conductor encima de la recarga, para que Ride no pierda
dinero en cada recarga.

Ejemplo del usuario: carrera de $6.000, comisión de $600. Con las tarifas nuevas, que se cambian
aparte, $6.000 solo es posible en moto: el mínimo del carro será $8.000 de día y $12.000 de noche.

## Quién lo usa
- **Conductor:** recarga (paga el saldo más el costo de transacción), ve su saldo y cada descuento.
  Recibe solicitudes aunque le falte saldo, y solo las acepta o contraoferta con el saldo exigido
  (RF-2). Su primera carrera no paga comisión ni exige saldo.
- **Administrador:** activa a cada conductor una sola vez, al aprobar su identidad (spec 002), y
  consulta saldos y recargas.
- **Cliente:** no cambia nada. Le paga la carrera al conductor igual que hoy y no ve la comisión.

## Definiciones
- **Saldo:** dinero a favor del conductor dentro de Ride, en pesos enteros, y se muestra en pesos.
  No hay puntos ni moneda propia. Nunca es negativo.
- **Movimiento:** cada suma o resta del saldo, con tipo, monto, fecha, saldo resultante y la
  carrera o el pago que lo causó.
- **Saldo mínimo:** $2.000.
- **Saldo exigido para una carrera:** el mayor entre $2.000 y la comisión de esa carrera. Con
  $2.000 y una carrera de $25.000 (comisión de $2.500) hacen falta $2.500.
- **Valor pactado:** el precio con el que la carrera quedó asignada, incluida la contraoferta, sin
  sumar ni restar la penalización por cancelar en ruta. Se lee de un solo sitio:
  `ajustePenalizacion.valorOriginal` si la carrera tiene ese ajuste, y si no `tarifa.total`
  (`functions/penalizaciones.js` guarda el valor original en `ajustePenalizacion.valorOriginal` y
  reescribe `tarifa.total` con el ajuste). Las reglas, la función de comisión y la 003 usan este
  mismo valor.
- **Costo de transacción:** lo que cobra Wompi por un pago (porcentaje + cargo fijo + IVA), que se
  suma a la recarga (RF-61).
- **Monto a pagar:** saldo de la recarga + costo de transacción, redondeado hacia arriba a la
  centena (RF-61).
- **Carrera activa:** asignada, en espera, en camino o en ruta.
- **Entrada en vigor:** un instante único, registrado por el servidor con su propia hora cuando el
  usuario la activa (RF-64). Desde ese instante no hay membresía para nadie. No hay periodo
  intermedio con membresía.
- **Fecha de asignación:** la hora del servidor en que la carrera quedó con conductor (RF-63). Nunca
  una fecha escrita libremente por la app.
- **Primera carrera:** la primera que el conductor completa con fecha de asignación posterior a la
  entrada en vigor (RF-10).
- **Activado:** aprobado por un administrador en la validación de identidad de la 002. Es la única
  forma de quedar activado.

| Saldo que recibe | Paga el conductor (con 2,65 % + $700 + IVA) | Costo de transacción | Bono (fuera de la primera versión, RF-24) |
|---|---|---|---|
| $2.000 (mínima) | $3.000 | $1.000 | — |
| $5.000 | $6.100 | $1.100 | — |
| $10.000 | $11.200 | $1.200 | — |
| $15.000 | $16.400 | $1.400 | — |
| $20.000 | $21.600 | $1.600 | $1.000 |

## Requisitos funcionales

### Activación
- RF-1: CUANDO un conductor termina su registro, el sistema DEBE dejarlo sin activar hasta que un
  administrador apruebe su validación de identidad (spec 002), sin cobrarle. Esa aprobación revisa
  también datos, vehículo y placa, y es la activación. Después queda activado siempre: solo dejan de
  llegarle solicitudes un cambio de foto sin aprobar, la deshabilitación y la pausa por cancelaciones;
  la falta de saldo solo le impide aceptar (RF-2).
- RF-2: El servidor DEBE aplicar una sola condición, en dos niveles:
  - **Puede recibir y aparecer:** activado (RF-1), identidad validada (spec 002), sin cambio de foto
    pendiente de aprobar, no deshabilitado y sin pausa por cancelaciones. Solo quien la cumple recibe avisos de solicitudes
    nuevas, lee las solicitudes abiertas (RF-66) y publica su presencia en `conductores_conectados`,
    donde lo ve el cliente. **El saldo no cuenta en este nivel.**
  - **Puede aceptar o contraofertar:** lo anterior, sin otra carrera activa (RF-56) y con el saldo
    exigido para esa carrera, salvo en su primera carrera sin comisión (RF-10 y RF-18), que omite
    solo el saldo, nunca lo demás. Solo quien la cumple puede enviar una contraoferta y quedar
    asignado, por aceptación propia o porque el cliente acepta su contraoferta.
  Es la misma condición en 001, 002 y 003, se comprueba en un solo lugar y ninguna de sus partes
  depende de un dato que pueda escribir el propio conductor (RF-35).
- RF-3: En la versión nueva, el sistema NO DEBE pedir membresía, valor de activación ni comprobante
  en ninguna pantalla, aviso ni texto de ayuda. Lo que ven las versiones viejas lo define RF-46.

### Saldo
- RF-4: El sistema DEBE llevar un saldo por conductor y registrar cada cambio como un movimiento.
  La suma de los movimientos siempre es igual al saldo.
- RF-5: El sistema DEBE admitir estos movimientos: recarga, bono (cuando exista, RF-24), comisión,
  abono por carrera gratis de un cliente (spec 003) y ajuste (RF-33). Un movimiento no se edita ni
  se borra: se corrige con otro.
- RF-6: El saldo solo sirve para pagar comisiones; no se retira en efectivo, tampoco el de bonos ni
  el de carreras gratis. El sistema DEBE decirlo antes de pagar una recarga.

### Comisión
- RF-7: CUANDO una carrera pasa a completada, el sistema DEBE descontar del saldo del conductor el
  10 % exacto del valor pactado. No se redondea a la centena; si da centavos, se redondea al peso
  más cercano, y las mitades hacia arriba ($655,5 → $656).
- RF-8: SI la carrera lleva el ajuste de la penalización por cancelar en ruta, ENTONCES el sistema
  DEBE calcular la comisión sobre el valor pactado, sin ese ajuste: la penalización es entre cliente
  y conductor y Ride no gana ni pierde con ella. Vale igual si el ajuste sube o baja el valor.
- RF-9: El sistema DEBE descontar como máximo una comisión por carrera, aunque el evento de carrera
  completada se repita o se reintente. El control es por carrera y va en la misma operación que
  cambia el saldo: si el saldo cambió, la carrera queda marcada como cobrada, y al revés. No sirve un
  control por evento.
- RF-10: CUANDO el conductor completa su primera carrera, el sistema NO DEBE cobrarle comisión y
  DEBE dejarlo registrado con $0. Vale para todos, nuevos y actuales: para los que ya trabajaban, la
  cuenta empieza en la entrada en vigor. No hay saldo de bienvenida: el beneficio es que cobra el
  valor completo al cliente y no paga comisión (decisión del usuario; se descarta la lectura del
  saldo de bienvenida). Desde la segunda carrera paga comisión. Si esa primera carrera es la gratis
  de un cliente nuevo, rige RF-67.
- RF-11: SI una carrera termina cancelada o sin respuesta, ENTONCES el sistema NO DEBE cobrar
  comisión ni gastar la primera carrera.
- RF-12: SI es la carrera gratis de un cliente (spec 003), ENTONCES el sistema NO DEBE cobrar
  comisión por ella, tampoco por la parte que paga el cliente. La recibe como cualquier otra; para
  aceptarla o contraofertar rige RF-2 con comisión $0: exige $2.000 de saldo, salvo en la primera
  carrera del conductor (RF-18).
- RF-13: SI el descuento falla, ENTONCES el servidor DEBE reintentarlo solo, al menos cada 30
  minutos, durante 72 horas, sin cobrar dos veces (RF-9) y dejando cada fallo registrado. Si a las 72
  horas no se aplicó, queda visible al administrador para un ajuste (RF-33).
- RF-14: eliminado (simplificación de la revisión: el porcentaje es 10 % fijo, definido en el
  servidor; cambiarlo será otra spec, así que no hace falta guardar un porcentaje por carrera).
- RF-15: CUANDO se descuenta una comisión, el sistema DEBE mostrarle al conductor el valor de la
  carrera, el porcentaje, el monto y el saldo que le queda.

### Saldo mínimo
- RF-16: MIENTRAS el conductor cumpla el nivel "puede recibir y aparecer" de RF-2 pero no tenga el
  saldo exigido, el sistema DEBE seguir enviándole los avisos de solicitudes nuevas, dejarle leer las
  solicitudes abiertas y publicar su presencia en `conductores_conectados`, así que el cliente lo ve
  en el mapa. La falta de saldo nunca impide recibir ni aparecer. Lo garantiza el servidor: las reglas
  de la presencia y de la lectura de solicitudes abiertas, y el envío del aviso, usan solo el nivel
  de recibir de RF-2 (RF-66).
- RF-17: MIENTRAS el conductor no tenga el saldo exigido para una carrera, el servidor y las reglas
  DEBEN impedir que envíe una contraoferta por ella y que quede asignado a ella, tanto si la acepta él
  como si un cliente acepta una contraoferta que envió antes, aunque la app esté modificada o sea
  vieja.
- RF-18: MIENTRAS el conductor no haya completado su primera carrera, el sistema DEBE dejarle aceptar y
  contraofertar sin saldo, si cumple lo demás de RF-2. Al completarla, se exige el saldo.
- RF-19: SI el conductor intenta aceptar o contraofertar una solicitud con menos saldo del exigido para
  ella, ENTONCES el sistema NO DEBE permitirlo y DEBE mostrarle el mensaje "Recarga saldo para
  aceptar nuevas solicitudes", con cuánto saldo necesita y un botón para recargar. Las solicitudes le
  siguen llegando y la que intentó sigue en su pantalla y disponible para los demás. Si
  un cliente acepta una contraoferta suya cuando ya no le alcanza, rige RF-17.
- RF-20: SI el saldo baja del mínimo con una carrera en curso, ENTONCES el sistema DEBE dejar que la
  termine con normalidad. Lo que quede por debajo del mínimo se conserva y se suma a la siguiente
  recarga.
- RF-21: SI pese a RF-17 una comisión supera el saldo (por ejemplo, tras un ajuste negativo con la
  carrera en curso), ENTONCES el sistema DEBE descontar lo que haya, dejar el saldo en $0 y registrar
  la diferencia, que asume Ride. No queda deuda.
- RF-22: MIENTRAS el saldo sea menor de $2.000 (fuera de la primera carrera), el sistema DEBE mostrarle
  en su inicio un aviso fijo de que no podrá aceptar solicitudes sin recargar, con un botón para
  recargar, y mostrarlo en cuanto baje de $2.000. El aviso no dice que dejará de recibir solicitudes,
  porque las sigue recibiendo (RF-16). No se confunde con la pausa por cancelaciones ni con la
  validación de identidad: si hay varios motivos, se muestran todos.
- RF-23: MIENTRAS falte saldo, el sistema DEBE dejarle usar su cuenta, su historial, el soporte, la
  recarga y el modo cliente.
- RF-68: MIENTRAS una carrera del conductor esté completada y su comisión o su marca de primera
  carrera todavía no se hayan aplicado (por ejemplo, porque el cobro falló y espera el reintento de
  RF-13), el servidor DEBE decidir si puede aceptar o contraofertar como si ya se hubieran aplicado:
  resta esa comisión de su saldo y da su primera carrera por gastada. Así no puede aceptar otra
  carrera sin el saldo exigido ni gastar dos veces su primera carrera. Si esa carrera terminó
  cancelada o sin respuesta, no se resta nada y la primera carrera sigue disponible (RF-11).

### Recargas (Wompi)
- RF-24: El sistema DEBE ofrecer solo las cinco recargas de la tabla, por el saldo que recibe ($2.000,
  $5.000, $10.000, $15.000 y $20.000). El conductor paga el monto a pagar de RF-61 (saldo + costo de
  transacción): el costo de Wompi lo paga él, no Ride. La primera versión sale **sin bonos**; el bono
  ($1.000 por $20.000) se enciende después de que Apple apruebe la app con la recarga, y no cambia el
  monto a pagar.
- RF-25: CUANDO el servidor confirma un pago aprobado (RF-49), el sistema DEBE sumar el saldo de la
  recarga (y su bono, cuando existan) y avisarle al conductor; si con eso cumple RF-2, DEBE poder
  aceptar en menos de 1 minuto desde la confirmación, sin reiniciar la app y sin aprobación de nadie.
- RF-26: SI la misma confirmación llega repetida, ENTONCES el sistema DEBE acreditarla una sola vez:
  la clave es la referencia que crea el servidor en RF-47 (una referencia, como máximo una
  acreditación). SI el conductor hizo dos pagos distintos (dos referencias) y los dos se aprobaron,
  ENTONCES se acreditan los dos. SI llega una segunda transacción aprobada con la misma referencia,
  ENTONCES no se acredita otra vez y queda visible al administrador, como en RF-29. El plan comprueba
  en la documentación de Wompi si una referencia puede pagarse dos veces.
- RF-27: MIENTRAS un pago esté pendiente, el sistema DEBE mostrarlo como "en proceso", sin sumar
  saldo, y advertirlo antes de iniciar otro.
- RF-28: SI el pago se rechaza, vence o se abandona, ENTONCES el sistema NO DEBE cambiar el saldo y
  DEBE explicarlo y permitir otro intento. SI Wompi lo aprueba más tarde, aunque Ride ya lo hubiera
  marcado vencido a las 72 horas (RF-51), ENTONCES se acredita igual con RF-49, una sola vez: un pago
  aprobado nunca se descarta en silencio.
- RF-29: SI el monto o la moneda que confirma Wompi no coinciden con el monto a pagar que creó el
  servidor (RF-47), ENTONCES el sistema NO DEBE acreditar nada automáticamente y DEBE dejar el pago
  visible al administrador, que lo resuelve con un ajuste (RF-33).
- RF-30: SI Wompi devuelve o revierte un pago ya acreditado, ENTONCES el sistema NO DEBE cambiar el
  saldo automáticamente; el pago queda marcado y visible al administrador, que decide con un ajuste.
- RF-47: CUANDO el conductor elige una recarga, el servidor DEBE crear el pago con una referencia
  única, el saldo que recibirá, el monto a pagar calculado con RF-61 y la firma de integridad. La app
  no decide el monto ni calcula la firma. Un pago ya creado conserva su monto aunque después cambie
  la configuración de RF-62.
- RF-48: El sistema DEBE abrir el pago de Wompi (Web Checkout) en el navegador del teléfono, no dentro
  de la app.
- RF-49: CUANDO llega un evento de Wompi, el servidor DEBE verificar su firma, consultar a Wompi el
  estado, el monto y la referencia de esa transacción, y acreditar solo si está aprobada y todo
  coincide con el pago creado en RF-47. Acredita una sola vez por referencia (RF-26), en la misma
  operación que suma el saldo, y guarda el identificador de la transacción de Wompi. Un evento con
  firma inválida no cambia nada y queda registrado.
- RF-50: CUANDO el conductor vuelve a la app desde Wompi, el sistema DEBE mostrar el estado que tiene
  el servidor. Nunca se acredita por la dirección de regreso ni porque la app diga que se pagó.
- RF-51: MIENTRAS haya pagos pendientes, el servidor DEBE consultarlos a Wompi por su cuenta, al menos
  cada 30 minutos durante 72 horas desde que se crearon, y acreditar los aprobados (RF-49): Wompi
  reintenta el evento como máximo 3 veces en 24 horas, y sin esto un evento perdido dejaría un pago
  sin acreditar. Pasadas 72 horas sin aprobación, el pago queda vencido para Ride, pero un evento de
  aprobación que llegue después se acredita (RF-28) y el administrador ve los vencidos para
  revisarlos si el conductor reclama. La misma tarea programada reintenta las comisiones y los abonos
  (RF-13).
- RF-52: Las llaves privadas y los secretos de Wompi DEBEN guardarse en el gestor de secretos de
  Firebase; nunca en la app ni en git. Los configura el usuario.
- RF-53: El sistema DEBE funcionar primero con el ambiente de pruebas de Wompi. Pasar a producción lo
  hace el usuario cambiando los secretos, sin publicar otra versión de la app.
- RF-54: Solo un conductor activado y no deshabilitado DEBE poder iniciar una recarga. SI un pago se
  aprueba cuando la cuenta ya está deshabilitada, ENTONCES se acredita a su saldo, que no puede usar
  mientras siga deshabilitada. SI la cuenta ya fue eliminada, ENTONCES el pago queda para revisión
  manual del administrador. En ningún caso hay devolución automática.

### Consulta
- RF-31: El sistema DEBE mostrarle al conductor su saldo y la lista de sus movimientos.
- RF-32: El sistema DEBE mostrarle al administrador, por conductor, saldo, movimientos, recargas
  (con los pagos de RF-26, RF-29, RF-30, RF-51 y RF-54 marcados), si puede recibir solicitudes y si
  puede aceptarlas.
- RF-33: CUANDO haya que corregir un error, el sistema DEBE permitirle a un administrador sumar o
  restar saldo con un motivo obligatorio; lo aplica el servidor y queda quién y cuándo. El saldo no
  baja de $0. Sin esto habría que editar datos de producción a mano.

### Integridad
- RF-34: Solo el servidor DEBE poder escribir el saldo, los movimientos, las recargas, la marca de
  primera carrera, la marca de comisión cobrada, el instante de entrada en vigor y los pagos por
  transferencia de RF-67 (el administrador solo los marca como pagados, por el servidor). Ni la app
  del conductor ni la del administrador escriben lo demás directamente.
- RF-35: Ninguna parte de la condición de RF-2 DEBE depender de un dato que el propio conductor pueda
  escribir, crear o borrar y recrear: ni la activación, ni la identidad, ni el saldo, ni la fecha de
  asignación. Desaparece la membresía, y en la misma salida se cierra el hueco actual: hoy las reglas
  dejan crear `usuarios/{uid}` con `membresia` y `membresiaVence` (y con `deshabilitado: false`),
  porque al crear solo revisan el rol (`firestore.rules`, `allow create` de `usuarios`). Al crear, el
  dueño no podrá poner campos que solo pone un administrador o el servidor.
- RF-36: Un conductor solo DEBE poder ver su propio saldo, sus movimientos y sus recargas.
- RF-37: El servidor DEBE aplicar la condición de RF-2 a **toda** escritura de una solicitud que ponga
  o cambie un conductor, o que la pase a un estado activo o terminal, no solo al paso exacto a
  `asignado`. Hoy las reglas solo revisan membresía y pausa en ese paso (`esNuevaAsignacion`), y el
  dueño de una solicitud abierta puede escribir `en ruta` o `completado` con cualquier conductor y
  cualquier valor. En concreto, el sistema DEBE:
  - dejar que una solicitud abierta quede con conductor solo de dos formas: el conductor se asigna a
    sí mismo al valor publicado (RF-55), o el cliente acepta una contraoferta vigente de ese conductor,
    con ese mismo valor; en las dos, con la fecha de asignación del servidor (RF-63);
  - que de abierta solo se pase a asignada (o a cancelada o sin respuesta), nunca directo a un estado
    posterior;
  - avanzar solo un paso del flujo cada vez, y solo quien lo da hoy: el cliente solo confirma "en
    camino"; el conductor asignado da los demás pasos;
  - que solo el conductor asignado, o el servidor, pueda pasar la carrera a completada, y solo desde
    "en ruta";
  - cancelaciones, como hoy: una solicitud abierta (buscando o programada) la cancela su cliente o el
    servidor (`cancelarSolicitudesBuscandoInactivas` y `cancelarSolicitudPorCierreApp`, que solo
    tocan solicitudes en `buscando` o `programada`); una carrera activa (asignado, en espera, en
    camino o en ruta) la cancelan el cliente o el conductor asignado, cada uno con `cancelledBy` a su
    propio nombre;
  - "sin respuesta" solo lo escribe el conductor asignado, desde "en espera", cuando se acaba la
    espera (hoy `markNoResponse` en `trip_firestore_service.dart`), o el servidor; el cliente no;
  - comparar con los valores de estado de `SolicitudEstado` y rechazar variantes como `assigned`,
    `completed` u otras que no sean las que escribe la versión nueva.
  El plan comprueba que estos pasos y cancelaciones son los que usa hoy la app, también las
  versiones viejas.
- RF-55: SI el valor de la solicitud cambió entre lo que vio el conductor y su aceptación, ENTONCES el
  servidor NO DEBE asignarla y la app DEBE mostrarle el valor nuevo para que decida de nuevo. Hoy la
  aceptación (`driver_request_firestore_service.dart`, `accept`) solo revisa membresía y estado, no el
  valor.
- RF-56: El servidor DEBE impedir que un conductor quede asignado a una carrera mientras tenga otra
  activa, por aceptación propia o por contraoferta.

### Eliminar la cuenta
- RF-38: CUANDO un conductor con saldo pide eliminar su cuenta, el sistema DEBE advertirle cuánto
  saldo pierde antes de confirmar. Devolver el saldo queda fuera de alcance.
- RF-39: SI se borra el perfil o la cuenta, ENTONCES el servidor DEBE conservar el saldo, los
  movimientos y la marca de primera carrera. SI solo se borró el perfil y se crea de nuevo con la
  misma cuenta, ENTONCES los recupera, sin repetir beneficios. Eliminar la cuenta desde la app borra
  también el acceso: quien vuelve, aunque use el mismo Google o Apple, es una cuenta nueva con saldo
  $0.
- RF-40: eliminado (simplificación de la revisión: el aviso de teléfono, correo o placa repetidos no
  se hace; el riesgo queda en "Casos límite").

### Transición
- RF-41: CUANDO llega la entrada en vigor, el sistema DEBE retirar la membresía a todos los
  conductores, nuevos y actuales, también a quienes la tienen vigente. Desde entonces ningún
  conductor está activado hasta que un administrador apruebe su identidad (spec 002), y ninguno recibe
  solicitudes mientras tanto. Se logra sin escritura masiva en producción: desde el instante de
  RF-64 los campos de membresía dejan de decidir y no tener estado de identidad equivale a "Sin
  validar". Si el plan necesitara escribir en documentos existentes, se pide permiso.
- RF-42: eliminado (decisión del usuario: no hay conductores "ya aprobados" que sigan activados; solo
  activa la aprobación de la 002).
- RF-43: eliminado (simplificación de la revisión y decisión del usuario: no hay periodo previo. Si el
  usuario quiere avisar antes, usa las promociones que ya existen).
- RF-44: El sistema NO DEBE cobrar comisión ni gastar la primera carrera por carreras con fecha de
  asignación (RF-63) anterior al instante de entrada en vigor (RF-64), aunque se completen después.
  Una carrera sin fecha de asignación del servidor se trata como anterior.
- RF-45: El sistema DEBE conservar los pagos de membresía ya registrados y el administrador DEBE
  poder consultarlos.
- RF-46: El sistema NO DEBE simular la membresía para las versiones viejas. En la entrada en vigor el
  usuario sube la versión mínima requerida, que hoy ya existe (Remote Config
  `minimum_required_version`): las versiones viejas ven "Esta actualización es obligatoria para
  continuar". Es la misma para todos los usuarios, también clientes. Las que no tengan ese aviso
  quedan protegidas por el servidor (RF-2, RF-37): no pueden quedar asignadas.
- RF-57: CUANDO llega la entrada en vigor, el servidor DEBE dejar de activar, vencer o recordar
  membresías: `onMembresiaActivada` (envía "¡Membresía activada!" cuando alguien escribe `membresia:
  'activa'`, también un administrador con la versión vieja), `expirarMembresiasVencidas` (cada 30
  minutos) y `recordarMembresias` dejan de actuar. Nada de lo que escriban versiones viejas en esos
  campos da saldo, activa ni envía avisos. `onSolicitudActivacionConductor` (`functions/index.js`)
  se adapta: al registrarse un conductor avisa a los administradores "Nuevo conductor por validar",
  sin texto de membresía, y deja de avisar por comprobantes.

### Conductor nuevo (decisión del usuario)
- RF-58: ANTES de que el conductor acepte o contraoferte su primera carrera, el sistema DEBE decirle
  que, por ser nuevo, esa carrera no paga comisión y que cobra al cliente el valor completo. SI esa
  carrera es la gratis de un cliente nuevo, ENTONCES en vez de eso ve el mensaje de RF-67 y el
  reparto de la 003.
- RF-59: CUANDO el conductor completa su primera carrera, el sistema DEBE decirle que, para aceptar
  más solicitudes, debe recargar saldo, y llevarlo a la pantalla de recarga. Desde la segunda carrera
  paga comisión.
- RF-60: La pantalla de recarga DEBE explicar que se necesitan al menos $2.000 de saldo para aceptar
  solicitudes (o la comisión de la carrera, si es mayor) y mostrar el saldo actual.

### Costo de transacción
- RF-61: El servidor DEBE calcular el monto a pagar de cada recarga como P = (S + (1 + IVA) × F) /
  (1 − (1 + IVA) × p), donde S es el saldo que recibe, p el porcentaje y F el cargo fijo de Wompi, e
  IVA el 19 %; y redondearlo **hacia arriba** a la centena, para que lo que le llega a Ride después de
  Wompi cubra el saldo. Con 2,65 % + $700 + IVA: $3.000 por $2.000, $6.100 por $5.000, $11.200 por
  $10.000, $16.400 por $15.000 y $21.600 por $20.000. Antes de pagar, la app DEBE mostrar el
  desglose "Saldo $X + costo de transacción $Y = $Z" de la recarga elegida, con los valores que da
  el servidor (RF-69).
- RF-62: El porcentaje y el cargo fijo DEBEN configurarse en el servidor, sin publicar otra versión de
  la app, porque Wompi los cambia cada año. Lo cambia el usuario.
- RF-69: La pantalla de recarga DEBE mostrar las cinco recargas en una lista compacta, una fila por
  recarga con el saldo que recibe y lo que paga ("$10.000 · pagas $11.200"), de modo que se vean
  todas sin desplazarse mucho. La elegida DEBE verse resaltada, y el desglose completo de RF-61
  DEBE aparecer solo para ella, junto al botón Pagar. CUANDO el conductor elige otra fila, el
  desglose y el monto del botón DEBEN cambiar a los de esa recarga.

### Fecha de asignación y entrada en vigor
- RF-63: La fecha de asignación que decide la primera carrera (RF-10) y la entrada en vigor (RF-44)
  DEBE ser la hora del servidor. Hoy la app del conductor escribe `'fecha de aceptacion conductor'`
  (`driver_request_firestore_service.dart:119`) y, al aceptar una contraoferta, la app del cliente
  escribe `fechaAceptacionContraoferta` (`trip_request_firestore_service.dart:280`); las dos usan la
  hora del servidor, pero las reglas no revisan su valor (`aceptaParaSiMismo`, `firestore.rules`).
  Una app modificada podría poner una fecha antigua y evitar la comisión. Por eso el sistema
  DEBE: o exigir en las reglas que esa fecha sea `request.time` en toda escritura que asigna
  conductor (por aceptación o por contraoferta) y que nadie la cambie después, o usar una marca
  propia del servidor que ninguna app escribe. Lo elige el plan.
- RF-64: La entrada en vigor DEBE ser un instante único que registra el servidor con su propia hora
  cuando el usuario la activa. Reglas y funciones comparan contra ese mismo valor; ninguna app lo
  escribe ni lo calcula.

### Presencia y lectura de solicitudes
- RF-65: CUANDO un conductor deja de cumplir el nivel "puede recibir" de RF-2 (pausa,
  deshabilitación, cambio de foto pendiente, identidad sin validar), el servidor DEBE quitar su
  presencia de `conductores_conectados` en ese momento, sin esperar a que caduque: hoy el mapa la da
  por buena 30 minutos (`connected_driver.dart:19`). En la entrada en vigor ningún conductor cumple
  el nivel, así que ninguna presencia anterior al instante de RF-64 cuenta para el mapa ni para el
  reparto, sin escritura masiva (si el plan necesitara borrarlas, se pide permiso). La falta de saldo
  no quita la presencia (RF-16).
- RF-66: Solo quien cumple el nivel "puede recibir" de RF-2 DEBE poder leer las solicitudes abiertas,
  y lo imponen las reglas de Firestore. Hoy cualquier cuenta con rol de conductor las lee, con nombre,
  teléfono y ubicación del cliente (`firestore.rules`, `allow read` de `solicitudes`, y el comentario
  "Consecuencia aceptada" de `usuarios`), y el rol se lo pone el propio usuario con "Ser conductor".
  El saldo no cuenta para leerlas.

### Apoyo a la 003 (conductor nuevo con cliente nuevo)
- RF-67: SI la primera carrera del conductor es la carrera gratis de un cliente nuevo (spec 003),
  ENTONCES el sistema NO DEBE abonarle saldo ni cobrarle comisión, DEBE gastar su primera carrera y
  DEBE registrar, solo desde el servidor, un pago por transferencia pendiente con el conductor, la
  carrera y el valor que cubre Ride (hasta $10.000). Quién lo paga, cómo se marca y qué ve cada uno se
  define en la 003. Ese pago no es saldo ni un movimiento (RF-5).

## Casos límite
- **Saldo justo para una carrera cara:** con $2.000, una de $25.000 (comisión de $2.500) no se puede
  aceptar ni contraofertar (RF-19); se le ofrece recargar. Con $2.500 sí.
- **Sin red al terminar la carrera:** la comisión se descuenta cuando el cierre llega al servidor.
- **Segunda carrera:** no puede aceptar otra mientras tenga una activa (RF-56).
- **Comisión pendiente de cobrar:** completó una carrera de $20.000 con $2.000 de saldo y el cobro
  falló; para aceptar otra cuenta como si tuviera $0 (RF-68) y ve el mensaje de recargar. Si esa era
  su primera carrera, ya cuenta como gastada.
- **Dos aceptaciones a la vez** (dos solicitudes, o la suya y una contraoferta que acepta un cliente):
  solo una lo asigna; la otra ve que ya no está disponible (RF-56).
- **Clientes con versiones viejas:** pueden ver en el mapa, hasta 30 minutos, a un conductor que ya
  no cumple el nivel de recibir (por ejemplo, el día de la entrada en vigor). Es solo visual: no
  puede quedar asignado. Riesgo aceptado.
- **Contraoferta enviada y saldo insuficiente al aceptarla el cliente:** se le informa que ese
  conductor ya no está disponible y su búsqueda sigue abierta.
- **El saldo baja con una solicitud en pantalla** (por ejemplo, un ajuste): la sigue viendo y le
  siguen llegando otras; al aceptar o contraofertar el servidor lo rechaza, ve el mensaje de RF-19
  con cuánto necesita y el botón para recargar, y la solicitud sigue disponible para los demás.
- **Conductor sin saldo suficiente en el mapa del cliente:** aparece como disponible aunque no pueda
  aceptar (decisión del usuario: "el conductor podrá tomarla si tiene los puntos mínimos"). El cliente
  puede ver conductores cerca y aun así esperar más. Riesgo aceptado.
- **Conductor que pierde el nivel de recibir** (lo pausan, lo deshabilitan, cambia la foto): sale
  del mapa del cliente en menos de 1 minuto (RF-65) y deja de leer solicitudes abiertas (RF-66).
- **Recarga mientras mira una solicitud:** cuando el servidor acredita, puede aceptarla sin reiniciar
  la app (RF-25), si sigue abierta.
- **El valor cambia con la solicitud en pantalla:** no se asigna y ve el nuevo (RF-55).
- **App cerrada durante el pago:** la recarga se acredita igual; al abrir se ve el saldo real.
- **Vuelve de Wompi diciendo "aprobado" pero el servidor no lo ha confirmado:** ve "en proceso".
- **Evento de Wompi perdido:** lo recupera la consulta de RF-51.
- **Pago aprobado horas después:** se acredita y se habilita si cumple RF-2.
- **Pago aprobado después de marcarse vencido a las 72 horas:** se acredita igual (RF-28).
- **Segunda transacción aprobada con la misma referencia:** no se acredita dos veces; la ve el
  administrador (RF-26).
- **Pagar desde una cuenta y reclamar en otra:** la recarga es de quien la inició.
- **Wompi cambia su tarifa:** el usuario cambia porcentaje y cargo fijo en el servidor (RF-62); los
  pagos ya creados conservan su monto (RF-47).
- **Recarga de $2.000:** paga $3.000 y casi un tercio se va en el costo de Wompi; el desglose lo
  muestra antes de pagar. Aceptado por el usuario (2026-12-22).
- **Versión que aún pide una recarga quitada** (por ejemplo, $50.000 desde una app de prueba
  anterior a este cambio): el servidor la rechaza y no crea el pago (RF-47).
- **Letra del sistema ampliada o teléfono pequeño:** la fila no corta el saldo ni el monto; si hace
  falta, la lista se desplaza (RF-69).
- **Carrera con valor cero, ausente o ilegible:** comisión de $0 y queda registrada para revisión.
- **Penalización por cancelar en ruta:** no cambia y no se cobra del saldo; la comisión no la cuenta
  (RF-8).
- **Cancelar o dejar "sin respuesta" para no pagar comisión**, o acordar por fuera: **riesgo
  aceptado** por el usuario. Se mantiene la pausa por cancelaciones que ya existe y se vigila al
  principio. Con RF-18, un conductor que nunca completa seguiría sin recargar.
- **Fecha de aceptación falsa desde una app modificada:** no cuenta; decide la hora del servidor
  (RF-63).
- **Conductor nuevo con cliente que ya viajó:** el cliente le paga el valor completo y no hay
  comisión (RF-10, RF-58).
- **La primera carrera del conductor es también la gratis del cliente:** no paga comisión, no recibe
  saldo, Ride le transfiere su parte al día siguiente y cuenta como su primera carrera: la siguiente
  ya paga comisión (RF-67 y 003).
- **Cliente nuevo con conductor que no es nuevo:** recibe la parte de Ride como saldo, sin comisión
  (003).
- **Conductor con carrera gratis del cliente y sin $2.000:** la recibe y la ve, pero no puede
  aceptarla ni contraofertar; no hay excepción, solo la da su propia primera carrera (RF-18).
- **Cuenta que es cliente y conductor:** el saldo solo limita el modo conductor.
- **Cuenta eliminada y registro nuevo:** es otra cuenta, con saldo $0 y sin activar ni validar. Puede
  repetir la primera carrera sin comisión: riesgo aceptado (RF-40 eliminado). El administrador puede
  pasar el saldo anterior con un ajuste si lo reclama.
- **Carrera en curso el día del cambio:** la termina y no paga comisión (RF-44).
- **Versión vieja:** ve la actualización obligatoria (RF-46). Si no la tiene, no puede quedar
  asignada; puede mostrar mensajes de membresía y enviar un comprobante que no da saldo ni activa. Un
  cliente con versión vieja tampoco puede aceptar una contraoferta si las reglas exigen la fecha del
  servidor (RF-63).
- **Wompi está caído:** no se puede recargar; quien tiene saldo sigue trabajando.

## Dependencias con otras specs
- **002 (identidad):** su aprobación es la activación de RF-1 y aporta la identidad de RF-2. La
  condición de RF-2 se comprueba en un solo lugar.
- **003 (primera carrera gratis del cliente):** usa el saldo de esta spec. Aquí se define el
  movimiento "abono por carrera gratis": máximo $10.000, uno por carrera, solo del servidor, y sin
  comisión en esa carrera. Ese abono no es dinero en efectivo (RF-6). Si la carrera es además la
  primera del conductor, no hay abono sino el pago por transferencia de RF-67, que la 003 detalla.
- **Orden:** 002 y 001 salen juntas, en la misma versión que retira la membresía. La 003 sale después
  y no puede encenderse antes.

## Orden de publicación
Lo hace el usuario:
1. Reglas y servidor nuevos que no cambian nada mientras no exista el instante de entrada en vigor
   (RF-64): hasta entonces sigue la membresía. Pagos en el ambiente de pruebas de Wompi.
2. Versión nueva aprobada en las dos tiendas, retenida sin publicar (lanzamiento manual).
3. Entrada en vigor, en una hora de poca demanda y con administradores disponibles, en este orden:
   a. el usuario activa la entrada en vigor y el servidor registra el instante con su hora;
   b. libera la versión en las dos tiendas;
   c. cuando la versión ya se puede descargar en las dos, sube la versión mínima requerida (RF-46).
   Entre a y c, las versiones viejas no pueden quedar asignadas (RF-37) y nadie está validado aún.
4. Pasar Wompi a producción cuando se haya probado (RF-53).
5. Después de que Apple apruebe la app con la recarga, encender los bonos (RF-24).

## Fuera de alcance
- Tarifas sugeridas del viaje (se hacen aparte).
- Reglas de la primera carrera gratis del cliente (003) y validación de identidad (002).
- Bonos en la primera versión (salen después, RF-24).
- Puntos o moneda propia: el saldo es en pesos.
- Saldo de bienvenida para el conductor nuevo.
- Deuda, tope de deuda o crédito al conductor.
- Retirar el saldo, pasarlo a otro conductor o devolverlo al cerrar la cuenta (se deja para luego).
- Devolución automática de pagos y contracargos: se resuelven a mano (RF-29, RF-30).
- Recargas de otro valor, automáticas o con tarjeta guardada.
- Cobrarle al cliente en la app o retener el dinero de la carrera.
- Porcentajes distintos o cambiar el 10 % (RF-14 eliminado).
- Aviso previo dentro de la app antes del cambio (RF-43 eliminado).
- Compensar a quien tiene membresía vigente: el usuario no lo ha decidido.
- Factura electrónica e impuestos (contador).
- Detectar carreras hechas por fuera de la app.
- Cambiar la penalización por cancelar en ruta o la pausa por cancelaciones.
- Borrar datos de membresías.
- `calificaciones_clientes`: hoy la lee cualquier cuenta con rol de conductor (`firestore.rules`,
  `match /calificaciones_clientes`), también sin validar. Riesgo conocido: expone solo el promedio
  del cliente, no sus datos de contacto. Se cierra en otra spec.

## Datos afectados
- **Nuevos, solo del servidor:** saldo, movimientos, pagos de Wompi (referencia, saldo, monto a
  pagar, identificador de transacción, estado), marca de primera carrera, marca de comisión cobrada
  por carrera, instante de entrada en vigor, configuración del costo de transacción y pagos por
  transferencia pendientes (RF-67). No pueden vivir en el perfil: él puede editarlo y borrarlo.
- **`usuarios`:** `membresia`, `membresiaVence`, `membresiaDias`, `membresiaInicio`, `servicioActivo`,
  `solicitudConductor`, `comprobanteUrl` y `comprobanteAt` no se borran ni se renombran, pero nada los
  usa para decidir. Al crear el documento, el dueño ya no puede ponerlos (RF-35).
- **`pagos_membresia`:** se conserva como historial.
- **`solicitudes`:** se leen `tarifa.total`, `ajustePenalizacion.valorOriginal`, conductor, estado y
  fecha de asignación. Cambia quién fija `'fecha de aceptacion conductor'` (hora del servidor,
  RF-63). No se prevén campos nuevos; si el plan los necesitara (por ejemplo, una marca de
  asignación propia del servidor), se pregunta antes.
- **`conductores_conectados`:** sin cambios de formato; cambia quién puede escribir (solo quien
  cumple el nivel de recibir de RF-2; el saldo no cuenta, RF-16) y el servidor borra la presencia de
  quien pierde ese nivel (RF-65).
- **`penalizaciones` y `sanciones_conductores`:** sin cambios.

## Requiere permiso expreso del usuario
Aprobar esta spec no lo autoriza; se pide en el plan, con el detalle.
1. Cambiar las reglas de Firestore: condición única de RF-2 y RF-37, envío de contraofertas (RF-17),
   cierre del hueco de RF-35, escritura en `conductores_conectados` con el nivel de recibir de RF-2
   (RF-16), lectura de solicitudes abiertas solo con ese nivel (RF-66) y fecha de asignación del
   servidor (RF-63).
2. Dejar sin uso los campos de membresía de `usuarios` y apagar `onMembresiaActivada`,
   `expirarMembresiasVencidas` y `recordarMembresias` (RF-57).
3. Que el servidor borre presencias de `conductores_conectados` (RF-65), y cualquier escritura sobre
   documentos existentes en la entrada en vigor, si el plan la necesitara (RF-41).
4. Wompi: secretos en el gestor de secretos de Firebase (los configura el usuario) y cualquier
   dependencia nueva. No se prevé ninguna: abrir el navegador ya se hace en la app.
5. Eliminar archivos de la membresía (pantallas de activación, membresías y comprobantes). Los datos
   no se borran.
6. Canales de notificación nuevos, si hicieran falta.
7. Subir la versión mínima requerida en Remote Config, que obliga a actualizar también a los clientes.
8. Publicar en el orden de arriba. Lo hace el usuario.

## Costos (consulta del 2026-12-21)
Wompi: 2,65 % + $700 + IVA del 19 %, leído en wompi.com/es/co/planes-tarifas/. Sin contar
retenciones. El costo lo paga el conductor (RF-61): Ride no lo asume.

| Saldo | Paga el conductor | Costo Wompi sobre lo pagado | Le queda a Ride | Con bono (después) |
|---|---|---|---|---|
| $2.000 | $3.000 | $928 | $2.072 | — |
| $5.000 | $6.100 | $1.025 | $5.075 | — |
| $10.000 | $11.200 | $1.186 | $10.014 | — |
| $15.000 | $16.400 | $1.350 | $15.050 | — |
| $20.000 | $21.600 | $1.514 | $20.086 por $20.000 de saldo | $21.000 de saldo |

- Lo que sobra por el redondeo (entre $14 y $86) queda para Ride.
- El bono no es un gasto inmediato: son comisiones que Ride no cobrará.
- La tarea programada de RF-51 no suma tareas: reemplaza a `expirarMembresiasVencidas`, que se apaga.
  Su costo se comprueba en el plan.

## Riesgos por comprobar
- **App Store y Google Play:** si permiten recargar este saldo con una pasarela externa en vez de sus
  compras integradas. Sin comprobar; puede cambiar el diseño, así que se resuelve antes de construir.
  La revisión de Apple también debe poder probar la recarga antes de la entrada en vigor (cuenta de
  prueba y ambiente de pruebas de Wompi): se resuelve en el plan.
- **Detalles de la API de Wompi** (firma del evento, consulta de la transacción, si una referencia
  puede pagarse dos veces, ambiente de pruebas): se verifican en el plan con la documentación actual.
- **Cobrar el costo de transacción al conductor:** confirmar con el contador o el abogado que se
  puede trasladar y cómo se factura.
- **Retenciones de Wompi:** si las hay, lo neto puede quedar por debajo del saldo; la fórmula de
  RF-61 no las cuenta.
- **Impuestos:** lo decide el contador, igual que las retenciones, y cómo se registran saldo, bonos,
  abonos y pagos por transferencia.
- **Saldo no retirable:** confirmar con un abogado si se puede negar la devolución de una recarga sin
  usar, sobre todo al eliminar la cuenta.
- **Datos de cuentas eliminadas:** confirmar con el abogado qué se puede conservar y cuánto tiempo,
  con el mismo criterio en las tres specs, y decirlo en la política de privacidad.
- **Membresías vigentes:** quien pagó días que no usará puede reclamar.
- **Sin conductores el día del cambio:** nadie recibe solicitudes hasta que un administrador lo
  apruebe. El usuario lo conoce y lo acepta ("para que todos sean igual"). Lo reducen elegir la hora y
  tener administradores revisando.
- **Requisitos de Wompi** para devoluciones y contracargos.

## Criterios de finalización
Con cuentas de prueba y el ambiente de pruebas de Wompi. Salvo que se diga otra cosa, el conductor ya
hizo su primera carrera y cumple lo demás de RF-2.

- [ ] CA-1 (RF-1 a RF-3): un conductor nuevo sin aprobar no recibe avisos de solicitudes, no aparece
      en el mapa del cliente y no puede aceptar ni contraofertar; en las pruebas de reglas su
      presencia y su lectura de solicitudes abiertas se rechazan. Tras la aprobación del administrador
      sí. Nadie le cobra ni le pide comprobante, y ninguna pantalla de la versión nueva habla de
      membresía.
- [ ] CA-2 (RF-7, RF-15): con saldo $10.000, una carrera de $6.000 descuenta $600 y deja $9.400. Una
      de $6.550 descuenta $655. Una de $6.555 descuenta $656.
- [ ] CA-3 (RF-7): una solicitud de $6.000 aceptada con contraoferta de $8.000 descuenta $800.
- [ ] CA-4 (RF-8): una carrera pactada en $10.000 descuenta $1.000 tanto si la penalización la sube a
      $11.000 como si la baja a $9.000 (se lee `ajustePenalizacion.valorOriginal`).
- [ ] CA-5 (RF-9, RF-13): el evento repetido descuenta una vez; un descuento que falló se aplica solo
      en el siguiente reintento, una vez; uno que falla 72 horas queda visible al administrador.
- [ ] CA-6 (RF-10, RF-18, RF-58 a RF-60): un conductor recién activado con saldo $0 ve, antes de
      aceptar su primera carrera, que no paga comisión y cobra el valor completo; completa una de
      $6.000 sin comisión; al terminar ve que debe recargar y llega a la pantalla de recarga, que
      explica el mínimo de $2.000. Sigue recibiendo solicitudes, pero no puede aceptarlas hasta
      recargar. Tras recargar $10.000, la siguiente de $6.000 deja $9.400. No recibe ningún saldo de
      bienvenida.
- [ ] CA-7 (RF-10): un conductor que ya trabajaba no paga comisión en su primera carrera desde el
      cambio y sí en la segunda.
- [ ] CA-8 (RF-11): cancelada o sin respuesta: saldo igual y la primera carrera sigue disponible.
- [ ] CA-9: eliminado (era de RF-14).
- [ ] CA-10 (RF-2, RF-16, RF-17): con $1.999 recibe el aviso y ve la solicitud, y aparece en el mapa
      del cliente; en las pruebas de reglas su presencia en `conductores_conectados` y su lectura de
      solicitudes abiertas se permiten, y su aceptación y su contraoferta son rechazadas. Con $2.000
      se aceptan.
- [ ] CA-11 (RF-17, RF-19): en las pruebas de reglas, con $2.000 y una carrera de $25.000 se rechaza
      enviar la contraoferta y la asignación por aceptación propia y por contraoferta aceptada por el
      cliente; con $2.500 se permite en todos los casos. Con $1.999 se rechaza en cualquier carrera.
- [ ] CA-12 (RF-19): con $2.000 puede aceptar una de $20.000 y queda en $0; en una de $25.000 la app
      dice que necesita $2.500 y ofrece recargar.
- [ ] CA-13 (RF-20): con $2.300 completa una de $6.000, la termina normal y queda en $1.700; al
      recargar $10.000 queda en $11.700.
- [ ] CA-14 (RF-21): si se fuerza una comisión de $2.500 con $2.000, el saldo queda en $0 y quedan
      registrados $500 asumidos por Ride.
- [ ] CA-15 (RF-19, RF-22, RF-23): con menos de $2.000 ve en su inicio el aviso fijo de que no podrá
      aceptar sin recargar, sin decir que dejará de recibir; al tocar aceptar o contraofertar ve el
      mensaje con el texto aprobado y el botón de recargar; y puede usar cuenta, historial, soporte y
      modo cliente.
- [ ] CA-16 (RF-24, RF-25, RF-47, RF-48, RF-61): desde $0, las recargas de $2.000, $5.000, $10.000,
      $15.000 y $20.000 muestran "Saldo $2.000 + costo de transacción $1.000 = $3.000",
      "$5.000 + $1.100 = $6.100", "$10.000 + $1.200 = $11.200", "$15.000 + $1.400 = $16.400" y
      "$20.000 + $1.600 = $21.600"; el pago se abre en el navegador por ese monto, deja $2.000,
      $5.000, $10.000, $15.000 y $20.000 de saldo, le avisa al conductor y puede volver a aceptar
      solicitudes en menos de 1 minuto, sin reiniciar la app. No se ofrece ni se acepta la de $50.000.
- [ ] CA-44 (RF-69): en "Mi saldo" se ven las cinco filas ("$10.000 · pagas $11.200") sin desplazar
      en un teléfono grande; la elegida está resaltada, el desglose solo sale para ella junto a
      Pagar, y al elegir otra cambian el desglose y el monto del botón. En teléfono pequeño y con la
      letra ampliada nada se corta.
- [ ] CA-17 (RF-26, RF-49): el mismo evento de $20.000 dos veces suma $20.000; dos pagos distintos de
      $20.000 suman $40.000; una segunda transacción aprobada con la misma referencia no suma y el
      administrador la ve marcada; un evento con firma inválida no suma nada.
- [ ] CA-18 (RF-27, RF-28, RF-50): pendiente y rechazada no cambian el saldo; volver a la app con la
      dirección de regreso de un pago no aprobado no suma nada; una pendiente aprobada con la app
      cerrada se acredita; un pago marcado vencido a las 72 horas cuya aprobación llega después se
      acredita una vez.
- [ ] CA-19 (RF-29, RF-30): un pago confirmado por un monto distinto del monto a pagar, o revertido,
      no cambia el saldo y el administrador lo ve marcado.
- [ ] CA-20 (RF-51): con el evento bloqueado, un pago aprobado se acredita en la siguiente consulta
      (máximo 30 minutos), una sola vez; uno sin aprobar pasa a vencido a las 72 horas y el
      administrador lo ve.
- [ ] CA-21 (RF-4, RF-5, RF-31, RF-32, RF-36): conductor y administrador ven el mismo saldo, que es la
      suma de los movimientos; otro conductor no puede leerlo.
- [ ] CA-22 (RF-33): un ajuste sin motivo o hecho por alguien que no es administrador se rechaza.
- [ ] CA-23 (RF-34, RF-35): en las pruebas de reglas, el conductor no puede escribir saldo,
      movimientos, recargas, marcas, instante de entrada en vigor ni pagos por transferencia, ni crear
      su perfil con `membresia`, `membresiaVence` u otro campo que solo pone un administrador; borrar
      y recrear el perfil no lo activa.
- [ ] CA-24 (RF-37): en las pruebas de reglas se rechazan: el dueño pasando una solicitud abierta a
      `en ruta`, `completado` o `en espera`; el dueño poniendo un conductor que no ofertó o con un valor
      distinto al de su contraoferta vigente; el dueño pasando a `completado` una carrera asignada o en
      ruta; el conductor asignado completando desde `asignado`; el cliente escribiendo `sin
      respuesta`; el conductor escribiendo `sin respuesta` fuera de `en espera`; cancelar con
      `cancelledBy` a nombre del otro; cualquier escritura con `assigned` u otra variante. Se permiten
      los pasos y cancelaciones que usa la app.
- [ ] CA-25 (RF-38, RF-39): eliminar la cuenta con $5.000 muestra la advertencia; borrar solo el
      perfil y recrearlo con la misma cuenta conserva los $5.000 y no repite la primera carrera; una
      cuenta nueva empieza en $0.
- [ ] CA-26 (RF-41, RF-44 a RF-46, RF-57, RF-64): el instante lo registra el servidor y la app no puede
      escribirlo. El día del cambio se prueban un conductor con membresía vigente (deja de recibir y
      sale del mapa en menos de 1 minuto hasta que lo aprueban), uno deshabilitado (sigue sin
      recibir), uno con una carrera asignada antes del cambio (la termina, no paga comisión y conserva
      su primera carrera) y uno con la versión anterior (ve la actualización obligatoria). Escribir
      `membresia: 'activa'` desde la versión vieja del administrador no activa, no da saldo ni envía
      aviso. Los pagos de membresía se siguen viendo. No se escribe en los documentos existentes de
      `usuarios`.
- [ ] CA-27 (RF-6): antes de pagar se lee que el saldo no se retira.
- [ ] CA-28 (RF-2, RF-12): la carrera gratis de un cliente no cobra comisión; con $1.999 y la primera
      carrera ya hecha no se puede aceptar, y con $2.000 sí (se prueba con la 003).
- [ ] CA-29: pantallas revisadas en teléfono pequeño, grande y tablet, en claro y oscuro.
- [ ] CA-30: flujo completo con dos teléfonos: aprobación, primera carrera con su mensaje, aviso de
      recargar, recarga con desglose, segunda carrera con comisión, bajar del mínimo y seguir
      recibiendo y apareciendo en el mapa, intentar aceptar y ver el mensaje, recargar y aceptar una
      solicitud nueva.
- [ ] CA-31: el análisis y todas las pruebas de la app, las funciones y las reglas pasan.
- [ ] CA-32: quedan comprobadas por escrito la regla de Apple y Google, la tarifa de Wompi y si una
      referencia de Wompi puede pagarse dos veces.
- [ ] CA-33 (RF-54): un conductor sin activar no puede iniciar una recarga; un pago aprobado tras
      deshabilitar la cuenta se acredita; uno de una cuenta eliminada queda para revisión manual.
- [ ] CA-34 (RF-55, RF-56, RF-2, RF-68): si el cliente cambia la oferta mientras el conductor la mira,
      aceptar no asigna y muestra el valor nuevo. En las pruebas se rechazan aceptar y enviar una
      contraoferta de un conductor no validado, en pausa, deshabilitado o con otra carrera activa.
      Dos aceptaciones simultáneas del mismo conductor (dos solicitudes, o una propia y una
      contraoferta aceptada por un cliente) dejan una sola asignada. Con una comisión completada y
      sin cobrar, el saldo disponible ya la descuenta y la primera carrera cuenta como gastada.
- [ ] CA-35 (RF-52, RF-53): ninguna llave privada ni secreto de Wompi está en la app ni en git; pasar
      a producción no exige publicar la app.
- [ ] CA-36 (RF-25): al acreditarse una recarga el conductor recibe un aviso con el saldo nuevo, con la
      app abierta y cerrada.
- [ ] CA-37 (RF-32): el administrador ve, para un conductor de prueba, saldo, movimientos, recargas con
      sus marcas (RF-26, RF-29, RF-30, RF-51, RF-54), si puede recibir y si puede aceptar, y coinciden
      con lo que pasa en la app del conductor.
- [ ] CA-38 (RF-33): un administrador suma $3.000 con motivo y otro resta $5.000 a un saldo de $2.000:
      el primero deja el saldo +$3.000; el segundo lo deja en $0. Los dos quedan con quién y cuándo.
- [ ] CA-39 (RF-47, RF-62): una app modificada que pide una recarga de otro monto o envía su propio
      monto o firma no cambia el pago creado; cambiar porcentaje o cargo fijo en el servidor cambia el
      monto de las recargas nuevas sin publicar la app y no el de las ya creadas.
- [ ] CA-40 (RF-63): en las pruebas de reglas, asignar con una `'fecha de aceptacion conductor'`
      distinta de la hora del servidor se rechaza, por aceptación y por contraoferta, y cambiarla
      después también (o, si el plan usa una marca propia del servidor, ninguna app puede escribirla).
      Una carrera asignada con fecha falsa antigua no evita la comisión.
- [ ] CA-41 (RF-65): pausar, deshabilitar o dejar sin validar a un conductor conectado lo quita del
      mapa del cliente y del reparto en menos de 1 minuto; quedarse sin saldo no lo quita.
- [ ] CA-42 (RF-66): en las pruebas de reglas, la lectura de solicitudes abiertas se rechaza a un
      conductor sin activar, sin validar, en pausa, deshabilitado o con foto pendiente, y a un cliente
      que se puso rol de conductor; se permite a uno validado con saldo $0.
- [ ] CA-43 (RF-67): la primera carrera de un conductor, gratis para un cliente nuevo, no cambia su
      saldo, no cobra comisión, gasta su primera carrera y deja un pago por transferencia pendiente
      con el valor que cubre Ride (se prueba con la 003).
