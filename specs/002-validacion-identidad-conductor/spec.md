# 002 — Validación de identidad del conductor
Estado: aprobada, 2026-12-21

La aprobación del usuario confirmó todas las interpretaciones y propuestas que antes iban marcadas
(ver "Decisiones confirmadas en la aprobación").

## Problema y objetivo
Hoy la app solo comprueba que en la foto de perfil se vea una cara. Nadie comprueba que quien se
registra como conductor sea la persona de esa foto.

Objetivo: que ningún conductor, nuevo o actual, reciba solicitudes hasta que un administrador haya
comparado su foto de perfil con fotos tomadas en el momento, y que cambiar la foto obligue a repetir
esa revisión. Con palabras del usuario: "Que no le salga ninguna hasta que el administrador los
valide. Para que todos sean igual."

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
- **Cliente:** no hace nada nuevo. Solo ve fotos de conductor aprobadas.

## Definiciones
- **Foto de perfil propuesta:** la que el conductor quiere usar y todavía no se ha aprobado.
- **Foto aprobada:** la última que aceptó un administrador. Es la única que ven los clientes.
- **Capturas:** las fotos tomadas en el momento con la cámara para comparar.
- **Envío:** una foto de perfil más sus capturas, enviadas a revisión.
- **Intento:** un envío rechazado por las fotos. Máximo 3 por ciclo.
- **Ciclo:** empieza al pedirse una validación y termina al aprobarse.
- **Entrada en vigor:** la de la 001: un instante único que registra el servidor con su propia hora
  cuando el usuario la activa (RF-64 de la 001). Desde ahí la validación es obligatoria para todos. No
  hay corte aparte ni revisión previa.

| Estado de identidad | Qué significa | ¿Recibe solicitudes? |
|---|---|---|
| Sin validar | Falta enviar las fotos | No |
| En revisión | Enviadas, un administrador debe decidir | No |
| Rechazada | Puede corregir y enviar de nuevo | No |
| Bloqueada | Tres rechazos por las fotos; debe hablar con soporte | No |
| Validada | Aprobada por un administrador | Sí, si cumple lo demás del nivel de recibir (RF-1); para aceptar necesita además el saldo |

## Requisitos funcionales

### Quién puede trabajar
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
  contraofertar (001, RF-16 y RF-17).
- RF-3: MIENTRAS el conductor no esté validado, el servidor DEBE impedir que envíe una contraoferta y
  que quede asignado a una carrera, tanto si acepta él como si un cliente acepta una contraoferta que
  envió antes, aunque la app esté modificada o sea vieja. Lo mismo si está en pausa, deshabilitado o
  tiene otra carrera activa. Cubre toda escritura que ponga un conductor o pase a un estado activo o
  terminal (RF-37 de la 001).
- RF-4: SI el conductor deja de estar validado con una carrera en curso, ENTONCES el sistema DEBE
  dejarle terminarla con normalidad.
- RF-5: MIENTRAS el conductor no esté validado, el sistema DEBE dejarle usar su cuenta, su historial,
  el soporte y el modo cliente.

### Pedir la validación
- RF-6: MIENTRAS un conductor no esté validado, cada vez que entre a la app el sistema DEBE mostrarle
  la alerta "Validar identidad", con el motivo y un botón para empezar.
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
  avisarle y dejarlo recibir solicitudes en menos de 1 minuto, sin reiniciar la app, si cumple lo
  demás del nivel de recibir de RF-1; para aceptarlas necesita además el saldo de la 001.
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
  dejará de recibir solicitudes hasta que un administrador la apruebe, y permitirle desistir.
- RF-26: CUANDO confirma el cambio, el sistema DEBE dejarlo "Sin validar" y pedirle validar en ese
  momento y cada vez que entre a la app. Enviar las fotos no lo habilita; lo habilita la aprobación.
- RF-27: MIENTRAS la foto nueva no esté aprobada, los clientes NO DEBEN verla. El conductor sí la ve,
  marcada como pendiente.
- RF-28: El sistema DEBE garantizar que la foto del conductor que recibe el cliente en una solicitud,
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
  Nunca queda validado con una foto distinta de la aprobada.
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

### Entrada en vigor
- RF-40: CUANDO llega la entrada en vigor, el sistema DEBE dejar "Sin validar" a todos los
  conductores, nuevos y actuales, sin plazo de gracia, sin revisión previa y aunque tengan membresía
  vigente. Ninguno recibe solicitudes hasta que un administrador lo apruebe, y todos ven la alerta de
  RF-6. Se logra sin escritura masiva en producción: no tener estado de identidad equivale a "Sin
  validar". Si el plan necesitara escribir en documentos existentes, se pide permiso.
- RF-41: eliminado (decisión del usuario: sin revisión previa).
- RF-42: eliminado (decisión del usuario: sin corte manual ni tablero de conteos).
- RF-43: eliminado (solo servía para suspender el corte, que ya no existe).
- RF-44: El sistema NO DEBE permitir validarse ni trabajar con versiones viejas: en la entrada en vigor
  se sube la versión mínima requerida (001, RF-46) y el servidor protege a las que no tengan ese aviso
  (RF-3).
- RF-45: Desde la entrada en vigor, la foto que se copia a una solicitud, contraoferta o carrera DEBE
  ser solo la aprobada. Como nadie está validado ese día, no hay conductores sin foto aprobada en
  carreras nuevas. Las carreras ya asignadas conservan la foto que tenían.

