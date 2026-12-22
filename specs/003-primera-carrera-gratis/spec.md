# 003 — Primera carrera gratis para el cliente
Estado: aprobada, 2026-12-21

La aprobación del usuario confirmó todas las interpretaciones y propuestas que antes iban marcadas.
Se planifica después de la salida conjunta de la 001 y la 002.

## Problema y objetivo
Un cliente nuevo no tiene motivo para probar Ride antes que otra opción.

Objetivo: que su primera carrera sea gratis hasta $10.000. Ride cubre esa parte y se la
entrega al conductor como saldo en Ride, el mismo saldo prepago con el que paga las comisiones
(spec 001). Lo que pase de $10.000 se lo paga el cliente al conductor. Desde la segunda
carrera, el cliente paga normal.

Excepción (decisión del usuario): si es también la primera carrera **del conductor**, Ride no le da
saldo: un administrador le transfiere a mano la parte de Ride al día siguiente, a la cuenta que
registró en su perfil (RF-33 a RF-38).

La primera carrera del conductor sin comisión, y lo que pasa cuando el conductor es nuevo y el
cliente no (el cliente le paga el valor completo, sin comisión), se especifican en la 001 (RF-10,
RF-18 y RF-58), no aquí.

## Quién lo usa
- **Cliente:** sabe antes de pedir si es gratis y cuánto le toca pagar.
- **Conductor:** sabe antes de aceptar cuánto cobra al cliente y cuánto recibe como saldo o, si es su
  primera carrera, cuánto se le transfiere y cuándo.
- **Administrador:** ve en el saldo del conductor qué carrera gratis originó cada abono (con la
  consulta de la 001), y ve y marca como pagadas las transferencias pendientes (RF-36, RF-37).

## Cuentas de la carrera gratis
Valor de la carrera = el valor pactado de la 001: `tarifa.total` (o
`ajustePenalizacion.valorOriginal` si existe), el precio al asignar el conductor, incluida la
contraoferta y sin penalización.
- Parte de Ride: el valor de la carrera, máximo $10.000.
- Parte del cliente: lo que pase de $10.000.
- Comisión: $0.

| Caso | Valor | Paga el cliente al conductor | Saldo que recibe el conductor | Comisión |
|---|---|---|---|---|
| A | $8.000 | $0 | $8.000 | $0 |
| B | $10.000 | $0 | $10.000 | $0 |
| C | $14.000 | $4.000 | $10.000 | $0 |
| D: el cliente ofrece $8.000 y acepta una contraoferta de $14.000 | $14.000 | $4.000 | $10.000 | $0 |
| E: como C, pero es la primera carrera del conductor | $14.000 | $4.000 | $0 (se le transfieren $10.000 al día siguiente) | $0 |

Penalización por cancelar en ruta: en una carrera gratis no se aplica; la que se deba queda pendiente
para la siguiente carrera de quien la debe (RF-32). Los antiguos casos E a H se quitaron por
simplificación; el caso E actual es nuevo.

## Requisitos funcionales

### Quién tiene el beneficio
- RF-1: El sistema DEBE dar el beneficio al cliente que no tiene ninguna carrera completada como
  cliente, contando las anteriores al lanzamiento. Quien se registró antes y nunca completó una
  carrera también lo tiene.
- RF-2: El sistema DEBE dar el beneficio una sola vez por cliente. El control es por el número de
  teléfono comprobado en RF-3 y también por cuenta: si el número o la cuenta ya lo usaron, no hay
  beneficio.
- RF-3: CUANDO un cliente va a usar el beneficio, el sistema DEBE tener su número comprobado antes de
  reservarlo. SI la cuenta ya entró con código por SMS, ENTONCES ese número ya está comprobado y no se
  pide otro código. SI no, ENTONCES se comprueba con un código por SMS, una sola vez, aunque el
  beneficio se le devuelva, y solo a quien vaya a usarlo. SI no lo completa, ENTONCES puede pedir la
  carrera pagando normal.
- RF-4: El servidor DEBE decidir y registrar quién tiene el beneficio, su reserva, su uso y su
  valor. La app solo los muestra; no basta con que ella lo diga.
- RF-5: El registro del uso DEBE conservarse aunque el cliente cambie su número, borre su perfil
  o elimine su cuenta y cree otra.

