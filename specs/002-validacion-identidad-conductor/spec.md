# 002 — Validación de identidad del conductor
Estado: aprobada, 2026-12-21 · aprobada 2026-12-22 (cambios "Validación previa", "Aceptar exige
validación", aclaraciones del QA, "Terminar membresías" y segunda pasada del QA)

La aprobación del usuario confirmó todas las interpretaciones y propuestas que antes iban marcadas
(ver "Decisiones confirmadas en la aprobación").

> **Cambio del 2026-12-22 (decisión del usuario: "Validar y seguir recibiendo").** Antes de la
> entrada en vigor, todo conductor no validado ve la alerta y puede hacer el flujo completo, sin dejar
> de recibir solicitudes con las reglas de membresía de hoy (superado por la corrección "Aceptar
> exige validación"). Desde la entrada en vigor solo reciben
> los validados. Así la app no se queda sin conductores el día que se active. Nuevo: RF-46 y RF-47,
> CA-25 a CA-29. Ajustados: Objetivo, Definiciones, RF-1 a RF-6, RF-18, RF-25 a RF-27, RF-31,
> RF-40, RF-44, RF-45, Riesgo de salida, Casos límite, Fuera de alcance, Dependencias, CA-1, CA-3,
> CA-13 y CA-18.
>
> **Respuestas del usuario (2026-12-22):** textos con "Pronto será obligatoria" (RF-47, sin cambios);
> en la fase previa el cliente ve la foto de perfil como hoy y la aprobada solo desde la entrada en
> vigor (RF-27, RF-28); al activar la comisión, los validados conectados siguen en el mapa y
> recibiendo sin reconectarse, y solo salen los que no cumplen el nivel de recibir (RF-40, CA-26;
> RF-65 de la 001); la spec 001 se actualiza para que coincida.
>
> **Corrección del 2026-12-22, "Aceptar exige validación" (palabras del usuario: "todos los
> conductores deben validarse la foto con el admin; como se retiró la membresía, todos reciben
> solicitudes, pero al aceptar una les salta la alerta de que deben validarse para continuar, y al
> tocarla los lleva a validar; las comisiones se activan después, cuando el admin lo decida").**
> Reemplaza lo anterior en un punto: en la fase previa **la membresía ya no decide nada**. Reciben
> y aparecen en el mapa todos los conductores no deshabilitados ni en pausa, sea cual sea su
> identidad, pero **aceptar y contraofertar exige la identidad validada**, comprobado por el
> servidor. Sin comisión ni saldo en esa fase. Desde la entrada en vigor todo sigue igual que antes.
> Siguen valiendo: "Pronto será obligatoria" solo donde sigue siendo cierto (recibir), foto de
> perfil en la fase previa, los validados conectados siguen en el mapa al activar y la 001 se
> alinea. Nuevo: RF-48 (diálogo al aceptar), CA-30 y CA-31. Ajustados: Objetivo, Definiciones,
> RF-18, RF-25, RF-26, RF-31, RF-44, RF-46, RF-47, Riesgo de salida, Casos límite, Fuera de
> alcance, Dependencias, Requiere permiso, CA-18 y CA-25 a CA-29.
>
> **Respuestas del usuario a la corrección (2026-12-22):** el día que sale la versión nadie está
> validado y se acepta con preparación, sin interruptor extra (Riesgo de salida); las reglas de
> Firestore exigen la identidad validada también a las versiones viejas (Requiere permiso, 1); las
> reglas y funciones de la fase previa se publican justo al liberar la versión, como segunda
> publicación, y después se sube la versión mínima (superado por la respuesta C de las
> aclaraciones: una sola publicación, y las versiones viejas pasan a la fase previa en el fin de
> la membresía, al subir la versión mínima); el conductor recién registrado recibe como todos sin
> poder aceptar (Casos límite, Riesgos); con la validación bloqueada, "Escribir a soporte" lleva al
> chat de soporte (RF-48).
>
> **Aclaraciones del QA (2026-12-22, con las respuestas del usuario A a D de la 001).** Una sola
> publicación; la versión nueva entra en la fase previa al usarse y las versiones viejas en el fin
> de la membresía (RF-72 de la 001). Aceptar en la fase previa exige además lo de hoy (RF-71 de la
> 001). Los pasos de una carrera ya asignada no exigen la identidad. RF-48 tiene textos para
> después de la entrada en vigor, un diálogo genérico y el estado en el rechazo del servidor.
> Ajustados: Objetivo, Quién lo usa, Definiciones, RF-3, RF-44, RF-46, RF-48, Riesgo de salida,
> Casos límite, Dependencias, Requiere permiso, CA-29 y CA-31. Nuevos: CA-32 y CA-33.
>
> **Respuestas del usuario a las aclaraciones (2026-12-22).** Se acepta el periodo entre la
> liberación y el fin de la membresía ("Sí, son unas horas"), en que una versión vieja con
> membresía acepta sin validar (Riesgos de la 001; que el fin de la membresía lo dispare Remote
> Config quedó superado por "Terminar membresías"). En la fase previa las reglas controlan solo la
> asignación; los pasos del viaje, desde la entrada en vigor (RF-37 de la 001: "Solo la
> asignación"). La actualización obligatoria de la versión nueva es la pantalla de marca de la 001
> (RF-73 a RF-77). Ajustados: RF-44 y Dependencias.
>
> **Cambio del 2026-12-22, "Terminar membresías" (con la 001), y segunda pasada del QA.** El fin
> de la membresía lo marca un administrador con el botón "Terminar membresías" (RF-72 de la 001),
> unas horas después de subir la versión mínima a "1.0.13"; la entrada en vigor también lo marca si
> llega antes. El grupo de prueba cambia solo las funciones; las reglas le aplican la fase previa
> (riesgo aceptado). Ajustados: Definiciones (fase previa con la redacción de la 001, periodos),
> encabezado de "Quién puede trabajar", RF-2, RF-44 (una regla por periodo), RF-46, Riesgo de
> salida, Casos límite, Requiere permiso (7 y 8), CA-19, CA-25, CA-28 y CA-31.

## Problema y objetivo
Hoy la app solo comprueba que en la foto de perfil se vea una cara. Nadie comprueba que quien se
registra como conductor sea la persona de esa foto.

Objetivo: que un administrador compare la foto de perfil de cada conductor, nuevo o actual, con
fotos tomadas en el momento, y que cambiar la foto obligue a repetir esa revisión. Se exige en dos
pasos:
- **Desde la versión nueva (fase previa, RF-46): para aceptar.** Todos los conductores no
  deshabilitados ni en pausa reciben solicitudes, pero solo el validado puede aceptarlas o
  contraofertar. Para las versiones viejas rige desde el fin de la membresía (RF-72 de la 001).
- **Desde la entrada en vigor: también para recibir.** Ningún conductor sin validar recibe
  solicitudes. Con palabras del usuario: "Que no le salga ninguna hasta que el administrador los
  valide. Para que todos sean igual." El que ya está validado sigue recibiendo sin más pasos.

Alcance de la garantía: confirma que quien se tomó las fotos **es la persona de la foto de perfil el
día de la revisión**. No confirma su nombre ni sus documentos.

**Límites conocidos y aceptados:**
- Se valida al activarse y al cambiar la foto, no en cada solicitud ni cada día. Si después otra
  persona usa la cuenta, no se detecta.
- La comparación es a ojo. Una foto de otra foto o de una pantalla podría engañar al administrador.
- La app no ofrece la galería, pero una app modificada puede enviar fotos guardadas como si fueran
  capturas. La única defensa es el administrador.

## Quién lo usa
- **Conductor:** se toma las fotos, ve el estado de su revisión y corrige si lo rechazan.
- **Administrador:** compara las fotos, aprueba (y con eso activa) o rechaza con un motivo, y
  desbloquea.
- **Cliente:** no hace nada nuevo. Desde la entrada en vigor solo ve fotos de conductor aprobadas;
  en la fase previa ve la foto de perfil, como hoy (RF-27).

## Definiciones
- **Foto de perfil propuesta:** la que el conductor quiere usar y todavía no se ha aprobado.
- **Foto aprobada:** la última que aceptó un administrador. Desde la entrada en vigor es la única
  que ven los clientes; en la fase previa ven la foto de perfil (RF-27).
- **Capturas:** las fotos tomadas en el momento con la cámara para comparar.
- **Envío:** una foto de perfil más sus capturas, enviadas a revisión.
- **Intento:** un envío rechazado por las fotos. Máximo 3 por ciclo.
- **Ciclo:** empieza al pedirse una validación y termina al aprobarse.
- **Entrada en vigor:** la de la 001: un instante único que registra el servidor con su propia hora
  cuando el usuario la activa (RF-64 de la 001). Desde ahí la validación es obligatoria para todos. No
  hay corte aparte.
- **Fase previa:** la de la 001: para cada conductor, el tiempo en que la comisión todavía no rige
  para él: antes de la entrada en vigor y antes de su fecha en el grupo de prueba
  (`config/comision.pruebas`; esta fecha, solo en las funciones). Empieza para la versión nueva en
  cuanto el conductor la usa (las funciones que usa ya no miran la membresía) y para las versiones
  viejas en el fin de la membresía. No hay membresía, comisión, saldo exigido ni "Mi saldo"; reciben
  todos los conductores no deshabilitados ni en pausa y solo aceptan o contraofertan los validados
  (RF-46). Para el grupo de prueba, solo en las funciones; las reglas le aplican la fase previa
  (riesgo aceptado).
- **Fin de la membresía:** el de la 001: el instante en que un administrador toca "Terminar
  membresías" (RF-72 de la 001), o la entrada en vigor si llega antes. Subir la versión mínima no lo
  marca.
- **Periodos** (los de la 001): (1) antes de la publicación, todo como hoy; (2) de la publicación a
  la liberación, las versiones publicadas siguen con la membresía y la versión nueva solo la usan
  cuentas de prueba y la revisión de las tiendas, ya en la fase previa (o en modo comisión desde su
  fecha, si están en el grupo de prueba); (3) de la liberación al fin de la membresía, quien
  actualiza está en la fase previa y quien no, sigue con la membresía; (4) del fin de la membresía
  a la entrada en vigor, todos en la fase previa; (5) desde la entrada en vigor, comisión y saldo.

| Estado de identidad | Qué significa | Fase previa: ¿recibe? / ¿acepta? | Desde la entrada en vigor: ¿recibe? |
|---|---|---|---|
| Sin validar | Falta enviar las fotos | Sí / No | No |
| En revisión | Enviadas, un administrador debe decidir | Sí / No | No |
| Rechazada | Puede corregir y enviar de nuevo | Sí / No | No |
| Bloqueada | Tres rechazos por las fotos; debe hablar con soporte | Sí / No | No |
| Validada | Aprobada por un administrador | Sí / Sí, sin saldo ni comisión | Sí, si cumple lo demás del nivel de recibir (RF-1); para aceptar necesita además el saldo |

En la fase previa, recibir y aceptar exigen además no estar deshabilitado ni en pausa; lo demás,
como hoy (RF-46).

## Requisitos funcionales

### Quién puede trabajar
RF-1 a RF-3 rigen desde la entrada en vigor (o desde la fecha del grupo de prueba: para el grupo de
prueba, solo en las funciones; las reglas le aplican la fase previa, riesgo aceptado). En la fase
previa rige RF-46. RF-4 y RF-5 valen en las dos.
- RF-1: El servidor DEBE aplicar la condición única de la 001 (RF-2), en dos niveles:
  - **Puede recibir y aparecer:** activado (aprobado aquí), sin cambio de foto pendiente de aprobar,
    no deshabilitado y sin pausa por cancelaciones. El saldo no cuenta en este nivel.
  - **Puede aceptar o contraofertar:** lo anterior, sin otra carrera activa y con el saldo exigido de
    la 001 (el mayor entre $2.000 y la comisión de esa carrera), salvo en su primera carrera sin
    comisión (RF-10 y RF-18 de la 001, decididos por el usuario), que omite solo el saldo, nunca lo
    demás.
  Es la misma condición en 001, 002 y 003, se comprueba en un solo lugar y no depende de ningún dato
  que escriba el propio conductor.
- RF-2: MIENTRAS el conductor no esté validado, el sistema NO DEBE enviarle avisos de solicitudes,
  dejarle leer solicitudes abiertas ni mostrarlo disponible en el mapa del cliente. Lo garantiza el
  servidor: las reglas rechazan que publique su presencia en `conductores_conectados` (hoy cualquier
  usuario escribe la suya, `firestore.rules`) y que lea las solicitudes abiertas (hoy las lee
  cualquier cuenta con rol de conductor, con nombre, teléfono y ubicación del cliente; RF-66 de la
  001), y el aviso de solicitud nueva sale solo a quien cumple el nivel de recibir de RF-1. CUANDO
  deja de estar validado (por ejemplo, al confirmar un cambio de foto), el servidor DEBE quitar su
  presencia en ese momento: sale del mapa del cliente en menos de 1 minuto, también el día de la
  entrada en vigor (RF-65 de la 001). Lo mismo vale si está sin activar, deshabilitado o en pausa. La
  falta de saldo, en cambio, no le quita avisos, solicitudes ni presencia: solo le impide aceptar y
  contraofertar (001, RF-16 y RF-17). Lo que hacen las reglas (presencia y lectura de abiertas) rige
  solo desde la entrada en vigor: para el grupo de prueba antes de ella, solo en las funciones (el
  aviso de solicitud nueva); las reglas le aplican la fase previa (riesgo aceptado).
- RF-3: MIENTRAS el conductor no esté validado, el servidor DEBE impedir que envíe una contraoferta y
  que quede asignado a una carrera, tanto si acepta él como si un cliente acepta una contraoferta que
  envió antes, aunque la app esté modificada o sea vieja. Lo mismo si está en pausa, deshabilitado o
  tiene otra carrera activa. Cubre toda escritura que ponga o cambie un conductor, también la que
  lo hace pasando una solicitud abierta a otro estado (RF-37 de la 001). Los pasos de una carrera
  ya asignada no exigen la identidad (RF-4).
- RF-4: SI el conductor deja de estar validado con una carrera en curso, o la tenía asignada sin
  estar validado cuando empezó su fase previa, ENTONCES el sistema DEBE dejarle terminarla con
  normalidad: "en espera", "en camino", "en ruta", "completado", "sin respuesta" y "cancelado" de
  una carrera ya asignada no exigen la identidad. Solo se exige al asignar.
- RF-5: MIENTRAS el conductor no esté validado, el sistema DEBE dejarle usar su cuenta, su historial,
  el soporte y el modo cliente.

### Pedir la validación
- RF-6: MIENTRAS un conductor no esté validado, cada vez que entre a la app el sistema DEBE mostrarle
  la alerta "Validar identidad", con el motivo y un botón para empezar. Vale también en la fase previa,
  con los textos de RF-47.
- RF-7: El sistema NO DEBE pedir la validación en cada solicitud, cada día ni por vencimiento.
- RF-8: ANTES de la primera captura, el sistema DEBE explicar qué fotos se toman, para qué, quién las
  ve y cuánto se guardan, y pedir una autorización expresa, separada de los términos. DEBE quedar
  registrada con fecha y versión del texto. Lo pide la protección de datos; el texto lo revisa un
  abogado.
- RF-9: SI el conductor no autoriza, ENTONCES el sistema NO DEBE tomar ni enviar capturas, y DEBE
  explicarle la consecuencia y cómo contactar a soporte.

### Foto de perfil y capturas
- RF-10: SI el conductor no tiene foto de perfil, o la suya no muestra exactamente una cara clara,
  ENTONCES el sistema DEBE pedirle una antes de las capturas, sin contarlo como intento.
- RF-11: CUANDO el conductor inicia la validación, el sistema DEBE tomarle 3 capturas de frente con
  la cámara, en el momento. No se piden poses
  laterales (simplificación de la revisión). La app NO DEBE ofrecer la galería ni archivos.
- RF-12: SI en una captura no se ve exactamente una cara clara, ENTONCES el sistema DEBE pedir
  repetirla con una indicación concreta, sin contarlo como intento.
- RF-13: CUANDO se completa el envío, el sistema DEBE dejarlo "En revisión", avisar a los
  administradores y decirle al conductor que debe esperar. Un envío incompleto no cuenta ni llega a
  revisión.
- RF-14: SI falla la cámara o la red, ENTONCES el sistema NO DEBE contarlo como intento y DEBE
  permitir reintentar.

### Revisión del administrador
- RF-15: El sistema DEBE mostrarle al administrador las revisiones pendientes, de la más antigua a la
  más reciente, y cuántas hay.
- RF-16: CUANDO el administrador abre una revisión, el sistema DEBE mostrarle juntas la foto
  propuesta, las capturas, los datos, el vehículo y la placa, los intentos usados y los motivos
  anteriores.
- RF-17: SI el conductor ya tuvo una foto aprobada, ENTONCES el sistema DEBE mostrarla junto a la
  nueva, para comprobar que sigue siendo la misma persona y no solo que las fotos nuevas coinciden
  entre sí.
- RF-18: CUANDO el administrador aprueba, el sistema DEBE validar la identidad, publicar la foto y
  activar al conductor en la misma decisión: es la única forma de quedar activado (001, RF-1). DEBE
  avisarle y, desde la entrada en vigor, dejarlo recibir solicitudes en menos de 1 minuto, sin
  reiniciar la app, si cumple lo demás del nivel de recibir de RF-1; para aceptarlas necesita además
  el saldo de la 001. En la fase previa ya recibía: la aprobación le deja aceptar y contraofertar
  en menos de 1 minuto, sin reiniciar la app (RF-46).
- RF-19: CUANDO el administrador rechaza, el sistema DEBE exigir un motivo y decir si es por las fotos
  o por los datos, el vehículo o la placa. Solo el rechazo por las fotos cuenta un intento. En los dos
  casos el conductor ve el motivo, los intentos que le quedan y cómo corregir, sin acusarlo, y vuelve
  a enviar por el mismo flujo.
- RF-20: eliminado (revisión: se sigue un solo flujo; el rechazo por datos, vehículo o placa ya no
  gasta intento según RF-19, y no existe "identidad aprobada sin activar").
- RF-21: CUANDO se rechaza por las fotos el tercer envío, el sistema DEBE dejar la identidad
  "Bloqueada", impedir más envíos y llevar al conductor al chat de soporte.
- RF-22: CUANDO un administrador lo desbloquea, el sistema DEBE dejarlo "Sin validar", con 3 intentos
  nuevos, y avisarle. Desbloquear no aprueba.
- RF-23: El sistema DEBE registrar quién decidió, cuándo, qué decidió y el motivo.
- RF-24: SI dos administradores revisan el mismo envío, ENTONCES el sistema DEBE aplicar solo la
  primera decisión y avisar al segundo que ya se resolvió. Una decisión solo vale para el envío que se
  vio.

### Cambio de foto de perfil
- RF-25: ANTES de que un conductor validado confirme una foto nueva, el sistema DEBE avisarle que
  dejará de recibir solicitudes hasta que un administrador la apruebe, y permitirle desistir. En la
  fase previa el aviso DEBE decir que no podrá aceptar solicitudes hasta que un administrador la
  apruebe, sin decir que deja de recibir (texto en RF-47).
- RF-26: CUANDO confirma el cambio, el sistema DEBE dejarlo "Sin validar" y pedirle validar en ese
  momento y cada vez que entre a la app. Enviar las fotos no lo habilita; lo habilita la aprobación.
  En la fase previa sigue recibiendo, pero no puede aceptar ni contraofertar hasta la aprobación; si
  no lo aprueban antes de la entrada en vigor, desde ella deja también de recibir, como cualquier
  conductor sin validar.
- RF-27: Desde la entrada en vigor, MIENTRAS la foto nueva no esté aprobada, los clientes NO DEBEN
  verla. El conductor sí la ve, marcada como pendiente. En la fase previa el cliente ve la foto de
  perfil como hoy, aunque no esté aprobada (decisión del usuario, 2026-12-22).
- RF-28: Desde la entrada en vigor, el sistema DEBE garantizar que la foto del conductor que recibe el cliente en una solicitud,
  contraoferta o carrera sea la aprobada, y que el conductor no pueda cambiarla por ningún camino.
  Hoy la controla él: la sube a su propia carpeta de archivos, que él escribe y borra
  (`storage.rules`, carpeta del usuario), la copia la app al aceptar o contraofertar (al contraofertar
  escribe su propia entrada de `contraofertas`, con foto: `ofertaSuContraoferta` en
  `firestore.rules`), y su app puede
  reescribir cualquier `conductor.*` del viaje en curso (`updateDriverInfo`). La protección cubre
  todas las claves con que se lee la foto: `foto`, `fotoUrl`, `photoUrl`, `photo` e `imagen`.
- RF-29: MIENTRAS haya una carrera en curso, el sistema NO DEBE permitir cambiar la foto, y DEBE
  explicar que podrá hacerlo al terminar.
- RF-30: MIENTRAS haya un envío en revisión, el sistema NO DEBE permitir cambiar la foto.
- RF-31: SI la foto se cambia por otro camino (modo cliente, versión vieja o app modificada),
  ENTONCES el sistema DEBE dejar al conductor "Sin validar", y el cliente sigue viendo la aprobada.
  Nunca queda validado con una foto distinta de la aprobada. Vale también en la fase previa (sigue
  recibiendo, pero ya no acepta, RF-46): así nadie acepta ni llega a la entrada en vigor validado
  con otra foto.
- RF-32: El sistema DEBE dar 3 intentos nuevos solo si el cambio de foto parte de una identidad
  validada. Cambiarla con rechazos pendientes o estando bloqueado NO DEBE reiniciar la cuenta ni
  quitar el bloqueo.

### Integridad y privacidad
- RF-33: Solo el servidor o un administrador DEBEN poder escribir el estado, los intentos, el bloqueo,
  la decisión, la activación y la foto aprobada. El conductor solo puede iniciar un envío y consultar
  su estado y sus motivos.
- RF-34: Las capturas y la copia de la foto usada para comparar DEBEN guardarse donde solo las lean
  los administradores. Ni el dueño ni otro usuario pueden leerlas; una vez enviadas, el dueño tampoco
  puede reemplazarlas ni borrarlas por su cuenta. Sí puede pedir que se borren (RF-37).
- RF-35: CUANDO un conductor borra solo su perfil y lo crea otra vez con la misma cuenta, el sistema
  DEBE conservar su estado, sus intentos, su bloqueo y su activación. Eliminar la cuenta es otro caso:
  rige RF-37.
- RF-36: eliminado (simplificación de la revisión: no se avisa al administrador de teléfono, correo o
  placa de una cuenta bloqueada; queda en "Casos límite").
- RF-37: CUANDO el conductor elimina su cuenta o retira su autorización, el sistema DEBE borrar sus
  capturas y la copia de referencia, sacar su envío de la lista y dejarlo sin validar. Retirar la
  autorización no quita un bloqueo ni devuelve intentos. Conserva lo mínimo para RF-35
  durante el plazo que confirme un abogado.
- RF-38: El sistema DEBE borrar las capturas y la copia de referencia de cada envío en cuanto un
  administrador lo decide, se apruebe o se rechace. Conserva la foto aprobada mientras exista la
  cuenta y la decisión con su motivo, sin capturas. Los plazos los confirma un abogado.
- RF-39: Los avisos y registros técnicos NO DEBEN incluir las capturas ni enlaces a ellas.

### Fase previa (cambio y corrección del 2026-12-22)
- RF-46: MIENTRAS dure la fase previa de un conductor, el sistema DEBE:
  - mostrarle la alerta de RF-6 en el inicio cada vez que entre, si no está validado, y dejarle hacer
    todo el flujo: autorizar (RF-8), foto de perfil (RF-10), capturas (RF-11 a RF-14), revisión del
    administrador (RF-15 a RF-24, aprobar, rechazar y desbloquear), cambio de foto (RF-25 a RF-32) e
    integridad y privacidad (RF-33 a RF-39);
  - **recibir y aparecer:** enviarle los avisos de solicitudes nuevas, dejarle ver las abiertas y
    mostrarlo en el mapa del cliente si está conectado, no está deshabilitado ni en pausa y cumple lo
    demás de hoy, **sin mirar la membresía ni la identidad**. Ningún estado de identidad (sin validar,
    en revisión, rechazada o bloqueada) le quita solicitudes ni presencia;
  - **aceptar y contraofertar:** solo si su identidad está validada, no está deshabilitado ni en
    pausa. No hay comisión ni saldo exigido. Lo garantiza el servidor, no solo la app: no puede
    aceptar ni enviar una contraoferta, y no puede quedar asignado porque un cliente acepte una
    contraoferta suya enviada antes (por ejemplo, antes de un cambio de foto). Además, como hoy,
    sin otra carrera activa y con el valor que vio (RF-71 de la 001, que dice qué comprueban las
    funciones y qué las reglas). Vale para la versión nueva desde la publicación, y para las
    versiones viejas (que asignan escribiendo directamente la solicitud) y una app modificada desde
    el fin de la membresía; antes de él, las versiones viejas siguen con la membresía, como hoy;
  - no quitar su presencia de `conductores_conectados` por cambiar de estado de identidad.
  CUANDO termina su fase previa, rige lo de la entrada en vigor (RF-1 a RF-3 y RF-40) sin que el
  conductor tenga que hacer nada: el validado sigue recibiendo y el que no, deja de recibir.
- RF-47: El sistema DEBE mostrar textos distintos en la fase previa y después. En la fase previa
  ningún texto DEBE decir que el conductor no recibe solicitudes por su identidad, y todo texto que
  hable de la validación DEBE decir que hace falta para aceptarlas; desde la entrada en vigor se usan
  los textos de hoy. Ningún texto menciona membresía, comisión, saldo ni pagos. Los de la fase
  previa:

  | Dónde | Texto en la fase previa |
  |---|---|
  | Alerta del inicio, sin validar | **Valida tu identidad** · "La necesitas para aceptar solicitudes. Un administrador comprobará que eres la persona de tu foto de perfil." · botón **Empezar** |
  | Alerta del inicio, rechazada | **Validar identidad** · "Revisa qué corregir y envía tus fotos de nuevo. Sin la validación no puedes aceptar solicitudes." · **Corregir** |
  | Alerta del inicio, en revisión | **Identidad en revisión** · "Un administrador está revisando tus fotos. Podrás aceptar solicitudes cuando las apruebe." · **Ver** |
  | Alerta del inicio, bloqueada | **Validación bloqueada** · "Escríbenos por el chat de soporte para continuar. Sin la validación no puedes aceptar solicitudes." · **Ver** |
  | Autorización, nota | "La validación es obligatoria para aceptar solicitudes, y pronto lo será también para recibirlas. Si te validas ahora, no tendrás que hacer nada más cuando lo sea." |
  | "No autorizo" | **Sin autorización no podemos validarte** · "No tomaremos ni enviaremos ninguna foto. Sin validar tu identidad no puedes aceptar solicitudes, aunque te sigan llegando. Si tienes dudas, escríbenos por el chat de soporte." |
  | Retirar autorización | **¿Retirar tu autorización?** · "Borraremos las fotos que enviaste para validar tu identidad. No podrás aceptar solicitudes hasta que vuelvas a autorizar y un administrador te valide. Los intentos que ya usaste no se recuperan." |
  | Pantalla, en revisión | **Tus fotos están en revisión** · "Un administrador las comparará con tu foto de perfil y te avisaremos cuando termine. Mientras tanto te siguen llegando solicitudes, pero no puedes aceptarlas." |
  | Pantalla, validada | **Identidad validada** · "Ya puedes aceptar solicitudes." |
  | Cambiar foto (RF-25) | **¿Cambiar tu foto de perfil?** · "Si cambias tu foto, no podrás aceptar solicitudes hasta que un administrador apruebe la nueva y valide tu identidad otra vez. Te seguirán llegando mientras tanto." |
  | Aviso push, aprobada | **Identidad validada** · "Un administrador aprobó tus fotos. Ya puedes aceptar solicitudes." (desde la entrada en vigor, el de hoy: "Ya puedes recibir solicitudes en Ride.") |
  | Registro de conductor y ayuda | "Después valida tu identidad: cuando un administrador la apruebe, podrás aceptar viajes." |
  | Revisión del administrador, aprobada | "Ya puede aceptar solicitudes." |

  Los demás textos (fotos, capturas, rechazos, intentos, bloqueo en pantalla, avisos de rechazo y
  desbloqueo) ya valen en las dos fases y no cambian.
- RF-48: CUANDO un conductor sin la identidad validada toca Aceptar o Contraofertar en una
  solicitud (antes de abrir la hoja de la contraoferta), o el servidor rechaza su aceptación o su
  contraoferta por la identidad, el sistema NO DEBE aceptar ni enviar nada y DEBE mostrarle un
  diálogo según su estado. La solicitud sigue en su pantalla y disponible para los demás, y le
  siguen llegando otras. Vale en las dos fases (desde la entrada en vigor solo pasa si pierde la
  validación con una solicitud en pantalla). Botón secundario a la izquierda, principal a la
  derecha. En la fase previa:

  | Estado | Título | Texto | Botones |
  |---|---|---|---|
  | Sin validar | Valida tu identidad para aceptar solicitudes | "Un administrador debe comprobar que eres la persona de tu foto de perfil. Las solicitudes te siguen llegando." | **Ahora no** · **Validar identidad** |
  | Rechazada | Corrige tu validación para aceptar solicitudes | "Un administrador revisó tus fotos y hay algo por corregir. Mira el motivo y envíalas de nuevo. Las solicitudes te siguen llegando." | **Ahora no** · **Corregir** |
  | En revisión | Tus fotos están en revisión | "Podrás aceptar solicitudes cuando un administrador las apruebe. Te avisaremos cuando termine; mientras tanto te siguen llegando." | **Entendido** · **Ver estado** |
  | Bloqueada | Tu validación está bloqueada | "Usaste los 3 intentos. Escríbenos por el chat de soporte para continuar. Las solicitudes te siguen llegando, pero no puedes aceptarlas." | **Ahora no** · **Escribir a soporte** |

  Desde la entrada en vigor (o la fecha del grupo de prueba), sin validar ya no le llegan
  solicitudes, así que el diálogo usa estos textos (mismos botones):

  | Estado | Título | Texto |
  |---|---|---|
  | Sin validar | Valida tu identidad para aceptar solicitudes | "Un administrador debe comprobar que eres la persona de tu foto de perfil. Hasta que la apruebe no te llegarán solicitudes nuevas." |
  | Rechazada | Corrige tu validación para aceptar solicitudes | "Un administrador revisó tus fotos y hay algo por corregir. Mira el motivo y envíalas de nuevo. Hasta que las apruebe no te llegarán solicitudes nuevas." |
  | En revisión | Tus fotos están en revisión | "Podrás aceptar solicitudes cuando un administrador las apruebe. Te avisaremos cuando termine. Mientras tanto no te llegarán solicitudes nuevas." |
  | Bloqueada | Tu validación está bloqueada | "Usaste los 3 intentos. Escríbenos por el chat de soporte para continuar. Mientras tanto no te llegarán solicitudes nuevas." |

  "Validar identidad", "Corregir" y "Ver estado" llevan a la pantalla de validar identidad
  (`RutasApp.validarIdentidad`); "Escribir a soporte", al chat de soporte. En revisión no se ofrece
  enviar otra vez.

  **Rechazo del servidor.** CUANDO el servidor rechaza una aceptación o una contraoferta por la
  identidad, la respuesta DEBE decir que el motivo es la identidad (motivo `identidad`) y traer el
  estado de identidad que tiene el servidor en ese momento; la app muestra el diálogo de ese estado,
  con los textos de la fase en que está el conductor. SI el rechazo no trae el estado, ENTONCES la
  app muestra el diálogo genérico, igual en las dos fases:

  | Título | Texto | Botones |
  |---|---|---|
  | Valida tu identidad para aceptar solicitudes | "Revisa el estado de tu validación para continuar." | **Ahora no** · **Validar identidad** |

  **Sin red.** SI la app no conoce el estado al tocar Aceptar o Contraofertar, ENTONCES no muestra el
  diálogo y llama al servidor, que decide: si rechaza por la identidad, rige el párrafo anterior; si
  la llamada no llega, la app muestra el error de conexión de hoy y la solicitud sigue en pantalla.

### Entrada en vigor
- RF-40: CUANDO llega la entrada en vigor, el sistema DEBE dejar "Sin validar" a todos los
  conductores, nuevos y actuales, que no se validaron en la fase previa, sin plazo de gracia y aunque
  en la fase previa recibieran solicitudes. Ninguno de ellos recibe solicitudes hasta que un administrador lo
  apruebe, y todos ven la alerta de RF-6. Los validados en la fase previa (y que no cambiaron la foto
  después) siguen recibiendo y apareciendo en el mapa sin volver a validarse, sin reconectarse y sin
  reiniciar la app, si cumplen lo demás del nivel de recibir de RF-1: si estaban conectados en el
  instante de la entrada en vigor, su presencia se conserva aunque sea anterior a ese instante. Los
  que no cumplen el nivel de recibir salen del mapa del cliente y del reparto en menos de 1 minuto
  (RF-65 de la 001). Se logra sin escritura masiva en producción: no tener estado de identidad
  equivale a "Sin validar", y la única escritura del instante es quitar esas presencias. Si el plan
  necesitara escribir en otros documentos existentes, se pide permiso.
- RF-41: eliminado (decisión del usuario: sin revisión previa). Desde el 2026-12-22 la fase previa
  (RF-46) abre el flujo normal antes; sigue sin haber una revisión aparte ni masiva.
- RF-42: eliminado (decisión del usuario: sin corte manual ni tablero de conteos).
- RF-43: eliminado (solo servía para suspender el corte, que ya no existe).
- RF-44: Las versiones viejas NO DEBEN poder validarse: la alerta, el flujo y el diálogo de RF-48
  solo existen en la versión nueva. Lo que puede hacer una versión vieja, una sola regla por
  periodo (periodos en las Definiciones):
  - **Periodos 1 a 3 (hasta el fin de la membresía):** recibe y acepta con la membresía, como hoy.
  - **Periodo 4 (del fin de la membresía a la entrada en vigor):** recibe como hoy, pero no puede
    aceptar, contraofertar ni quedar asignada si el conductor no está validado, está deshabilitado
    o en pausa: lo impiden las reglas (RF-46; RF-71 de la 001). Ve el mensaje de error genérico de
    su versión, que no se puede cambiar.
  - **Periodo 5 (desde la entrada en vigor):** rige RF-1 a RF-3 por las reglas: sin cumplir el
    nivel de recibir no recibe, y no queda asignada sin cumplir RF-1 (RF-37 de la 001).
  Aparte de los periodos, desde que se sube la versión mínima a "1.0.13" (paso 4 de la 001, en
  cuanto la versión nueva está disponible en las dos tiendas) ve la actualización obligatoria de su
  versión, con la demora de la caché de Remote Config; subirla no termina la membresía, que llega
  unas horas después con "Terminar membresías" (001, RF-72 y RF-73). Las versiones ya instaladas
  muestran su diálogo de actualización de hoy; la pantalla de marca solo existe desde la versión
  nueva (001, RF-77).
- RF-45: Desde la entrada en vigor, la foto que se copia a una solicitud, contraoferta o carrera DEBE
  ser solo la aprobada. Solo reciben los validados, que tienen foto aprobada, así que no hay
  conductores sin foto aprobada en carreras nuevas. Las carreras ya asignadas conservan la foto que
  tenían.

## Riesgo de salida
**El día que sale la versión nueva ningún conductor que actualice puede aceptar hasta ser
validado**: nadie está validado todavía, porque el flujo solo existe en esa versión (RF-44, RF-46).
Los que no actualizan aceptan con su membresía solo hasta el fin de la membresía, unas horas
después, cuando un administrador toca "Terminar membresías" (RF-72 de la 001); desde ahí nadie
acepta sin validar. Siguen recibiendo y apareciendo en
el mapa, pero los clientes no consiguen conductor hasta que los administradores aprueben los
primeros. **Decisión del usuario (2026-12-22): se acepta con preparación**, sin
interruptor extra ni otra forma de dejar aceptar sin validar: la versión se libera en una hora de
poca demanda, con administradores revisando, y se avisa antes a los conductores con las promociones
que ya existen.

El día de la entrada en vigor **ningún conductor sin validar puede recibir hasta ser revisado**. Con
la fase previa (RF-46) los que se validaron antes siguen trabajando; el riesgo queda en los que no lo
hicieron. Se suma a la 001: cada conductor tiene que actualizar, enviar fotos y esperar la revisión;
la primera carrera no exige saldo ni paga comisión (decisión del usuario) y después tiene que
recargar.

El usuario lo conoce y lo acepta. Sin cambiar la decisión, lo reducen (en los dos días):
1. Elegir una hora de poca demanda, con administradores disponibles para revisar.
2. Avisar antes con las promociones que ya existen (decidido para el día que sale la versión).
3. Activar la entrada en vigor cuando haya suficientes conductores validados en la fase previa. El
   usuario decide cuándo; no hay tablero de conteos (RF-42 sigue eliminado): se ve en la lista del
   administrador.

## Casos límite
- **Sin red:** no se envía ni se decide nada; avisa y permite reintentar.
- **App cerrada durante la captura:** se empieza de nuevo, sin gastar un intento.
- **App cerrada después de enviar:** al abrir se ve el estado real.
- **Se toca enviar dos veces, o desde dos teléfonos:** queda un solo envío en revisión.
- **Permiso de cámara negado:** explica cómo activarlo. Sin cámara no hay validación.
- **Teléfono sin cámara frontal o dañada:** puede usar la trasera o entrar desde otro teléfono. El
  administrador no aprueba sin capturas.
- **Casco, gafas oscuras, tapabocas o poca luz:** pide quitarlos o mejorar la luz.
- **Sin foto de perfil:** la pone primero (RF-10); el administrador no recibe un envío sin ella.
- **Foto de perfil mala o vieja:** puede cambiarla antes de enviar. Si pasa el control de la app y el
  administrador la rechaza, sí cuenta; el conductor puede enviar otra foto en el siguiente intento.
- **Datos, vehículo o placa mal:** rechazo sin gastar intento (RF-19); corrige y envía de nuevo.
- **Cambio de aspecto:** decide el administrador. La foto aprobada anterior es una ayuda.
- **Gemelos o personas muy parecidas:** pueden pasar.
- **Cambia la foto por la de otra persona, que también se toma las capturas:** las nuevas coinciden
  entre sí; por eso se compara con la foto aprobada anterior (RF-17).
- **Cambia la foto durante un viaje:** no se permite (RF-29). Si llega por otro camino, el cliente
  sigue viendo la aprobada (RF-28), el viaje termina y después no recibe más.
- **Cambia la foto con una revisión pendiente:** no se permite (RF-30).
- **Cambia la foto con contraofertas enviadas:** si un cliente acepta una, se le informa que ese
  conductor ya no está disponible y su búsqueda sigue abierta.
- **Pierde la validación con una solicitud en pantalla:** no puede aceptarla y se le explica; la
  solicitud sigue para los demás.
- **Rechazos repetidos:** al tercero por las fotos queda bloqueado (RF-21), también si iba cambiando
  la foto (RF-32) o retiró y volvió a dar la autorización (RF-37).
- **Conductor que cambió la foto y agota los intentos:** queda bloqueado aunque antes estuviera
  validado; no vuelve solo a la foto anterior.
- **Ningún administrador revisa:** sigue esperando. No se aprueba por tiempo; la lista muestra la
  espera.
- **Dos administradores a la vez:** vale la primera decisión (RF-24).
- **Se deshabilita la cuenta durante la revisión:** aprobar no la vuelve a habilitar.
- **Borra y recrea el perfil:** conserva estado, intentos, bloqueo y activación (RF-35).
- **Elimina la cuenta y crea otra, aunque sea con el mismo Google o Apple:** es una cuenta nueva y
  empieza con 3 intentos, sin validar. No puede trabajar sin que un administrador la apruebe. Un
  bloqueado puede así volver a intentarlo: riesgo aceptado (RF-36 eliminado).
- **Cuenta que es cliente y conductor:** comparten la foto. Cambiarla en modo cliente también exige
  validar antes de volver a recibir solicitudes. Puede pedir viajes; se muestra la foto aprobada.
- **Vuelve al modo cliente y luego al modo conductor:** conserva la validación.
- **Cliente que nunca fue conductor:** cambia su foto como hoy.
- **Versión vieja:** ve la actualización obligatoria (RF-44). Si no tiene ese aviso, sin validar no
  acepta, y puede mostrar un mensaje genérico o de membresía que no se puede cambiar. Si estaba en una
  carrera, la termina.
- **Validado pero sin saldo o en pausa:** son motivos distintos; se muestran todos por separado. Sin
  saldo sigue recibiendo solicitudes y apareciendo en el mapa, pero no puede aceptar ni
  contraofertar; en pausa no recibe ni aparece.
- **Clientes con versiones viejas:** pueden ver en el mapa, hasta 30 minutos, a un conductor que
  dejó de estar validado (por ejemplo, el día de la entrada en vigor o tras un cambio de foto). Es
  solo visual: no puede quedar asignado. Riesgo aceptado.
- **Validado en la fase previa:** recibe, aparece en el mapa y acepta sin saldo ni comisión. Al
  llegar la entrada en vigor sigue recibiendo y apareciendo sin más pasos, también si estaba
  conectado en ese instante (RF-40); desde ahí, para aceptar necesita además el saldo de la 001.
- **Sin validar en la fase previa:** recibe y aparece en el mapa, pero al tocar Aceptar o
  Contraofertar ve el diálogo de RF-48 y no se acepta nada. Desde la entrada en vigor deja también de
  recibir.
- **Rechazado o en revisión en la fase previa:** recibe, no acepta; ve el diálogo de su estado. Desde
  la entrada en vigor no recibe hasta que lo aprueben.
- **Bloqueado en la fase previa:** recibe, no acepta; el diálogo lo lleva al chat de soporte. Desde
  la entrada en vigor no recibe hasta que lo desbloqueen y lo aprueben.
- **Cambia la foto en la fase previa estando validado:** queda "Sin validar", sigue recibiendo y en
  el mapa, y no puede aceptar ni contraofertar hasta que aprueben la nueva; si no la aprueban antes de
  la entrada en vigor, desde ella deja también de recibir (RF-26).
- **Lo aprueban con una solicitud en pantalla:** puede aceptarla en menos de 1 minuto, sin reiniciar
  la app (RF-18), si sigue abierta.
- **Tenía membresía vigente al salir la versión nueva:** no cambia nada por ella: recibe igual que los
  demás y para aceptar necesita validarse. Compensarla queda fuera de alcance (001).
- **No autoriza o retira la autorización en la fase previa:** sigue recibiendo, no puede aceptar;
  desde la entrada en vigor tampoco recibe.
- **Deshabilitado o en pausa en la fase previa:** no recibe ni acepta, aunque esté validado: la app
  no publica su presencia y el servidor no lo asigna (RF-71 de la 001). No se borra su presencia.
  Riesgo aceptado: una app modificada podría publicar la presencia de un deshabilitado, pero no
  podría aceptar.
- **Carrera en curso, o programada y ya asignada, cuando empieza su fase previa:** si el conductor
  no está validado, la termina igual; los pasos de una carrera ya asignada no exigen la identidad
  (RF-4). Lo siguiente que acepte sí la exige.
- **Conductor recién registrado en la fase previa, aunque nunca haya enviado fotos:** recibe
  solicitudes y aparece en el mapa como cualquier otro (decisión del usuario: "como todos"), pero no
  puede aceptar ni contraofertar hasta que un administrador lo apruebe, y con eso queda activado. Las
  reglas de lectura de solicitudes abiertas no cambian en la fase previa. Riesgo aceptado: ve los
  datos del cliente que muestra una solicitud abierta (nombre, origen y destino) sin estar validado.
- **En el grupo de prueba:** su fase previa termina en la fecha del grupo, solo en las funciones;
  desde ahí las funciones lo tratan como si la comisión estuviera en vigor. Las reglas le aplican la
  fase previa (riesgo aceptado): sus reglas de presencia y de lectura de abiertas son las de todos.
- **Revisión pendiente en el instante de la entrada en vigor:** sigue en la lista del administrador
  y no recibe hasta que la aprueben.
- **Versión vieja entre la liberación y el fin de la membresía:** no ve la alerta ni el flujo y
  acepta con la membresía, como hoy (RF-44).
- **Versión vieja tras subir la versión mínima y antes del fin de la membresía:** ve la
  actualización obligatoria (con la demora de la caché); si su versión no la tiene, sigue
  aceptando con la membresía hasta el fin de la membresía.
- **Versión vieja desde el fin de la membresía:** ve la actualización obligatoria. Si su versión no
  la tiene: recibe como hoy; validado (desde otro teléfono con la versión nueva), acepta como hoy;
  sin validar, el servidor rechaza su aceptación o su contraoferta y ve el error de su versión.
  Para validarse debe actualizar (RF-44).
- **Cliente con versión vieja que acepta una contraoferta de un conductor sin validar,** desde el
  fin de la membresía: el servidor la rechaza y ve el error de su versión; su búsqueda sigue
  abierta. Antes de él, decide la membresía del conductor, como hoy.
- **Sin red al tocar Aceptar:** si la app no conoce el estado de identidad, no muestra el diálogo y
  decide el servidor; si rechaza por la identidad, sale el diálogo de su estado o el genérico
  (RF-48).
- **El estado cambió justo al tocar Aceptar** (lo rechazaron o le pidieron validar otra vez): el
  rechazo del servidor trae el estado nuevo y sale su diálogo (RF-48).

## Fuera de alcance
- Validación en cada solicitud, diaria o por vencimiento.
- Comparación automática, servicio en la nube o prueba de que hay una persona viva.
- Validar la identidad del cliente.
- Verificar cédula, licencia, SOAT o antecedentes, o buscar la cara en otras cuentas o listas.
- Avisar al administrador de teléfono, correo o placa repetidos (RF-36 eliminado).
- Una revisión aparte o masiva, corte manual, tablero de conteos o suspender la obligación. La fase
  previa (RF-46) usa el mismo flujo y la misma lista del administrador.
- En la fase previa, quitar solicitudes o presencia por la identidad (solo se impide aceptar y
  contraofertar), y cualquier uso de la membresía.
- En la fase previa, exigir saldo o cobrar comisión (empiezan con la entrada en vigor, 001).
- Repetir la validación al cambiar vehículo, placa, nombre o teléfono.
- Recuperar la foto anterior después de confirmar un cambio.
- Distintivo de "conductor verificado" o reporte del cliente de que no es la misma persona.
- Cambiar la pausa, la deshabilitación, la comisión o el saldo (spec 001).
- `calificaciones_clientes` la sigue leyendo cualquier cuenta con rol de conductor, también sin
  validar (riesgo conocido, ver la 001).

## Dependencias
- **Spec 001 (comisión):** retira la membresía, define el saldo exigido y la primera carrera sin
  comisión. La aprobación de esta spec es la activación de la 001 (RF-1 de la 001). La condición de
  RF-1 es la misma y se comprueba en un solo lugar.
- **Spec 003 (primera carrera gratis del cliente):** no cambia RF-1: para tomar una carrera gratis se
  exige lo mismo que para cualquier otra. Como su comisión es $0, se exigen $2.000 de saldo, salvo
  en la primera carrera del conductor.
- **Orden:** 002 y 001 salen juntas, en la misma versión que retira la membresía, con el orden de
  publicación de la 001. La 003 sale después. Entre la publicación y la entrada en vigor está la
  fase previa (RF-46): sin membresía ni comisión, todos reciben y solo los validados aceptan. Los
  periodos (publicación, liberación, fin de la membresía, entrada en vigor) están en las
  Definiciones de la 001.
- **Spec 004 (validación de identidad del cliente):** sale en la versión siguiente, no en esta. En
  esta versión el cliente no valida nada (RF-5, "Quién lo usa" y Fuera de alcance).
- **Chat de soporte y panel del administrador:** ya existen; se usan para desbloquear y revisar.
- **Aviso de actualización:** lo define la 001 (RF-73 a RF-77) para todos los roles; esta spec no
  lo cambia.

## Datos afectados
- **Nuevos, solo del servidor o del administrador:** estado de identidad por conductor, intentos,
  bloqueo, activación, decisiones con responsable y motivo, autorización, capturas, copia de la foto
  comparada y foto aprobada. No pueden vivir en el perfil ni en la carpeta de fotos del conductor: él
  edita ambos, y esa carpeta la lee cualquier usuario con sesión.
- **`usuarios`:** la foto de perfil sigue donde está; la que ve el cliente sale de la foto aprobada.
  No se quitan ni renombran campos.
- **`solicitudes`:** mismas claves. Cambia que la foto del conductor debe ser la aprobada y que su app
  no puede reescribirla.
- **`conductores_conectados`:** mismo formato. Un conductor que no cumple el nivel de recibir de RF-1
  no puede escribir su presencia; el saldo no cuenta.
- **`sanciones_conductores`:** sin cambios. El bloqueo por identidad va aparte de la pausa.

## Requiere permiso expreso del usuario
Aprobar esta spec no lo autoriza; se pide en el plan, con el detalle.
1. Reglas de Firestore y de archivos: estado protegido, capturas privadas, foto aprobada fuera del
   control del conductor (también en `contraofertas`), presencia en `conductores_conectados`,
   lectura de solicitudes abiertas solo con el nivel de recibir, condición para contraofertar y
   quedar asignado, y que el servidor borre la presencia de quien deja de estar validado.
   **Además, por la corrección del 2026-12-22:** en la fase previa, desde el fin de la membresía,
   las reglas de `solicitudes` **reemplazan** un requisito por otro al asignar (aceptar, o que el
   cliente acepte una contraoferta): la membresía vigente por la identidad validada, sin
   deshabilitar ni pausa, en toda escritura que ponga o cambie un conductor; y al enviar una
   contraoferta **añaden** la identidad validada (hoy no exigen nada). No se relaja nada: nunca vale
   "membresía o identidad", y antes del fin de la membresía la rama vieja queda exactamente como
   hoy. Sin este cambio, una versión vieja o una app modificada acepta sin validar escribiendo
   directamente la solicitud, y RF-46 no se cumple.
2. Cambiar qué foto se acepta en `solicitudes` y quién puede escribir `conductor.*` en un viaje.
3. Texto del permiso de cámara en iPhone: hoy habla de foto de perfil y documentos, no de validar
   identidad. En Android el permiso no está declarado; hará falta solo según cómo se capture.
4. Dependencias: no se prevé ninguna. Si el plan necesita una para la cámara, se pregunta antes.
5. Canal de notificación nuevo, solo si los actuales no sirven.
6. Política de privacidad y declaraciones de datos en las tiendas.
7. Publicar junto con la 001, en su orden de publicación, en una sola publicación de reglas y
   funciones, antes de liberar la versión nueva. Lo hace el usuario. No hay segunda publicación:
   la rama vieja de las reglas cambia cuando un administrador toca "Terminar membresías" (001,
   Orden de publicación, pasos 1, 4 y 5).
8. Subir la versión mínima requerida en Remote Config (`minimum_required_version`) a "1.0.13"
   cuando la versión nueva esté disponible en las dos tiendas. Obliga a actualizar también a los
   clientes; no termina la membresía (001, RF-46, RF-72 y RF-73).

## Riesgos por comprobar
- **Legal (confirmar con un abogado antes de publicar):** si estas fotos y su comparación manual se
  consideran datos sensibles o biométricos en Colombia; el texto de autorización; si se puede exigir
  para trabajar y qué alternativa dar a quien no autorice; los plazos de RF-37 y RF-38; y los datos
  que se conservan después de eliminar una cuenta.
- **Política de privacidad:** hay que revisar que cubra las capturas y su revisión por
  administradores.
- **Google Play y App Store:** revisar qué piden declarar por estas fotos.
- **Carga de revisión:** el pico es el día que sale la versión nueva, porque nadie acepta sin
  validarse (Riesgo de salida); el día de la entrada en vigor llegan solo los que no se validaron
  antes. La espera depende de cuántos administradores
  haya y su horario.
- **Cámara:** comprobar en Android que otra aplicación de cámara no permita entregar una foto guardada.
- **Conductor sin validar en la fase previa (aceptado por el usuario):** cualquier cuenta con rol de
  conductor, también una recién registrada que nunca envió fotos, ve los datos del cliente en las
  solicitudes abiertas. Se cierra en la entrada en vigor, cuando leerlas exige el nivel de recibir.

## Decisiones confirmadas en la aprobación (2026-12-21)
- C1 (RF-25, RF-26): al cambiar la foto deja de recibir hasta la **aprobación**, no solo hasta enviar.
- C2 (RF-27): los clientes no ven la foto nueva hasta que se apruebe.
- C3 (RF-11): son 3 capturas.
- C5 (RF-19): si fallan solo los datos, el vehículo o la placa, no se gasta un intento.
- C6 (RF-29, RF-30): no se cambia la foto durante una carrera ni con una revisión pendiente.
- C7 (RF-32): 3 intentos nuevos solo si parte de una identidad validada; si no, sigue la cuenta.
- C9 (RF-37, RF-38): borrar las capturas al decidir cada revisión y al retirar la autorización.

## Criterios de finalización
- [ ] CA-1 (RF-1, RF-6, RF-13, RF-18): un conductor nuevo envía sus fotos, el administrador lo aprueba
      una vez y queda activado y validado; desde la entrada en vigor recibe solicitudes en menos de 1
      minuto, sin reiniciar la app, si cumple lo demás de RF-1.
- [ ] CA-2 (RF-1): quitando uno por uno activación, identidad, saldo, ausencia de pausa o de otra
      carrera activa, o deshabilitándolo, no puede quedar asignado. La excepción de la primera carrera
      solo omite el saldo. Quitando solo el saldo sigue recibiendo y publicando su presencia. Lo del
      saldo se prueba con la 001.
- [ ] CA-3 (RF-2): desde la entrada en vigor, en "Sin validar", "En revisión", "Rechazada" y "Bloqueada" no recibe avisos, no ve
      solicitudes abiertas ni aparece en el mapa del cliente; en las pruebas de reglas no puede
      escribir su presencia en `conductores_conectados` y su lectura de solicitudes abiertas se
      rechaza. Un conductor validado y conectado que confirma un cambio de foto sale del mapa del
      cliente en menos de 1 minuto.
- [ ] CA-4 (RF-3): las pruebas de reglas rechazan, a un conductor no validado, en pausa, deshabilitado
      o con otra carrera activa, enviar una contraoferta y quedar asignado por aceptación propia o por
      contraoferta, en cada uno de esos estados, y que el cliente lo ponga en un estado activo o
      terminal.
- [ ] CA-5 (RF-4, RF-5): un conductor que pierde la validación termina su carrera en curso y sigue
      usando cuenta, historial, soporte y modo cliente.
- [ ] CA-6 (RF-7): tras varias solicitudes y al día siguiente, a un conductor validado no se le pide
      de nuevo.
- [ ] CA-7 (RF-8, RF-9): sin autorización no se toma ni se envía ninguna captura; al aceptar quedan
      fecha y versión del texto.
- [ ] CA-8 (RF-10 a RF-12, RF-14): sin foto de perfil la pide antes; no hay opción de galería; sin
      cara, con dos caras o sin red permite repetir y los intentos no cambian.
- [ ] CA-9 (RF-15 a RF-17): el administrador ve las pendientes por antigüedad y, en una sola revisión,
      fotos, datos, vehículo, placa, intentos y la foto aprobada anterior si existe.
- [ ] CA-10 (RF-19, RF-21, RF-22): no se puede rechazar sin motivo; el conductor ve cada motivo y los
      intentos que quedan; al tercer rechazo por las fotos no puede enviar más; desbloquear da 3
      intentos y no lo habilita.
- [ ] CA-11 (RF-19): rechazar solo por la placa no cambia los intentos y no lo activa; tras corregirla
      y enviar de nuevo, el administrador puede aprobarlo.
- [ ] CA-12 (RF-23, RF-24): con dos administradores a la vez queda una sola decisión, con responsable
      y fecha, y el segundo ve que ya se resolvió.
- [ ] CA-13 (RF-25 a RF-28): desde la entrada en vigor, al cambiar la foto se avisa antes; desistir
      no cambia nada; confirmar lo detiene hasta la aprobación. En las pruebas de reglas, el conductor no puede escribir la foto
      aprobada, ni en archivos ni en `foto`, `fotoUrl`, `photoUrl`, `photo` o `imagen` de una
      solicitud o carrera, ni en su entrada de `contraofertas` al contraofertar; el cliente solo
      recibe la aprobada.
- [ ] CA-14 (RF-29 a RF-32): no puede cambiar la foto en carrera ni en revisión; cambiarla desde el
      modo cliente o una versión vieja no lo deja validado con otra foto; cambiarla tras 2 rechazos
      deja 1 intento; cambiarla estando bloqueado no lo desbloquea.
- [ ] CA-15 (RF-33 a RF-35): en las pruebas de reglas, el conductor no puede escribir estado,
      intentos, bloqueo, activación ni decisión, tampoco al crear, borrar y recrear su perfil; dueño,
      cliente y otro conductor no pueden leer las capturas ni la copia, y el dueño no puede
      reemplazarlas ni borrarlas.
- [ ] CA-16: eliminado (era RF-36).
- [ ] CA-17 (RF-37 a RF-39): las capturas desaparecen al aprobar, al rechazar, al eliminar la cuenta y
      al retirar la autorización; retirarla con 2 rechazos deja 1 intento; ningún aviso contiene fotos
      ni enlaces.
- [ ] CA-18 (RF-40, RF-45): en la entrada en vigor un conductor que recibía en la fase previa y no se
      validó queda "Sin validar", ve la alerta, sale del mapa del cliente en menos de 1 minuto y no recibe nada hasta que
      lo aprueban, sin que se escriba en los documentos existentes de `usuarios`; un cliente no recibe
      nunca una foto sin aprobar en una carrera nueva.
- [ ] CA-19 (RF-44): con la versión anterior se ve la actualización obligatoria y, sin ella, desde el
      fin de la membresía no se puede aceptar una carrera sin la identidad validada.
- [ ] CA-20: pantallas revisadas en teléfono pequeño, grande y tablet, en claro y oscuro.
- [ ] CA-21: flujo completo en Android y iPhone reales con cuentas de prueba, incluidos cambio de foto
      y bloqueo.
- [ ] CA-22: el análisis y todas las pruebas de la app, las funciones y las reglas pasan.
- [ ] CA-23: un abogado revisó autorización, plazos y política de privacidad antes de publicar.
- [ ] CA-24 (RF-13): al completar las 3 capturas el envío queda "En revisión", los administradores
      reciben un aviso y el conductor ve que debe esperar; cerrar la app a mitad de las capturas no
      crea envío, no llega a la lista del administrador y no gasta intento.
- [ ] CA-25 (RF-46, RF-6, RF-18): sin `entradaEnVigor`, fuera del grupo de prueba y con la versión
      nueva, un conductor sin membresía y sin validar ve la alerta al entrar, recibe el aviso de una solicitud nueva, la ve en
      su lista y aparece en el mapa del cliente, pero no puede aceptarla ni contraofertar. Sin
      validar, en revisión, rechazado y bloqueado reciben igual y ninguno acepta. Tras la aprobación
      del administrador acepta en menos de 1 minuto, sin reiniciar la app, con saldo $0 y sin que se
      le cobre comisión. Con membresía vigente o vencida pasa exactamente lo mismo. Deshabilitado o en
      pausa no recibe ni acepta, aunque esté validado.
- [ ] CA-26 (RF-46, RF-40; 001 RF-65): un conductor validado en la fase previa y conectado en el
      instante de la entrada en vigor sigue apareciendo en el mapa del cliente, recibe el aviso de una
      solicitud nueva y la ve en su lista, sin volver a validarse, sin reconectarse y sin reiniciar
      la app; uno bloqueado y uno sin estado de identidad, los dos conectados, reciben (sin poder
      aceptar) hasta ese instante y desde ahí no, y salen del mapa del cliente en menos de 1 minuto. En las pruebas de
      funciones, activar la entrada en vigor conserva la presencia anterior al instante del validado
      y quita la de los otros dos; en las pruebas de reglas, el validado sigue actualizando esa
      presencia y leyendo las abiertas.
- [ ] CA-27 (RF-46, RF-25, RF-26, RF-31): en la fase previa, un validado que cambia la foto ve el aviso
      de RF-47, queda "Sin validar", ve la alerta, sigue recibiendo y en el mapa, y al tocar Aceptar
      ve el diálogo de RF-48; un cliente que acepta una contraoferta que ese conductor envió antes
      del cambio ve que ya no está disponible y su búsqueda sigue abierta. En las pruebas de
      funciones su presencia no se borra.
- [ ] CA-28 (RF-47): en la fase previa ninguna alerta, pantalla, diálogo ni aviso dice que no recibe
      solicitudes por su identidad, todos los que hablan de la validación dicen que hace falta para
      aceptar, y ninguno menciona membresía, comisión, saldo o pagos; en ninguna pantalla del
      conductor de la versión nueva queda un texto de membresía (tampoco el error "Tu membresía no
      está activa."). El historial de pagos de membresía del administrador sigue (RF-45 de la 001).
      Desde la entrada en vigor salen los textos de hoy. Con el grupo de prueba el cambio de textos
      ocurre en su fecha.
- [ ] CA-29 (RF-44, RF-46): en la fase previa, a un conductor sin estado de identidad, sin validar,
      en revisión, rechazado o bloqueado: en las pruebas de funciones, desde la publicación, se
      rechazan `aceptarSolicitud`, `enviarContraoferta` y `aceptarContraoferta`, y la respuesta trae
      el motivo `identidad` y su estado; en las pruebas de reglas, desde el fin de la membresía, se
      rechazan asignarse escribiendo la solicitud (como la versión vieja), escribir su contraoferta
      en la solicitud y que un cliente lo asigne aceptando su contraoferta. Se permiten a uno
      validado, con y sin membresía y con saldo $0; se rechazan a uno validado en pausa o
      deshabilitado, a uno con otra carrera activa (funciones) y si el valor cambió (funciones).
      Antes del fin de la membresía, las reglas de la rama vieja dan exactamente lo de hoy (CA-47
      de la 001). La presencia y la lectura de abiertas se siguen permitiendo a todos los
      conductores, como hoy.
- [ ] CA-30 (RF-48): en la fase previa, sin validar, rechazado, en revisión y bloqueado, al tocar
      Aceptar y al tocar Contraofertar sale el diálogo de su estado con los textos de RF-48, no se
      llama al servidor ni se abre la hoja de la contraoferta; "Validar identidad", "Corregir" y "Ver
      estado" abren la pantalla de validar identidad, "Escribir a soporte" el chat de soporte, y "Ahora
      no" o "Entendido" dejan la solicitud en pantalla. Si el servidor rechaza por la identidad (el
      estado cambió en ese momento), sale el mismo diálogo. Revisado en teléfono pequeño, grande y
      tablet, con letra ampliada, en claro y oscuro.
- [ ] CA-31 (RF-44): con la versión anterior y un conductor sin validar, entre la liberación y el fin
      de la membresía acepta con membresía vigente, como hoy, también después de subir la versión
      mínima; tras subirla ve la actualización obligatoria; y desde que se toca "Terminar
      membresías", con una versión sin ese aviso, recibe como hoy y su aceptación se rechaza.
- [ ] CA-32 (RF-48): desde la entrada en vigor (o la fecha del grupo de prueba), un conductor que
      pierde la validación con una solicitud en pantalla ve, al tocar Aceptar o Contraofertar, el
      diálogo de su estado con los textos de después de la entrada en vigor, que no dicen que le
      siguen llegando solicitudes. Si el servidor rechaza por la identidad con el estado, sale el
      diálogo de ese estado; si el rechazo no trae el estado, sale el genérico ("Valida tu
      identidad para aceptar solicitudes", "Ahora no" y "Validar identidad"), en las dos fases. Sin
      red y sin estado conocido no sale ningún diálogo antes de llamar; si la llamada no llega, sale
      el error de conexión y la solicitud sigue en pantalla.
- [ ] CA-33 (RF-4, RF-3; 001 RF-37): un conductor sin validar con una carrera asignada antes de que
      empiece su fase previa (al actualizar o en el fin de la membresía) la pasa a "en espera", "en
      camino" (lo confirma el cliente), "en ruta" y "completado", y en otra la cancela o la deja
      "sin respuesta", en las pruebas de reglas y en dos teléfonos; después no puede aceptar otra.