## Riesgo de salida
El día de la entrada en vigor **ningún conductor puede trabajar hasta ser revisado**, y los clientes
no encuentran conductor mientras tanto. Se suma a la 001: cada conductor tiene que actualizar, enviar
fotos y esperar la revisión; la primera carrera no exige saldo ni paga comisión (decisión del
usuario) y después tiene que recargar.

El usuario lo conoce y lo acepta. Sin cambiar la decisión, lo reducen:
1. Elegir una hora de poca demanda, con administradores disponibles para revisar.
2. Avisar antes con las promociones que ya existen, si el usuario quiere.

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
- **Versión vieja:** ve la actualización obligatoria (RF-44). Si no tiene ese aviso, no recibe ni
  acepta y puede mostrar un mensaje genérico o de membresía que no se puede cambiar. Si estaba en una
  carrera, la termina.
- **Validado pero sin saldo o en pausa:** son motivos distintos; se muestran todos por separado. Sin
  saldo sigue recibiendo solicitudes y apareciendo en el mapa, pero no puede aceptar ni
  contraofertar; en pausa no recibe ni aparece.
- **Clientes con versiones viejas:** pueden ver en el mapa, hasta 30 minutos, a un conductor que
  dejó de estar validado (por ejemplo, el día de la entrada en vigor o tras un cambio de foto). Es
  solo visual: no puede quedar asignado. Riesgo aceptado.

## Fuera de alcance
- Validación en cada solicitud, diaria o por vencimiento.
- Comparación automática, servicio en la nube o prueba de que hay una persona viva.
- Validar la identidad del cliente.
- Verificar cédula, licencia, SOAT o antecedentes, o buscar la cara en otras cuentas o listas.
- Avisar al administrador de teléfono, correo o placa repetidos (RF-36 eliminado).
- Revisión previa, corte manual, tablero de conteos o suspender la obligación.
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
  publicación de la 001. La 003 sale después. No hay periodo con membresía y validación a la vez.
- **Chat de soporte y panel del administrador:** ya existen; se usan para desbloquear y revisar.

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
2. Cambiar qué foto se acepta en `solicitudes` y quién puede escribir `conductor.*` en un viaje.
3. Texto del permiso de cámara en iPhone: hoy habla de foto de perfil y documentos, no de validar
   identidad. En Android el permiso no está declarado; hará falta solo según cómo se capture.
4. Dependencias: no se prevé ninguna. Si el plan necesita una para la cámara, se pregunta antes.
5. Canal de notificación nuevo, solo si los actuales no sirven.
6. Política de privacidad y declaraciones de datos en las tiendas.
7. Publicar junto con la 001, en su orden de publicación. Lo hace el usuario.

## Riesgos por comprobar
- **Legal (confirmar con un abogado antes de publicar):** si estas fotos y su comparación manual se
  consideran datos sensibles o biométricos en Colombia; el texto de autorización; si se puede exigir
  para trabajar y qué alternativa dar a quien no autorice; los plazos de RF-37 y RF-38; y los datos
  que se conservan después de eliminar una cuenta.
- **Política de privacidad:** hay que revisar que cubra las capturas y su revisión por
  administradores.
- **Google Play y App Store:** revisar qué piden declarar por estas fotos.
- **Carga de revisión:** el día de la entrada en vigor llegan todos los conductores a la vez; la espera
  depende de cuántos administradores haya y su horario.
- **Cámara:** comprobar en Android que otra aplicación de cámara no permita entregar una foto guardada.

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
      una vez y queda activado y validado; recibe solicitudes en menos de 1 minuto, sin reiniciar la
      app, si cumple lo demás de RF-1.
- [ ] CA-2 (RF-1): quitando uno por uno activación, identidad, saldo, ausencia de pausa o de otra
      carrera activa, o deshabilitándolo, no puede quedar asignado. La excepción de la primera carrera
      solo omite el saldo. Quitando solo el saldo sigue recibiendo y publicando su presencia. Lo del
      saldo se prueba con la 001.
- [ ] CA-3 (RF-2): en "Sin validar", "En revisión", "Rechazada" y "Bloqueada" no recibe avisos, no ve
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
- [ ] CA-13 (RF-25 a RF-28): al cambiar la foto se avisa antes; desistir no cambia nada; confirmar lo
      detiene hasta la aprobación. En las pruebas de reglas, el conductor no puede escribir la foto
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
- [ ] CA-18 (RF-40, RF-45): en la entrada en vigor un conductor con membresía vigente queda "Sin
      validar", ve la alerta, sale del mapa del cliente en menos de 1 minuto y no recibe nada hasta que
      lo aprueban, sin que se escriba en los documentos existentes de `usuarios`; un cliente no recibe
      nunca una foto sin aprobar en una carrera nueva.
- [ ] CA-19 (RF-44): con la versión anterior se ve la actualización obligatoria y, sin ella, no se
      puede aceptar una carrera.
- [ ] CA-20: pantallas revisadas en teléfono pequeño, grande y tablet, en claro y oscuro.
- [ ] CA-21: flujo completo en Android y iPhone reales con cuentas de prueba, incluidos cambio de foto
      y bloqueo.
- [ ] CA-22: el análisis y todas las pruebas de la app, las funciones y las reglas pasan.
- [ ] CA-23: un abogado revisó autorización, plazos y política de privacidad antes de publicar.
- [ ] CA-24 (RF-13): al completar las 3 capturas el envío queda "En revisión", los administradores
      reciben un aviso y el conductor ve que debe esperar; cerrar la app a mitad de las capturas no
      crea envío, no llega a la lista del administrador y no gasta intento.