### Pedir la carrera
- RF-6: MIENTRAS el cliente tiene el beneficio, el sistema DEBE mostrarle antes de pedir que es
  gratis hasta $10.000 y cuánto le toca pagar con el valor elegido. Si aún no tiene su número
  comprobado, DEBE decirle que es necesario para que sea gratis.
- RF-7: CUANDO el cliente pide la carrera, el sistema DEBE reservar el beneficio para esa
  solicitud y fijarlo antes de que un conductor pueda verla.
- RF-8: SI el servidor no puede confirmar el beneficio, ENTONCES el sistema DEBE decírselo al
  cliente y dejarlo reintentar o pedir pagando normal. Nunca se crea como gratis sin confirmar,
  ni se cobra normal sin avisarle.
- RF-9: MIENTRAS el beneficio está reservado para una solicitud, el sistema NO DEBE aplicarlo a
  otra del mismo cliente; la otra se muestra y se cobra normal desde el principio.
- RF-10: CUANDO cambia el valor antes de asignar conductor (nueva oferta o contraoferta), el
  sistema DEBE recalcular las dos partes y mostrárselas al cliente antes de que acepte. La parte
  de Ride nunca pasa de $10.000. SI el valor cambió entre lo que vio el conductor y su aceptación,
  ENTONCES no se asigna y el conductor ve el valor y el reparto nuevos (RF-55 de la 001).

### Aceptar y cobrar
- RF-11: ANTES de que el conductor acepte o contraoferte, el sistema DEBE mostrarle el valor,
  cuánto cobra al cliente, cuánto recibe como saldo y que ese saldo solo sirve para pagar
  comisiones y no se retira en efectivo. SI es su primera
  carrera, ENTONCES en vez del saldo le muestra lo de RF-34.
- RF-12: El conductor DEBE poder no tomar una carrera gratis sin ninguna consecuencia, igual que
  cualquier otra.
- RF-13: MIENTRAS la carrera está en curso y al terminarla, el sistema DEBE mostrar el mismo
  reparto a los dos, con "Cobra" y "Paga" referidos solo a la parte del cliente. Ninguna pantalla
  ni aviso puede decirle al conductor que cobre el valor completo, tampoco el mensaje de conductor
  nuevo de la 001 (RF-58).
- RF-14: SI la parte del cliente es $0, ENTONCES el sistema DEBE decir "No cobres nada" al
  conductor y "No pagas nada" al cliente, sin pedirle un medio de pago. SI es mayor que $0, el
  medio de pago elegido vale solo para esa parte. SI pasa de $0 por una contraoferta y el cliente no
  había elegido medio de pago, ENTONCES el sistema DEBE pedírselo antes de aceptarla.
- RF-15: CUANDO se asigna un conductor, el sistema NO DEBE retirar el beneficio de esa carrera, ni
  aunque se apague el beneficio (RF-28) o se complete otra carrera del cliente.
- RF-32: ver "Penalización" al final.

### Al completar
- RF-16: CUANDO una carrera gratis se completa, el servidor DEBE abonar la parte de Ride al saldo
  del conductor, como el movimiento "abono por carrera gratis" de la 001 (RF-5), que identifica la
  carrera, y dar el beneficio por usado. SI es la primera carrera del conductor, ENTONCES no hay
  abono: rige RF-33.
- RF-17: El sistema DEBE hacer el abono como máximo una vez por carrera, aunque el cierre se
  procese más de una vez. El control es por carrera y va en la misma operación que suma el saldo.
- RF-18: SI el abono falla, ENTONCES el servidor DEBE reintentarlo solo, con el mismo plazo que la
  comisión (RF-13 de la 001: al menos cada 30 minutos durante 72 horas), sin perderlo ni duplicarlo,
  y mostrarlo al conductor "en proceso" mientras tanto. Pasado el plazo, queda visible al
  administrador.
- RF-19: El sistema NO DEBE cobrar comisión por una carrera gratis, aunque no sea la primera del
  conductor, tampoco por la parte que paga el cliente (RF-12 de la 001).
- RF-20: El saldo recibido DEBE servir solo para pagar comisiones y no se puede retirar en
  efectivo. Cuenta para el saldo exigido de la 001 y no
  está sujeto al mínimo ni al máximo de las recargas.
