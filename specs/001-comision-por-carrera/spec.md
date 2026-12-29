# 001 — Comisión por carrera con saldo prepago
Estado: aprobada, 2026-12-21 · aprobada 2026-12-22 (cambios "Validación previa", "Aceptar exige
validación", aclaraciones del QA, "Aviso de actualización", "Terminar membresías" y segunda pasada
del QA)

La aprobación del usuario confirmó todas las interpretaciones y propuestas que antes iban marcadas.

> **Cambio del 2026-12-22, "Validación previa" (decisión del usuario, con la spec 002).** La
> validación de identidad se abre antes de la entrada en vigor (fase previa, RF-46 de la 002): los
> conductores se validan sin dejar de trabajar con la membresía (superado por la corrección
> "Aceptar exige validación"). Por eso ya no es cierto que "ningún
> conductor recibe al activar": desde la entrada en vigor reciben los validados en la fase previa, y
> los que estén conectados en ese instante siguen en el mapa y recibiendo sin reconectarse. Solo
> salen los que no cumplen el nivel de recibir de RF-2, en menos de 1 minuto. Ajustados:
> Definiciones (entrada en vigor), RF-41, RF-42, RF-43, RF-64, RF-65, Casos límite, Dependencias,
> Orden de publicación, Fuera de alcance, Datos afectados, Riesgos, CA-1, CA-26 y CA-41.
>
> **Corrección del 2026-12-22, "Aceptar exige validación" (con la 002).** La membresía deja de
> decidir desde que sale la versión nueva, no desde la entrada en vigor. En la fase previa reciben
> todos los conductores no deshabilitados ni en pausa, y aceptar o contraofertar exige la identidad
> validada (RF-46 de la 002), sin comisión ni saldo. "Activar comisión" sigue igual: añade la
> comisión y el saldo exigido, y pasa a exigir la validación también para recibir. Ajustados:
> Definiciones (entrada en vigor), RF-41, RF-46, RF-57, Casos límite, Dependencias, Orden de
> publicación, Datos afectados, Requiere permiso, Riesgos, CA-26. Nuevo: CA-45.
>
> **Respuestas del usuario a la corrección (2026-12-22):** el día que sale la versión nadie acepta
> hasta ser validado y se acepta con preparación, sin interruptor extra (Riesgos); las reglas exigen
> la identidad validada también a las versiones viejas, y las reglas y funciones de la fase previa se
> publican justo al liberar la versión, como segunda publicación, antes de subir la versión mínima
> (superado por la respuesta C de las aclaraciones: hay una sola publicación).
>
> **Aclaraciones del QA (2026-12-22, respuestas del usuario A a D).** (A) En la fase previa "Mi
> saldo" y las recargas están ocultos y nadie fuera del grupo de prueba puede crear una recarga
> (RF-54, RF-70). (B) Aceptar en la fase previa exige la identidad validada, no estar deshabilitado
> ni en pausa y lo demás de hoy (RF-55, RF-56 y el paso de abierta a asignada de RF-37); solo deja
> de contar la membresía (RF-71). (C) Una sola publicación de reglas y funciones, sin segunda
> publicación ni botón: la versión nueva entra en la fase previa al instalarse, y las versiones
> viejas en el "fin de la membresía" (Definiciones, RF-72, Orden de publicación; superado en el
> disparador por "Terminar membresías": lo marca un botón del administrador, no la versión mínima). (D) El grupo de prueba solo cambia
> las funciones; las reglas no lo miran (Definiciones). Ajustados: Definiciones, RF-1, RF-2,
> RF-16, RF-17, RF-22, RF-24, RF-37, RF-41, RF-46, RF-54, RF-57, RF-58, RF-59, RF-65, RF-66,
> Casos límite, Orden de publicación, Datos afectados, Requiere permiso, Riesgos, CA-10 a CA-12,
> CA-26, CA-34, CA-41, CA-42. Nuevos: RF-70 a RF-72, CA-46 y CA-47.
>
> **Respuestas del usuario a las aclaraciones (2026-12-22).** (1) Periodo 3: "Sí, son unas horas".
> Se acepta que, entre la liberación y el fin de la membresía, una versión vieja con membresía siga
> aceptando sin validar (Riesgos). Que el fin de la membresía lo dispare la publicación de Remote
> Config quedó superado por "Terminar membresías". (2) Tabla de estados de RF-37: "Solo la
> asignación". En la fase previa las reglas controlan solo la asignación (RF-71); los pasos del viaje se controlan desde la
> entrada en vigor (RF-37).
>
> **Cambio del 2026-12-22, "Aviso de actualización" (pedido del usuario: "que al subir esta nueva
> versión salga un mensaje a los usuarios para que actualicen, para que todos tengan la nueva
> versión y no haya errores"; eligió el diseño C, "Pantalla de marca").** La actualización
> obligatoria pasa a ser una pantalla completa de marca y la opcional una tarjeta con la misma
> ilustración; el título y el texto salen de Remote Config. Nuevos: RF-73 a RF-77, CA-48 a CA-51.
> Ajustados: Orden de publicación (paso 4), Casos límite, Datos afectados y Requiere permiso.
>
> **Cambio del 2026-12-22, "Terminar membresías" (decisión del usuario), y segunda pasada del QA.**
> El fin de la membresía ya no lo dispara Remote Config: lo marca un administrador con el botón
> "Terminar membresías" de Configuración, junto a "Activar comisión", después de subir la versión
> mínima y de esperar unas horas. La entrada en vigor también termina la membresía si llega antes.
> Respuestas del usuario: las claves `update_title` y `update_message` se crean con el texto
> general (no hay "texto de esta salida": nadie vería la pantalla nueva en esta salida, RF-77); la
> versión de esta salida es la 1.0.13, nunca publicada antes, y la mínima se sube a "1.0.13".
> Decisiones por defecto del coordinador, que el usuario puede cambiar al aprobar: (P3) los avisos y
> recordatorios de membresía se apagan con el fin de la membresía o la entrada en vigor, lo que pase
> primero; (P4) en el periodo 3 solo un administrador con la versión vieja puede activar membresías
> (riesgo aceptado) y el aviso de comprobantes a los administradores sigue hasta el fin de la
> membresía; (P5) tras subir la mínima, una versión vieja puede tardar hasta unas 6 horas en ver la
> actualización obligatoria por la caché de Remote Config, así que se esperan unas horas antes de
> tocar "Terminar membresías" (riesgo aceptado: mientras tanto la versión vieja sigue como hoy);
> (P6) "se puede descargar en las dos tiendas" es el lanzamiento al 100 %, no por fases. Ajustados:
> Definiciones (fin de la membresía, entrada en vigor, fase previa, periodos, grupo de prueba,
> disponible en las dos tiendas), RF-2 (encabezado), Saldo mínimo, RF-17, RF-34, RF-46, RF-57,
> RF-64, RF-71, RF-72, RF-73, RF-74, RF-76, Casos límite, Orden de publicación, Datos afectados,
> Requiere permiso, Riesgos, CA-1, CA-23, CA-47, CA-48 y CA-50; CA reordenados por número. Nuevos:
> CA-52 a CA-55.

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
- **Conductor:** desde la entrada en vigor (o su fecha del grupo de prueba), recarga (paga el saldo
  más el costo de transacción), ve su saldo y cada descuento.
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
- **Publicación:** la única publicación de reglas, índices y funciones de esta salida (Orden de
  publicación, paso 1). Va antes de liberar la versión nueva y no cambia nada para las versiones
  ya publicadas.
- **Versión de esta salida:** la 1.0.13, que nunca se ha publicado ni distribuido antes.
- **Disponible en las dos tiendas:** la versión de esta salida está publicada al 100 % en Google
  Play y en App Store, no en un lanzamiento por fases.
- **Fin de la membresía:** un instante único que el servidor registra con su propia hora en
  `config/comision.finMembresia` cuando un administrador toca "Terminar membresías" (RF-72). Ninguna
  app lo escribe directamente y no se mueve ni se deshace. Desde ahí las reglas ya no miran la
  membresía y exigen la identidad validada también a las versiones viejas. La entrada en vigor
  cuenta también como fin de la membresía si llega antes: en todo este documento, "desde el fin de
  la membresía" significa desde el primero de los dos instantes.
- **Entrada en vigor:** un instante único, registrado por el servidor con su propia hora cuando el
  usuario la activa (RF-64). Desde ese instante rigen la comisión y el saldo exigido, y solo recibe
  quien tiene la identidad validada. Si todavía no había fin de la membresía, también la termina.
- **Fase previa:** para cada conductor, el tiempo en que la comisión todavía no rige para él: antes
  de la entrada en vigor y antes de su fecha en el grupo de prueba (esta fecha, solo en las
  funciones). Empieza para la versión nueva en cuanto el conductor la usa (las funciones que usa ya
  no miran la membresía) y para las versiones viejas en el fin de la membresía. No hay membresía, comisión, saldo exigido ni "Mi
  saldo" (RF-70); reciben todos los conductores no deshabilitados ni en pausa y solo aceptan o
  contraofertan los validados (RF-71; RF-46 de la 002).
- **Periodos, en orden:** (1) antes de la publicación, todo como hoy; (2) de la publicación a la
  liberación de la versión nueva, las versiones publicadas siguen con la membresía y la versión
  nueva solo la usan cuentas de prueba (y la revisión de las tiendas), ya en la fase previa o, si
  están en el grupo de prueba, en modo comisión desde su fecha; (3) de la liberación al fin de la
  membresía (horas: la versión queda disponible en las dos tiendas, se sube la versión mínima, se
  esperan unas horas y un administrador toca "Terminar membresías"), quien actualiza está en la
  fase previa y quien no, sigue con la membresía; (4) del fin de la membresía a la entrada en vigor,
  todos en la fase previa; (5) desde la entrada en vigor, comisión y saldo. Sin más periodos: si el
  usuario activa la entrada en vigor antes de tocar "Terminar membresías", el periodo 4 no existe.
- **Grupo de prueba:** `config/comision.pruebas`, un mapa de uid → Timestamp; la fecha de cada uid
  es su propia entrada en vigor. Lo escribe el usuario en la consola. En las **funciones**, para
  ese uid rige todo el modo comisión desde su fecha: aceptar y contraofertar con el saldo exigido,
  comisión, primera carrera, "Mi saldo" y recargas (RF-70), foto aprobada en lo que copian las
  funciones y los textos de después de la entrada en vigor. En las **reglas**, nada: no miran
  `pruebas` y le aplican lo mismo que a los demás en su periodo, es decir, la fase previa (o, antes
  del fin de la membresía, lo de hoy). Regla corta, que vale en toda la spec: **para el grupo de
  prueba, solo en las funciones; las reglas le aplican la fase previa (riesgo aceptado)** (decisión
  D-7 del plan: una app modificada de un uid del grupo podría asignarse escribiendo la solicitud sin
  pasar por el saldo, y su presencia y su lectura de abiertas siguen las reglas de la fase previa).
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
RF-1 y RF-2 rigen desde la entrada en vigor (o desde la fecha del grupo de prueba: para el grupo de
prueba, solo en las funciones; las reglas le aplican la fase previa, riesgo aceptado). En la fase
previa rige RF-71: leen las solicitudes abiertas y publican su presencia
todos los conductores no deshabilitados ni en pausa, y la identidad solo decide si aceptan. RF-3
vale desde la versión nueva.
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
Esta sección (RF-16 a RF-23 y RF-68) rige desde la entrada en vigor o desde la fecha del grupo de
prueba. Para el grupo de prueba, solo en las funciones; las reglas le aplican la fase previa (riesgo
aceptado): lo que esta sección dice de las reglas (RF-16, RF-17) vale solo desde la entrada en vigor.
En la fase previa no se exige saldo ni se muestra ningún aviso de saldo (RF-70).
- RF-16: MIENTRAS el conductor cumpla el nivel "puede recibir y aparecer" de RF-2 pero no tenga el
  saldo exigido, el sistema DEBE seguir enviándole los avisos de solicitudes nuevas, dejarle leer las
  solicitudes abiertas y publicar su presencia en `conductores_conectados`, así que el cliente lo ve
  en el mapa. La falta de saldo nunca impide recibir ni aparecer. Lo garantiza el servidor: las reglas
  de la presencia y de la lectura de solicitudes abiertas, y el envío del aviso, usan solo el nivel
  de recibir de RF-2 (RF-66).
- RF-17: MIENTRAS el conductor no tenga el saldo exigido para una carrera, el servidor y las reglas
  DEBEN impedir que envíe una contraoferta por ella y que quede asignado a ella, tanto si la acepta él
  como si un cliente acepta una contraoferta que envió antes, aunque la app esté modificada o sea
  vieja. Para el grupo de prueba antes de la entrada en vigor, solo las funciones; las reglas le
  aplican la fase previa (riesgo aceptado, Definiciones).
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
- RF-22: Desde la entrada en vigor (o la fecha del grupo de prueba), MIENTRAS el saldo sea menor de
  $2.000 (fuera de la primera carrera), el sistema DEBE mostrarle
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
- RF-24: Desde la entrada en vigor (o la fecha del grupo de prueba; antes, rige RF-70), el sistema
  DEBE ofrecer solo las cinco recargas de la tabla, por el saldo que recibe ($2.000,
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
  saldo, y advertirlo antes de iniciar otro. Uno anterior al último aprobado solo cuenta si Wompi
  tiene un pago suyo en curso: si no, se abandonó (2026-12-29).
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
  sin acreditar. Pasadas 72 horas sin aprobación, el pago queda vencido para Ride (1 hora después de
  vencer el enlace si Wompi confirma que nadie intentó pagar, y se sigue consultando hasta las 72;
  2026-12-29), pero un evento de
  aprobación que llegue después se acredita (RF-28) y el administrador ve los vencidos para
  revisarlos si el conductor reclama. La misma tarea programada reintenta las comisiones y los abonos
  (RF-13).
- RF-52: Las llaves privadas y los secretos de Wompi DEBEN guardarse en el gestor de secretos de
  Firebase; nunca en la app ni en git. Los configura el usuario.
- RF-53: El sistema DEBE funcionar primero con el ambiente de pruebas de Wompi. Pasar a producción lo
  hace el usuario cambiando los secretos, sin publicar otra versión de la app.
- RF-54: Solo un conductor activado, no deshabilitado y fuera de la fase previa (desde la entrada en
  vigor o desde su fecha del grupo de prueba) DEBE poder iniciar una recarga. Lo comprueba el
  servidor al crear el pago (`crearRecarga`), no solo la app: en la fase previa lo rechaza aunque
  la app esté modificada o sea de prueba. `cotizarRecargas` solo da precios y no crea nada. SI un pago se
  aprueba cuando la cuenta ya está deshabilitada, ENTONCES se acredita a su saldo, que no puede usar
  mientras siga deshabilitada. SI la cuenta ya fue eliminada, ENTONCES el pago queda para revisión
  manual del administrador. En ningún caso hay devolución automática.

- RF-70: MIENTRAS dure la fase previa de un conductor, el sistema NO DEBE mostrarle "Mi saldo" en
  Cuenta ni en el inicio, ni el aviso de saldo (RF-22), el mensaje de recargar (RF-19), los
  mensajes de la primera carrera (RF-58, RF-59) ni ningún botón o enlace de recarga. CUANDO llega
  su entrada en vigor (la general o su fecha del grupo de prueba), DEBE mostrarlos sin reiniciar la
  app. Al grupo de prueba se le muestran desde su fecha (así lo prueba la revisión de Apple). La
  app lo sabe por su propio estado de conductor (`conductores_estado`) o por una función invocable
  que lo responde, sin leer la lista `pruebas`.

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
  primera carrera, la marca de comisión cobrada, el instante de entrada en vigor, el instante del fin
  de la membresía (`config/comision.finMembresia`, RF-72) y los pagos por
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
  o cambie un conductor, no solo al paso exacto a `asignado`, y la tabla de pasos de abajo a toda
  escritura que cambie el estado. Los pasos de una carrera ya asignada ("en espera", "en camino",
  "en ruta", "completado", "sin respuesta" y "cancelado") no exigen la condición de RF-2: el
  conductor asignado la termina aunque haya perdido la identidad, la pausa o el saldo (RF-20; RF-4
  de la 002). Hoy las reglas solo revisan membresía y pausa en ese paso (`esNuevaAsignacion`), y el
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
  versiones viejas. Esta tabla rige en las reglas desde la entrada en vigor; en la fase previa las
  reglas controlan solo la asignación (RF-71) y los pasos del viaje quedan como hoy (decisión del
  usuario, 2026-12-22: "Solo la asignación").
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
- RF-41: En la fase previa, el sistema DEBE dejar de usar la membresía para todos los conductores,
  nuevos y actuales, también para quienes la tienen vigente: no da ni quita solicitudes ni la
  posibilidad de aceptar (RF-46 de la 002). Para la versión nueva, desde que se usa; para las
  versiones viejas, desde el fin de la membresía (RF-72). Hasta el fin de la membresía (periodos 1
  a 3), una versión vieja sigue aceptando con la membresía, como hoy. CUANDO llega la entrada en vigor, solo
  recibe solicitudes quien cumple el nivel de recibir de RF-2: los aprobados por un administrador en la
  validación de la 002, también los aprobados en la fase previa (RF-46 de la 002), que siguen
  recibiendo sin hacer nada más. Los demás no reciben hasta que un administrador apruebe su
  identidad. Se logra sin escritura masiva en `usuarios` ni en `conductores_estado`: los campos de
  membresía ya no deciden desde la fase previa y no tener estado de identidad equivale a "Sin
  validar". La única escritura del instante es el borrado de presencias de RF-65. Si el plan
  necesitara escribir en otros documentos existentes, se pide permiso.
- RF-42: eliminado (decisión del usuario: no hay conductores "ya aprobados" que sigan activados; solo
  activa la aprobación de la 002). Desde el 2026-12-22 esa aprobación puede darse en la fase previa
  de la 002, con el mismo flujo; sigue sin haber otra forma de quedar activado.
- RF-43: eliminado (simplificación de la revisión y decisión del usuario: no hay aviso previo de la
  comisión dentro de la app. Si el usuario quiere avisar antes, usa las promociones que ya existen).
  Desde el 2026-12-22 la 002 sí abre antes la validación (fase previa), con textos que no mencionan
  la comisión (RF-47 de la 002).
- RF-44: El sistema NO DEBE cobrar comisión ni gastar la primera carrera por carreras con fecha de
  asignación (RF-63) anterior al instante de entrada en vigor (RF-64), aunque se completen después.
  Una carrera sin fecha de asignación del servidor se trata como anterior.
- RF-45: El sistema DEBE conservar los pagos de membresía ya registrados y el administrador DEBE
  poder consultarlos.
- RF-46: El sistema NO DEBE simular la membresía para las versiones viejas. En cuanto la versión
  nueva está disponible en las dos tiendas (no en la entrada en vigor), el usuario sube la
  versión mínima requerida, que hoy ya existe (Remote Config `minimum_required_version`), a
  "1.0.13" (RF-73): las versiones viejas ven "Esta actualización es obligatoria para continuar".
  Unas horas después, un administrador toca "Terminar membresías" y el servidor registra el fin de
  la membresía (RF-72); subir la mínima no lo registra. Es la misma para todos los usuarios,
  también clientes. Las que no
  tengan ese aviso quedan protegidas por el servidor: desde el fin de la membresía no pueden
  aceptar, contraofertar ni quedar asignadas sin la identidad validada (RF-71); desde la entrada en
  vigor, sin cumplir RF-2 (RF-37).
- RF-57: CUANDO llega el fin de la membresía o la entrada en vigor, lo que pase primero (RF-72;
  antes decía "cuando sale la versión nueva" y, antes, "la entrada en vigor"), el servidor DEBE
  dejar de activar, vencer o recordar membresías y de enviar sus avisos. Hasta ese instante siguen
  como hoy, porque las versiones viejas todavía aceptan con la membresía (periodo 3). Desde él,
  porque ya no deciden nada y sus avisos hablarían de membresía: `onMembresiaActivada` (envía
  "¡Membresía activada!" cuando alguien escribe `membresia: 'activa'`), `expirarMembresiasVencidas`
  (cada 30 minutos) y `recordarMembresias` dejan de actuar. Nada de lo que escriban versiones viejas
  en esos campos da saldo, activa ni envía avisos. En el periodo 3 solo un administrador con la
  versión vieja puede activar una membresía, porque la versión nueva ya no tiene esa pantalla
  (riesgo aceptado, decisión P4). `onSolicitudActivacionConductor` (`functions/index.js`) se
  adapta: al registrarse un conductor avisa a los administradores "Nuevo conductor por validar", sin
  texto de membresía; el aviso a los administradores por un comprobante nuevo sigue hasta el fin de
  la membresía (P4) y desde ahí deja de enviarse.
- RF-71: MIENTRAS dure la fase previa, el servidor DEBE dejar que un conductor quede asignado
  (aceptando él o porque un cliente acepta su contraoferta) o envíe una contraoferta solo si tiene
  la identidad validada, no está deshabilitado ni en pausa por cancelaciones, no tiene otra
  carrera activa (RF-56), el valor no cambió desde que lo vio (RF-55) y la solicitud pasa de
  abierta a asignada (RF-37, primer y segundo punto). Sin membresía, comisión ni saldo. Cada parte
  la comprueba quien ya la comprueba hoy:
  - **Las funciones** (`aceptarSolicitud`, `enviarContraoferta`, `aceptarContraoferta`, que usa la
    versión nueva) comprueban todo: identidad, deshabilitado, pausa, otra carrera activa, valor
    visto y que la solicitud siga abierta. Desde la publicación ya no miran la membresía.
  - **Las reglas** (las versiones viejas asignan y contraofertan escribiendo la solicitud) comprueban,
    desde el fin de la membresía, en toda escritura que ponga o cambie un conductor: identidad
    validada, no deshabilitado y sin pausa, que se pase de abierta a asignada y que el conductor se
    asigne a sí mismo sin tocar el valor (así queda al valor publicado, RF-55); y al enviar una
    contraoferta, la identidad validada, no deshabilitado y sin pausa. CUANDO un cliente con la
    versión vieja pone en su solicitud al conductor de una contraoferta, las reglas comprueban que:
    la solicitud pasa de abierta a asignada; esa contraoferta sigue vigente (está en la solicitud,
    no fue retirada ni reemplazada); el valor con que queda la solicitud es el de esa contraoferta;
    y el conductor que la envió tiene la identidad validada, no está deshabilitado ni en pausa (lo
    leen del estado de ese conductor, no de quien escribe). Antes del fin de la membresía,
    exactamente lo de hoy (membresía y pausa al asignar). Las reglas no pueden consultar otras
    carreras: en la rama vieja, RF-56 lo sigue comprobando solo la app vieja, como hoy.
  - **Límite de lecturas de las reglas:** una evaluación admite como máximo 10 llamadas a `get()` o
    `exists()` en una escritura de un solo documento. En el peor caso (cliente con la versión vieja
    que acepta una contraoferta) las reglas leen `config/comision`, el perfil de quien escribe
    (rol), el estado de quien escribe, el estado del conductor de la oferta y su pausa, unos 5
    documentos. El plan cuenta las llamadas del peor caso sin contar con la caché y lo comprueba
    con una prueba de reglas; SI se pasara de 10, ENTONCES la escritura se rechaza (nunca se
    permite) y el plan reduce las lecturas.
  - Los pasos de una carrera ya asignada no exigen nada de esto (RF-37).
  Presencia y lectura de abiertas, en la fase previa: las reglas las permiten a todo conductor, como
  hoy, sin mirar la identidad. La app no publica la presencia de un conductor deshabilitado ni en
  pausa, y el servidor no le asigna nada porque esta condición exige no estarlo. No hay borrado de
  presencias en la fase previa.
- RF-72: El panel del administrador DEBE tener en Configuración, junto a "Activar comisión", el
  botón "Terminar membresías". Funciona igual que "Activar comisión" (RF-64):
  - CUANDO un administrador lo toca y pasa las dos confirmaciones, el servidor DEBE registrar el
    fin de la membresía con su propia hora en `config/comision.finMembresia`. Lo hace una función
    invocable que solo puede usar un administrador; ninguna app escribe ese campo directamente.
  - Se registra una sola vez y no se deshace: SI ya está registrado, ENTONCES tocarlo otra vez, o
    que lo toque otro administrador a la vez, no lo mueve; la función responde que ya estaba hecho.
  - SI ya hay entrada en vigor, ENTONCES la membresía ya terminó con ella: el botón no aparece y la
    función no escribe nada (las reglas y las funciones tratan la entrada en vigor como fin de la
    membresía, Definiciones).
  - Se toca después de subir `minimum_required_version` a "1.0.13" y de esperar unas horas (Orden
    de publicación, pasos 4 y 5). Subir la mínima no registra nada.
  - Antes de tocarlo, la fila dice qué hace y que no se deshace; después muestra la fecha y hora
    del fin de la membresía, o que terminó con la comisión si la entrada en vigor llegó antes.
  - Textos, con el estilo de "Activar comisión" (dos confirmaciones). Según el estándar visual de
    AGENTS.md, el rojo de peligro va solo en el botón final "Terminar membresías" de la segunda
    confirmación, porque no se deshace; "Continuar" de la primera es el botón principal:

  | Dónde | Texto |
  |---|---|
  | Fila, antes | **Terminar membresías** · "Las versiones viejas dejan de aceptar sin identidad validada. No se deshace." |
  | Primera confirmación | **Terminar membresías** · "Las versiones viejas de la app ya no podrán aceptar sin identidad validada. Hazlo después de subir la versión mínima." · **Cancelar** · **Continuar** |
  | Segunda confirmación | **¿Terminarlas ahora?** · "No se puede deshacer. Comprueba que ya subiste la versión mínima y que pasaron unas horas desde entonces." · **Cancelar** · **Terminar membresías** |
  | Éxito | **Membresías terminadas** · "Desde ahora nadie acepta sin identidad validada, tampoco con versiones viejas." |
  | Error | **No se terminaron** · el motivo que da el servidor |
  | Fila, después | **Membresías terminadas** · "Desde el {fecha}, {hora}" o "Terminaron al activar la comisión" |

### Conductor nuevo (decisión del usuario)
RF-58 y RF-59 rigen desde la entrada en vigor o desde la fecha del grupo de prueba. En la fase
previa no se muestra ningún mensaje de comisión ni de recarga, tampoco en la primera carrera, que
sigue disponible para después (RF-44).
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
  escribe ni lo calcula. Antes de activarla, la confirmación del administrador DEBE decir que los
  conductores con identidad validada siguen recibiendo y que los demás dejan de recibir hasta que
  se apruebe su identidad; no DEBE decir que ningún conductor recibe. Texto propuesto: "Todos los
  conductores pasan a pagar el 10 % de cada carrera con su saldo. Los que ya validaron su identidad
  siguen recibiendo solicitudes; los demás, desde ahora, solo cuando apruebes su identidad." SI
  todavía no se tocó "Terminar membresías", ENTONCES la entrada en vigor también termina la
  membresía (RF-72), sin escribir nada más, y la confirmación DEBE añadir: "Si todavía no tocaste
  «Terminar membresías», también se terminan las membresías: las versiones viejas de la app dejan
  de aceptar con ellas." (no se muestra si ya hay fin de la membresía).

### Presencia y lectura de solicitudes
RF-65 y RF-66 rigen desde la entrada en vigor. En la fase previa leen las solicitudes abiertas y
publican su presencia todos los conductores, y la presencia no se quita por la identidad (RF-71).
- RF-65: CUANDO un conductor deja de cumplir el nivel "puede recibir" de RF-2 (pausa,
  deshabilitación, cambio de foto pendiente, identidad sin validar), el servidor DEBE quitar su
  presencia de `conductores_conectados` en ese momento, sin esperar a que caduque: hoy el mapa la da
  por buena 30 minutos (`connected_driver.dart:19`). La falta de saldo no quita la presencia (RF-16).
  CUANDO se activa la entrada en vigor (RF-64), el servidor DEBE:
  - quitar de `conductores_conectados`, en menos de 1 minuto, la presencia de todo conductor que en
    ese instante no cumple el nivel de recibir de RF-2, también la del que no tiene estado de
    identidad (equivale a "Sin validar");
  - conservar la presencia de quien sí lo cumple aunque la haya publicado antes del instante: sigue en
    el mapa del cliente, recibiendo avisos de solicitudes nuevas y leyendo las abiertas, sin
    reconectarse ni reiniciar la app. La fecha de la presencia no decide nada; decide el nivel de
    recibir. Lo mismo vale para el reparto de solicitudes y la lectura de abiertas (RF-66), que
    tampoco miran si la presencia es anterior al instante.
  Volver a activarla (por un corte a mitad) no mueve el instante y repite solo esta revisión.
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

### Aviso de actualización (cambio del 2026-12-22, diseño C "Pantalla de marca")
Lo ven todos los roles (cliente, conductor y administrador), al abrir la app y al volver a ella,
como hoy. Rige desde la versión nueva; lo que ven las versiones ya instaladas lo dice RF-77.
- RF-73: CUANDO la versión de esta salida (1.0.13) ya está disponible en las dos tiendas (al 100 %,
  Definiciones), el usuario DEBE subir `minimum_required_version` a "1.0.13" (paso 4 del Orden de
  publicación). Es un paso obligatorio del lanzamiento, no opcional: es lo que obliga a todos a
  actualizar (RF-46). El fin de la membresía es un paso aparte, después (RF-72, paso 5).
- RF-74: CUANDO la versión instalada es menor que `minimum_required_version`, el sistema DEBE
  mostrar una pantalla completa que no se puede cerrar ni con el botón atrás ni con un gesto, ni
  dejar usar la app detrás. La pantalla:
  - fondo de marca: crema `#FFF4E6` en modo claro; `#121417` con un brillo ámbar suave en oscuro.
    El crema se añade a la paleta de Ride (`AppColores` o la paleta de la app) como un color con
    nombre, no como un color suelto en la pantalla;
  - barra de estado del color del fondo, nunca ámbar, con íconos oscuros en claro y claros en
    oscuro;
  - arriba, el ícono y el nombre "Ride" grandes, y la ilustración del carro y la moto de Ride sobre
    un halo ámbar;
  - el título (RF-76, `w800`), el texto corto (RF-76) y un botón principal grande "Actualizar"
    (estándar de Ride, alto 54) que abre la ficha de Ride en Google Play en Android y en App Store
    en iPhone;
  - debajo, en gris y pequeño, "Versión {nueva} · Tu versión {instalada}". {nueva} es la versión de
    la tienda; SI la tienda no responde, ENTONCES es `latest_version` de Remote Config; SI tampoco
    se conoce, ENTONCES solo "Tu versión {instalada}";
  - sin texto rojo y sin "(mínimo X)".
  SI el usuario vuelve a la app sin haber actualizado, ENTONCES la pantalla sigue ahí.
- RF-75: CUANDO hay una versión más nueva en la tienda y la instalada no es menor que la mínima,
  el sistema DEBE mostrar una tarjeta flotante con la misma ilustración arriba, el título y el texto
  de RF-76 y dos botones lado a lado según el estándar de modales: "Más tarde" (secundario, a la
  izquierda), que la cierra, y "Actualizar" (principal, a la derecha), que abre la tienda. Se puede
  cerrar también con el botón atrás o tocando fuera, como hoy.
- RF-76: El título y el texto de RF-74 y RF-75 DEBEN salir de Remote Config, claves `update_title`
  y `update_message`, sin publicar otra versión de la app. SI una clave falta, está vacía o solo
  tiene espacios, ENTONCES se usa su texto por defecto:
  - título por defecto: "Hay una nueva versión de Ride";
  - texto por defecto: "Actualiza Ride para seguir usándola con las últimas mejoras.".
  En esta salida el usuario crea las dos claves en la consola con ese mismo texto general (decisión
  del usuario, P1): no hay un texto propio de esta salida, porque las versiones ya instaladas no
  leen estas claves y nadie vería la pantalla nueva hasta la próxima actualización (RF-77).
  Ningún texto, por defecto o de la consola, menciona la comisión, el saldo ni los pagos. Las mismas
  dos claves valen para la obligatoria y la opcional. Un texto largo no se corta: el contenido se
  desplaza.
- RF-77: Las versiones ya instaladas (anteriores a esta salida) DEBEN seguir mostrando su diálogo
  de hoy ("Nueva actualización", "Esta actualización es obligatoria para continuar (mínimo X)") y
  no leen las claves nuevas: el diseño C solo se verá en las actualizaciones siguientes a esta.
  Límite conocido y aceptado por el usuario.
Las dos pantallas cumplen las Reglas de pantallas de AGENTS.md: responsivas en teléfono pequeño,
grande y tablet, contenido centrado con ancho máximo, letra del sistema ampliada sin cortes, y modo
claro y oscuro.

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
  no cumple el nivel de recibir (por ejemplo, uno sin validar el día de la entrada en vigor). Es solo
  visual: no puede quedar asignado. Riesgo aceptado.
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
- **Conductor validado y conectado al activar la entrada en vigor:** sigue en el mapa y recibiendo,
  sin reconectarse (RF-65). Ya recibía y aceptaba en la fase previa; desde ahí paga comisión y para
  aceptar necesita el saldo exigido (salvo su primera carrera).
- **Fase previa:** no hay membresía, comisión ni saldo exigido, y no ve "Mi saldo" (RF-70). Un
  validado acepta con saldo $0 y no se le descuenta nada; uno sin validar recibe pero no acepta ni
  contraoferta (RF-71; RF-46 y RF-48 de la 002). Las carreras de la fase previa no gastan la
  primera carrera (RF-44).
- **Membresía vigente al salir la versión nueva:** con la versión nueva deja de contar: recibe como
  todos y para aceptar necesita validarse. Con la versión vieja sigue aceptando con ella hasta el
  fin de la membresía (periodo 3, unas horas), y desde ahí ya no. Compensarla sigue fuera de
  alcance.
- **Periodo 3, cliente con la versión nueva y contraoferta de un conductor con la versión vieja sin
  validar:** `aceptarContraoferta` la rechaza por la identidad; el cliente ve que ese conductor ya
  no está disponible y su búsqueda sigue abierta.
- **Periodo 3, cliente con la versión vieja y contraoferta de un conductor validado sin
  membresía** (enviada desde la versión nueva): las reglas todavía piden la membresía y la
  rechazan; el cliente ve el error de su versión y su búsqueda sigue abierta. Termina en el fin de
  la membresía. Riesgo aceptado: el periodo dura unas horas.
- **Periodo 3, administrador con la versión vieja que activa una membresía:** solo sirve con la
  versión vieja y hasta el fin de la membresía (RF-57). Con la versión nueva ningún administrador
  puede activarla, porque esa pantalla ya no existe; los comprobantes que envíen conductores con la
  versión vieja siguen avisando a los administradores hasta el fin de la membresía (P4, riesgo
  aceptado).
- **Carrera en curso, o programada y ya asignada, cuando empieza la fase previa** (al actualizar o
  en el fin de la membresía): el conductor asignado, aunque no esté validado, la termina con
  normalidad; "en espera", "en camino", "en ruta", "completado", "sin respuesta" y "cancelado" de
  una carrera ya asignada no exigen la identidad (RF-37). Solo se exige al asignar.
- **Se libera la versión antes de la publicación:** no debe pasar (Orden de publicación). Si pasa,
  aceptar, contraofertar, validar y recargar fallan en la versión nueva con el error de la función,
  sin asignar nada, hasta que se publique; las versiones viejas siguen como hoy.
- **Se sube la versión mínima antes de que la versión nueva esté disponible en las dos tiendas**
  (o con un lanzamiento por fases): quien está en la tienda atrasada, o fuera del porcentaje, ve la
  actualización obligatoria y no puede actualizar. Por eso se sube después (paso 4). Subirla no
  registra el fin de la membresía.
- **Caché de Remote Config tras subir la mínima:** una versión vieja puede tardar hasta unas 6
  horas en enterarse y mostrar la actualización obligatoria; mientras tanto sigue como hoy (P5,
  riesgo aceptado). Por eso se esperan unas horas antes de tocar "Terminar membresías" (paso 5).
- **Se toca "Terminar membresías" antes de subir la mínima, o sin esperar:** las versiones viejas
  sin validar dejan de aceptar sin haber visto la actualización obligatoria y ven el error genérico
  de su versión. No asigna nada indebido; solo confunde. Lo evitan el orden de los pasos 4 y 5 y el
  texto de la primera confirmación.
- **Nunca se toca "Terminar membresías":** las versiones viejas siguen aceptando con la membresía
  hasta la entrada en vigor, que termina la membresía. Desde ella ninguna app puede quedar
  asignada escribiendo la solicitud: solo asignan las funciones, con la condición de RF-2 (RF-37,
  RF-46; D-1 del plan). Lo evita el paso 5.
- **Dos administradores tocan "Terminar membresías" a la vez, o uno lo toca dos veces:** queda un
  solo instante; el segundo ve que ya estaba hecho (RF-72).
- **Entrada en vigor antes de "Terminar membresías":** vale la entrada en vigor, que también
  termina la membresía; el botón ya no aparece (RF-72).
- **Conductor deshabilitado o en pausa en la fase previa:** la app no publica su presencia y no
  puede quedar asignado ni contraofertar (RF-71). Riesgo aceptado: `usuarios/{uid}.deshabilitado`
  es solo del lado de la app (CLAUDE.md), así que una app modificada podría publicar su presencia y
  el cliente lo vería en el mapa, pero no podría aceptar.
- **Conductor conectado sin validar al activar:** sale del mapa y del reparto en menos de 1 minuto y
  ya no puede volver a publicar su presencia hasta que lo aprueben.
- **Lo aprueban o lo pausan justo mientras se activa:** vale su estado más reciente. Si lo pausan,
  sale por RF-65; si lo aprueban y su presencia se quitó, vuelve al mapa con su siguiente posición.
- **Presencia sin fecha de un conductor validado:** no se quita por la entrada en vigor; el mapa la
  trata como hoy.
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
- **Versión vieja:** ve la actualización obligatoria (RF-46) desde que se sube la versión mínima
  (con la demora de la caché, P5). Si no la tiene, desde el fin de la membresía no puede quedar asignada sin la identidad validada (y
  desde la entrada en vigor, sin cumplir RF-2);
  puede mostrar mensajes de membresía y enviar un comprobante que no da saldo ni activa. Un
  cliente con versión vieja tampoco puede aceptar una contraoferta si las reglas exigen la fecha del
  servidor (RF-63).
- **Wompi está caído:** no se puede recargar; quien tiene saldo sigue trabajando.
- **Aviso de actualización sin red:** decide el último valor de la versión mínima que el teléfono
  ya conoce, como hoy; si es la de esta salida, la pantalla sale igual, con los últimos textos
  conocidos o los de por defecto (RF-76).
- **No se puede abrir la tienda** (tienda desactivada o sin red): la pantalla obligatoria sigue
  ahí y el botón se puede tocar de nuevo; la tarjeta opcional se puede cerrar con "Más tarde".
- **Actualización obligatoria con un viaje en curso:** sale igual, como hoy, para cliente y
  conductor. Al reabrir la app ya actualizada se vuelve al viaje en curso; el plan lo comprueba.
- **Textos de Remote Config cambiados con la pantalla abierta:** se ven en la siguiente vez que se
  muestre; no hace falta cambiarlos en vivo.
- **El usuario pone en Remote Config un texto con la comisión o el saldo:** la app lo muestra tal
  cual; cuidar el texto es parte del paso 4 del Orden de publicación. En esta salida se usa el texto
  general (RF-76).
- **Versión ya instalada con la versión mínima subida:** ve el diálogo de hoy, no el diseño C
  (RF-77).

## Dependencias con otras specs
- **002 (identidad):** su aprobación es la activación de RF-1 y aporta la identidad de RF-2. La
  condición de RF-2 se comprueba en un solo lugar. Antes de la entrada en vigor (fase previa, RF-46
  de la 002) no hay membresía: reciben todos los no deshabilitados ni en pausa y solo aceptan o
  contraofertan los validados, sin comisión ni saldo.
- **003 (primera carrera gratis del cliente):** usa el saldo de esta spec. Aquí se define el
  movimiento "abono por carrera gratis": máximo $10.000, uno por carrera, solo del servidor, y sin
  comisión en esa carrera. Ese abono no es dinero en efectivo (RF-6). Si la carrera es además la
  primera del conductor, no hay abono sino el pago por transferencia de RF-67, que la 003 detalla.
- **Orden:** 002 y 001 salen juntas, en la misma versión que retira la membresía. La 003 sale después
  y no puede encenderse antes.

## Orden de publicación
Lo hace el usuario:
1. Publicación (la única): reglas, índices y funciones. **Requisito previo:** el documento
   `config/comision` ya existe (lo crea el usuario en la consola, sin `entradaEnVigor` ni
   `finMembresia`, con los costos de Wompi, el IVA, `bonosActivos: false` y `pruebas`), porque
   las reglas y las funciones lo leen. Para las versiones publicadas no cambia nada: siguen con
   la membresía, y sus funciones siguen activas hasta el fin de la membresía (RF-57). Las
   funciones que solo usa la versión nueva ya trabajan en la fase previa (identidad, sin
   membresía, RF-71) y, para el grupo de prueba, en modo comisión desde su fecha. Pagos en el
   ambiente de pruebas de Wompi. Va siempre antes del paso 3.
2. Versión nueva aprobada en las dos tiendas, retenida sin publicar (lanzamiento manual).
3. Liberación, en una hora de poca demanda, con administradores revisando y avisada antes a los
   conductores con las promociones que ya existen: el usuario libera la versión 1.0.13 en las dos
   tiendas, al 100 % (sin lanzamiento por fases). No se publica nada más. Desde ahí, quien actualiza
   está en la fase previa y no acepta hasta que un administrador lo valide; quien no actualiza sigue
   con la membresía (periodo 3). Decisión del usuario: se acepta con esta preparación, sin
   interruptor extra (Riesgo de salida de la 002).
4. Versión mínima (paso obligatorio, RF-73): cuando la 1.0.13 ya está disponible en las dos tiendas
   (se comprueba en cada tienda), el usuario crea en Remote Config `update_title` y `update_message`
   con el texto general (RF-76) y sube `minimum_required_version` a "1.0.13" (RF-46). Esto no
   termina la membresía.
5. Fin de la membresía (RF-72): unas horas después del paso 4, para que la caché de Remote Config
   alcance a las versiones viejas (hasta unas 6 horas, P5), un administrador toca "Terminar
   membresías" en Configuración y pasa las dos confirmaciones. El usuario comprueba que la fila
   muestra la fecha. Desde ahí todos están en la fase previa: las reglas exigen la identidad también
   a las versiones viejas y se apagan las funciones de membresía (RF-57).
6. Entrada en vigor, cuando haya suficientes conductores validados, en una hora de poca demanda y
   con administradores disponibles: el usuario toca "Activar comisión" y el servidor registra el
   instante con su hora. Desde ahí rigen la comisión y el saldo, y solo reciben los validados. Si
   se hace antes del paso 5, también termina la membresía y el paso 5 ya no hace falta.
7. Pasar Wompi a producción cuando se haya probado (RF-53).
8. Después de que Apple apruebe la app con la recarga, encender los bonos (RF-24).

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
- Aviso previo de la comisión dentro de la app antes del cambio (RF-43 eliminado). El aviso de que la
  validación será obligatoria es de la 002 (RF-47) y no menciona la comisión.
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
  por carrera, instante de entrada en vigor, instante del fin de la membresía
  (`config/comision.finMembresia`, RF-72), configuración
  del costo de transacción y pagos por transferencia pendientes (RF-67). El grupo de prueba
  (`config/comision.pruebas`) lo escribe el usuario en la consola. No pueden vivir en el perfil: él puede editarlo y borrarlo.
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
  quien pierde ese nivel y, al activar la entrada en vigor, la de quien no lo cumple (RF-65). La de
  quien lo cumple se conserva.
- **`penalizaciones` y `sanciones_conductores`:** sin cambios.
- **Remote Config:** claves nuevas `update_title` y `update_message` (RF-76), que crea el usuario
  con el texto general. `minimum_required_version` pasa a "1.0.13" en el paso 4.
  `minimum_required_version` y `latest_version` no cambian de nombre ni de formato.

## Requiere permiso expreso del usuario
Aprobar esta spec no lo autoriza; se pide en el plan, con el detalle.
1. Cambiar las reglas de Firestore: condición única de RF-2 y RF-37, envío de contraofertas (RF-17),
   cierre del hueco de RF-35, escritura en `conductores_conectados` con el nivel de recibir de RF-2
   (RF-16), lectura de solicitudes abiertas solo con ese nivel (RF-66) y fecha de asignación del
   servidor (RF-63). Además, en la fase previa, desde el fin de la membresía (RF-71, RF-72): al
   asignar, se **reemplaza** un requisito por otro, la membresía vigente por la identidad validada
   (sin deshabilitar ni pausa), en toda escritura que ponga o cambie un conductor; al enviar una
   contraoferta escribiendo la solicitud, se **añade** la identidad validada (hoy no se exige nada).
   No se relaja nada: no hay ningún momento en que valga "membresía o identidad", y antes del fin
   de la membresía las reglas de la rama vieja quedan exactamente como hoy.
2. Dejar sin uso los campos de membresía de `usuarios` y apagar `onMembresiaActivada`,
   `expirarMembresiasVencidas` y `recordarMembresias` (RF-57), desde el fin de la membresía o la
   entrada en vigor, lo que pase primero.
3. Que el servidor borre presencias de `conductores_conectados` (RF-65), y cualquier escritura sobre
   documentos existentes en la entrada en vigor, si el plan la necesitara (RF-41).
4. Wompi: secretos en el gestor de secretos de Firebase (los configura el usuario) y cualquier
   dependencia nueva. No se prevé ninguna: abrir el navegador ya se hace en la app.
5. Eliminar archivos de la membresía (pantallas de activación, membresías y comprobantes). Los datos
   no se borran.
6. Canales de notificación nuevos, si hicieran falta.
7. Subir la versión mínima requerida en Remote Config a "1.0.13" cuando la versión nueva esté
   disponible en las dos tiendas, que obliga a actualizar también a los clientes (RF-73). No
   registra nada en el servidor.
8. Publicar en el orden de arriba. Lo hace el usuario.
9. Crear en la consola de Remote Config las claves `update_title` y `update_message` con el texto
   general (RF-76). Lo hace el usuario. El aviso de actualización no necesita dependencias
   nuevas (ya se abre la tienda y se lee Remote Config).
10. El botón "Terminar membresías" y su función invocable de administrador (RF-72), que cambia qué
    exigen las reglas a las versiones viejas. Lo toca un administrador en el paso 5.
11. Crear `config/comision` en la consola antes de la publicación (paso 1). Lo hace el usuario.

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
- La tarea programada de RF-51 no suma tareas: reemplaza a `expirarMembresiasVencidas`, que deja de
  vencer membresías desde el fin de la membresía (RF-57).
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
- **Membresías vigentes:** quien pagó días que no usará puede reclamar; con la versión nueva, y para
  todos desde el fin de la membresía, ya no le sirve, y sin validarse no puede aceptar.
- **Pocos conductores el día que sale la versión nueva:** quien actualiza no acepta hasta que lo
  validen; quien no actualiza acepta con su membresía solo hasta el fin de la membresía (002,
  Riesgo de salida). El usuario lo acepta con preparación: hora de poca demanda, administradores
  revisando y aviso previo por promociones, sin interruptor extra.
- **Periodo 3 (liberación → fin de la membresía), riesgo aceptado por el usuario (2026-12-22:
  "Sí, son unas horas"):** las versiones viejas con membresía aceptan sin validar, y eso premia no
  actualizar durante unas horas. Lo acotan subir la versión mínima en cuanto la versión esté
  disponible en las dos tiendas (RF-73) y tocar "Terminar membresías" unas horas después (RF-72).
- **Caché de Remote Config (P5, riesgo aceptado):** tras subir la mínima, una versión vieja puede
  tardar hasta unas 6 horas en ver la actualización obligatoria y mientras tanto sigue como hoy. Con
  el botón, ese hueco solo importa si "Terminar membresías" se toca antes de que pase; por eso el
  paso 5 espera unas horas.
- **Olvidar el paso 5:** sin "Terminar membresías", las versiones viejas con membresía siguen
  aceptando sin validar hasta la entrada en vigor. Lo evita el Orden de publicación; la fila del
  botón muestra si ya se hizo.
- **Rama vieja sin RF-56 en las reglas:** en la fase previa, una app vieja modificada podría quedar
  con dos carreras a la vez, como hoy. Se cierra en la entrada en vigor: desde ella ninguna app
  puede quedar asignada escribiendo la solicitud y solo asignan las funciones, con la condición de
  RF-2 (RF-37, RF-46; D-1 del plan).
- **Pocos conductores el día del cambio:** solo reciben los validados en la fase previa de la 002; los
  demás no reciben hasta que un administrador los apruebe. El usuario lo conoce y lo acepta ("para que
  todos sean igual"). Lo reducen activar cuando haya suficientes validados, elegir la hora y tener
  administradores revisando.
- **Requisitos de Wompi** para devoluciones y contracargos.

## Criterios de finalización
Con cuentas de prueba y el ambiente de pruebas de Wompi. Salvo que se diga otra cosa, el conductor ya
hizo su primera carrera y cumple lo demás de RF-2.

- [ ] CA-1 (RF-1 a RF-3): desde la entrada en vigor, un conductor nuevo sin aprobar no recibe avisos de solicitudes, no aparece
      en el mapa del cliente y no puede aceptar ni contraofertar; en las pruebas de reglas su
      presencia y su lectura de solicitudes abiertas se rechazan. Tras la aprobación del administrador
      sí. Nadie le cobra ni le pide comprobante, y ninguna pantalla del conductor en la versión
      nueva habla de membresía. El historial de pagos de membresía del administrador sigue (RF-45).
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
- [ ] CA-10 (RF-2, RF-16, RF-17): desde la entrada en vigor, con $1.999 recibe el aviso y ve la solicitud, y aparece en el mapa
      del cliente; en las pruebas de reglas su presencia en `conductores_conectados` y su lectura de
      solicitudes abiertas se permiten, y su aceptación y su contraoferta son rechazadas. Con $2.000
      se aceptan.
- [ ] CA-11 (RF-17, RF-19): desde la entrada en vigor, en las pruebas de reglas, con $2.000 y una carrera de $25.000 se rechaza
      enviar la contraoferta y la asignación por aceptación propia y por contraoferta aceptada por el
      cliente; con $2.500 se permite en todos los casos. Con $1.999 se rechaza en cualquier carrera.
- [ ] CA-12 (RF-19): desde la entrada en vigor, con $2.000 puede aceptar una de $20.000 y queda en $0; en una de $25.000 la app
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
- [ ] CA-23 (RF-34, RF-35): en las pruebas de reglas, ni el conductor ni un administrador desde la
      app pueden escribir saldo, movimientos, recargas, marcas, instante de entrada en vigor,
      `config/comision.finMembresia` ni pagos por transferencia; el conductor tampoco puede crear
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
- [ ] CA-26 (RF-41, RF-44 a RF-46, RF-57, RF-64, RF-65): el instante lo registra el servidor y la app no puede
      escribirlo. La confirmación del administrador dice que los validados siguen recibiendo y no
      dice que ningún conductor recibe. El día del cambio se prueban un conductor sin validar que
      recibía en la fase previa (deja de recibir y sale del mapa en menos de 1 minuto hasta que lo
      aprueban), uno validado en la fase previa y conectado (sigue en el mapa y recibiendo, sin
      reconectarse), uno deshabilitado (sigue sin
      recibir), uno con una carrera asignada antes del cambio (la termina, no paga comisión y conserva
      su primera carrera) y uno con la versión anterior (ve la actualización obligatoria). Desde el
      fin de la membresía, escribir `membresia: 'activa'` desde la versión vieja del administrador
      no activa, no deja aceptar, no da saldo ni envía aviso, y no llegan recordatorios de membresía. Los pagos de membresía se siguen viendo. No se escribe en los documentos existentes de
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
- [ ] CA-34 (RF-55, RF-56, RF-2, RF-68): desde la entrada en vigor (en la fase previa, lo mismo sin
      saldo: CA-47 y CA-29 de la 002), si el cliente cambia la oferta mientras el conductor la mira,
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
- [ ] CA-41 (RF-65): desde la entrada en vigor, pausar, deshabilitar o dejar sin validar a un conductor conectado lo quita del
      mapa del cliente y del reparto en menos de 1 minuto; quedarse sin saldo no lo quita. En las
      pruebas de funciones, activar la entrada en vigor con tres presencias publicadas antes del
      instante (un validado, uno en revisión y uno sin estado de identidad) conserva la del validado
      y quita las otras dos; el validado sigue en el reparto y su lectura de abiertas se permite.
- [ ] CA-42 (RF-66): desde la entrada en vigor, en las pruebas de reglas, la lectura de solicitudes abiertas se rechaza a un
      conductor sin activar, sin validar, en pausa, deshabilitado o con foto pendiente, y a un cliente
      que se puso rol de conductor; se permite a uno validado con saldo $0.
- [ ] CA-43 (RF-67): la primera carrera de un conductor, gratis para un cliente nuevo, no cambia su
      saldo, no cobra comisión, gasta su primera carrera y deja un pago por transferencia pendiente
      con el valor que cubre Ride (se prueba con la 003).
- [ ] CA-44 (RF-69): en "Mi saldo" se ven las cinco filas ("$10.000 · pagas $11.200") sin desplazar
      en un teléfono grande; la elegida está resaltada, el desglose solo sale para ella junto a
      Pagar, y al elegir otra cambian el desglose y el monto del botón. En teléfono pequeño y con la
      letra ampliada nada se corta.
- [ ] CA-45 (RF-41, RF-44; 002 RF-46): en la fase previa, un conductor validado sin membresía y con
      saldo $0 recibe, acepta y completa una carrera de $6.000 sin descuento, y su primera carrera
      sigue disponible para la entrada en vigor; uno sin validar con membresía vigente y la versión
      nueva recibe pero no puede aceptar. "Activar comisión" muestra el texto de RF-64.
- [ ] CA-46 (RF-70, RF-54): en la fase previa, un conductor validado fuera del grupo de prueba no ve
      "Mi saldo" en Cuenta ni en el inicio, ni avisos de saldo, de recarga o de la primera carrera;
      en las pruebas de funciones `crearRecarga` lo rechaza y no crea el pago. Uno del grupo de
      prueba, desde su fecha, ve "Mi saldo" y recarga. Al activar la entrada en vigor, el primero ve
      "Mi saldo" sin reiniciar la app.
- [ ] CA-47 (RF-71, RF-72, RF-57): en las pruebas de reglas y de funciones, antes del fin de la
      membresía, la asignación escribiendo la solicitud sigue exactamente como hoy (con membresía
      vigente se permite, sin ella se rechaza, también a un validado), y `aceptarSolicitud` ya
      exige la identidad y no mira la membresía. Con `finMembresia` registrado y sin
      `entradaEnVigor`, asignarse o contraofertar escribiendo la solicitud se rechaza sin identidad
      validada, deshabilitado o en pausa (con o sin membresía) y se permite a un validado sin
      membresía; un cliente con la versión vieja que acepta una contraoferta se rechaza si la
      contraoferta ya no está, si el valor no es el de la oferta o si el conductor que la envió no
      está validado, está deshabilitado o en pausa, y se permite en el caso válido, sin pasar del
      límite de 10 lecturas. Con `entradaEnVigor` registrado (haya o no `finMembresia`), ninguna
      app puede asignarse, contraofertar ni aceptar una contraoferta escribiendo la solicitud, ni
      siquiera un validado: solo las funciones asignan, porque las reglas no ven el saldo (RF-17,
      RF-37, D-1); un cliente no puede poner un conductor sin validar pasando la
      solicitud a `en ruta` u otro estado; las funciones de membresía dejan de actuar y no envían
      avisos ni recordatorios. Un conductor sin validar con una carrera ya asignada la lleva hasta
      `completado`, y puede cancelarla. (corregido 2026-12-22 tras la validación)
- [ ] CA-48 (RF-74, RF-76): con una versión instalada menor que `minimum_required_version`, en
      Android y en iPhone, como cliente, conductor y administrador, al abrir la app y al volver a
      ella sale la pantalla completa de marca: fondo crema (el color con nombre de la paleta) en
      claro y `#121417` con brillo ámbar en oscuro, barra de estado del color del fondo, ícono y
      nombre "Ride", carro y moto sobre el halo, título, texto, "Actualizar" y "Versión {nueva} ·
      Tu versión {instalada}". No hay texto rojo ni "(mínimo X)". El botón atrás y el gesto de
      volver no la cierran y no se ve la app detrás; "Actualizar" abre Google Play o App Store; al
      volver sin actualizar sigue ahí. Se prueba con una compilación local de una versión más baja
      que la mínima o en un entorno de prueba, nunca subiendo la mínima en producción.
- [ ] CA-49 (RF-75): con una versión más nueva en la tienda y la instalada no menor que la
      mínima, sale la tarjeta con la ilustración, "Más tarde" a la izquierda y "Actualizar" a la
      derecha; "Más tarde", atrás y tocar fuera la cierran; "Actualizar" abre la tienda.
- [ ] CA-50 (RF-76): en las pruebas, con `update_title` y `update_message` puestas se ven esos
      textos; con cada una ausente, vacía o solo con espacios se ve su texto por defecto, en la
      obligatoria y en la opcional. Ni los textos por defecto ni los creados en la consola dicen
      comisión, saldo ni pagos. Sin la versión de la tienda sale la de `latest_version` ("Versión
      {nueva} · Tu versión {instalada}"); sin ninguna de las dos, solo "Tu versión {instalada}".
- [ ] CA-51 (RF-74, RF-75): las dos pantallas revisadas en teléfono pequeño, grande y tablet, con
      el contenido centrado con ancho máximo, con la letra del sistema ampliada y un texto largo de
      prueba (nada se corta; si no cabe, se desplaza), en claro y oscuro, con los botones visibles
      en los dos modos.
- [ ] CA-52 (RF-72, RF-34, RF-57): en las pruebas de funciones y de reglas, "Terminar membresías"
      solo lo puede usar un administrador (un conductor o un cliente se rechazan); registra
      `config/comision.finMembresia` con la hora del servidor; una segunda llamada, o dos a la vez,
      no lo mueven y responden que ya estaba hecho; con `entradaEnVigor` ya registrada no escribe
      nada; ninguna app escribe `finMembresia` directamente. En el panel, el botón pide las dos
      confirmaciones con los textos de RF-72, cancelar en cualquiera no registra nada, y después la
      fila muestra la fecha; con la comisión activada antes, muestra que terminaron con ella.
- [ ] CA-53 (RF-73): en el lanzamiento queda anotado que `minimum_required_version` se subió a
      "1.0.13" solo después de comprobar que la 1.0.13 está publicada al 100 % en Google Play y en
      App Store, y que "Terminar membresías" se tocó unas horas después de subirla.
- [ ] CA-54 (RF-77): tras el paso 4 real, un teléfono que todavía tiene la 1.0.12 muestra su
      diálogo de hoy ("Nueva actualización", "Esta actualización es obligatoria para continuar
      (mínimo 1.0.13)"), no la pantalla de marca, y su botón abre la tienda.
- [ ] CA-55 (RF-70): un conductor validado cuyo uid está en el grupo de prueba con una fecha
      futura no ve "Mi saldo" antes de ella y lo ve al llegar, sin reiniciar la app. La app lo sabe
      por su propio `conductores_estado` o por una función invocable, sin leer la lista `pruebas`.