- RF-21: CUANDO se hace el abono, el sistema DEBE mostrarle al conductor el monto, la carrera y
  su saldo nuevo.
- RF-22: El detalle del viaje, en el historial de los dos, DEBE mostrar qué parte cubrió Ride (y, al
  conductor, si se pagó por saldo o por transferencia y si la transferencia está pendiente o
  pagada). Las ganancias del conductor siguen sumando el valor completo de la carrera, sin separar.

### Si no se completa
- RF-23: SI la carrera gratis termina cancelada o sin respuesta, ENTONCES el sistema NO DEBE
  abonar saldo ni crear un pago por transferencia. El conductor recibe solo la penalización que ya
  existe, si corresponde.
- RF-24: SI termina antes de pasar a "en ruta", sin importar quién cancele, o la cancela el conductor
  o el servidor en cualquier momento, incluso en ruta, ENTONCES el sistema DEBE devolverle el
  beneficio al cliente, salvo que para entonces el cliente ya tenga otra carrera completada (por
  ejemplo, una gratis programada que se cancela después de completar una inmediata): en ese caso lo
  pierde, porque ya no sería su primera carrera. Hoy el servidor solo cancela solicitudes en
  `buscando` o `programada`; si alguna vez cancela en ruta, cuenta como no culpa del cliente.
- RF-25: SI la cancela el cliente con la carrera en ruta, con o sin un motivo exento, ENTONCES el
  sistema DEBE dar el beneficio por usado y avisárselo antes de que confirme la cancelación.

### Contra el abuso
- RF-26: El sistema NO DEBE permitir que una misma cuenta sea cliente y conductor de una carrera
  gratis. No se compara el teléfono del conductor: no está comprobado y él lo edita.
- RF-27: eliminado (revisión: la marca de "en ruta" la escribe el propio conductor y el código de
  recogida lo genera y valida su app, así que no prueba nada. El orden de los estados ya lo impone
  RF-37 de la 001; el acuerdo entre conductor y cliente queda como riesgo aceptado).
- RF-28: El sistema DEBE permitir dejar de ofrecer el beneficio sin publicar una versión nueva de
  la app. Las carreras gratis ya pedidas se respetan.

### Versiones viejas de la app
- RF-29: SI el cliente pide desde una versión que no muestra el beneficio, ENTONCES el sistema NO
  DEBE aplicarlo; la carrera es normal. Conserva el beneficio solo hasta completar esa carrera,
  porque desde entonces ya no es la primera.
- RF-30: El servidor DEBE impedir que un conductor con una versión que no muestra el reparto acepte
  una carrera gratis o envíe una contraoferta en ella: su app le diría que cobre el valor completo.
  Las demás carreras las puede tomar si cumple la condición de la 001 (RF-2). Se le pide actualizar.

### Comprobación del número
- RF-31: SI el código no llega, vence o es incorrecto, ENTONCES el sistema DEBE explicarlo y dejarle
  corregir el número, pedir otro código (máximo 3 envíos por número cada 24 horas) o seguir pagando
  normal. SI el número ya está vinculado a otra cuenta de Ride, ENTONCES el sistema DEBE decirle que
  ese número ya se usó en otra cuenta, no darle el beneficio y dejarlo pedir pagando normal. El
  límite existe porque cada mensaje cuesta.

### Penalización
- RF-32: SI el cliente o el conductor debe la penalización por cancelar en ruta, ENTONCES el sistema
  NO DEBE aplicarla en una carrera gratis: queda pendiente para la siguiente carrera de quien la debe.
  La carrera gratis se reparte como en la tabla.

### Conductor nuevo con cliente nuevo (decisión del usuario)
- RF-33: CUANDO se completa una carrera gratis que es también la primera carrera del conductor, el
  sistema NO DEBE abonarle saldo ni cobrarle comisión, DEBE gastar su primera carrera y DEBE dejar un
  pago por transferencia pendiente con la parte de Ride (hasta $10.000), según RF-67 de la 001. Un
  administrador se la transfiere a mano al día siguiente, a la cuenta registrada en su perfil. El
  cliente paga al conductor solo lo que pase de $10.000, como en cualquier carrera gratis.
- RF-34: ANTES de que el conductor acepte o contraoferte esa carrera, el sistema DEBE decirle cuánto
  cobra al cliente y que Ride le pagará la parte de Ride al día siguiente en la cuenta registrada en
  su perfil. SI no tiene cuenta registrada, ENTONCES DEBE decírselo y ofrecerle registrarla, sin
  impedirle aceptar.
- RF-35: El sistema DEBE permitir que el conductor registre y edite en su perfil una cuenta para
  recibir pagos: Nequi (número) o cuenta bancaria (banco, tipo y número). Solo la leen él y los
  administradores. Es un dato nuevo en `usuarios` **(requiere permiso)**.
- RF-36: El sistema DEBE mostrarle al administrador la lista de pagos por transferencia pendientes,
  del más antiguo al más reciente, con conductor, carrera, fecha, valor y la cuenta registrada, y
  marcar los que no tienen cuenta.
- RF-37: CUANDO un administrador marca un pago como pagado, el servidor DEBE registrar quién, cuándo
  y a qué cuenta, y avisarle al conductor. Solo un administrador puede marcarlo, una sola vez: si dos
  lo marcan a la vez, vale la primera y el segundo ve que ya se pagó. Un pago marcado no se desmarca
  desde la app.
- RF-38: SI el conductor no tiene cuenta registrada cuando se completa la carrera, ENTONCES el pago
  queda pendiente y el sistema DEBE pedirle que la registre (aviso y en su cuenta) hasta que lo haga;
  desde entonces el administrador lo ve listo para pagar.
- RF-39: SI la cuenta del conductor está deshabilitada o eliminada cuando el pago está pendiente,
  ENTONCES el sistema DEBE dejarlo retenido, marcado así en la lista del administrador, hasta que un
  administrador lo revise y decida si lo paga. No se paga ni se cancela solo.

## Textos que ve cada uno
Los montos son del caso C ($14.000), del caso A ($8.000) y del caso E ($14.000, conductor nuevo). La
redacción puede ajustarse; los datos no.

| Momento | Cliente | Conductor |
|---|---|---|
| Antes de pedir o aceptar, C | "Tu primera carrera: Ride paga $10.000 y tú pagas $4.000 al conductor" | "Cobra $4.000 al cliente. Ride te abona $10.000 de saldo" |
| Antes de pedir o aceptar, A | "Tu primera carrera es gratis. No pagas nada" | "No cobres nada al cliente. Ride te abona $8.000 de saldo" |
| Antes de aceptar, E | igual que C | "Cobra $4.000 al cliente. Por ser tu primera carrera, Ride te paga $10.000 mañana en tu cuenta registrada" |
| Siempre junto al saldo | — | "El saldo paga tus comisiones. No se retira en efectivo. Esta carrera no paga comisión" |
| Al terminar, C | "Paga $4.000 al conductor" | "Cobra solo $4.000" |
| Al terminar, A | "No pagas nada" | "No cobres nada" |
| Al pagarse la transferencia, E | — | "Ride te pagó $10.000 en tu cuenta" |

## Casos límite
- **Sin red al pedir:** no se confirma el beneficio ni se crea la solicitud (RF-8).
- **Sin red al terminar:** el abono o el pago pendiente se crea cuando el cierre llega al servidor.
- **App cerrada:** al abrirla de nuevo, los dos ven el mismo reparto.
- **Clientes que ya viajaron antes del lanzamiento:** no tienen beneficio.
- **Búsqueda cancelada o vencida:** el beneficio vuelve (RF-24). No depende de que el documento de la
  solicitud siga existiendo, porque las canceladas se borran a los 30 minutos.
- **Carrera programada y otra inmediata:** hoy se permite una de cada una. El beneficio es de la
  que se pidió primero; la otra se cobra normal.
- **La carrera normal se completa antes que la gratis reservada:** la reservada sigue gratis si se
  completa, porque así se le prometió. Si se cancela, el beneficio se pierde (RF-24).
- **Dos solicitudes desde dos teléfonos a la vez:** solo una reserva el beneficio.
- **Dos cuentas con el mismo número a la vez:** solo la primera reserva.
- **Número ya vinculado a otra cuenta:** no hay beneficio en esta (RF-31).
- **Contraoferta para cobrarle más a Ride:** el tope limita el costo a $10.000 por cliente. Hasta
  ese tope, al cliente le da igual aceptar un valor mayor. Riesgo aceptado, sin más control.
- **Acuerdo entre conductor y cliente:** un viaje falso con otra cuenta da hasta $10.000 de saldo, o
  hasta $10.000 en dinero si es la primera carrera del conductor (RF-33). RF-2, RF-3 y RF-26 lo
  dificultan; no lo eliminan. **Riesgo aceptado** (RF-27 eliminado).
- **Conductor que elimina su cuenta y se registra de nuevo, con un cliente nuevo cómplice:** su
  cuenta nueva tiene otra vez primera carrera, así que una carrera gratis falsa le da hasta $10.000
  en dinero por transferencia. **Riesgo aceptado** (decisión del usuario, 2026-12-21): el
  administrador revisa la carrera y la cuenta antes de transferir.
- **Cuenta del conductor deshabilitada o eliminada con una transferencia pendiente:** queda retenida
  hasta que un administrador la revise (RF-39).
- **Varias cuentas de una persona:** cada número distinto podría obtener el beneficio.
- **Cuenta eliminada y creada otra vez:** es una cuenta nueva, aunque use el mismo Google o Apple.
  No recupera el beneficio con el mismo número (RF-5). Si viajó antes del lanzamiento, eliminó la
  cuenta y crea otra, puede obtenerlo una vez: no hay un número comprobado con qué compararlo.
- **Número reciclado por el operador:** el nuevo dueño no tendrá el beneficio. Se atiende por
  soporte; no se crea una herramienta.
- **Un conductor que usa el modo cliente:** tiene el beneficio si nunca completó una carrera como
  cliente. Las que hizo como conductor no cuentan.
- **Penalización pendiente:** no se aplica en la carrera gratis y sigue pendiente (RF-32).
- **La carrera gratis también es la primera del conductor:** no paga comisión, no recibe saldo, se
  le transfiere la parte de Ride al día siguiente y cuenta como su primera carrera: la siguiente ya
  paga comisión y exige saldo (RF-33, igual en la 001).
- **Conductor nuevo con cliente que ya viajó:** no es carrera gratis; el cliente le paga el valor
  completo y no hay comisión (001, RF-10 y RF-58).
- **Cliente nuevo con conductor que no es nuevo:** la parte de Ride va como saldo, sin comisión
  (RF-16).
- **Conductor nuevo sin cuenta registrada:** puede aceptar; el pago queda pendiente hasta que la
  registre (RF-38).
- **Cambia la cuenta antes de que le paguen:** el administrador ve la cuenta vigente al pagar y el
  pago guarda a cuál se hizo (RF-37).
- **El administrador no paga al día siguiente:** el pago sigue en la lista con su antigüedad; no hay
  pago automático.
- **Conductor por debajo de $2.000:** recibe y ve las carreras gratis, pero no puede aceptarlas ni
  contraofertar aunque su comisión sea $0; ve el mensaje para recargar de la 001
  (RF-19). La única excepción es su propia primera carrera (RF-10 y RF-18 de la 001).
- **Conductores con versión vieja ven la solicitud gratis pero no pueden tomarla** (RF-30): el
  cliente nuevo puede esperar más. Riesgo aceptado; se reduce subiendo la versión mínima requerida.
- **Valor $0 o ausente:** no se abona nada y queda para revisión.
- **El conductor cobra de más:** el cliente lo reporta con lo que ya existe. No hay devolución
  automática.

## Fuera de alcance
- La primera carrera del conductor sin comisión, las recargas y el saldo exigido (spec 001).
- Retirar el saldo o pagarle al conductor en efectivo o por transferencia, salvo el pago de RF-33.
- Pagar la transferencia de RF-33 automáticamente o desde la app: la hace un administrador por fuera.
- Que el cliente pague a Ride dentro de la app.
- Códigos de promoción, referidos, segunda carrera con descuento u otros topes.
- Una pantalla del administrador para el beneficio, sus costos o sus abusos (sí la lista de pagos
  pendientes de RF-36).
- Detección automática de fraude, bloqueo por dispositivo o revisión de identidad del cliente.
- Comprobar que la cuenta registrada es del conductor.
- Comprobar en el servidor el código de recogida (RF-27 eliminado).
- Separar en "Mis ganancias" lo cobrado de lo recibido como saldo (RF-22).
- Cambiar las reglas de penalización o los motivos exentos, salvo que no se aplican en una carrera
  gratis (RF-32).
- Cambiar las tarifas sugeridas (se hacen aparte).
- Obligar a todos los usuarios actuales a comprobar su número.

## Datos afectados
- **Nuevo, solo del servidor:** registro del beneficio por número y por cuenta, con su estado
  (reservado o usado) y la carrera; pagos por transferencia (conductor, carrera, valor, estado, y al
  pagarse quién, cuándo y a qué cuenta). No pueden vivir en `usuarios`: el dueño puede editar y
  borrar su perfil.
- **`solicitudes`:** se necesita un dato nuevo para el reparto (parte de Ride y parte del
  cliente), que solo escribe el servidor. Las claves de precio actuales conservan su nombre y su
  significado: el valor completo de la carrera.
- **Saldo y movimientos de la 001:** se usa su movimiento "abono por carrera gratis" (RF-5).
- **`usuarios`:** campo nuevo con la cuenta de pago del conductor (RF-35), que escribe él y leen él y
  los administradores (hoy `usuarios` ya solo lo leen el dueño y los administradores,
  `firestore.rules`). `telefono` es texto que el usuario escribe y edita; no sirve como número
  comprobado.
- **`penalizaciones` y `pagos_membresia`:** sin cambios de formato.
- **Dato personal:** el registro por número sobrevive a la eliminación de la cuenta. Se guarda lo
  mínimo, y hay que decirlo en la política de privacidad, igual que la cuenta de pago. El plazo lo
  confirma un abogado, con el mismo criterio que en la 001 y la 002.

## Requiere permiso expreso del usuario
Aprobar esta spec no lo autoriza; se pide en el plan, con el detalle.
1. Agregar el reparto al formato de `solicitudes`.
2. Agregar la cuenta de pago del conductor al formato de `usuarios` (RF-35).
3. Cambiar las reglas de Firestore. Hoy el cliente puede agregar cualquier campo nuevo a su
   propia solicitud; el reparto debe quedar protegido al crear y al actualizar. También la lectura
   de solicitudes abiertas solo con el nivel de recibir (RF-66 de la 001) y los pagos por
   transferencia, que solo escribe el servidor.
4. Activar el servicio de SMS en Firebase, su costo por mensaje y la configuración nativa que pueda
   necesitar. La app no tiene hoy ese paso para cuentas que no entraron con SMS.
5. Conservar un dato del número después de eliminar la cuenta y ajustar la política de
   privacidad.
6. Dependencias nuevas, si hicieran falta. No se prevé ninguna.
7. Cambiar cómo se aplica la penalización en una carrera gratis (RF-32).
8. Canal de notificación nuevo para el aviso de pago, solo si los actuales no sirven.
9. Publicar: después de la salida conjunta de la 002 y la 001, primero servidor y reglas, después la
   app, y al final encender el beneficio. Lo hace el usuario.

## Dependencias con otras specs
- **Orden:** 002 y 001 salen juntas; la 003 después. No se puede encender antes que la 001: sin
  saldo ni comisiones, el conductor recibiría algo que no puede usar.
- **001:** aporta el saldo, el movimiento "abono por carrera gratis" hecho solo por el servidor
  (RF-5), la carrera sin comisión (RF-12), el reintento (RF-13), la regla de valor cambiado (RF-55),
  el orden de estados (RF-37), la primera carrera del conductor (RF-10, RF-18, RF-58) y el pago por
  transferencia pendiente (RF-67).
- **Condición única, igual en 001 (RF-2), 002 (RF-1) y aquí:**
  - Puede recibir y aparecer: activado por un administrador al aprobar su identidad, sin cambio de
    foto pendiente, no deshabilitado y sin pausa. Solo así lee las solicitudes abiertas y aparece en
    el mapa. El saldo no cuenta.
  - Puede aceptar o contraofertar: lo anterior, sin otra carrera activa y con el saldo exigido (el
    mayor entre $2.000 y la comisión), salvo en su primera carrera sin comisión, que omite solo el
    saldo, nunca lo demás. En una carrera gratis la comisión es $0, así que se exigen $2.000.

## Riesgos
- **Rechazo de los conductores.** En el caso A hacen el viaje, ponen la gasolina y no reciben
  efectivo. Si lo ignoran, el cliente nuevo espera más en su primera carrera.
- **Costo.** Hasta $10.000 de comisiones futuras por cliente, o $10.000 en dinero si el conductor es
  nuevo. No hay un tope total; RF-28 permite parar.
- **Transferencias a mano:** errores de cuenta o de monto, costo de cada transferencia y retrasos si
  ningún administrador paga; no hay forma de comprobar que la cuenta es del conductor.
- **Acuerdo entre conductor y cliente** (ver "Casos límite"): riesgo aceptado. Con conductor nuevo
  sale en dinero, no en saldo.
- **Carreras en carro.** Con las tarifas nuevas, que se cambian aparte, el mínimo de noche será
  $12.000: toda primera carrera de noche en carro le costará al cliente al menos $2.000. De día, el
  valor sugerido en carro pasa de $10.000 desde unos 4,5 km ($8.000 los primeros 2 km y $800 por km).
  El texto no puede prometer "gratis" sin el tope.
- **Condiciones de la promoción e impuestos** de pagar en saldo y por transferencia: el usuario debe
  consultarlos con su contador o abogado.
- **Costo y entrega del SMS** en Colombia: sin comprobar. Hay que confirmarlos antes de construir. Se
  paga también el mensaje de quien no termina la carrera.

## Criterios de finalización
- [ ] CA-1 (RF-6, RF-11, RF-13, RF-14, RF-16, RF-19): carrera de $8.000. El cliente ve $0, el
      conductor ve "No cobres nada", su saldo sube exactamente $8.000 y no hay comisión.
- [ ] CA-2 (los mismos): carrera de $14.000. El cliente ve $4.000, el conductor ve "Cobra solo
      $4.000", su saldo sube exactamente $10.000 y no hay comisión, ni siquiera por los $4.000.
- [ ] CA-3 (RF-10, RF-14): una oferta de $8.000 que termina en una contraoferta de $14.000 da el mismo
      resultado que CA-2; el cliente ve sus $4.000 y elige medio de pago antes de aceptarla.
- [ ] CA-4 (RF-32): con una penalización pendiente del cliente o del conductor, la carrera gratis de
      $14.000 se reparte igual que el caso C y la penalización sigue pendiente para su siguiente
      carrera.
- [ ] CA-5 (RF-1, RF-2): la segunda carrera del mismo cliente, de $8.000, muestra que paga $8.000
      y genera una comisión normal de $800.
- [ ] CA-6 (RF-1): un cliente con una carrera completada antes del lanzamiento no ve el beneficio;
      uno registrado sin carreras completadas sí.
- [ ] CA-7 (RF-7, RF-9): con una programada y una inmediata, y con dos teléfonos a la vez, solo
      una queda gratis, y nadie ve la solicitud antes de que el reparto esté fijado.
- [ ] CA-8 (RF-17, RF-18): procesar dos veces el cierre deja un solo abono; un abono que falla se
      aplica solo en el siguiente reintento, una sola vez.
- [ ] CA-9 (RF-23 a RF-25): se prueban búsqueda vencida, cancelación del cliente antes y después
      de estar en ruta, con y sin motivo exento, cancelación del conductor antes y después de estar
      en ruta, y sin respuesta. En ninguna cambia el saldo ni se crea un pago por transferencia. El
      beneficio vuelve antes de en ruta y cuando cancela el conductor; se pierde cuando cancela el
      cliente en ruta.
- [ ] CA-10 (RF-2, RF-5): el mismo número en otra cuenta, y una cuenta eliminada y creada otra vez
      con el mismo número, no obtienen el beneficio.
- [ ] CA-11 (RF-3, RF-31): con el código correcto se reserva el beneficio; con uno incorrecto,
      vencido o sin completar el paso no se reserva y se puede pedir pagando normal; el cuarto envío
      en 24 horas se rechaza; un número vinculado a otra cuenta no obtiene el beneficio. A quien no
      tiene el beneficio, o ya entró con SMS, no se le pide código.
- [ ] CA-12 (RF-4, RF-26): en las pruebas de reglas, ni el cliente ni el conductor pueden escribir
      el reparto, el beneficio, el saldo ni los pagos por transferencia; y la misma cuenta no puede
      ser las dos partes.
- [ ] CA-13: eliminado (era RF-27).
- [ ] CA-14 (RF-29, RF-30): un cliente con la versión anterior viaja normal; un conductor con la
      versión anterior no puede aceptar ni contraofertar una carrera gratis.
- [ ] CA-15 (RF-22): el detalle de la carrera de $14.000 en el historial de los dos muestra $10.000
      cubiertos por Ride; en el caso E, el conductor ve además si la transferencia está pendiente o
      pagada.
- [ ] CA-16 (RF-8, RF-28): sin red no se crea la solicitud; con el beneficio apagado no se ofrece,
      y una carrera gratis ya pedida se respeta.
- [ ] CA-17: ninguna pantalla ni aviso de la carrera gratis dice al conductor que cobre el valor
      completo, tampoco el de conductor nuevo. Se revisan solicitud, contraoferta, viaje, detalles,
      cierre, resumen, historial y ganancias.
- [ ] CA-18: pantallas revisadas en teléfono pequeño, grande y tablet, en claro y oscuro.
- [ ] CA-19: flujo completo con dos teléfonos y cuentas de prueba para $8.000 y $14.000, con un
      conductor que ya trabajaba y con uno nuevo (caso E, hasta que el administrador marca el pago).
- [ ] CA-20: el análisis y todas las pruebas de la app, las funciones y las reglas pasan, incluido
      el contrato de `solicitudes`.
- [ ] CA-21 (casos límite, RF-33): un conductor validado, con saldo $0 y en su primera carrera,
      completa una gratis de $8.000: su saldo sigue en $0, no paga comisión y queda un pago pendiente
      de $8.000; su siguiente carrera exige recargar y, de $8.000, paga $800. Otro con $1.999 y la
      primera ya hecha recibe y ve la carrera gratis, pero no puede aceptarla ni contraofertar.
- [ ] CA-22: quedan comprobados por escrito el costo y la entrega del SMS en Colombia.
- [ ] CA-23 (RF-12): un conductor que deja pasar o ignora varias carreras gratis no recibe pausa,
      aviso ni cambio en su cuenta.
- [ ] CA-24 (RF-15): con una carrera gratis ya asignada, apagar el beneficio o completar otra carrera
      del cliente no cambia su reparto.
- [ ] CA-25 (RF-21): al completar la carrera de $14.000, el conductor ve "$10.000", la carrera y su
      saldo nuevo.
- [ ] CA-26 (RF-24): una gratis programada cancelada después de completar una inmediata no devuelve
      el beneficio.
- [ ] CA-27 (RF-10): si el cliente cambia la oferta mientras el conductor la mira, aceptar no asigna
      y muestra el valor y el reparto nuevos.
- [ ] CA-28 (RF-18): con el abono bloqueado, el conductor lo ve "en proceso"; al desbloquearlo se
      aplica en el siguiente reintento; si sigue fallando 72 horas, el administrador lo ve.
- [ ] CA-29 (RF-24): una carrera gratis que el servidor cancela (búsqueda inactiva o cierre de la app)
      devuelve el beneficio; si en pruebas se fuerza una cancelación del servidor en ruta, también.
- [ ] CA-30 (RF-34, RF-35, RF-38): en el caso E el conductor ve, antes de aceptar, "Cobra $4.000" y
      que Ride le paga $10.000 mañana en su cuenta; sin cuenta registrada se le pide registrarla y
      puede aceptar; registra Nequi o cuenta bancaria y la edita; en las pruebas de reglas otro
      conductor y un cliente no pueden leerla.
- [ ] CA-31 (RF-36, RF-37): el administrador ve el pago pendiente con conductor, carrera, fecha, valor
      y cuenta (o "sin cuenta"); al marcarlo pagado queda quién, cuándo y a qué cuenta, el conductor
      recibe el aviso, y un segundo administrador que lo marca a la vez ve que ya se pagó. En las
      pruebas de reglas un conductor no puede marcarlo.
