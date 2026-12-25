# 004 — Validación de identidad del cliente
Estado: aprobada 2026-12-23 (cambio de requisitos del 2026-12-23, con tarjeta de propiedad y QA 1;
la versión anterior se aprobó el 2026-12-22). Cambio del 2026-12-24 (respuesta 31): borrador, por
aprobar

Petición del usuario (2026-12-22): "agrega que también haya validación para los clientes"; después,
"realiza el 004".

Cambio pedido por el usuario (2026-12-23): "el cliente cuando se registre carga la foto en el
registro, luego mandara a la inicio del cliente, saldra una nota o mensaje que diga, valida
identidad, la cual si no lo hace no permitira crear solicitudes. esa validacion se envia al admin
para validarlo y aceptar al cliente la validacion, ya el cliente esta validado con eso, si ese
cliente quiere ser conductor, se registrara como conductor, los datos del vehiculo y ya podra
recibir solicitudes porque ya se valido como cliente y funciona como conductor, si se cambia la
foto ya debe validar sea en cliente o conductor y en ambos servira."

Corrección del usuario el mismo día: "deja lo de que el conductor cuando se registre como
conductor, deba tomar foto a la tarjeta de propiedad de la moto para validar y ademas que el admin
deba validar, para validar como conductor." La tarjeta se pide para moto y carro, y los conductores
que ya trabajan también la suben y un administrador la aprueba para que sigan trabajando.

Decisiones del usuario que fija esta spec:
- Mientras la exigencia esté encendida (RF-1), un cliente sin la identidad validada **no puede pedir
  viajes**. Puede usar el resto de la app. Al tocar "Pedir" ve una alerta para validarse y, al
  tocarla, va a tomarse las fotos. Lo aprueba un administrador, igual que a los conductores (002).
- Tras registrarse, y mientras no esté validado, el inicio del cliente muestra la nota "Valida tu
  identidad" (RF-37).
- Aplica a **todos los clientes, nuevos y actuales**, desde la versión siguiente a la 1.0.13 (la de
  la 001 y la 002).
- **Una validación de identidad por cuenta.** Las fotos validan a la persona, no al rol (RF-15,
  RF-31). Cambiar la foto de perfil obliga a validar de nuevo, y la nueva validación sirve en los
  dos modos.
- **Ser conductor exige además un registro aprobado por un administrador**, con foto de la tarjeta
  de propiedad del vehículo (carro o moto): identidad validada + registro aprobado = trabaja
  (RF-19, RF-33, RF-39).
- **Los conductores actuales también suben la tarjeta** y un administrador la aprueba. La tarjeta
  se exige **desde que se sube la versión nueva**: un administrador enciende la exigencia en el
  mismo paso en que la versión mínima pasa a ser la nueva. Hasta entonces trabajan con las reglas de
  la 001 y la 002 (RF-38, RF-41).
- Un cliente validado que cambia su foto no pide hasta que aprueben la nueva (RF-22 a RF-24).
- Para la revisión de las tiendas hay dos cuentas de cliente: una validada y otra sin validar (RF-34).

> **Respuestas del usuario a la revisión de QA (2026-12-22):**
> 1. "Identidad validada" y "conductor aprobado" son dos marcas distintas. La aprobación solo la
>    pone un administrador al aprobar el registro de un conductor. **Restablecida el 2026-12-23,
>    con la tarjeta de propiedad** (RF-19 a RF-21, RF-33).
> 2. Cuenta el **rol que tenga la cuenta cuando el administrador decide** (RF-15).
> 3. Con su registro de conductor en revisión, puede volver a modo cliente y pedir. **Restablecida
>    el 2026-12-23** (RF-32).
> 4. Hay **una llave** para volver atrás: apagada, los clientes piden sin validar, como hoy (RF-1 a
>    RF-3).
> 5. La llave se enciende **unas 6 h después** de subir la versión mínima (RF-29, orden de
>    publicación).
> 6. **Un texto de actualización para todos**, clientes y conductores (RF-29).
> 7. A los administradores, un **aviso push por cada envío**, de clientes y conductores (RF-18;
>    cambió el 2026-12-25: antes, solo el número de clientes).
> 8. **Dos cuentas de revisión** para las tiendas: una validada y otra sin validar (RF-34).
> 9. **Menores de edad:** ~~el cliente confirma "Soy mayor de edad" junto a la autorización, y~~
>    el abogado revisa el caso de los menores antes de publicar (RF-12). **La casilla se quitó el
>    2026-12-24 (respuesta 31).**
> 10. **"Quitar conductor" quita también la aprobación del conductor**, sin tocar la identidad: la
>     persona sigue pidiendo viajes. Para volver a conducir necesita otro registro aprobado, con
>     tarjeta (RF-35). **Restablecida el 2026-12-23 + tarjeta de propiedad.**
> 11. **Revisión de las tiendas con la llave apagada: basta con eso.** El revisor ve el flujo de
>     fotos desde Cuenta y desde la nota del inicio, y las notas de revisión explican que pedir
>     exigirá la validación cuando se encienda; sin grupo de prueba (RF-34).
>
> **Respuestas del usuario a la 2.ª revisión de QA (2026-12-22):**
> 12. **Exigir registro:** aprobar las fotos solo aprueba como conductor si hay un registro de
>     conductor en revisión y el rol al decidir es conductor (RF-16). **Restablecida el
>     2026-12-23 + tarjeta de propiedad:** esa revisión muestra también el registro y su tarjeta.
> 13. ~~Función de limpieza de las aprobaciones indebidas.~~ **Sustituida el 2026-12-23** por la
>     exigencia de tarjeta (RF-38): ver RF-36.
> 14. Al rechazar un registro de conductor, `usuarios.solicitudConductor` pasa a false, para que el
>     reenvío vuelva a avisar a los administradores y el panel de versiones viejas deje de mostrarlo
>     como pendiente (RF-33). **Restablecida el 2026-12-23 + tarjeta de propiedad.**
>
> **Respuesta del usuario a la 3.ª revisión de QA (2026-12-22):**
> 15. ~~Limpieza con criterio estricto.~~ **Sustituida el 2026-12-23** junto con la 13 (RF-36).
>
> **Cambio de requisitos (2026-12-23):**
> 16. ~~"Sí, sin revisión": con la identidad validada, completar "Ser conductor" basta para
>     trabajar.~~ **Revertida el mismo día** por la corrección de abajo.
>
> Corrección del mismo día (sin número): **tarjeta de propiedad y aprobación del administrador.**
> Al registrarse como conductor toma una foto de la tarjeta de propiedad del vehículo, para **moto
> y carro**, y un administrador revisa el registro; solo con identidad validada y registro aprobado
> trabaja. **Los conductores que ya trabajan la suben** y un administrador la aprueba para seguir.
>
> **Respuestas del usuario sobre la tarjeta de propiedad (2026-12-23):**
> 17. **Cuándo se exige:** "desde cuando se suba la version nueva". Sin esperar a que el contador
>     baje: un administrador enciende la exigencia de tarjeta en el mismo paso en que sube la
>     versión mínima a la nueva, ya al 100 % en las dos tiendas (RF-38, orden de publicación, paso
>     5). No puede encenderse al desplegar: reglas y funciones salen antes que la app, y con la
>     1.0.13 no se puede subir la tarjeta. El interruptor sirve además de marcha atrás de
>     emergencia. **Consecuencia aceptada:** ese día los conductores sin tarjeta aprobada del
>     vehículo en uso dejan de aceptar (y, desde la entrada en vigor de la 001, también de recibir;
>     en la fase previa siguen viendo las solicitudes abiertas) hasta subirla y que un
>     administrador la apruebe; el aviso "Sube la tarjeta de propiedad…" lo ven desde que tienen la
>     versión nueva.
> 18. **"Mis vehículos":** solo un vehículo nuevo o una placa cambiada piden la tarjeta y una nueva
>     aprobación; cambiar la foto o el modelo lo devuelve a revisión; el color, no (RF-40).
> 19. **Captura:** frente y reverso, solo con la cámara, con marco guía y sin galería (RF-39).
> 20. **Titular:** la tarjeta puede estar a nombre de otra persona; el administrador ve los datos y
>     decide (RF-39).
> 21. **Tarjeta en revisión:** el conductor puede recargar y ver "Mi saldo"; solo recibir y aceptar
>     con ese vehículo esperan la aprobación (RF-19).
> 22. **Limpieza:** se borra el código de la limpieza ya escrito y sin publicar (`revisarActivaciones`,
>     `criterioLimpieza`, su parte en data y sus pruebas). El usuario autoriza ese borrado (RF-36).
>
> **Respuestas del usuario a la QA de la tarjeta de propiedad (2026-12-23):**
> 23. **Panel de la 1.0.13:** si un administrador con la 1.0.13 aprueba las fotos de identidad de
>     un conductor cuyo registro trae tarjeta, la identidad se aprueba (y, si toca, la aprobación de
>     conductor, RF-16), pero **la tarjeta queda pendiente** en la lista hasta que un administrador
>     con la versión nueva la vea y la apruebe (RF-16, RF-36).
> 24. **Fotos de una tarjeta que pierde la aprobación** (placa cambiada o vehículo borrado): **se
>     borran en ese momento.** Solo se guarda quién la aprobó y cuándo (RF-39, RF-40).
> 25. **Tarjeta suelta al reenviar "Ser conductor"** (2026-12-23): si alguien quedó con su tarjeta
>     suelta (le aprobaron las fotos con rol de cliente, RF-16) y reenvía "Ser conductor" con ese
>     mismo vehículo, **usa la que ya está**: si la placa es la misma, el registro lleva esa tarjeta
>     sin tomar fotos nuevas, y la tarjeta vuelve a ir con el registro y deja de ser suelta. Si la
>     placa cambió, se piden fotos nuevas y la tarjeta suelta anterior se borra con sus fotos
>     (respuesta 24) (RF-16, RF-33, RF-39).
> 26. **Aviso al cambiar la placa** (2026-12-23, tras T8): si el vehículo tiene la tarjeta aprobada,
>     el diálogo de "Mis vehículos" lo avisa: "Tu tarjeta aprobada deja de valer y tendrás que
>     enviarla de nuevo." Sin tarjeta aprobada, el texto no cambia (RF-25, RF-40).
>
> **Respuesta del usuario del 2026-12-25 (manda sobre RF-16, RF-20, RF-32, CA-26 y el caso límite
> "Cambia de rol…" donde digan otra cosa):**
> 32. **Volver a modo cliente no pierde el registro:** si la app envió "Ser conductor" con su tarjeta,
>     aprobar las fotos aprueba también al conductor y la tarjeta aunque la cuenta esté en modo
>     cliente, y un rechazo "por los datos" rechaza el registro. Un registro viejo escrito en el
>     perfil (sin tarjeta) sigue sin aprobarse en modo cliente. Tras enviar "Ser conductor" sin
>     validar (o por corregir) se abre "Validar identidad" para las 3 fotos. Las decisiones del
>     administrador (identidad, registro y tarjeta) quedan también en la campana, en los dos modos.
> 33. **Rechazar el registro:** el administrador elige qué falla,
>     "La tarjeta o la placa" o "El vehículo", y el motivo. La identidad sigue **validada**; solo se
>     rechaza el registro (sin gastar intento) y el motivo llega en el aviso. Por la tarjeta se
>     borran sus fotos; por el vehículo, su foto, modelo y color (la placa se queda y la tarjeta
>     queda suelta para reutilizarla). Lo demás del formulario sigue lleno. Manda sobre RF-16, RF-33
>     y D-29. El panel de la 1.0.13 no dice qué falla y conserva el rechazo de antes.
> 34. **Dos decisiones:** si llegan juntas las fotos y "Ser conductor", el administrador decide
>     primero la identidad. Al aprobarla queda validada (como cliente y conductor), el usuario recibe
>     el aviso y se abre su registro, que queda pendiente en la lista hasta que apruebe o rechace la
>     tarjeta y el vehículo (respuesta 33). Con la identidad ya validada se abre directo el registro,
>     que la muestra como "Identidad validada". El panel de la 1.0.13 sigue aprobando todo junto.
>
> **Correcciones de la revisión de código (2026-12-25):** una tarjeta enviada con "Ser conductor"
> por alguien ya activado va suelta; rechazar "La tarjeta o la placa" rechaza también la ya aprobada
> que se reutilizó; "Quitar conductor" borra la fecha del registro; al eliminar la cuenta se quitan
> activación y tarjetas; validado sin el registro aprobado, "Aceptar" explica el estado del registro.
> 27. **"Falta la tarjeta"** (2026-12-23, corrección tras la validación): cuando el registro queda
>     aprobado pero su tarjeta no (panel de la 1.0.13), o la exigencia de tarjeta está encendida
>     sin tarjeta aprobada del vehículo en uso, el aviso es **Registro de conductor aprobado** ·
>     "Falta que un administrador revise tu tarjeta de propiedad.", no "Ya puedes…". Con la tarjeta
>     aprobada, el de hoy (RF-25, CA-12).
> 28. **Correcciones tras `/code-review`** (aprobadas el 2026-12-23): (a) en "Mis vehículos", si se
>     cambia la placa de un vehículo que ya tiene otra tarjeta en revisión, se avisa y no se abre la
>     cámara; (b) si se cambia la placa y no se sabe el estado de la tarjeta (no cargó o falló, por
>     ejemplo sin red), no se guarda y se avisa; un vehículo nuevo no se bloquea; (c) en la revisión
>     de una tarjeta suelta, "Aprobar" queda bloqueado hasta que carguen sus fotos; rechazar sigue
>     permitido; (d) quien envió "Ser conductor" antes de validar su identidad ve su registro "En
>     revisión" en Cuenta y en el inicio del conductor y no puede reenviarlo, mientras la identidad
>     esté sin validar, en revisión o rechazada con intentos (RF-25, RF-32, RF-39, RF-40).
> 29. **Registro enviado e identidad bloqueada** (2026-12-24, tras la validación final): si envió
>     "Ser conductor" y después su identidad quedó bloqueada (3 intentos), no se ofrece reenviar el
>     registro: la fila de Cuenta dice "Validación bloqueada · Escribe a soporte" y abre el chat de
>     soporte; en el inicio del conductor vale el aviso de identidad bloqueada de la 002, sin "Envía
>     tu registro" ni "en revisión". Además, en el servidor, un reintento con el mismo `envioId` de
>     una tarjeta ya aprobada cuenta como repetido: no se crea otra tarjeta en revisión ni se borra
>     ninguna foto (RF-25, RF-32, RF-39, CA-30).
> 30. **Registro rechazado e identidad bloqueada** (2026-12-24, tras la revisión): si el
>     administrador rechazó el registro "por los datos" (sin gastar intento) y después la identidad
>     quedó bloqueada por las fotos, el bloqueo gana sobre el rechazo: la fila de Cuenta dice
>     "Validación bloqueada · Escribe a soporte" y abre el chat de soporte, no "Por corregir" ni
>     "Ser conductor"; en el inicio del conductor vale el aviso de identidad bloqueada de la 002, sin
>     "Revisa tu registro de conductor" ni "Corregir registro" (RF-25, RF-32, CA-30).
>
> **Cambio pedido por el usuario (2026-12-24):** "retira el cuadro de validar si soy mayor de edad
> […] luego como se comienza siendo cliente, salga el validar identidad cuando se termine de mostrar
> el globo de la dirección […] ya como esta validado desde el cliente, ya en el conductor no es
> necesario mostrar ese validar porque ya validado como cliente es igual como en conductor la foto."
> 31. **Sin casilla de mayoría de edad, nota después del globo y nada que validar en el conductor
>     validado** (2026-12-24):
>     (a) Se quita la casilla "Soy mayor de edad" de la autorización, con cualquier rol, y el
>     servidor deja de exigirla. **Deshace en parte la respuesta 9:** ya nadie declara la mayoría
>     de edad; el abogado sigue revisando el caso de los menores antes de publicar (RF-12, CA-22).
>     Las autorizaciones ya dadas siguen valiendo, con cualquier versión y en cualquier modo.
>     (b) La nota "Valida tu identidad" del inicio del cliente no sale a la vez que el globo de la
>     recogida ("Te recogeremos aquí…"): sale cuando el globo termina o se cierra, o al terminar la
>     entrada si esta vez no hay globo. Sigue saliendo con la llave encendida o apagada (RF-37).
>     (c) Con la cuenta validada, en cualquier modo, el inicio del conductor no muestra ningún aviso
>     de validar identidad. Ya era así (una identidad por cuenta); queda explícito (RF-31).

## Tabla de cambios del 2026-12-23 (antes → ahora, contra la spec aprobada el 2026-12-22)
Los números no se renumeran: los quitados quedan marcados como sustituidos.

| RF / CA | Antes (2026-12-22) | Ahora |
|---|---|---|
| RF-9 | Ninguna alerta fuera de Pedir | Sin diálogos al entrar, pero con la nota fija del inicio (RF-37) |
| RF-16 | Aprobar fotos aprueba al conductor si hay rol conductor y registro en revisión | Igual; además aprueba la tarjeta que venga en ese registro |
| RF-17, RF-18 | Lista con fotos y registros sin fotos | Más las tarjetas sueltas, con push |
| RF-19 | Trabajar = identidad + aprobación del administrador | Igual; con la exigencia de tarjeta encendida, además la tarjeta aprobada del vehículo en uso |
| RF-21 | La aprobación se pierde con Quitar y con la limpieza | Solo con Quitar; los conductores de la 002 conservan la aprobación y suben la tarjeta (RF-41) |
| RF-25 | Textos de registro y limpieza | Con tarjeta; nuevos: nota del inicio, tarjeta, exigencia de tarjeta; quitados los de la limpieza |
| RF-32, RF-33 | Registro: datos, vehículo y placa | Más la tarjeta de propiedad (RF-39) |
| RF-35 | Quitar quita la aprobación | También las tarjetas aprobadas |
| RF-36 | Limpieza de aprobaciones | **Sustituido** por RF-38 |
| RF-37 | — | **Nuevo:** nota "Valida tu identidad" en el inicio del cliente |
| RF-38 a RF-41 | — | **Nuevos:** exigencia de tarjeta, tarjeta de propiedad, cambios de vehículo, conductores actuales |
| CA-4 | Sin ninguna alerta al abrir la app | Sin diálogos; con la nota del inicio |
| CA-10, CA-17, CA-24, CA-26, CA-28, CA-30, CA-33 | Sin tarjeta | Con tarjeta y exigencia de tarjeta |
| CA-25 | Limpieza | **Sustituido** |
| CA-32, CA-34 a CA-37 | — | **Nuevos:** nota del inicio; tarjeta; exigencia; conductores actuales; cambios de vehículo |
| CA-38 | — | **Nuevo (QA 1):** decisión de una tarjeta suelta en las funciones |
| RF-16, CA-26, caso límite "Cambia de rol mientras el administrador revisa" | Con rol cliente, el registro "sigue en la lista" | **Corregido 2026-12-23 tras T2:** el registro sale de la lista, el usuario ve "Envía tu registro de conductor" y su tarjeta queda suelta (decisión del 2026-12-22, D-7, D-19) |
| RF-25, aviso de tarjeta aprobada | "Tu {carro/moto} quedó aprobado en Ride." | **Corregido 2026-12-23 tras T2:** "Tu vehículo quedó aprobado en Ride." |
| RF-16, RF-33, RF-39, RF-40, CA-38, caso límite "Envió las fotos como cliente…" | Reenviar "Ser conductor" con una tarjeta suelta en revisión se rechazaba (un envío por vehículo) | **Respuesta 25:** con la misma placa, el registro lleva la tarjeta suelta sin fotos nuevas y deja de ser suelta; con otra placa, fotos nuevas y la suelta se borra |
| RF-25 (diálogo de RF-40), RF-40, CA-37 | El diálogo solo pedía la tarjeta nueva, sin avisar que se pierde la aprobada | **2026-12-23 tras T8 (respuesta 26):** con tarjeta aprobada añade "Tu tarjeta aprobada deja de valer y tendrás que enviarla de nuevo." |
| RF-25 (avisos de registro aprobado), CA-12 | Registro aprobado: siempre el texto de hoy ("Ya puedes…") | **2026-12-23, corrección tras la validación (respuesta 27):** sin tarjeta aprobada (panel de la 1.0.13 o exigencia encendida sin tarjeta en uso), "Falta que un administrador revise tu tarjeta de propiedad."; con ella, el de hoy |
| RF-25, RF-32, RF-39, RF-40, CA-30, CA-34, CA-37 | Sin aviso por otra tarjeta en revisión ni por estado de la tarjeta desconocido; "Aprobar" siempre activo en la tarjeta suelta; el registro enviado sin validar no tenía estado propio en Cuenta ni en el inicio del conductor | **2026-12-23/24, correcciones tras /code-review (respuesta 28):** dos avisos "Tarjeta de propiedad" en "Mis vehículos" (tarjeta en revisión, estado desconocido); "Aprobar" bloqueado hasta cargar las fotos, con su error; registro enviado sin validar = "En revisión" y sin reenvío mientras la identidad esté sin validar, en revisión o rechazada con intentos |
| RF-25, RF-32, RF-39, CA-30, casos límite | Con el registro enviado y la identidad bloqueada, Cuenta decía "Por enviar" y dejaba abrir "Ser conductor"; un reintento de `envioTarjeta` con el mismo `envioId` de una tarjeta ya aprobada podía crear otra en revisión y borrar sus fotos | **2026-12-24, tras la validación final (respuesta 29):** fila de Cuenta "Validación bloqueada · Escribe a soporte", abre el chat de soporte, sin reenvío; el inicio del conductor solo muestra el aviso de identidad bloqueada; ese reintento cuenta como repetido y no borra fotos |
| RF-25, RF-32, CA-30, casos límite | Con el registro rechazado "por los datos" y después la identidad bloqueada, Cuenta decía "Por corregir" y abría "Ser conductor" | **2026-12-24, tras la revisión (respuesta 30):** el bloqueo gana sobre el rechazo: fila de Cuenta "Validación bloqueada · Escribe a soporte", abre el chat de soporte; el inicio del conductor solo muestra el aviso de identidad bloqueada, sin "Corregir registro" |
| RF-12, RF-25, RF-31, RF-34, RF-37, CA-7, CA-17, CA-18, CA-31, CA-32, casos límite, Dependencias, Datos afectados, Riesgos | Casilla "Soy mayor de edad" obligatoria para enviar (salvo autorización de la 002 con rol conductor); la nota del inicio salía a la vez que el globo de la recogida | **2026-12-24, cambio del usuario (respuesta 31):** sin casilla con ningún rol, el servidor no la exige y valen todas las autorizaciones ya dadas; la nota sale después del globo (o al terminar la entrada si no hay globo) y nunca a la vez; validada la cuenta, el modo conductor no muestra aviso de validar identidad (explícito) |

Ajustes de la QA 1 (mismo día): registro y tarjeta van juntos por una función del servidor (RF-39);
placa de la raíz como referencia de la tarjeta y marca del servidor "tarjeta del vehículo en uso"
(Definiciones, RF-19, RF-40); variantes de la fase previa (RF-25, RF-38); panel de la 1.0.13 deja la
tarjeta pendiente (RF-16, respuesta 23); fotos que pierden la aprobación se borran (RF-39,
respuesta 24); limpieza de fotos huérfanas en `tarjetas/` (RF-39); el interruptor de la tarjeta va
en `config/comision` (Datos afectados).

## Problema y objetivo
Hoy cualquiera que entra con Google, Apple o su celular puede pedir un viaje. El conductor recibe a
una persona de la que solo sabe lo que ella misma escribió y la foto que ella eligió. Nadie comprueba
que el cliente sea la persona de su foto de perfil. Y del lado del conductor, nadie comprueba que el
vehículo y la placa que registra existan y correspondan a un documento.

Objetivo: que ningún cliente pida un viaje hasta que un administrador haya comparado su foto de
perfil con fotos tomadas en el momento, con el mismo flujo, la misma revisión y las mismas
garantías de privacidad que el conductor (002), y que cambiar la foto obligue a repetir esa
revisión. La misma validación sirve para ser conductor, pero para trabajar como conductor hace
falta además que un administrador apruebe su registro con la tarjeta de propiedad del vehículo.

Alcance de la garantía: el mismo de la 002 para la identidad (quien se tomó las fotos **es la
persona de la foto de perfil el día de la revisión**). La tarjeta solo confirma que el
administrador vio, el día de la revisión, una tarjeta de propiedad con esa placa y ese vehículo. No
se consulta ningún registro oficial.

**Límites conocidos y aceptados** (los mismos de la 002): se valida una vez y al cambiar la foto,
no en cada viaje; la comparación es a ojo; una app modificada puede enviar fotos guardadas como si
fueran capturas; nadie pide ni comprueba la mayoría de edad (respuesta 31). Además: la tarjeta
se revisa a ojo, sin consultar el RUNT, y una tarjeta falsa bien hecha puede pasar.

## Quién lo usa
- **Cliente:** ve la nota del inicio (después del globo de la recogida), autoriza, se toma las
  fotos, ve el estado de su revisión, corrige si lo rechazan y, una vez validado, pide viajes como
  hoy. Si quiere conducir, envía "Ser conductor" con la tarjeta y espera la aprobación.
- **Conductor:** envía su registro con la tarjeta; si ya trabajaba, sube la tarjeta de su vehículo.
  Si su cuenta pide viajes como cliente, su validación de identidad le sirve (RF-31).
- **Administrador:** revisa clientes, conductores, registros y tarjetas en la misma lista, aprueba o
  rechaza con un motivo, desbloquea, quita conductores y enciende o apaga las dos exigencias
  (clientes y tarjeta).

## Definiciones
Valen las de la 002 (foto de perfil propuesta, foto aprobada, capturas, envío, intento, ciclo). Además:
- **Pedir:** crear una solicitud nueva, para ahora o programada ("Pedir para más tarde"), desde
  cualquier entrada: inicio, búsqueda de destino, atajos, favoritos, recientes, "Detalle de la
  solicitud", o volver a pedir después de "Sin conductores disponibles", de cancelar o de que la
  búsqueda termine. Todas terminan en la misma acción de crear. **No es pedir** lo que se hace sobre
  una solicitud ya creada: cambiar la oferta, aceptar una contraoferta, cancelar, chatear, calificar,
  ni que un viaje programado salga a buscar a su hora. **Sí cuenta como pedir** cambiar el origen,
  el destino o la hora programada de una solicitud abierta (buscando o programada): hoy la app no
  lo hace, pero una app modificada podría reutilizar una solicitud vieja como si fuera nueva
  (RF-4).
- **Identidad de la cuenta:** un solo estado por cuenta, el de la 002, con los mismos valores. Lo
  comparten el modo cliente y el modo conductor de una misma cuenta (RF-31). Valida a la persona, no
  al rol.
- **Registro de conductor:** lo que se envía desde "Ser conductor": datos, vehículo (carro o moto),
  placa, foto del vehículo y **tarjeta de propiedad** (RF-39). Estados: por enviar, en revisión,
  por corregir (rechazado con motivo) y aprobado.
- **Conductor aprobado** (la aprobación): un administrador aprobó su registro (RF-33), o aprobó sus
  fotos con el registro en revisión (RF-16), o lo aprobó en la 002. Distinta de la identidad: no la
  da validarse, no la quita cambiar la foto y no depende del modo. Solo la escribe el servidor
  (RF-20) y solo la quita "Quitar conductor" (RF-35).
- **Tarjeta aprobada de un vehículo:** un administrador aprobó la tarjeta de propiedad de ese
  vehículo (el carro o la moto de "Mis vehículos") **con esa placa**: el servidor guarda el tipo y
  la placa aprobada (en mayúsculas y sin espacios). Se aprueba con el registro o aparte
  (conductores actuales, vehículo nuevo, placa cambiada: RF-40, RF-41). La pierde, y sus fotos se
  borran en ese momento (respuesta 24), cuando la placa de ese vehículo deja de ser la aprobada
  (en "Mis vehículos" o en la placa del perfil mientras ese tipo está en uso), cuando se borra el
  vehículo o con "Quitar conductor".
- **Vehículo en uso:** el que el conductor tiene marcado en uso en "Mis vehículos" (como máximo un
  carro y una moto, uno en uso). En los datos es el tipo de vehículo del perfil y la **placa del
  perfil** (la de la raíz de `usuarios`, no la de `vehiculos.{tipo}`): esa placa es la que se copia
  a la solicitud al aceptar y la que ve el pasajero. Un perfil viejo sin tipo de vehículo cuenta
  solo con la placa.
- **Tarjeta del vehículo en uso** (lo que exige RF-19): hay una tarjeta aprobada cuya placa
  aprobada es **igual a la placa del perfil** y, si el perfil tiene tipo de vehículo, del mismo
  tipo. Así nadie trabaja con una placa del perfil distinta de la aprobada, aunque la cambie por
  otro camino. El servidor la mantiene como una marca suya en el estado del conductor, que
  recalcula en unos segundos al cambiar la placa, el tipo o una tarjeta; reglas y funciones leen
  esa marca, y al aceptar el servidor compara además con la placa del perfil del momento. **La forma
  concreta (marca, campos y quién la recalcula) la decide el plan**, cuidando que las reglas no
  leen el perfil de otro usuario y el límite de lecturas.
- **Modo conductor:** el rol de la cuenta (cliente o conductor), que cambia el propio usuario. Lo
  usa la app para mostrar el inicio del conductor; el servidor no lo exige para trabajar.
- **Rol al decidir:** el rol de la cuenta (cliente o conductor) en el momento en que el
  administrador toca Aprobar o Rechazar, según el servidor (RF-15, RF-16).
- **Exigencia a clientes (la llave):** interruptor del servidor que enciende y apaga un
  administrador (RF-1, RF-2). Sin valor, está apagada.
- **Exigencia de tarjeta:** otro interruptor del servidor, aparte, con las mismas garantías (RF-38).
  Sin valor, está apagada.
- **Versión nueva:** la primera versión de la app que trae esta spec (la siguiente a la 1.0.13).

Con la exigencia a clientes encendida:

| Estado de identidad | ¿Puede pedir? | Nota del inicio (RF-37) | Qué ve al tocar Pedir |
|---|---|---|---|
| Sin validar (también sin estado) | No | "Valida tu identidad" | Alerta "Valida tu identidad para pedir viajes" |
| En revisión | No | "Identidad en revisión" | Alerta "Tus fotos están en revisión" |
| Rechazada | No | "Corrige tu validación" | Alerta "Corrige tu validación para pedir viajes" |
| Bloqueada | No | "Validación bloqueada" | Alerta "Tu validación está bloqueada" |
| Validada | Sí | No se muestra | Nada nuevo: pide como hoy |

Con la exigencia apagada, todos piden como hoy y nadie ve la alerta; la nota del inicio sale igual,
con los textos de "pronto será obligatoria" (RF-37).

Trabajar como conductor (además de lo que piden la 001 y la 002):

| | Exigencia de tarjeta apagada | Exigencia de tarjeta encendida |
|---|---|---|
| Aceptar, contraofertar | Identidad validada + conductor aprobado | Además, tarjeta del vehículo en uso |
| Recibir y aparecer (desde la entrada en vigor de la 001) | Identidad validada + conductor aprobado | Además, tarjeta del vehículo en uso |
| Ver las solicitudes abiertas en la fase previa (antes de la entrada en vigor) | Rol de conductor, como hoy | Igual: las ve, pero no acepta sin la tarjeta |
| Recargar saldo y ver "Mi saldo" | Identidad validada + conductor aprobado | Igual (no exige la tarjeta) |

## Requisitos funcionales

### Exigencia a clientes (la llave)
- RF-1: MIENTRAS la exigencia esté apagada o sin valor, el sistema DEBE dejar pedir a todos los
  clientes como hoy, estén o no validados, y NO DEBE mostrar la alerta de RF-7. La pantalla de
  validar identidad sigue disponible en Cuenta y en la nota del inicio (RF-9, RF-37) y las
  revisiones siguen su curso: quien se valide con la llave apagada ya queda validado para cuando se
  encienda. La app y el servidor (reglas de creación de `solicitudes`) DEBEN respetar el mismo
  valor: las reglas solo lo **leen**.
- RF-2: El sistema DEBE permitir solo a un administrador encender y apagar la exigencia, desde su
  Configuración, con una confirmación (textos en RF-25), y registrar quién y cuándo. La escribe
  **solo una función del servidor** que comprueba que quien la llama es administrador; nadie la
  escribe directamente desde la app, tampoco un administrador (la configuración del servidor no
  admite escrituras desde la app y eso no se relaja). Sin red o si la función falla, la llave no
  cambia y el administrador ve que no se pudo. El cambio DEBE llegar a la app y al servidor en
  menos de 1 minuto, sin reiniciar la app ni publicar una versión. Se puede encender y apagar las
  veces que haga falta.
- RF-3: CUANDO se apaga la exigencia, el sistema NO DEBE perder nada: identidades validadas,
  revisiones pendientes, intentos y bloqueos quedan como estaban. Es la marcha atrás de emergencia
  si la lista de clientes por validar se desborda.

### Quién puede pedir
- RF-4: MIENTRAS la exigencia esté encendida y la identidad de la cuenta no esté validada, el
  sistema NO DEBE crear una solicitud nueva, para ahora ni programada. Lo garantiza el servidor, no
  solo la app: la creación se rechaza también con una versión vieja o una app modificada. Por lo
  mismo, el servidor NO DEBE dejar que el dueño sin validar cambie el origen, el destino o la hora
  programada de una solicitud abierta (buscando o programada) con la llave encendida; todo lo
  demás que permite RF-6 sigue igual.
- RF-5: MIENTRAS el cliente no esté validado, el sistema DEBE dejarle usar todo lo demás: inicio,
  búsqueda de lugares, favoritos, historial, cuenta, soporte, notificaciones y promociones.
- RF-6: SI el cliente deja de estar validado (o se enciende la exigencia) con un viaje en curso, una
  búsqueda abierta o un viaje programado ya creado, ENTONCES el sistema DEBE dejarlo seguir hasta
  terminar: cambiar la oferta, aceptar ofertas o contraofertas, cancelar, calificar y chatear como
  hoy, y el programado sale a su hora. Solo se bloquea pedir.

### Alerta al pedir
- RF-7: CUANDO, con la exigencia encendida, un cliente sin la identidad validada toca Pedir (o
  "Pedir para más tarde"), el sistema NO DEBE crear la solicitud y DEBE mostrarle un diálogo según
  su estado. Lo que había elegido (destino, paradas, vehículo, oferta, comentario, método de pago) se
  conserva al cerrar el diálogo y al volver de la validación. Botón secundario a la izquierda,
  principal a la derecha:

  | Estado | Título | Texto | Botones |
  |---|---|---|---|
  | Sin validar | Valida tu identidad para pedir viajes | "Por la seguridad de todos, un administrador de Ride comprueba que eres la persona de tu foto de perfil. Te pediremos 3 fotos de tu cara con la cámara." | **Ahora no** · **Validar identidad** |
  | Rechazada | Corrige tu validación para pedir viajes | "Un administrador revisó tus fotos y hay algo por corregir. Mira el motivo y envíalas de nuevo." | **Ahora no** · **Corregir** |
  | En revisión | Tus fotos están en revisión | "Podrás pedir viajes cuando un administrador las apruebe. Te avisaremos cuando termine." | **Entendido** · **Ver estado** |
  | Bloqueada | Tu validación está bloqueada | "Usaste los 3 intentos. Escríbenos por el chat de soporte para continuar." | **Ahora no** · **Escribir a soporte** |

  "Validar identidad", "Corregir" y "Ver estado" llevan a la pantalla de validar identidad (la de la
  002); "Escribir a soporte", al chat de soporte. En revisión no se ofrece enviar otra vez.
- RF-8: **Sin red o con un estado desactualizado.** Justo antes de crear, la app DEBE consultar al
  servidor (no a la copia del teléfono) el estado de la identidad y el de la exigencia, como ya
  hace para saber si hay otro viaje activo.
  - SI no hay red, ENTONCES el sistema NO DEBE crear la solicitud ni dejarla en cola para cuando
    vuelva la conexión; DEBE mostrar el aviso de sin conexión de hoy y conservar lo elegido. La
    creación DEBE ser una operación que sin red falla en el acto (una transacción o una función
    del servidor), no una escritura suelta: esa se encola sin red y se aplicaría más tarde, cuando
    el estado o la llave pueden haber cambiado.
  - SI el servidor rechaza la creación aunque la consulta dijera que podía (el estado o la llave
    cambiaron en ese instante), ENTONCES la app DEBE volver a consultar y mostrar el diálogo de RF-7
    si ya no puede pedir, o el error de hoy si sí puede. Nunca un error genérico por la identidad.
- RF-9: El sistema NO DEBE mostrar diálogos ni ventanas de validación al entrar a la app ni en
  otras pantallas: el diálogo sale solo al tocar Pedir (RF-7). Lo que sí hay fuera de Pedir es la
  nota fija del inicio del cliente (RF-37), que no tapa nada ni hay que cerrar. La pantalla de
  validar identidad DEBE estar también en Cuenta, con el estado visible, para quien quiera
  validarse antes (también con la llave apagada), ver un rechazo o retirar la autorización.
- RF-10: CUANDO un administrador aprueba al cliente, el sistema DEBE dejarlo pedir en menos de 1
  minuto, sin reiniciar la app, quitar la nota del inicio en ese mismo plazo y avisarle (RF-25).

### Nota en el inicio del cliente
- RF-37: MIENTRAS la identidad de la cuenta no esté validada, el inicio del cliente DEBE mostrar una
  nota fija "Valida tu identidad", también la primera vez que llega al inicio después de
  registrarse, con la llave encendida o apagada. La nota:
  - tiene una variante por estado (sin validar o sin estado, en revisión, rechazada, bloqueada) con
    los textos de RF-25, y su botón lleva a donde dice: "Validar identidad", "Corregir" y "Ver
    estado", a la pantalla de validar identidad; "Escribir a soporte", al chat de soporte;
  - con la llave apagada dice que **pronto** será obligatoria para pedir; con la llave encendida,
    que hoy no se puede pedir sin ella. Cambia de variante en menos de 1 minuto cuando cambian el
    estado o la llave, sin reiniciar la app;
  - desaparece cuando la identidad queda validada, y vuelve si deja de estarlo (cambio de foto,
    retiro de la autorización);
  - **no sale a la vez que el globo de la recogida** ("Te recogeremos aquí…", bajo la dirección del
    encabezado, como mucho una vez al día) (respuesta 31). Al entrar al inicio, la nota DEBE salir
    cuando ese globo termina (se cierra solo, con su X o al tocar la dirección); SI esta vez no toca
    globo (ya salió ese día, no hay dirección, sin GPS, recogida elegida a mano), ENTONCES DEBE
    salir al terminar la entrada (bienvenida y recorrido, si salen), sin esperar más. SI el globo
    aparece con la nota ya visible (la dirección llegó tarde, o vuelve a la app otro día), ENTONCES
    la nota DEBE ocultarse mientras el globo esté y volver al cerrarse. Con la llave encendida o
    apagada, igual;
  - fuera de ese caso, no se puede cerrar ni ocultar mientras no esté validado; no tapa la búsqueda
    de destino ni impide usar el resto del inicio (RF-5);
  - cumple las Reglas de pantallas de AGENTS.md: se acomoda a teléfono pequeño, grande y tablet sin
    cortes, centrada con ancho máximo en pantallas anchas, con la letra del sistema ampliada no se
    corta, botón con los colores del estándar "Negro y ámbar" en claro y en oscuro, y se ve bien en
    los dos modos;
  - no sale en el modo conductor: allí siguen el aviso de identidad de la 002 y los del registro y
    la tarjeta (RF-25).
  La foto que el cliente sube al registrarse está guardada en Ride, así que es la foto de
  referencia (RF-13): no tiene que subir otra, salvo que no muestre una cara clara.

### Flujo de validación (reutiliza la 002)
- RF-11: El sistema DEBE usar para el cliente el mismo flujo de la 002, con los textos propios de
  RF-25: autorización expresa versionada (RF-8 y RF-9 de la 002), foto de perfil que se pueda
  comparar (RF-10 de la 002 y RF-13 de esta), 3 capturas con la cámara en el momento y sin galería
  (RF-11 y RF-12 de la 002), envío "En revisión" (RF-13 de la 002) y fallos de cámara o red sin
  gastar intento (RF-14 de la 002).
- RF-12: **Sin casilla de mayoría de edad** (respuesta 31, sustituye la casilla del 2026-12-23).
  La autorización NO DEBE llevar casilla "Soy mayor de edad" ni pedir declarar la edad, con
  ningún rol: "Autorizo y continuar" se activa sin más. El servidor NO DEBE rechazar un envío por
  no tener esa confirmación, con rol de cliente ni de conductor. Como el texto de la autorización
  cambia (sin la casilla), lleva una **versión nueva**; las autorizaciones vigentes ya dadas (texto
  de la 002, el que usa la 1.0.13, o el de la 004 con la casilla, marcada o no) siguen valiendo con
  cualquier rol: nadie tiene que autorizar otra vez por este cambio ni ve un error al enviar desde
  el otro modo. Las confirmaciones ya guardadas (solo de cuentas de prueba: la 004 no está
  publicada) se quedan sin uso y se borran con la autorización al retirarla; sin escritura masiva.
  La 1.0.13 sigue funcionando igual (CA-23). El sistema no comprueba la edad. Qué hacer con un
  menor (si hace falta alguna confirmación, si puede pedir, con qué alternativa) lo decide el
  abogado antes de publicar (CA-22); si cambia algo, se actualiza esta spec.
- RF-13: **Foto de referencia.** Una foto "está guardada en Ride" si el propio usuario la subió con
  la app al almacenamiento de Ride, en su carpeta (también la del registro); una dirección de
  Google, Apple u otra web no lo está. SI el cliente no tiene foto de perfil, o la suya no está
  guardada en Ride, o no muestra exactamente una cara clara, ENTONCES el sistema DEBE pedirle una
  antes de las capturas, con el mismo control de cara de hoy, sin contarlo como intento. Puede
  tomarla con la cámara o elegirla de la galería, como en el registro y en editar perfil: lo que se
  compara con ella son las 3 capturas, que solo salen de la cámara. El servidor DEBE rechazar un
  envío cuya foto no esté guardada en Ride, sin gastar intento. La que se compara es la que el
  cliente tiene en Ride al enviar.
- RF-14: El sistema DEBE aplicar al cliente la revisión del administrador de la 002: pendientes de
  la más antigua a la más reciente (RF-15 de la 002), foto propuesta junto a las capturas, sus datos,
  los intentos usados y los motivos anteriores (RF-16), la foto aprobada anterior si existe (RF-17),
  rechazo con motivo por las fotos o por los datos y solo el de fotos gasta intento (RF-19), bloqueo
  al tercer rechazo por las fotos (RF-21), desbloqueo con 3 intentos nuevos sin aprobar (RF-22),
  registro de quién decidió (RF-23) y primera decisión gana (RF-24). A una cuenta sin registro de
  conductor en revisión no se le muestran ni piden vehículo, placa ni tarjeta.
- RF-15: **Rol al decidir.** Las fotos validan a la persona; el rol decide los textos y, con RF-16,
  si se aprueba al conductor. El sistema DEBE:
  - mostrar en la lista y en la revisión la etiqueta del rol **actual** de la cuenta ("Cliente" o
    "Conductor"), actualizada si cambia mientras está pendiente;
  - avisar al usuario con los textos del **rol al decidir** (RF-25) y, en pantalla, mostrarle
    después los textos de su rol de ese momento;
  - SI el rol cambió entre que el administrador abrió la revisión y la decisión, ENTONCES decirle al
    administrador con qué rol quedó.
- RF-16: CUANDO el administrador aprueba un envío de fotos, el sistema DEBE validar la identidad y
  guardar la foto aprobada, con cualquier rol. **Además** aprueba al conductor solo si el rol al
  decidir es conductor y la cuenta tiene un registro de conductor en revisión con placa (respuesta
  12); en ese caso la revisión le mostró el registro (datos, vehículo, placa y tarjeta, RF-39) y,
  si el registro trae tarjeta, la aprueba también para ese vehículo. **Panel de la 1.0.13
  (respuesta 23):** ese panel no muestra la tarjeta; su aprobación valida la identidad (y aprueba
  al conductor con las mismas condiciones), pero la tarjeta queda pendiente en la lista como
  "Tarjeta de propiedad" hasta que la decida un administrador con la versión nueva. El servidor
  solo aprueba una tarjeta cuando la decisión dice expresamente que se vio (cómo, lo decide el
  plan); una decisión sin esa indicación nunca aprueba una tarjeta. Sin registro en revisión, o
  con rol de cliente, solo valida la identidad: el administrador lo ve ("Aún no ha enviado su
  registro de conductor", RF-25) y el usuario, para conducir, envía su registro (RF-32). **Con rol
  de cliente y un registro en revisión** (decisión del usuario del 2026-12-22, corregida el
  2026-12-23): el registro **sale de la lista** sin aprobarse, para que no entren registros viejos
  que nadie confirmó; en modo conductor y en Cuenta el usuario ve "Envía tu registro de conductor"
  y tiene que enviarlo él (RF-25, RF-33). Si ese registro traía tarjeta, la tarjeta sigue en
  revisión como **suelta**, en la lista como "Tarjeta de propiedad" (RF-17, RF-40). CUANDO reenvía
  "Ser conductor" con ese mismo tipo de vehículo y la misma placa, el registro DEBE llevar esa
  tarjeta sin pedir fotos nuevas, y la tarjeta deja de ser suelta y se decide con el registro; con
  otra placa, pide fotos nuevas y la suelta se borra con sus fotos (respuesta 25, RF-33). Un rechazo
  "por los datos" en esa revisión rechaza también el registro y su tarjeta (RF-33): las fotos de la
  tarjeta se borran al rechazar y se toman de nuevo al reenviar (RF-39).
- RF-17: El administrador DEBE ver "Por validar" con dos pestañas, **Conductores** y **Clientes**,
  cada una con su número, por antigüedad y de 10 en 10. En Conductores van sus fotos, los registros
  de cuentas ya validadas (RF-33) y las tarjetas sueltas (RF-40, RF-41), con el paso ("1 de 3 ·
  Identidad", "2 de 3 · Registro", "3 de 3 · Tarjeta") y un filtro por paso; en Clientes, sus fotos
  con el intento. Al decidir, sale de la lista. En Usuarios, cada persona lleva "Validado" o lo que
  le falta, con filtro, y la ficha del conductor muestra los tres pasos (decisión del 2026-12-25).
- RF-18: **Avisos al administrador.** Por cada envío (fotos de un cliente o de un conductor, "Ser
  conductor" o tarjeta suelta, también el reenvío) el sistema DEBE mandar un aviso push a los
  administradores, que abre "Por validar" en su pestaña. El inicio del panel DEBE mostrar,
  actualizados en menos de 1 minuto, "Conductores por validar" (con sus tarjetas) y "Clientes por
  validar"; sin pendientes, la fila no sale. Son cifras distintas de "N conductores sin tarjeta
  aprobada" (RF-41). Aceptado el 2026-12-25: el día de salida pueden ser cientos de avisos.

### Trabajar como conductor
- RF-19: El servidor DEBE exigir, además de lo que ya piden la 001 y la 002 (no deshabilitado, sin
  pausa, sin otra carrera activa y el saldo exigido desde la entrada en vigor), en los dos niveles
  de la 001 y la 002 (para aceptar o contraofertar, siempre; para recibir y aparecer, desde la
  entrada en vigor):
  - **identidad validada y conductor aprobado**, siempre;
  - con la **exigencia de tarjeta encendida** (RF-38), además la **tarjeta del vehículo en uso**
    (Definiciones): la placa del perfil, la que se copia a la solicitud y ve el pasajero, es la
    aprobada. Reglas y funciones comprueban la misma condición, la marca del servidor; al aceptar y
    contraofertar el servidor compara además con la placa del perfil de ese momento, así que un
    cambio de placa recién hecho no deja aceptar ni en los segundos en que la marca se recalcula.
  - **Fase previa** (antes de la entrada en vigor de la 001): como hoy, cualquier rol de conductor
    ve las solicitudes abiertas y solo aceptar y contraofertar exigen los requisitos. Con la
    exigencia de tarjeta encendida en la fase previa, el conductor sin tarjeta del vehículo en uso
    las ve pero no acepta ni contraoferta.
  - **Antes del fin de la membresía** (`finMembresia`, "Terminar membresías" de la 001, o la entrada
    en vigor): la rama de la membresía de las reglas, que deja asignarse escribiendo la solicitud
    directamente, no comprueba identidad, aprobación ni tarjeta. Queda **fuera de RF-19**: solo la
    usan las versiones 1.0.12 o anteriores (bloqueadas por la versión mínima 1.0.13) o una app
    modificada, y deja de valer al ejecutar "Terminar membresías". Conviene ejecutarlo antes del
    paso 5 de esta spec (orden de publicación, paso 0); no se cambia esa rama.
  **Recargar saldo** (iniciar una recarga en el servidor) y ver "Mi saldo" exigen identidad validada
  y conductor aprobado, sin la tarjeta: un conductor con su tarjeta en revisión puede recargar
  (respuesta 21). La
  app solo muestra estas funciones en modo conductor; el servidor no exige el modo. Una cuenta que
  no cumple está, en modo conductor, como un conductor sin validar y ve el aviso que le toca (RF-25).
- RF-20: La aprobación del conductor DEBE escribirla **solo el servidor**, y solo por una decisión de
  un administrador: aprobar las fotos con registro en revisión y rol conductor (RF-16) o aprobar el
  registro (RF-33). Los conductores aprobados en la 002 ya la tienen. Cambiar el rol, validar la
  identidad, enviar "Ser conductor" o escribir una placa NO DEBEN darla. Lo mismo para la tarjeta
  aprobada: solo el servidor, por decisión de un administrador (RF-16, RF-33, RF-40, RF-41).
- RF-21: La aprobación NO DEBE perderse por cambiar la foto, retirar la autorización ni cambiar de
  modo; solo la quita "Quitar conductor" (RF-35). Al cambiar la foto o retirar la autorización la
  cuenta queda sin validar y, al validarse otra vez (en modo cliente o conductor), vuelve a
  trabajar sin repetir el registro. La tarjeta aprobada de un vehículo solo se pierde al cambiar su
  placa, al borrar ese vehículo o con "Quitar conductor", y sus fotos se borran en ese momento
  (RF-35, RF-40, respuesta 24). **Conductores ya aprobados
  con la 002:** conservan la aprobación y siguen trabajando sin hacer nada mientras la exigencia de
  tarjeta esté apagada; desde que tienen la versión nueva suben la tarjeta (RF-41), sin perder
  saldo, primera carrera, presencia ni estado. Al encenderse la exigencia (paso 5 del orden de
  publicación), quien no la tenga aprobada deja de aceptar (y de recibir desde la entrada en vigor)
  hasta que se la aprueben (respuesta 17).
- RF-32: CUANDO un cliente validado envía "Ser conductor" (datos, vehículo, placa y tarjeta), el
  sistema NO DEBE pedirle otra vez las fotos ni la autorización; el registro queda **en revisión**
  (RF-33) y trabaja cuando un administrador lo apruebe. Mientras tanto puede volver a modo cliente y
  pedir (respuesta 3). SI envía "Ser conductor" sin estar validado, ENTONCES el registro queda en
  revisión y se decide junto con sus fotos (RF-16), que puede enviar desde el modo conductor (002) o
  desde el cliente (RF-37). MIENTRAS la identidad esté sin validar, en revisión o rechazada con
  intentos y ese registro siga guardado, el sistema DEBE mostrarlo **"En revisión"** en Cuenta y en
  el inicio del conductor (texto "registro en revisión" de RF-25) y NO DEBE ofrecer reenviarlo
  (respuesta 28). Con la identidad validada y el registro fuera de la lista (rol de cliente al
  decidir, RF-16), ve "Envía tu registro de conductor". SI la identidad queda **bloqueada** (agotó
  los 3 intentos) con ese registro guardado, ENTONCES el sistema NO DEBE ofrecer reenviarlo ni
  abrir "Ser conductor": la fila de Cuenta DEBE mostrar "Validación bloqueada · Escribe a soporte"
  y abrir el chat de soporte (RF-25), y en el inicio del conductor no sale "Envía tu registro" ni
  "en revisión", solo el aviso de identidad bloqueada de la 002 (respuesta 29). Lo mismo SI el
  registro está **rechazado** ("Por corregir", RF-33) y la identidad queda bloqueada: el bloqueo
  gana sobre el rechazo, la fila de Cuenta DEBE mostrar "Validación bloqueada · Escribe a soporte"
  y abrir el chat de soporte, y en el inicio del conductor no sale "Revisa tu registro de
  conductor" ni "Corregir registro" (respuesta 30).
- RF-33: **Registro de conductor de una cuenta ya validada** (restablecido 2026-12-23 + tarjeta de
  propiedad). CUANDO una cuenta con la identidad validada envía o reenvía "Ser conductor", el
  sistema DEBE ponerlo en la lista del administrador (RF-17) y avisar como hoy (RF-18). El
  administrador ve los datos, el vehículo, la placa, la foto del vehículo y la tarjeta (RF-39) y:
  - **aprueba:** el servidor aprueba al conductor y la tarjeta de ese vehículo, y le avisa (RF-25);
    trabaja en menos de 1 minuto si cumple RF-19;
  - **rechaza con un motivo** obligatorio: el registro queda "Por corregir" con el motivo,
    `usuarios.solicitudConductor` pasa a false (respuesta 14), las fotos de su tarjeta se borran
    (RF-39) y se le avisa; puede corregirlo y reenviarlo sin límite de veces, con fotos nuevas de la
    tarjeta, y el reenvío vuelve a la lista y avisa;
  - vale la primera decisión si dos administradores deciden a la vez, y se registra quién y cuándo.
  Rechazar el registro no toca la identidad, los intentos ni la foto aprobada.
  **Cómo llega un registro (QA 1):**
  - **Versión nueva:** el registro y la tarjeta van **juntos**. La app sube primero las dos fotos y
    después pide a una función del servidor que registre el envío completo (datos, vehículo, placa,
    foto del vehículo y las dos fotos). Esa función comprueba que las dos fotos existen y son del
    dueño y escribe, en una sola operación que se aplica completa o no se aplica, lo mismo que hoy
    escribe "Ser conductor" en el perfil (los mismos campos y valores) y el registro con su
    tarjeta. Si falla (sin red, sin fotos, error), no se guarda nada y lo escrito sigue en la
    pantalla. La versión nueva ya no escribe "Pidió ser conductor" directamente en el perfil.
  - **Versión 1.0.13:** escribe el perfil directamente, sin tarjeta. El servidor lo distingue porque
    no pasó por esa función y lo acepta como registro **"Sin tarjeta de propiedad"**: se decide con
    la identidad (RF-16) o aparte, y aprobarlo aprueba al conductor pero ningún vehículo. Con la
    exigencia de tarjeta apagada trabaja (CA-23); encendida, no trabaja hasta subir la tarjeta y que
    se la aprueben (RF-41). Una app modificada que escriba el perfil directamente queda igual: sin
    tarjeta, no trabaja con la exigencia encendida.
  - Un registro de la versión nueva sin las dos fotos no existe: la función lo rechaza y no se
    guarda nada.
  - **Reenvío con una tarjeta suelta (respuesta 25):** SI la cuenta tiene una tarjeta suelta en
    revisión del tipo que registra (RF-16), ENTONCES, con la misma placa, la pantalla NO DEBE pedir
    fotos nuevas y la función DEBE registrar el envío con esa tarjeta, que pasa a ir con el registro
    (sale de la lista como "Tarjeta de propiedad" y entra como parte del "Registro de conductor");
    con otra placa, DEBE pedir las dos fotos nuevas, y al registrarse el envío la suelta se borra con
    sus fotos. Si la suelta se decidió entre abrir la pantalla y enviar: aprobada (misma placa), el
    registro se registra igual sin fotos y la tarjeta sigue aprobada; rechazada (sus fotos ya se
    borraron), la función lo rechaza, no guarda nada y la pantalla pide fotos nuevas.
- RF-35: **"Quitar conductor".** CUANDO un administrador quita a un conductor, el sistema DEBE
  hacerlo **entero en el servidor, en una sola operación que se aplica completa o no se aplica**:
  lo que hace hoy en el perfil (rol y marca vieja de tipo de usuario en cliente, "Pidió ser
  conductor" en false, sin membresía ni servicio activo, los mismos valores de hoy), quitarle la
  aprobación y las tarjetas aprobadas (y borrar sus fotos, RF-39), y registrar quién y cuándo. La
  app del administrador ya no escribe el perfil para esto: solo pide la operación. NO DEBE tocar la
  identidad, los intentos, el bloqueo ni la foto aprobada: si estaba validada, sigue validada y
  puede pedir viajes. Para volver a conducir necesita **otro registro, con tarjeta, aprobado por un
  administrador** (respuesta 10). SI la operación falla (sin red, error), ENTONCES no cambia nada y
  el sistema DEBE decirle al administrador que no se pudo y que lo intente de nuevo.
  **Panel de una versión anterior (1.0.13):** ese panel sigue quitando conductores escribiendo el
  perfil desde la app, sin tocar la aprobación. CUANDO, en una misma escritura de un perfil
  existente, el rol queda en cliente **y** además "Pidió ser conductor" pasa de true a false o la
  marca vieja de tipo de usuario pasa a cliente desde otro valor (o desde no tenerla), el servidor
  DEBE quitar la aprobación y las tarjetas en unos segundos y registrar que vino de un panel
  anterior. Cambiar a modo cliente solo escribe el rol y nunca la dispara; "Ser conductor" y pasar a
  modo conductor no escriben esos valores; si alguien la provoca con una app modificada, solo pierde
  su propia aprobación. **Riesgo aceptado:** si la cuenta ya tenía "Pidió ser conductor" en false y
  la marca vieja en cliente, ese "Quitar conductor" solo cambia el rol y no se distingue de cambiar a
  modo cliente: la aprobación se queda. Con la exigencia de tarjeta apagada, al volver a modo
  conductor trabaja; encendida, solo si tenía la tarjeta aprobada. Lo reduce que los administradores
  actualicen su app antes que nadie (orden de publicación).
- RF-36: **Sustituido el 2026-12-23** por RF-38 (respuestas 13 y 15). Era la limpieza de las
  aprobaciones indebidas que pudo dejar la 1.0.13 (conductores quitados desde su panel, aprobados
  sin registro o con rol de cliente). Ya no hace falta: con la exigencia de tarjeta encendida nadie
  trabaja sin una tarjeta aprobada por un administrador en el panel de la versión nueva, donde ve el
  rol, los datos y el vehículo de la cuenta y puede rechazarla o quitar al conductor; el panel de la
  1.0.13 no aprueba tarjetas (respuesta 23, RF-16). Queda una
  ventana, desde la 1.0.13 hasta encender la exigencia de tarjeta (paso 5), en la que esas
  aprobaciones indebidas siguen valiendo (Riesgos). El código de la limpieza ya escrito y sin
  publicar (`revisarActivaciones`, `criterioLimpieza`, su parte en data y sus pruebas) se borra
  (respuesta 22).

### Tarjeta de propiedad (nuevo, 2026-12-23)
- RF-39: **Captura.** "Ser conductor" DEBE pedir, para el vehículo que se registra (carro o moto),
  dos fotos de la tarjeta de propiedad (licencia de tránsito): **frente y reverso**. El frente trae
  la placa y los datos del vehículo; el reverso, el propietario. Las dos:
  - se toman **solo con la cámara**, en el momento, sin galería, como las capturas de identidad:
    evita reutilizar imágenes descargadas o de otro conductor. Con un marco guía del tamaño de la
    tarjeta y vista previa para repetirla antes de enviar;
  - van con el resto del registro, en un solo envío que registra el servidor (RF-33, "Cómo llega
    un registro"): no se puede enviar "Ser conductor" sin ellas en la versión nueva, salvo que
    lleve la tarjeta suelta de ese vehículo con la misma placa (respuesta 25). Lo mismo para
    una tarjeta suelta (RF-40, RF-41): fotos primero, después la función que registra el envío;
  - sin permiso de cámara o si falla la cámara o la red, no se envía nada y no se pierde lo ya
    escrito en el registro (como RF-14 de la 002);
  - solo las ven **el dueño y los administradores**; nunca el cliente, otros conductores ni los
    avisos;
  - **cuánto se guardan:** las de una tarjeta aprobada, mientras siga aprobada (son la prueba de la
    revisión). Se borran: las de un envío rechazado (también "por los datos"), **en el momento del
    rechazo**, y el conductor toma fotos nuevas al reenviar; las de una tarjeta que pierde la
    aprobación (placa cambiada, vehículo borrado, "Quitar conductor"), **en ese momento**
    (respuesta 24); las de un envío en revisión, al borrar el vehículo; todas, al eliminar la
    cuenta. De una tarjeta borrada solo queda quién la aprobó o rechazó y cuándo. Hay como máximo
    un envío en revisión por vehículo: mientras lo esté no se ofrece enviar otro, salvo el reenvío
    de "Ser conductor" con una tarjeta suelta, que la reutiliza o, con otra placa, la reemplaza
    (respuesta 25, RF-33);
  - **fotos sin envío:** las fotos subidas a la carpeta de tarjetas que no quedan registradas en un
    envío (la app se cerró, falló la función o una app modificada sube de más) las borra el
    servidor en un plazo corto, como mucho 24 h, para que nadie llene el almacenamiento;
  - el servidor DEBE rechazar un registro o una tarjeta sin las dos fotos subidas por el dueño.
  **Revisión del administrador:** la tarjeta (frente y reverso, ampliables) junto a la placa
  escrita, el tipo de vehículo, marca, modelo y color, la foto del vehículo y los datos y la foto de
  perfil del conductor, para comparar a ojo que la placa y el vehículo coinciden. No se exige que el
  conductor sea el propietario: la tarjeta puede estar a nombre de otra persona y el administrador
  decide (respuesta 20). Sin galería, tampoco para tarjetas escaneadas (respuesta 19). En la
  revisión de una tarjeta suelta, "Aprobar" DEBE quedar bloqueado hasta que carguen las dos fotos;
  SI aun así se intenta, ENTONCES no se aprueba y se muestra el error de RF-25. Rechazar sigue
  permitido aunque las fotos no carguen (respuesta 28).
- RF-40: **Cambios en "Mis vehículos".** CUANDO el conductor añade un vehículo (el otro tipo) o
  cambia la placa de uno, el sistema DEBE pedirle la tarjeta de ese vehículo (RF-39) antes de
  guardar: **el vehículo nuevo o la placa nueva no se guardan hasta subir la tarjeta**, y se guardan
  junto con ella por la misma función que registra el envío (RF-33). "Cancelar" en el diálogo de
  RF-25, o salir sin tomar las fotos, no guarda nada: el vehículo y su placa quedan como estaban,
  con su tarjeta aprobada si la tenía. SI la placa que cambia es la de un vehículo con la tarjeta
  aprobada, ENTONCES el diálogo DEBE avisar antes de continuar que esa tarjeta deja de valer y hay
  que enviarla de nuevo (texto en RF-25, respuesta 26); sin tarjeta aprobada, el texto no cambia.
  Al cambiar la placa (respuesta 28):
  - SI el vehículo ya tiene otra tarjeta en revisión, ENTONCES el sistema NO DEBE abrir la cámara ni
    guardar, y DEBE mostrar el aviso de RF-25 "placa cambiada con otra tarjeta en revisión";
  - SI no se sabe el estado de la tarjeta de ese vehículo (no cargó o falló, por ejemplo sin red),
    ENTONCES el sistema NO DEBE guardar y DEBE mostrar el aviso de RF-25 "placa cambiada sin saber
    el estado de la tarjeta". Añadir un vehículo nuevo no se bloquea por esto.
  Al guardarse, la tarjeta va a revisión (RF-17) y:
  - la placa anterior, si tenía tarjeta aprobada, la pierde en ese momento y sus fotos se borran
    (respuesta 24);
  - **aprobar** (con la indicación de que se vio, RF-16): el servidor guarda el tipo y la placa
    aprobada, quién y cuándo, y avisa "Tarjeta de propiedad aprobada" (RF-25);
  - **rechazar** con un motivo obligatorio: queda "Por corregir" con el motivo, sus fotos se borran
    al rechazar, se avisa "Revisa tu tarjeta de propiedad" y puede reenviarla sin límite, con fotos
    nuevas; rechazar no toca la identidad, los intentos, la aprobación del conductor ni las otras
    tarjetas;
  - vale la primera decisión si dos administradores deciden a la vez, y se registra quién y cuándo.
  - **cada vehículo se valida por separado** (2026-12-26): con su foto, su modelo y su propia
    tarjeta. Sin foto o sin modelo guardados el servidor no recibe su tarjeta, y una placa con
    tarjeta aprobada o en revisión no vale para el otro vehículo (tampoco por "Ser conductor" si ya
    está activado; sin activar, corrige el tipo y la tarjeta del otro con esa placa se descarta). Al
    que está en uso se le revisan la foto y el modelo que ve el cliente. Al rechazar, el administrador
    elige qué falla: "La tarjeta o la placa" (se borran las fotos de la tarjeta) o "El vehículo" (se
    borran además la foto, el modelo y el color de **ese** vehículo). El otro no cambia. La ficha
    del conductor muestra los dos, cada uno con el estado de su tarjeta.
  Cambiar la **foto o el modelo** (con la marca) de un vehículo con la tarjeta aprobada, sin cambiar
  la placa, lo DEBE devolver a revisión con las mismas fotos de la tarjeta (decisión del 2026-12-26;
  antes no se revisaba): la app lo avisa antes de guardar, los administradores reciben un push y la
  revisión dice que ya estaba aprobada. Cada
  decisión lleva la foto y el modelo que se mostraron: si ya cambiaron, no se aplica. Lo hace el servidor, así que vale para cualquier versión. El
  color no se revisa. Con la
  exigencia de tarjeta encendida, no puede trabajar con ese vehículo hasta su aprobación (si el otro
  vehículo tiene tarjeta aprobada y lo pone en uso, trabaja con él; si era el único, no trabaja);
  con la exigencia apagada sigue trabajando mientras tanto. Un cambio de placa por otro camino
  (versión vieja, app modificada, en `vehiculos.{tipo}` o en la placa del perfil) también le quita
  la tarjeta aprobada a ese vehículo en unos segundos y borra sus fotos; y aunque no lo hiciera, la
  placa del perfil distinta de la aprobada ya no cumple RF-19 (respuesta 18).
- RF-41: **Conductores actuales.** Los conductores aprobados (de la 002 o de esta spec) que no
  tienen la tarjeta aprobada del vehículo en uso DEBEN:
  - ver en modo conductor un aviso fijo "Sube la tarjeta de propiedad" con el botón "Subir
    tarjeta" (RF-39), y su variante en revisión o por corregir, con los textos de RF-25 según la
    exigencia y la fase; no tapa las solicitudes ni impide trabajar mientras la exigencia de
    tarjeta esté apagada;
  - poder subirla también desde Cuenta y desde "Mis vehículos".
  Esa tarjeta suelta se envía y se decide como en RF-40 (fotos primero y luego la función, motivo
  obligatorio al rechazar, "Por corregir", reenvío sin límite, primera decisión, quién y cuándo,
  avisos y borrado de fotos). La tarjeta suelta que deja RF-16 se decide igual mientras siga
  suelta; si antes se reenvía "Ser conductor" con ese vehículo, pasa al registro (RF-33, respuesta
  25).
  El administrador DEBE ver en su Configuración, junto a la exigencia de tarjeta, "N conductores sin
  tarjeta aprobada" (conductores aprobados, no deshabilitados, cuyo vehículo en uso no la tiene),
  actualizado en menos de 1 minuto, para seguir cuántos faltan (no decide cuándo se enciende:
  RF-38). Las tarjetas que suben llegan a
  la lista (RF-17) con push (RF-18).

### Exigencia de tarjeta (nuevo, 2026-12-23)
- RF-38: El sistema DEBE tener un interruptor del servidor "Exigir tarjeta de propiedad", aparte de
  la llave de clientes, con las mismas garantías que RF-2 y RF-3: solo un administrador lo cambia,
  desde Configuración, con confirmación, por una función del servidor que lo comprueba, con quién y
  cuándo; las reglas solo lo leen; sin red no cambia; el cambio llega en menos de 1 minuto; se
  puede encender y apagar cuando haga falta.
  - MIENTRAS esté apagado o sin valor, los conductores trabajan con las reglas de la 001 y la 002
    más la aprobación (RF-19), tengan o no la tarjeta.
  - MIENTRAS esté encendido, solo trabaja quien además tiene la tarjeta del vehículo en uso
    (RF-19). Al encenderlo, los que no la tienen dejan de aceptar y contraofertar en menos de 1
    minuto y, desde la entrada en vigor de la 001, también de recibir y aparecer; **en la fase
    previa** siguen viendo las solicitudes abiertas (como cualquier rol de conductor hoy), pero no
    las aceptan. Un viaje que ya aceptaron sigue hasta terminar.
  - CUANDO se apaga, NO DEBE perderse nada: tarjetas aprobadas, en revisión y rechazadas quedan
    como estaban. Es la marcha atrás de emergencia.
  - **Cuándo se enciende (respuesta 17):** desde que se sube la versión nueva. Un administrador lo
    enciende en el mismo paso en que la versión mínima pasa a ser la nueva, con ella al 100 % en
    las dos tiendas (orden de publicación, paso 5), sin esperar a que baje el contador de RF-41. NO
    DEBE encenderse al desplegar reglas y funciones ni antes del paso 5: salen antes que la app y
    con la 1.0.13 no se puede subir la tarjeta.
  - **Consecuencia aceptada por el usuario:** ese día, los conductores sin tarjeta aprobada del
    vehículo en uso dejan de aceptar (y de recibir, desde la entrada en vigor; en la fase previa
    siguen viendo las solicitudes) hasta subirla y que un administrador la apruebe. El
    aviso "Sube la tarjeta de propiedad…" (RF-41) lo ven desde que tienen la versión nueva, también
    durante el lanzamiento escalonado.
  Descartado: una fecha límite fija, porque moverla exige publicar o cambiar configuración; y
  esperar a que el contador baje, porque el usuario quiere la exigencia desde la versión nueva.

### Cambio de foto de perfil
- RF-22: ANTES de que un cliente validado confirme una foto nueva, el sistema DEBE avisarle que no
  podrá pedir viajes hasta que un administrador la apruebe, y permitirle desistir (texto en RF-25).
  Con la exigencia apagada, el aviso lo dice igual: la necesitará cuando se encienda. En modo
  conductor vale el aviso de la 002.
- RF-23: CUANDO confirma el cambio, en modo cliente o conductor, el sistema DEBE dejar la cuenta
  "Sin validar" en los dos modos (RF-31) y, con la exigencia encendida, no dejarla pedir; y no
  dejarla trabajar hasta que un administrador apruebe la nueva; esa aprobación vale para los dos
  modos. Si la foto cambia por otro camino (versión vieja o app modificada), pasa lo mismo: nunca
  queda validado con una foto distinta de la aprobada (RF-31 de la 002). 3 intentos nuevos solo si
  parte de una identidad validada (RF-32 de la 002). La aprobación del conductor y sus tarjetas no
  se pierden (RF-21).
- RF-24: MIENTRAS el cliente tenga un viaje en curso o un envío en revisión, el sistema NO DEBE
  permitirle cambiar la foto, y DEBE explicar que podrá hacerlo al terminar (RF-29 y RF-30 de la
  002). Una búsqueda abierta o un viaje programado no lo impiden: siguen por RF-6.

### Textos (aptos para la revisión de Apple, Guideline 5.1.1)
- RF-25: El sistema DEBE mostrar estos textos. Los del cliente dicen para qué son las fotos, quién
  las ve, cuánto se guardan y que no hay reconocimiento automático. Ninguno menciona membresía,
  comisión, saldo, pagos ni "solicitudes" de conductor. El texto de la autorización y el de la
  tarjeta los revisa un abogado, junto con el caso de los menores (RF-12).

  | Dónde | Texto |
  |---|---|
  | Autorización, título | **Valida tu identidad** |
  | Autorización, para qué | "Para cuidar a conductores y pasajeros, en Ride cada persona que pide un viaje confirma que es la de su foto de perfil." |
  | Autorización, qué haremos | "Te tomarás 3 fotos de tu cara con la cámara, en este momento. Un administrador de Ride las comparará a ojo con tu foto de perfil. No usamos reconocimiento facial automático." |
  | Autorización, quién las ve | "Solo los administradores de Ride. No las ven los conductores ni otros usuarios, y no las compartimos con nadie." |
  | Autorización, cuánto se guardan | "Borramos estas fotos en cuanto el administrador decide. Guardamos tu foto de perfil aprobada mientras tengas tu cuenta." |
  | Autorización, retirar | "Puedes retirar tu autorización cuando quieras desde Cuenta. Si lo haces, borraremos las fotos y no podrás pedir viajes hasta validarte de nuevo." |
  | Autorización, botones | **No autorizo** · **Autorizo y continuar** (sin casilla, RF-12) |
  | "No autorizo" | **Sin autorización no podemos validarte** · "No tomaremos ni enviaremos ninguna foto. Sin validar tu identidad no puedes pedir viajes, pero puedes seguir usando el resto de Ride. Si tienes dudas, escríbenos por el chat de soporte." |
  | Retirar autorización | **¿Retirar tu autorización?** · "Borraremos las fotos que enviaste para validar tu identidad. No podrás pedir viajes hasta que vuelvas a autorizar y un administrador te valide. Los intentos que ya usaste no se recuperan." |
  | Pantalla, en revisión | **Tus fotos están en revisión** · "Un administrador las comparará con tu foto de perfil y te avisaremos cuando termine. Mientras tanto puedes usar Ride, pero no pedir viajes." |
  | Pantalla, validada | **Identidad validada** · "Ya puedes pedir viajes." |
  | Cuenta, fila | **Validar identidad** con el estado: "Sin validar", "En revisión", "Por corregir", "Bloqueada" o "Validada" |
  | Nota del inicio, sin validar (RF-37) | **Valida tu identidad** · encendida: "La necesitas para pedir viajes. Un administrador comprobará que eres la persona de tu foto de perfil." · apagada: "Pronto la necesitarás para pedir viajes. Un administrador comprobará que eres la persona de tu foto de perfil." · **Validar identidad** |
  | Nota del inicio, en revisión | **Identidad en revisión** · encendida: "Un administrador está revisando tus fotos. Podrás pedir viajes cuando las apruebe." · apagada: "Un administrador está revisando tus fotos. Te avisaremos cuando termine." · **Ver estado** |
  | Nota del inicio, rechazada | **Corrige tu validación** · encendida: "Revisa qué corregir y envía tus fotos de nuevo. Sin la validación no puedes pedir viajes." · apagada: "Revisa qué corregir y envía tus fotos de nuevo. Pronto la necesitarás para pedir viajes." · **Corregir** |
  | Nota del inicio, bloqueada | **Validación bloqueada** · encendida: "Escríbenos por el chat de soporte para continuar. Sin la validación no puedes pedir viajes." · apagada: "Escríbenos por el chat de soporte para continuar. Pronto la necesitarás para pedir viajes." · **Escribir a soporte** |
  | Cambiar foto (RF-22) | **¿Cambiar tu foto de perfil?** · "Si cambias tu foto, no podrás pedir viajes hasta que un administrador apruebe la nueva y valide tu identidad otra vez." · **Cancelar** · **Cambiar foto** |
  | "Ser conductor", tarjeta (RF-39) | **Tarjeta de propiedad** · "Toma una foto del frente y otra del reverso de la tarjeta de propiedad (licencia de tránsito) de tu {carro/moto}. Un administrador de Ride la revisará con tu placa. Solo la ven tú y los administradores." · **Foto del frente** · **Foto del reverso** |
  | Modo conductor y Cuenta, validado sin registro enviado | **Envía tu registro de conductor** · "Para recibir y aceptar viajes, registra tus datos, tu vehículo y su tarjeta de propiedad. Un administrador lo revisará." · **Enviar registro** |
  | Modo conductor y Cuenta, registro en revisión (también el enviado antes de validar la identidad, RF-32) | **Tu registro de conductor está en revisión** · "Un administrador revisará tus datos, tu vehículo y tu tarjeta de propiedad. Te avisaremos cuando termine." (sin botón de reenviar) |
  | Modo conductor y Cuenta, registro rechazado | **Revisa tu registro de conductor** · "Un administrador encontró algo por corregir: {motivo}." · **Corregir registro** (abre "Ser conductor" con sus datos) |
  | Cuenta, fila del registro | **Registro de conductor** con el estado "Por enviar", "En revisión", "Por corregir" o "Aprobado" |
  | Cuenta, fila del registro con la identidad bloqueada, enviado o rechazado (RF-32, respuestas 29 y 30) | **Registro de conductor** con el estado "Validación bloqueada · Escribe a soporte"; al tocarla abre el chat de soporte, no "Ser conductor" |
  | Modo conductor, sin tarjeta (RF-41) | **Sube la tarjeta de propiedad** · apagada: "Sube la tarjeta de propiedad de tu {carro/moto} para seguir {recibiendo/aceptando} solicitudes. Pronto será obligatoria." · encendida: "Sube la tarjeta de propiedad de tu {carro/moto} para {recibir/aceptar} solicitudes." · **Subir tarjeta** |
  | Modo conductor, tarjeta en revisión | **Tarjeta en revisión** · apagada: "Un administrador la revisará. Mientras tanto sigues {recibiendo/aceptando} solicitudes." · encendida: "Podrás {recibir/aceptar} solicitudes con este vehículo cuando un administrador la apruebe." |
  | Modo conductor, tarjeta rechazada | **Revisa tu tarjeta de propiedad** · "Un administrador encontró algo por corregir: {motivo}. Toma las fotos de nuevo." · **Subir de nuevo** |
  | "Mis vehículos", vehículo nuevo o placa cambiada (RF-40) | **Tarjeta de propiedad** · "Para guardar este cambio, toma las fotos de la tarjeta de propiedad. Un administrador la revisará y, hasta que la apruebe, no podrás trabajar con este vehículo." (con la exigencia apagada: "…Mientras tanto puedes seguir trabajando.") Si se cambia la placa de un vehículo con la tarjeta aprobada, se añade al final: "Tu tarjeta aprobada deja de valer y tendrás que enviarla de nuevo." (respuesta 26) · **Cancelar** (no guarda el cambio) · **Continuar** |
  | "Mis vehículos", placa cambiada con otra tarjeta en revisión (RF-40) | **Tarjeta de propiedad** · "Ya hay una tarjeta de propiedad en revisión para este vehículo. Podrás cambiar la placa cuando un administrador la revise." (no abre la cámara) |
  | "Mis vehículos", placa cambiada sin saber el estado de la tarjeta (RF-40) | **Tarjeta de propiedad** · "No se pudo comprobar tu tarjeta de propiedad. Revisa tu conexión e intenta de nuevo." (no guarda; no aplica a un vehículo nuevo) |
  | Aviso push, aprobada (rol al decidir = cliente) | **Identidad validada** · "Ya puedes pedir viajes en Ride." |
  | Aviso push, aprobada (rol conductor, con registro en revisión: queda aprobado) | El de hoy (002): en la fase previa "Un administrador aprobó tus fotos. Ya puedes aceptar solicitudes."; después "Ya puedes recibir solicitudes en Ride." |
  | Aviso push, aprobada (rol conductor, sin registro en revisión) | **Identidad validada** · "Ya puedes pedir viajes. Para conducir, envía tu registro de conductor." |
  | Aviso push, registro aprobado (RF-33) | **Registro de conductor aprobado** · el texto de hoy de aprobación según la fase (fila anterior) |
  | Aviso push, registro aprobado sin tarjeta aprobada (respuesta 27) | **Registro de conductor aprobado** · "Falta que un administrador revise tu tarjeta de propiedad." En lugar de los dos anteriores (aprobada con registro en revisión y registro aprobado) cuando el registro queda aprobado pero su tarjeta no (por ejemplo, desde el panel de la 1.0.13, que no dice que vio la tarjeta), o cuando la exigencia de tarjeta está encendida y el vehículo en uso no tiene tarjeta aprobada. Con la tarjeta aprobada, el de hoy no cambia. |
  | Aviso push, registro rechazado | **Revisa tu registro de conductor** · "Abre Ride para ver qué corregir." |
  | Aviso push, tarjeta aprobada | **Tarjeta de propiedad aprobada** · "Tu vehículo quedó aprobado en Ride." |
  | Aviso push, tarjeta rechazada | **Revisa tu tarjeta de propiedad** · "Abre Ride para ver qué corregir." |
  | Aviso push, rechazada | El de hoy (002): **Revisa tu validación de identidad** · "Abre Ride para ver qué corregir. Te quedan N intentos." |
  | Aviso push, desbloqueada | El de hoy (002): **Puedes validar tu identidad** · "Abre Ride y envía tus fotos de nuevo." |
  | Panel del administrador (RF-18) | "Conductores por validar" y "Clientes por validar", con su número; cada una, sin pendientes, no se muestra |
  | Revisión del administrador, aprobada (cliente) | "Ya puede pedir viajes." |
  | Revisión del administrador, aprobada sin registro (RF-16) | "Identidad validada. Aún no ha enviado su registro de conductor." |
  | Revisión del administrador, registro sin tarjeta (RF-33) | "Sin tarjeta de propiedad: la enviará después." |
  | Revisión del administrador, rol cambiado (RF-15) | "Cambió a {Cliente/Conductor} mientras revisabas. Se avisó como {Cliente/Conductor}." |
  | Revisión de una tarjeta suelta, aprobar sin fotos cargadas (RF-39) | "Espera a que carguen las fotos de la tarjeta." ("Aprobar" bloqueado hasta que carguen) |
  | Revisión del administrador, rechazo de registro o tarjeta | "Motivo" obligatorio; **Cancelar** · **Rechazar** |
  | Quitar conductor, error (RF-35) | "No se pudo quitar el conductor. Revisa tu conexión e intenta de nuevo." |
  | Llave o exigencia de tarjeta, error (RF-2, RF-38) | "No se pudo cambiar. Revisa tu conexión e intenta de nuevo." |
  | Configuración del administrador, fila de la llave | **Exigir validación a clientes** con el estado "Encendida" o "Apagada" y la nota "Enciéndela unas 6 h después de subir la versión mínima." |
  | Encender la llave | **¿Exigir la validación a los clientes?** · "Los clientes sin identidad validada no podrán pedir viajes. Puedes apagarlo cuando quieras." · **Cancelar** · **Exigir** |
  | Apagar la llave | **¿Dejar de exigir la validación?** · "Los clientes podrán pedir viajes sin validar su identidad. Las validaciones hechas y las pendientes no se pierden." · **Cancelar** · **Dejar de exigir** |
  | Configuración del administrador, fila de la tarjeta (RF-38, RF-41) | **Exigir tarjeta de propiedad** con el estado "Encendida" o "Apagada", "N conductores sin tarjeta aprobada" y la nota "Enciéndela al subir la versión mínima a la versión nueva." |
  | Encender la exigencia de tarjeta | **¿Exigir la tarjeta de propiedad?** · "Los conductores sin la tarjeta aprobada del vehículo que usan no podrán {recibir ni aceptar/aceptar} solicitudes. Hoy faltan N. Puedes apagarlo cuando quieras." · **Cancelar** · **Exigir** |
  | Apagar la exigencia de tarjeta | **¿Dejar de exigir la tarjeta?** · "Los conductores aprobados podrán trabajar sin la tarjeta aprobada. Las tarjetas enviadas no se pierden." · **Cancelar** · **Dejar de exigir** |
  | Permiso de cámara (iPhone) | "Usamos la cámara para tu foto de perfil, para validar tu identidad y para la tarjeta de propiedad de tu vehículo." (hoy termina en "como conductor") |

  **Fase previa (QA 1), como en la 002:** en los textos con `{recibir/aceptar}`,
  `{recibiendo/aceptando}` o `{recibir ni aceptar/aceptar}`, la primera forma se usa desde la
  entrada en vigor de la 001 y la segunda en la fase previa, en la que el conductor sin tarjeta
  sigue viendo las solicitudes y solo no las acepta (RF-19, RF-38).

  Quitados el 2026-12-23: los textos de "Revisar activaciones de conductor" (limpieza, RF-36).

  Los textos de fotos, capturas, rechazo en pantalla, intentos y bloqueo en pantalla son los de la
  002. Con rol de conductor se usan los de la 002; con rol de cliente, estos (RF-15).

### Integridad y privacidad (las de la 002, también para el cliente)
- RF-26: Solo el servidor DEBE poder escribir el estado, los intentos, el bloqueo, la decisión, la
  foto aprobada, la aprobación del conductor, el estado del registro y de las tarjetas, y las dos
  exigencias; un administrador los cambia pidiéndoselo a una función del servidor, nunca
  escribiéndolos desde la app (las reglas solo los dejan leer). El cliente solo autoriza, inicia un
  envío y consulta su estado y sus motivos (RF-33 de la 002). Capturas y copia de referencia solo
  las leen los administradores, el dueño no las reemplaza ni borra (RF-34), se borran al decidir
  cada envío (RF-38) y nunca van en avisos ni registros (RF-39). Las fotos de la tarjeta las leen el
  dueño y los administradores, el dueño no las reemplaza ni borra desde la app (RF-39). Borrar y
  recrear el perfil conserva estado, intentos, bloqueo, aprobación y tarjetas (RF-35 de la 002).
- RF-27: CUANDO el cliente elimina su cuenta o retira su autorización, el sistema DEBE borrar sus
  capturas y la copia de referencia, sacar su envío de la lista y dejarlo sin validar (RF-37 de la
  002). Al eliminar la cuenta borra además su foto aprobada y las fotos de sus tarjetas. Retirar la
  autorización NO DEBE quitar un bloqueo ni devolver intentos, ni tocar el registro ni las tarjetas.
- RF-28: **Clientes en el estado de conductores.** El estado de identidad del cliente vive junto al
  del conductor (ver "Datos afectados"). Una cuenta que no sea conductor aprobado NO DEBE contarse
  ni tratarse como conductor en: la copia del grupo de prueba de la comisión, "Terminar
  membresías", "Activar comisión", cobros y reintentos de cobro, recargas y "Mi saldo" (RF-19),
  presencia y reparto, estadísticas de conductores, el contador de RF-41 ni las listas de
  conductores del administrador. Tener un estado de identidad no convierte a nadie en conductor.

### Versiones viejas y salida
- RF-29: Las versiones viejas no tienen la alerta, la nota, el flujo ni la tarjeta: con la exigencia
  encendida, una versión vieja sin validar no puede pedir y ve el error genérico de su versión, que
  no se puede cambiar. Para que eso no le pase a nadie:
  - la versión mínima requerida DEBE subirse a la versión nueva cuando esté liberada al 100 % en las
    dos tiendas, con el título "Hay una nueva versión de Ride" y el mensaje "Actualiza para seguir
    pidiendo y aceptando viajes." para todos, clientes y conductores (se cambian en la consola de
    Remote Config, sin código);
  - la exigencia NO DEBE encenderse hasta unas 6 h después de subir la versión mínima, lo que tarda
    la configuración en llegar a todos los teléfonos;
  - la exigencia de tarjeta se enciende al subir la versión mínima, no antes, porque solo la
    versión nueva puede subir la tarjeta (RF-38). Un conductor con la 1.0.13 que aún no ve la
    actualización obligatoria (hasta unas 6 h) no acepta (ni recibe, desde la entrada en vigor) y
    no puede subir la tarjeta
    hasta actualizar: aceptado (respuesta 17).
- RF-30: MIENTRAS la exigencia esté encendida, el sistema NO DEBE eximir a un cliente por tener
  viajes anteriores ni darle plazo de gracia: todos, nuevos y actuales, la necesitan para pedir. Se
  logra sin escritura masiva en producción: no tener estado de identidad equivale a "Sin validar".
  Lo mismo para la tarjeta: no tenerla aprobada equivale a no tenerla.

### Cuenta que es cliente y conductor
- RF-31: La identidad es **una por cuenta**: la que validó un administrador como conductor le
  sirve para pedir viajes en modo cliente, y la del cliente le sirve como conductor si además le
  aprueban el registro. Cambiar la foto en cualquiera de los dos modos la deja sin validar en los
  dos, y la nueva aprobación vale para los dos. La aprobación del conductor y las tarjetas son
  aparte (RF-19 a RF-21). MIENTRAS la identidad de la cuenta esté validada (la haya validado en
  modo cliente o en modo conductor), el inicio del conductor NO DEBE mostrar ningún aviso ni
  diálogo de validar identidad, y "Ser conductor" no pide fotos ni autorización (RF-32); solo
  quedan los avisos del registro y de la tarjeta que le toquen (RF-25, RF-41). Mientras no se sabe
  el estado (cargando), tampoco sale. La fila "Validar identidad" de Cuenta sigue en los dos modos
  con el estado "Validada", para retirar la autorización (RF-9) (respuesta 31).

### Revisión de las tiendas
- RF-34: Para la revisión de Apple y Google DEBE haber **dos cuentas de cliente**, que entran por
  celular con números de prueba de Firebase Auth y código fijo (el revisor no recibe SMS), o por el
  mismo método que las cuentas de revisión de la 001 y la 002:
  - **una validada** por un administrador antes de enviar, para pedir viajes; las notas de revisión
    piden no cambiar su foto ni retirar la autorización, porque perdería la validación;
  - **una sin validar**, para ver la nota del inicio, la autorización, la cámara y el estado "En
    revisión".
  Durante la revisión un administrador DEBE estar pendiente: si la cuenta validada pierde la
  validación, la vuelve a validar, y decide los envíos de la cuenta sin validar. No hay lista de
  excepción ni grupo de prueba. Mientras la versión está en revisión las dos exigencias siguen
  apagadas (orden de publicación), así que el revisor no ve la alerta al pedir, y eso basta: la
  cuenta sin validar ve la nota "pronto la necesitarás", y las notas de revisión DEBEN indicar que
  el flujo está en esa nota y en Cuenta → Validar identidad, y que pedir un viaje exigirá la
  identidad validada cuando se encienda la exigencia. Si el revisor prueba "Ser conductor", las
  notas explican la foto de la tarjeta y que un administrador revisa el registro.

## Riesgo de salida
**Desde que se enciende la exigencia, ningún cliente sin validar puede pedir hasta que un
administrador lo apruebe.** Por eso sale en la **versión siguiente** a la 1.0.13: el pico de los
conductores de la 002 ya pasó y los administradores no revisan a todos a la vez. Los conductores ya
validados piden sin más pasos (RF-31), así que tampoco entran en este pico. **La campaña de
tarjetas** suma una revisión por cada conductor actual, y su exigencia se enciende al subir la
versión mínima aunque falten muchos (respuesta 17): **ese día, los conductores sin tarjeta aprobada
del vehículo en uso dejan de aceptar (y, desde la entrada en vigor de la 001, de recibir; en la fase
previa siguen viendo las solicitudes) hasta subirla y que un administrador la apruebe** (RF-38,
RF-41).

El usuario lo conoce y lo acepta. Lo reducen:
1. **La llave (RF-1 a RF-3) y la exigencia de tarjeta (RF-38):** durante el lanzamiento
   escalonado, con las dos apagadas, quienes ya tienen la versión nueva pueden validarse y subir la
   tarjeta antes, y los administradores van vaciando la lista. Si al encender una la lista se
   desborda o faltan conductores, se apaga (marcha atrás de emergencia) y se vuelve a encender
   cuando baje.
2. **La nota del inicio (RF-37) y el aviso de la tarjeta (RF-41):** con las exigencias apagadas ya
   invitan a hacerlo ("pronto"), así que parte llega lista al encenderlas.
3. **Horario y administradores:** subir la versión mínima y encender la exigencia de tarjeta (paso
   5) en una hora de poca demanda y **con administradores disponibles ese día** para aprobar
   tarjetas; la llave de clientes, al menos 6 h después (paso 6), mejor otro día para no juntar las
   dos colas.
4. **Varios administradores:** dar de alta más cuentas de administrador antes (en la consola, sin
   código) y repartir turnos. La lista ya impide que dos decidan el mismo envío.
5. **Conductores primero:** con el filtro de RF-17, revisar primero a los conductores pendientes;
   sin ellos nadie acepta, aunque los clientes estén validados.
6. **Avisar antes con promociones:** días antes, una a los clientes: "Pronto validaremos la
   identidad de quienes piden viajes. Ten lista una foto de perfil tuya, de frente y con buena
   luz."; y otra a los conductores: "Actualiza Ride y sube la tarjeta de propiedad de tu vehículo
   para seguir recibiendo solicitudes."
7. **Lanzamiento escalonado:** liberar la versión de forma gradual (Google Play por porcentaje, App
   Store por fases). La versión mínima sube solo al llegar al 100 % (RF-29).

## Casos límite
- **Sin red al tocar Pedir:** no se crea ni queda en cola; ve el aviso de sin conexión y conserva lo
  elegido (RF-8).
- **La llave o el estado cambian justo al tocar Pedir:** decide el servidor; si rechaza, la app
  vuelve a consultar y muestra el diálogo o el error de hoy (RF-8).
- **Se enciende la llave con "Detalle de la solicitud" abierto:** al tocar Pedir ve la alerta, sin
  perder lo elegido (RF-2, RF-7).
- **Se apaga la llave con un envío en revisión:** sigue en revisión; mientras tanto pide como hoy;
  la nota cambia a su texto de llave apagada (RF-1, RF-3, RF-37).
- **Lo aprueban con "Detalle de la solicitud" abierto:** puede pedir en menos de 1 minuto sin
  perder lo elegido (RF-7, RF-10).
- **Cliente recién registrado:** llega al inicio y, después de la bienvenida y del globo de la
  recogida (si salen), ve la nota "Valida tu identidad"; su foto del registro sirve de referencia
  (RF-13, RF-37).
- **Globo de la recogida y nota del inicio:** nunca salen a la vez. Sin globo ese día (ya salió,
  sin GPS, sin dirección o con la recogida elegida a mano), la nota sale al terminar la entrada; si
  el globo aparece después (la dirección llegó tarde, vuelve a la app otro día), la nota se oculta
  mientras el globo esté y vuelve al cerrarse (RF-37, respuesta 31).
- **Nota del inicio sin red:** muestra la última variante conocida; al volver la red se actualiza.
  El botón abre la pantalla de validar, que ya maneja la falta de red (002).
- **Nota del inicio en teléfono pequeño, con letra ampliada o en tablet:** no se corta ni tapa la
  búsqueda de destino (RF-37).
- **Cliente que nunca va a validarse:** ve la nota siempre en el inicio y usa el resto de la app;
  con la llave encendida no pide.
- **Viaje en curso, búsqueda abierta o viaje programado al encender la llave o perder la
  validación:** sigue hasta terminar y el programado sale a su hora (RF-6).
- **"Sin conductores disponibles" y quiere volver a buscar:** es pedir; sin validar, ve la alerta.
- **Cambia la oferta de una búsqueda abierta sin estar validado:** puede (no es pedir).
- **Viaje pendiente de calificar:** puede calificar aunque no esté validado.
- **App cerrada durante la captura o después de enviar:** como en la 002; con la tarjeta, lo escrito
  en "Ser conductor" no se envía a medias: la función del servidor registra el perfil, el registro
  y la tarjeta juntos o nada (RF-33). Si la app se cierra con las fotos ya subidas y sin llamar a la
  función, no hay registro y esas fotos se borran en 24 h como mucho (RF-39).
- **Sin red al tocar "Enviar" en "Ser conductor" o en "Mis vehículos":** no se guarda nada (ni el
  perfil ni el vehículo ni la placa nueva); lo escrito sigue en la pantalla (RF-33, RF-40).
- **Cancela el diálogo de la tarjeta al cambiar la placa:** la placa no cambia y su tarjeta aprobada
  sigue valiendo (RF-40).
- **Cambia la placa con otra tarjeta del vehículo en revisión:** ve el aviso y no se abre la
  cámara; podrá cambiarla cuando un administrador decida (RF-40, respuesta 28).
- **Cambia la placa sin red o sin que cargue el estado de su tarjeta:** no se guarda y ve "No se pudo
  comprobar tu tarjeta de propiedad…"; un vehículo nuevo sí sigue al diálogo de la tarjeta (RF-40).
- **El administrador abre una tarjeta suelta y las fotos no cargan (red lenta):** no puede aprobar
  hasta verlas; sí puede rechazar (RF-39, respuesta 28).
- **Permiso de cámara negado, sin cámara frontal, gafas, poca luz:** como en la 002. Para la tarjeta
  se usa la cámara trasera; sin permiso no puede enviar el registro y ve cómo darlo.
- **Tarjeta borrosa, con reflejo o cortada:** la vista previa permite repetirla; si llega así, el
  administrador la rechaza con el motivo y el conductor la reenvía sin límite (RF-33, RF-40).
- **La placa escrita no coincide con la de la tarjeta:** el administrador rechaza "por los datos";
  las fotos de la tarjeta se borran al rechazar, y el conductor corrige la placa, toma las dos
  fotos de nuevo y reenvía (RF-33, RF-39).
- **Cambia la placa en el perfil con una app modificada, sin tocar `vehiculos`:** la placa del
  perfil ya no es la aprobada, así que no acepta (y, desde la entrada en vigor, no recibe); el
  servidor le quita la tarjeta y borra sus fotos (RF-19, RF-40).
- **Tarjeta a nombre de otra persona (moto prestada o alquilada):** el administrador decide; la spec
  no exige ser el propietario (respuesta 20).
- **Quiere subir la tarjeta desde la galería (escaneada):** no puede; solo cámara (respuesta 19).
- **Cuenta vieja con la foto de Google o Apple:** primero sube una foto a Ride (RF-13).
- **Cuenta vieja sin foto:** la pone primero (RF-13).
- **Autorizó con una versión anterior** (texto de la 002, o el de la 004 con la casilla, marcada o
  no) **o en el otro modo:** no autoriza otra vez; envía sus fotos con cualquier rol y el servidor
  no lo rechaza por la mayoría de edad. Por ejemplo, autorizó en modo conductor sin enviar fotos,
  pasa a modo cliente y toca Validar: va directo a la foto de perfil o a las capturas, sin error
  (RF-12, respuesta 31). Lo que se haga con un menor lo decide el abogado.
- **Cambia la foto con una búsqueda abierta:** la búsqueda sigue; no puede pedir otra hasta la
  aprobación (RF-23, RF-24).
- **Cancela y quiere volver a pedir sin estar validado:** no puede; ve la alerta.
- **Rechazos repetidos y bloqueo:** como en la 002; el bloqueado va al chat de soporte. Los rechazos
  del registro o de la tarjeta no gastan intentos ni bloquean.
- **Retira la autorización estando bloqueado:** sigue bloqueado y sin intentos nuevos (RF-27).
- **Ningún administrador revisa:** sigue esperando. No se aprueba por tiempo; si urge, se apaga la
  exigencia que corresponda.
- **Dos administradores a la vez:** vale la primera decisión, también en registros y tarjetas.
- **Cambia de rol mientras el administrador revisa sus fotos:** la aprobación de la identidad vale
  igual; el administrador ve con qué rol quedó y el usuario recibe el aviso de ese rol. Si quedó en
  cliente, el registro en revisión no se aprueba con las fotos y sale de la lista; para conducir
  ve "Envía tu registro de conductor" y lo envía él, y su tarjeta, si la traía, queda suelta en la
  lista (RF-15, RF-16, RF-33).
- **Cliente validado que envía "Ser conductor":** no repite fotos; queda "en revisión" y puede pedir
  como cliente mientras tanto; trabaja al aprobarle el registro (RF-32, RF-33).
- **Envía "Ser conductor" sin estar validado:** registro y fotos se deciden juntos (RF-16, RF-32).
  Mientras tanto (identidad sin validar, en revisión o rechazada con intentos) ve el registro "En
  revisión" en Cuenta y en el inicio del conductor y no puede reenviarlo (respuesta 28). Si la
  identidad queda bloqueada, tampoco puede reenviarlo: Cuenta lo manda a soporte (respuesta 29).
- **Respuesta perdida y reintento de la tarjeta ya aprobada:** si la tarjeta se aprueba entre una
  respuesta perdida y el reintento con el mismo envío, el reintento cuenta como repetido: no crea
  otra tarjeta en revisión ni borra fotos (RF-39, respuesta 29).
- **Envió las fotos como cliente, tenía un registro guardado y lo aprueban en modo cliente:** queda
  validado, no aprobado como conductor; el registro sale de la lista y su tarjeta, si la traía,
  queda suelta en la lista como "Tarjeta de propiedad"; en modo conductor ve "Envía tu registro de
  conductor" y, al enviarlo, va a la lista (RF-16, RF-33). Si lo reenvía con el mismo vehículo y
  la misma placa, no toma fotos nuevas: el registro lleva esa tarjeta, que deja de salir suelta;
  si cambió la placa, toma fotos nuevas y la suelta se borra con sus fotos. Si un administrador
  aprueba la suelta mientras llena el registro, el envío sale igual sin fotos; si la rechaza, el
  envío falla sin guardar nada y la pantalla le pide fotos nuevas (respuesta 25, RF-33).
- **Rechazan el registro "por los datos" en la revisión con las fotos:** la identidad queda
  rechazada sin gastar intento, como en la 002, y el registro "Por corregir" con
  `solicitudConductor` en false; al reenviar los dos vuelven a la lista (RF-16, RF-33). Si después
  le rechazan las fotos hasta bloquear la identidad, el bloqueo gana: Cuenta lo manda a soporte, no
  a "Corregir registro" (RF-32, respuesta 30).
- **Le rechazan el registro y vuelve a modo cliente:** sigue validado y pide; el registro queda por
  corregir (RF-33).
- **Cliente validado que cambia su rol a conductor sin registro aprobado (o con una app
  modificada):** no recibe (desde la entrada en vigor) ni acepta y ve "Envía tu registro de
  conductor" (RF-19, RF-20).
- **Conductor de la 002 que no sube la tarjeta:** trabaja mientras la exigencia de tarjeta esté
  apagada; al encenderla (paso 5) deja de aceptar (y de recibir desde la entrada en vigor); al
  aprobarle la tarjeta vuelve en menos de 1 minuto (RF-38, RF-41).
- **Exigencia de tarjeta encendida en la fase previa:** el conductor sin tarjeta ve las solicitudes
  abiertas, pero al aceptar o contraofertar el servidor lo rechaza y ve "Sube la tarjeta de
  propiedad… para aceptar solicitudes" (RF-19, RF-25).
- **Antes de "Terminar membresías", una app 1.0.12 o modificada que se asigna escribiendo la
  solicitud:** la rama de la membresía no mira la tarjeta. Queda fuera de RF-19 hasta
  "Terminar membresías" (RF-19).
- **Conductor que sube la tarjeta el mismo día del paso 5:** no acepta (ni recibe, desde la entrada
  en vigor) hasta que un
  administrador la apruebe; mientras tanto ve "Tarjeta en revisión" y puede recargar y ver "Mi
  saldo" (RF-19, respuestas 17 y 21).
- **Conductor con la 1.0.13 cuando se enciende la exigencia de tarjeta:** no acepta (ni recibe,
  desde la entrada en vigor) y ve
  el error de su versión; no puede subir la tarjeta hasta actualizar, y la actualización obligatoria
  le llega en unas 6 h como mucho o al abrir la tienda. Aceptado (RF-29, respuesta 17).
- **Se apaga la exigencia de tarjeta por emergencia:** los conductores aprobados vuelven a trabajar
  en menos de 1 minuto, tengan o no tarjeta; las enviadas siguen en la lista (RF-38).
- **Enciende la exigencia de tarjeta con un viaje aceptado de un conductor sin tarjeta:** el viaje
  sigue hasta terminar; no acepta otro (RF-38).
- **Conductor con carro y moto, solo uno aprobado, con la exigencia encendida:** trabaja con el
  aprobado; si pone en uso el otro, no acepta y ve "Tarjeta en revisión" o "Sube la tarjeta"
  (RF-19, RF-40).
- **Cambia la placa del único vehículo aprobado con la exigencia encendida:** deja de trabajar hasta
  que aprueben la tarjeta nueva; mientras tanto puede recargar y ver "Mi saldo" (RF-19, RF-40,
  respuestas 18 y 21).
- **Cambia la placa con una versión vieja:** el servidor le quita la tarjeta aprobada a ese
  vehículo y borra sus fotos en unos segundos (RF-40, respuesta 24).
- **Borra un vehículo con la tarjeta en revisión:** sale de la lista y sus fotos se borran (RF-39).
- **Borra un vehículo con la tarjeta aprobada:** la pierde y sus fotos se borran en ese momento;
  queda quién la aprobó y cuándo (RF-39, respuesta 24).
- **Se apaga la exigencia de tarjeta con tarjetas en revisión:** siguen en revisión; nada se pierde
  (RF-38).
- **Conductor que cambia la foto:** queda sin validar y no trabaja; al aprobarle la nueva, vuelve
  sin repetir el registro ni la tarjeta (RF-21, RF-23).
- **Cambia la foto en modo conductor y luego pide como cliente:** con la llave encendida no puede
  hasta que aprueben la nueva; esa aprobación le sirve en los dos modos (RF-23, RF-31).
- **Conductor aprobado con la 002 al publicar esta spec, en modo conductor o cliente:** sigue
  trabajando sin hacer nada mientras la exigencia de tarjeta esté apagada (RF-21).
- **Validado sin aprobación, con una versión 1.0.13 en otro teléfono en modo conductor:** esa
  versión puede creer que acepta; el servidor lo rechaza y ve el error de su versión. Lo cierra la
  versión mínima.
- **Conductor con la 1.0.13 que envía "Ser conductor" con las funciones de la 004 publicadas:** su
  registro llega sin tarjeta (escribió el perfil sin pasar por la función) y el administrador lo ve
  "Sin tarjeta de propiedad"; puede aprobarlo y, con la exigencia de tarjeta apagada, trabaja; el
  conductor sube la tarjeta al actualizar y, encendida la exigencia, no trabaja hasta que se la
  aprueben (RF-33, RF-41).
- **Validado sin aprobación intenta recargar saldo o abrir "Mi saldo":** no puede; el servidor
  rechaza la recarga (RF-19). Con la tarjeta en revisión, sí puede (RF-19).
- **Le quitan el conductor:** sigue validado y pidiendo como cliente; para volver a conducir envía
  otro registro con tarjeta y espera la aprobación (RF-35).
- **Le quitan el conductor con un envío de fotos en revisión:** al aprobarlo queda validado, como
  cliente, sin aprobación de conductor (RF-16, RF-35).
- **Quitar conductor sin red o con error del servidor:** no cambia nada; el administrador ve que no
  se pudo y lo repite (RF-35).
- **Administrador con la 1.0.13 que toca "Quitar conductor" con las funciones de la 004
  publicadas:** su panel escribe el perfil como hoy; el servidor reconoce la combinación y quita la
  aprobación y las tarjetas en unos segundos (RF-35).
- **Ese mismo "Quitar conductor" sobre una cuenta con "Pidió ser conductor" ya en false y la marca
  vieja ya en cliente:** no se distingue de cambiar a modo cliente y la aprobación se queda. Riesgo
  aceptado (RF-35).
- **El usuario cambia a modo cliente teniendo la marca vieja en cliente:** solo cambia el rol; no
  pierde la aprobación (RF-35).
- **Aprobaciones indebidas de la 1.0.13 (quitados desde su panel antes de la 004, aprobados sin
  registro):** valen hasta encender la exigencia de tarjeta; después necesitan una tarjeta aprobada
  en el panel nuevo, donde el administrador ve la cuenta (RF-36).
- **Administrador con la 1.0.13 ante un envío de un cliente:** lo ve en su lista como si fuera un
  conductor, sin etiqueta ni vehículo, y sin el contador de clientes. Si decide, el servidor aplica
  las reglas de la 004, así que el resultado es correcto aunque sus textos digan "conductor". No ve
  las tarjetas sueltas ni la tarjeta de un registro: si aprueba las fotos de un conductor cuyo
  registro trae tarjeta, la identidad (y, si toca, la aprobación) queda aprobada, pero la tarjeta
  sigue pendiente en la lista hasta que la decida un administrador con la versión nueva (RF-16,
  respuesta 23). Se acepta hasta que actualice; conviene que los administradores actualicen antes
  que nadie.
- **Panel 1.0.13 con registros rechazados:** como `solicitudConductor` pasa a false, ya no los
  muestra como pendientes (respuesta 14).
- **Encender o apagar una exigencia sin red:** no cambia; el administrador ve que no se pudo (RF-2,
  RF-38).
- **Cuenta deshabilitada:** no cambia nada; aprobar no la habilita y no cuenta en RF-41.
- **Elimina la cuenta y crea otra con el mismo Google o Apple:** cuenta nueva, sin validar, sin
  aprobación ni tarjetas, con 3 intentos. Riesgo aceptado, como en la 002.
- **Conductor validado que pide como cliente:** pide sin más pasos (RF-31).
- **Conductor sin validar que pide como cliente:** con la llave encendida no puede pedir; ve la
  alerta y la nota del cliente. Al validarse por cualquiera de los dos flujos, puede pedir y, si
  está aprobado, trabajar.
- **Cliente con versión vieja:** pide como hoy mientras la llave esté apagada; al subir la versión
  mínima ve la actualización obligatoria con el texto general (RF-29).
- **Versión vieja que no recibió la versión mínima a tiempo (encendida la llave antes de las
  6 h):** su pedido falla con el error genérico de su versión. Por eso la espera (RF-29).
- **Promociones y anuncios:** los sigue viendo; si una promoción lleva a pedir, al tocar Pedir ve
  la alerta.
- **Primera carrera gratis (003):** se aplica cuando el cliente ya está validado y pide; validarse
  no la gasta.
- **App modificada que cambia el destino, el origen o la hora de una solicitud abierta vieja sin
  estar validado, con la llave encendida:** el servidor lo rechaza (RF-4).
- **Conductor con la 1.0.13 que envía sus fotos con las funciones de la 004 ya publicadas:** su
  autorización es la del texto de la 002; se acepta, como cualquier autorización vigente (RF-12,
  CA-23).
- **Cuenta validada como cliente que pasa a modo conductor:** no ve ningún aviso de validar
  identidad; solo "Envía tu registro de conductor" o el aviso del registro o la tarjeta que le
  toque (RF-31, respuesta 31).
- **Revisor de Apple que crea una cuenta nueva en vez de usar las dadas:** mientras la llave esté
  apagada pide igual y ve la nota; las notas dan las dos cuentas (RF-34).

## Fuera de alcance
- Validar en cada viaje, a diario o por vencimiento.
- Comparación automática, prueba de vida, verificar cédula o comprobar la edad.
- Consultar la tarjeta o la placa en el RUNT u otro registro oficial; pedir SOAT, revisión
  técnico-mecánica o licencia de conducción; vencimientos de documentos del vehículo.
- Exigir que el conductor sea el propietario del vehículo (respuesta 20).
- Subir la tarjeta desde la galería; pedirla de nuevo al cambiar marca, modelo, color o
  foto del vehículo (respuestas 18 y 19); revisarlo al cambiar el color.
- Esperar a que el contador de RF-41 baje para encender la exigencia de tarjeta (respuesta 17).
- La función de limpieza de aprobaciones de la 1.0.13 (RF-36, respuesta 22).
- Plazo de gracia o excepción para clientes con viajes anteriores.
- Lista de excepción de clientes o grupo de prueba con la exigencia, también para la revisión de las
  tiendas (RF-34).
- Cerrar u ocultar la nota del inicio (RF-37).
- Que el conductor vea la foto aprobada del cliente en vez de la que la app copia hoy a la
  solicitud. Hoy el cliente controla esa copia; propuesta para una spec aparte.
- Distintivo de "cliente verificado" o de "vehículo verificado".
- Cambiar la comisión (001) o la primera carrera gratis (003). De la 002 solo cambia lo de
  "Dependencias".

## Dependencias
- **Spec 002 (requisito previo, aún sin publicar):** sale con la 001 en la 1.0.13. Esta spec sale
  en la versión siguiente y exige que la 1.0.13 esté liberada al 100 % en las dos tiendas, con su
  versión mínima ya subida (pasos 1 a 4 del orden de la 001+002, `MEMORY.md` y sección 14 del plan
  de la 001), con la fase previa en marcha. Reutiliza su flujo, sus pantallas, su revisión del
  administrador, sus funciones del servidor y su estado, que hoy exigen el rol de conductor y pasan a
  aceptar también al cliente. Cambia de la 002: (a) trabajar exige identidad validada y conductor
  aprobado, y con la exigencia de tarjeta encendida, la tarjeta aprobada (RF-19); (b) aprobar las
  fotos solo aprueba al conductor si hay registro en revisión y rol conductor (RF-16); (c) el
  registro de una cuenta ya validada lo decide un administrador aparte (RF-33); (d) "Ser conductor"
  pide la tarjeta (RF-39); (e) "Quitar conductor" lo hace el servidor (RF-35); (f) ~~la casilla de
  mayoría de edad también para conductores (RF-12)~~ quitada el 2026-12-24: sin casilla para nadie
  (respuesta 31). Lo demás de la 002 no cambia.
- **Spec 001:** la versión mínima sube dos veces: a la 1.0.13 en el paso 4 de la 001 y a la versión
  nueva en esta (RF-29), ahora con el texto general. El grupo de prueba de `config/comision.pruebas`
  no cambia y no debe incluir clientes (RF-28). No depende de "Terminar membresías" ni de "Activar
  comisión": puede salir antes o después. La exigencia de tarjeta tampoco depende de ellas.
- **Spec 003:** se aplica después de la validación; no cambia.

### Orden de publicación (lo hace el usuario)
0. **Antes:** 1.0.13 liberada al 100 % y su versión mínima subida. Conviene que la lista de
   conductores de la 002 esté casi vacía. Comprobar, solo leyendo, que todo conductor aprobado con
   la 002 tiene la marca de su aprobación (RF-21). Conviene que "Terminar membresías" (paso 5 de la
   001+002) ya esté hecho antes del paso 5 de esta spec: hasta entonces la rama de la membresía de
   las reglas no mira la tarjeta (RF-19).
1. **Reglas (Firestore y Storage) y funciones de la 004**, con las dos exigencias apagadas (sin
   valor): recibir y aceptar con identidad y aprobación (y la tarjeta cuando se encienda), envío y
   decisión de clientes, registros y tarjetas, contador de clientes y de conductores sin tarjeta,
   "Quitar conductor" del servidor y del panel anterior, las dos exigencias y la regla de creación
   de `solicitudes` que respeta la llave. Con las dos apagadas no cambia nada para los clientes, y
   para los conductores con la 1.0.13 todo sigue igual (CA-23). Se publican antes de enviar la
   versión a revisión: la versión nueva y el revisor las necesitan. Los administradores actualizan
   su app antes que nadie (riesgo aceptado de RF-35).
2. Crear las dos cuentas de revisión y validar una por la app (RF-34).
3. Notas de revisión, política de privacidad y declaraciones de datos de las tiendas actualizadas
   (fotos de clientes y tarjetas de propiedad); el abogado revisó la autorización, la tarjeta y el
   caso de los menores (CA-22).
4. Enviar la versión nueva a las tiendas y liberarla (escalonada, si el usuario quiere), con las dos
   exigencias apagadas. Opcional: las promociones de aviso a clientes y a conductores; quienes ya
   tienen la versión nueva pueden validarse y subir la tarjeta.
5. Con la versión al 100 % en las dos tiendas, en una hora de poca demanda y con administradores
   disponibles: cambiar `update_title` y `update_message` al texto general, subir
   `minimum_required_version` a la versión nueva (RF-29) y, **en ese mismo paso, encender la
   exigencia de tarjeta** desde Configuración (RF-38, respuesta 17). Nunca antes: ni al desplegar
   (paso 1) ni durante el lanzamiento escalonado.
6. **Unas 6 h después como mínimo** (mejor otro día que el 5), en una hora de poca demanda y con
   administradores disponibles: encender la llave de clientes desde Configuración.
7. **Tras el paso 5:** los administradores atienden primero las tarjetas (filtro Conductores,
   RF-17) y siguen "N conductores sin tarjeta aprobada" (RF-41). No hay condición de contador para
   encender nada. Puede ir antes o después de "Activar comisión" (001).
8. Si una lista se desborda o faltan conductores: apagar la exigencia que toque y volver a
   encenderla cuando baje. Se puede volver atrás en cualquier momento; nada se pierde (RF-3, RF-38).

Quitado el 2026-12-23: el paso 1b (limpieza de aprobaciones, RF-36).

## Datos afectados
Propuesta para que la confirme el plan; ninguna escritura masiva en producción.
- **Identidad:** una sola por cuenta, en el mismo lugar del servidor donde ya vive la del conductor
  (hoy `conductores_estado/{uid}`), con los campos de la 002. Así una cuenta que es cliente y
  conductor tiene una sola validación (RF-31) y se reutilizan funciones, reglas de solo servidor y
  la lista del administrador. Se acepta que el nombre diga "conductores"; renombrarlo cambiaría la
  001 y la 002. Por eso RF-28. Descartado: una colección `clientes_estado`, porque la misma persona
  y la misma foto tendrían dos estados que pueden contradecirse, y habría que duplicar funciones y
  reglas.
- **Aprobación del conductor:** `conductores_estado/{uid}.activadoEn` vuelve a significar
  "registro aprobado por un administrador" (o aprobado en la 002). La escribe solo el servidor al
  aprobar las fotos con registro en revisión y rol conductor (RF-16) o al aprobar el registro
  (RF-33); la borra "Quitar conductor" (función o panel anterior, con quién, cuándo y de dónde). Las
  reglas (`estadoPuedeRecibir`) y las funciones (`puedeRecibir`, `puedeAceptar`, recargas) siguen
  comprobando `identidad == 'validada'` y `activadoEn != null`.
- **Registro de conductor:** `conductores_estado/{uid}.registro` (en revisión, enviado en, rechazo
  con motivo, tarjeta del envío, y de dónde vino: función de la versión nueva o perfil escrito por
  una versión anterior), escrito solo por el servidor. Con la versión nueva lo escribe la función
  de envío, junto con los mismos campos de hoy en `usuarios` (`rol`, `solicitudConductor`,
  `solicitudConductorAt`, `placa`, `tipoVehiculo`, `vehiculos`…), en una sola operación (RF-33).
  Con la 1.0.13, el disparador de `usuarios` a partir de lo que esa versión escribe.
- **Tarjetas:** por vehículo (carro, moto), en `conductores_estado/{uid}` o en otro sitio que solo
  escriba el servidor (lo elige el plan): tipo, placa aprobada, estado (en revisión, aprobada, por
  corregir), motivo, fotos mientras existan, quién y cuándo. La app sube las fotos a Storage y pide
  a una función que registre el envío (con el vehículo o la placa nuevos, si los hay, RF-40); no
  escribe el estado. El disparador de `usuarios` la quita y borra sus fotos si cambia la placa de
  ese vehículo (en `vehiculos.{tipo}` o en la del perfil con ese tipo en uso) o se borra.
- **Marca "tarjeta del vehículo en uso"** (Definiciones): la mantiene el servidor en
  `conductores_estado/{uid}` (el disparador de `usuarios` y las decisiones), para que reglas y
  funciones la lean del documento que ya leen. **Forma concreta: el plan.**
- **Exigencia de tarjeta:** un campo en **`config/comision`** (con quién y cuándo), escrito solo
  por una función invocable de administrador; `config/` sigue con `allow write: if false`. Va ahí y
  no en un documento nuevo porque las reglas que la necesitan (lectura de abiertas, asignación) ya
  leen `config/comision` una vez (`comision()`), y la marca vive en `conductores_estado`, que
  `puedeRecibir` ya lee: no suma lecturas. El plan comprueba que `onConfigComisionEscrita` no
  reaccione a ese campo y que, sin él, la exigencia esté apagada.
- **Presupuesto de lecturas (máx. 10 por evaluación):** el plan deja la cuenta por rama de
  `solicitudes` (crear, leer abierta, actualizar abierta del dueño y del conductor, terminal). El
  peor caso conocido, el dueño que acepta una contraoferta y cambia la ruta a la vez (comisión,
  llave de clientes e identidad), no debe pasar de 10.
- **Contador de conductores sin tarjeta (RF-41):** lo calcula el servidor o una consulta de conteo;
  lo elige el plan.
- **`rolCuenta` en `conductores_estado`:** sigue (autorizado en el plan, pregunta 1).
- **`usuarios`:** sin campos nuevos. Rechazar un registro pone `solicitudConductor` en false
  (respuesta 14, valor que ya existe). "Quitar conductor" escribe los mismos valores de hoy, desde el
  servidor.
- **Campos nuevos en `conductores_estado`:** los del registro (`registro.*`) y de las tarjetas,
  quién y cuándo se quitó la aprobación y `rolCuenta`. La confirmación de mayoría de edad ya no se
  pide ni se lee (respuesta 31); la que ya esté guardada en cuentas de prueba se queda y se borra
  con la autorización. Los demás, los de la 002.
- **La llave de clientes:** un valor en `config/` (con quién y cuándo), como arriba.
- **Archivos:** las carpetas de la 002 (`validaciones/{uid}/{envioId}/` y la de fotos aprobadas) y
  una **carpeta nueva para las tarjetas** (propuesta: `tarjetas/{uid}/{envioId}/` con `frente.jpg` y
  `reverso.jpg`): la leen solo el dueño y los administradores, el dueño sube cada archivo una vez
  (solo imágenes, menos de 5 MB) y nadie la reemplaza ni la borra desde la app; borra el servidor,
  también las fotos sin envío registrado en 24 h como mucho (RF-39). Como `comprobantes/` hoy. No
  va en `usuarios/{uid}/`, que lee cualquier usuario con sesión.
- **`solicitudes`:** mismas claves. Cambia que, con la llave encendida, crear una exige la
  identidad validada, y que el dueño sin validar no cambie origen, destino ni `programadaPara`
  de una abierta (RF-4).
- **Índices:** el de registros en revisión (ya previsto) y el que necesite la lista de tarjetas.

## Requiere permiso expreso del usuario
Aprobar esta spec no lo autoriza; se pide en el plan, con el detalle. Lo ya autorizado el
2026-12-22 (plan, pregunta 4) sigue valiendo para lo que no se quita.
1. **`firestore.rules`, creación de `solicitudes`:** exigir la identidad validada de quien crea
   (para ahora y programada) cuando la llave esté encendida, y en la actualización de una solicitud
   abierta impedir al dueño sin validar cambiar origen, destino o `programadaPara` (RF-4).
2. **`firestore.rules`, recibir:** `estadoPuedeRecibir` (y lo que lo use: lectura de solicitudes
   abiertas desde la entrada en vigor, presencia) exige `activadoEn` y, con la exigencia de tarjeta
   encendida, la marca "tarjeta del vehículo en uso" (RF-19), con la exigencia leída del
   `config/comision` que ya se lee: sin lecturas nuevas. Lo mismo en las funciones (`puedeRecibir`
   y `puedeAceptar` de `condicion_conductor.js`, y sus `CASOS` compartidos con `rules-tests`;
   `puedeAceptar` compara además con la placa del perfil). La rama de la fase previa
   (`isConductorRole`) y la de la membresía no cambian. Toca a los conductores en producción: CA-23.
3. **`firestore.rules`, lecturas:** **sin reglas de lectura nuevas.** La regla actual de
   `conductores_estado` ya deja leer el documento (registro y tarjetas incluidos) al dueño y a los
   administradores. Solo cambia `firestore.indexes.json`: el índice de la lista de tarjetas.
4. **`storage.rules` (nuevo en este cambio):** la carpeta **`tarjetas/{uid}/{envioId}/`**
   (`frente.jpg`, `reverso.jpg`): lectura del dueño y de los administradores, creación única por el
   dueño, solo imágenes de menos de 5 MB, sin reemplazar ni borrar desde la app; y que el cliente
   suba sus capturas como el conductor si el plan lo necesita. **Las exigencias no cambian las
   reglas de escritura:** `config/` sigue con `allow write: if false` (relajarlo está prohibido);
   las escribe solo una función invocable de administrador. Lo mismo para "Quitar conductor"
   (RF-35): función con el Admin SDK, sin abrir reglas.
5. **Interruptor "Exigir tarjeta de propiedad" (RF-38):** un campo nuevo en `config/comision`
   (con quién y cuándo), su función invocable de administrador y su lectura en reglas y funciones.
   Lo enciende el usuario (o un administrador) en el paso 5, nunca al desplegar.
6. **Formato de `conductores_estado`:** `activadoEn` como aprobación del registro, `registro.*`,
   las tarjetas, la marca "tarjeta del vehículo en uso" y los demás campos nuevos. **Formato de
   `usuarios`:** sin campos nuevos; `solicitudConductor` en false al rechazar (respuesta 14);
   "Quitar conductor" desde el servidor; con la versión nueva, "Ser conductor" y el vehículo nuevo
   o la placa nueva de "Mis vehículos" los escribe la función de envío (mismos campos y valores de
   hoy) en vez de la app. **Formato de `solicitudes`:** sin cambios de claves.
7. **Funciones nuevas o cambiadas que escriben en producción** (las publica el usuario): la llave
   de clientes, la exigencia de tarjeta, "Quitar conductor", la decisión del registro
   (`registroDecidir`), la función de envío del registro con su tarjeta (escribe `usuarios` y
   `conductores_estado` en una sola operación, RF-33) y la de la tarjeta suelta con su vehículo o
   placa (RF-40), la decisión de la tarjeta, el borrado de las fotos de tarjetas (envío rechazado,
   también "por los datos"; tarjeta que pierde la aprobación por placa cambiada o vehículo borrado,
   respuesta 24; "Quitar conductor"; cuenta eliminada; fotos sin envío registrado en 24 h, que es
   una tarea programada nueva), la marca "tarjeta del vehículo en uso", el disparador de `usuarios`
   ampliado (registro de la 1.0.13, cambio de placa o vehículo borrado y panel anterior), los
   contadores de tarjetas por revisar y de conductores sin tarjeta si los calcula el servidor,
   `puedeRecibir`,
   `puedeAceptar` y recargas con la tarjeta, y, si el plan crea las solicitudes con una función en
   vez de una transacción (RF-8), esa función.
8. **Borrar el código de la limpieza (autorizado por el usuario, respuesta 22):** la función
   `revisarActivaciones`, `criterioLimpieza`, su parte en data (repositorio, servicio, fakes) y sus
   pruebas en `functions/`, `rules-tests/` y `test/`, escritos en T2, T3 y T6 y sin publicar. El plan
   lista los archivos y si alguno se elimina entero o solo se recorta.
9. **`ios/Runner/Info.plist`** (confirmarlo aparte, es configuración nativa): el texto del permiso
   de cámara cambia al de RF-25 (foto de perfil, identidad y tarjeta).
10. **Canal de notificación:** se usan los de la 002; ninguno nuevo.
11. **Dependencias:** ninguna nueva.
12. **Fuera del código, lo hace el usuario:** política de privacidad (fotos de los clientes, su
   revisión por administradores, plazos de borrado, mayoría de edad y **tarjetas de propiedad**,
   que traen datos del propietario), "Data safety" de Google Play y "App Privacy" de App Store (hoy
   dicen "solo conductores, no se recolecta de clientes"), notas de revisión y cuentas de revisión,
   revisión del abogado, textos de Remote Config, promociones de aviso y el orden de publicación.

## Riesgos por comprobar
- **Legal (abogado, antes de publicar):** lo mismo que la 002, ahora para todos los clientes: si
  estas fotos se consideran datos sensibles o biométricos en Colombia, el texto de autorización, si
  se puede exigir para pedir viajes y qué alternativa dar a quien no autorice, los plazos, y **los
  menores de edad**: la app ya no pide declarar la mayoría de edad (respuesta 31); si hace falta
  alguna confirmación, si pueden validarse o pedir, y con qué alternativa.
  Además, la **tarjeta de propiedad** trae nombre y documento del propietario, que puede no ser el
  conductor: autorización y plazo de conservación.
- **Revisión de la tarjeta a ojo:** sin consultar el RUNT, una tarjeta falsa o de otro vehículo
  puede pasar. Aceptado (Fuera de alcance).
- **Ventana sin limpieza (RF-36):** desde la 1.0.13 hasta encender la exigencia de tarjeta (paso
  5), una aprobación indebida de la 1.0.13 sigue valiendo. Se cierra ese día.
- **Día del paso 5 (aceptado, respuesta 17):** la exigencia se enciende con muchos conductores sin
  tarjeta aprobada; dejan de trabajar hasta subirla y que la aprueben, y los clientes pueden quedarse
  sin conductores. **Recomendado: tener varios administradores disponibles ese día** para aprobar
  tarjetas (filtro Conductores), avisar antes con la promoción, y apagar la exigencia si faltan
  conductores. Lo cubren también el aviso desde la versión nueva y el contador.
- **Límite de lecturas de las reglas:** con la exigencia en `config/comision` y la marca en
  `conductores_estado`, la tarjeta no suma lecturas a las ramas que ya leen esos documentos. El plan
  deja la cuenta por rama; el peor caso no pasa de 10 (Datos afectados).
- **Marca recalculada en unos segundos:** tras un cambio de placa por otro camino, la marca puede
  seguir encendida unos segundos; en ese tiempo el conductor podría ver abiertas (desde la entrada
  en vigor), pero no aceptar: la aceptación compara con la placa del perfil (RF-19). Aceptado.
- **Almacenamiento de `tarjetas/`:** las reglas de Storage no pueden contar envíos. Lo acota que
  cada archivo pese menos de 5 MB, que solo el dueño suba en su carpeta y que el servidor borre las
  fotos sin envío registrado en 24 h como mucho (RF-39). Queda aceptado que, dentro de ese plazo,
  una app modificada suba más fotos de la cuenta.
- **Rama de la membresía antes de `finMembresia`:** no comprueba identidad, aprobación ni tarjeta;
  solo la usan versiones 1.0.12 o anteriores o apps modificadas, y se cierra con "Terminar
  membresías" (RF-19, orden de publicación, paso 0).
- **Apple, Guideline 5.1.1:** exigir fotos de la cara para la función principal debe estar
  justificado por la seguridad del servicio y explicado antes de pedirlas (RF-25). Riesgo de
  rechazo si el revisor no puede pedir o no encuentra el flujo: lo cubren la nota del inicio y
  RF-34.
- **Google Play y App Store:** las declaraciones de datos cambian de "solo conductores" a
  "conductores y clientes", y añaden las fotos de documentos del vehículo.
- **Carga de revisión:** ver "Riesgo de salida". Es el riesgo principal; las exigencias lo hacen
  reversible, no lo eliminan.
- **Cambio en la 002 en producción:** la tarjeta y la decisión del registro tocan las funciones y
  reglas con que trabajan los conductores. Un error ahí deja a conductores aprobados sin recibir o
  sin aceptar, o deja trabajar a quien no tiene la aprobación. Por eso el paso 0, CA-23 y CA-33.
- **Identidad vs. aprobación:** si algún punto del servidor siguiera mirando solo la identidad, un
  cliente validado que cambia su rol a conductor aceptaría sin registro aprobado. CA-10 lo comprueba
  en funciones y reglas.
- **Clientes y conductores que se van:** algunos no querrán tomarse fotos o subir la tarjeta.

## Criterios de finalización
- [ ] CA-1 (RF-4, RF-30, RF-1): en las pruebas de reglas, con la llave encendida, una cuenta sin
      estado de identidad, sin validar, en revisión, rechazada o bloqueada no puede crear una
      solicitud, para ahora ni programada; una validada sí. Con la llave apagada o sin valor, todas
      pueden. En cualquier caso, cancelar, cambiar oferta, aceptar contraoferta y calificar siguen
      permitidas. Con la llave encendida, el dueño sin validar no puede cambiar origen, destino ni
      `programadaPara` de una solicitud abierta (buscando o programada); uno validado, o con la
      llave apagada, sí puede lo que hoy permiten las reglas.
- [ ] CA-2 (RF-7): con la llave encendida, en los cuatro estados, al tocar Pedir y "Pedir para más
      tarde" (también al volver a pedir tras "Sin conductores disponibles") sale el diálogo de su
      estado con los textos de RF-7, no se crea nada y lo elegido se conserva; cada botón lleva a
      donde dice.
- [ ] CA-3 (RF-8): en modo avión, tocar Pedir no crea nada, no queda nada en cola al volver la
      red (la creación es una transacción o una función, no una escritura suelta; una prueba lo
      fija), sale el aviso de sin conexión y lo elegido se conserva. Si el estado o la llave cambian
      entre la consulta y la creación, sale el diálogo de RF-7 (o el error de hoy si puede pedir),
      nunca un error genérico.
- [ ] CA-4 (RF-5, RF-9): sin validar, el cliente usa inicio, búsqueda, favoritos, historial, cuenta,
      soporte y promociones sin ningún diálogo ni ventana de validación, ni al abrir la app; solo
      ve la nota fija del inicio (CA-32). En Cuenta ve la fila con su estado, puede validarse con la
      llave apagada y retirar la autorización desde ahí.
- [ ] CA-5 (RF-6): un cliente con búsqueda abierta, viaje en curso o viaje programado que deja de
      estar validado, o al que le encienden la llave, cambia la oferta, acepta contraofertas,
      termina el viaje, cancela y califica con normalidad, y el programado sale a su hora.
- [ ] CA-6 (RF-10, RF-16): el administrador aprueba a un cliente (rol al decidir = cliente) y este
      pide en menos de 1 minuto sin reiniciar la app, la nota del inicio desaparece y recibe "Ya
      puedes pedir viajes en Ride."; no queda aprobado como conductor.
- [ ] CA-7 (RF-11, RF-12, RF-13): sin autorización no se toma ni envía ninguna captura; la
      autorización no tiene casilla de mayoría de edad y "Autorizo y continuar" funciona sin más,
      con rol de cliente y de conductor; una cuenta con foto de Google, de otra web o sin foto debe
      poner una antes, y el servidor rechaza sin gastar intento un envío con una foto que no está
      guardada en Ride; la foto subida en el registro se acepta como referencia; las capturas no
      ofrecen galería.
- [ ] CA-8 (RF-14, RF-17, RF-18): fotos de clientes y conductores, registros y tarjetas aparecen en
      su pestaña con su paso, el filtro funciona, la revisión de un cliente no muestra vehículo,
      placa ni tarjeta, y rechazo, bloqueo, desbloqueo y primera decisión funcionan como en la 002.
      El panel muestra cuántos conductores y clientes faltan y lo actualiza en menos de 1 minuto;
      todo envío manda push: fotos de cliente o conductor, tarjeta suelta,
      "Ser conductor" y los reenvíos.
- [ ] CA-9 (RF-15): en las pruebas de funciones, la misma cuenta envía con un rol y se decide con el
      otro: la identidad queda validada en los dos casos; el aviso al usuario es el del rol al
      decidir; la etiqueta muestra el rol actual y el administrador ve el aviso de rol cambiado.
- [ ] CA-10 (RF-19, RF-20, RF-21): en las pruebas de funciones y reglas (los `CASOS` compartidos),
      con la exigencia de tarjeta apagada: validada sin aprobación no acepta ni contraoferta en la
      fase previa ni recibe desde la entrada en vigor, aunque su rol sea conductor; validada y
      aprobada, sí; aprobada sin validar, no. Con la exigencia encendida: validada y aprobada sin
      la marca "tarjeta del vehículo en uso", no; con ella, sí (la misma condición en funciones y
      reglas). En la fase previa con la exigencia encendida, sin la marca ve las abiertas (rol de
      conductor) pero no acepta. Solo en funciones: con la marca puesta pero la placa del perfil
      distinta de la aprobada (o de otro tipo), no acepta ni contraoferta. Cambiar el rol, enviar "Ser
      conductor" o escribir una placa no aprueban. Un conductor que cambia la foto o retira la
      autorización conserva aprobación y tarjetas y vuelve a trabajar al validarse otra vez. Un
      conductor que vuelve a modo cliente lo conserva todo y, al regresar a modo conductor, trabaja
      sin ningún paso.
- [ ] CA-11 (RF-22, RF-23, RF-24): un cliente validado ve el aviso antes de cambiar la foto;
      desistir no cambia nada; confirmar lo deja "Sin validar" en los dos modos y, con la llave
      encendida, sin poder pedir, y sin trabajar hasta la aprobación, que vale para los dos; un
      cambio por otro camino también lo deja sin validar. Con un viaje en curso o un envío en
      revisión no puede cambiarla y ve la explicación; con una búsqueda abierta o un viaje
      programado, sí.
- [ ] CA-12 (RF-25): todos los textos de RF-25 salen como están escritos, con el rol que
      corresponde; ninguno habla de comisión, saldo, membresía o solicitudes de conductor; no queda
      ninguno de los de la limpieza. En las pruebas de funciones, aprobar un registro con la tarjeta
      pendiente (panel de la 1.0.13) o con la exigencia encendida y sin tarjeta aprobada avisa
      "Falta que un administrador revise tu tarjeta de propiedad."; con la tarjeta aprobada, el de
      hoy (respuesta 27).
- [ ] CA-13 (RF-26, RF-27): en las pruebas de reglas el cliente no escribe su estado, la aprobación,
      el registro, las tarjetas ni las exigencias, ni lee sus capturas; las capturas se borran al
      decidir, al retirar la autorización y al eliminar la cuenta, y al eliminarla también la foto
      aprobada y las tarjetas; retirar la autorización estando bloqueado lo deja bloqueado y sin
      intentos nuevos, y retirarla con intentos usados no los devuelve.
- [ ] CA-14 (RF-28): en las pruebas de funciones, con clientes con estado de identidad (validados,
      en revisión, rechazados) y sin aprobación de conductor: la copia del grupo de prueba,
      "Terminar membresías", "Activar comisión", cobros, reintentos de cobro, presencia, reparto y
      el contador de RF-41 no los tocan ni los cuentan; las estadísticas de conductores y la lista
      de conductores del administrador no los incluyen.
- [ ] CA-15 (RF-1, RF-2, RF-3): solo un administrador enciende y apaga la llave, con confirmación y
      registro de quién y cuándo, y solo por la función del servidor: en las pruebas de funciones
      un no administrador recibe un rechazo, y en las de reglas nadie (tampoco un administrador)
      escribe `config/` desde la app; sin red la llave no cambia y sale el error de RF-25; el cambio
      llega a la app abierta y al servidor en menos de 1 minuto; apagada, un cliente sin validar
      pide sin alerta; al apagarla, validaciones, envíos en revisión, intentos y bloqueos siguen
      igual.
- [ ] CA-16 (RF-29): con la versión anterior, tras subir la versión mínima se ve la actualización
      obligatoria con "Hay una nueva versión de Ride" y "Actualiza para seguir pidiendo y aceptando
      viajes.", en modo cliente y en modo conductor; con la llave encendida, esa versión no puede
      crear una solicitud sin validar.
- [ ] CA-17 (RF-31, RF-32): un conductor validado pide como cliente sin más pasos; un cliente
      validado que envía "Ser conductor" no repite fotos, queda "en revisión", puede pedir como
      cliente mientras tanto y, al aprobarle el registro, en menos de 1 minuto recibe (desde la
      entrada en vigor) y acepta; uno sin validar que envía "Ser conductor" no trabaja hasta que
      aprueban sus fotos con el registro; cambiar la foto en un modo lo deja sin validar en los dos.
      Una cuenta validada en modo cliente que pasa a modo conductor no ve ningún aviso ni diálogo
      de validar identidad, ni al cargar el inicio; la fila de Cuenta dice "Validada" (respuesta 31).
- [ ] CA-18 (RF-34): las dos cuentas de revisión existen, entran sin SMS; con las exigencias
      apagadas, la validada pide un viaje con la versión que se envía a revisión y la sin validar ve
      la nota del inicio y llega a la autorización, la cámara y "En revisión"; las notas
      de revisión explican ese camino, que pedir exigirá la validación cuando se encienda la
      exigencia, y la tarjeta de "Ser conductor", y piden no cambiar la foto de la validada. No hay
      grupo de prueba ni lista de excepción.
- [ ] CA-19: pantallas, la nota del inicio, los avisos del conductor, la captura de la tarjeta y los
      diálogos revisados en teléfono pequeño, grande y tablet, con letra ampliada, en claro y oscuro.
- [ ] CA-20: flujo completo en Android y iPhone reales con cuentas de prueba: cliente nuevo se
      registra con foto, ve la nota, con la llave encendida toca Pedir, se valida, el administrador
      aprueba y pide; envía "Ser conductor" con la tarjeta, el administrador lo aprueba y acepta un
      viaje; rechazo del registro y reenvío; conductor que sube la tarjeta con la exigencia apagada y
      trabaja con ella encendida; rechazo, bloqueo, cambio de foto en cada modo, cambio de rol
      durante la revisión, y apagar y encender las dos exigencias.
- [ ] CA-21: el análisis y todas las pruebas de la app, las funciones y las reglas (Firestore y
      Storage) pasan.
- [ ] CA-22: política de privacidad, declaraciones de las tiendas y notas de revisión actualizadas,
      y el abogado revisó la autorización del cliente, la tarjeta y el caso de los menores, antes de
      publicar.
- [ ] CA-23 (Dependencias): con las funciones y reglas de la 004 publicadas, las dos exigencias
      apagadas y la 1.0.13, un conductor envía su registro (escribiendo el perfil, sin tarjeta) y
      sus fotos, lo rechazan, lo bloquean y lo aprueban (y, con su registro sin tarjeta, trabaja),
      y los ya aprobados reciben y aceptan, igual que antes. Un administrador con la 1.0.13 que
      aprueba las fotos de un conductor cuyo registro trae tarjeta deja la identidad aprobada y la
      tarjeta pendiente en la lista (respuesta 23).
- [ ] CA-24 (RF-35, RF-26): en las pruebas de funciones y reglas, "Quitar conductor" deja la cuenta
      como cliente, sin aprobación ni tarjetas (y sus fotos borradas), con quién y cuándo, y sin
      tocar identidad, intentos, bloqueo ni foto aprobada; esa cuenta validada pide viajes; si
      vuelve a modo conductor no acepta ni contraoferta (ni recibe desde la entrada en vigor);
      enviar "Ser conductor" otra vez lo deja en revisión, no aprobado. Todo lo hace el servidor en
      una sola operación: ni el administrador ni el usuario escriben la aprobación desde la app. Si
      la operación falla, no cambia nada y el administrador ve el error.
- [ ] CA-25: **Sustituido el 2026-12-23** (era la limpieza, RF-36).
- [ ] CA-26 (RF-16, RF-20): en las pruebas de funciones, aprobar las fotos solo aprueba al conductor
      con rol al decidir conductor, `solicitudConductor` en true y placa; si el registro trae
      tarjeta, la aprueba para ese vehículo; con rol conductor sin registro queda validada sin
      aprobación y el administrador ve "Aún no ha enviado su registro de conductor"; con rol cliente
      y registro guardado **sin tarjeta** (con ella se aprueba, respuesta 32), queda validada sin aprobación, el registro sale de la lista (el usuario ve
      "Envía tu registro de conductor") y, si traía tarjeta, la tarjeta queda en revisión como
      suelta ("Tarjeta de propiedad" en la lista).
- [ ] CA-27 (RF-19, RF-28): en las pruebas de funciones, una cuenta validada sin aprobación (o
      aprobada sin validar) no puede iniciar una recarga, también con la comisión en vigor; con las
      dos, sí, como en la 001, aunque no tenga la tarjeta aprobada. En la app, "Mi saldo" no aparece
      sin las dos.
- [ ] CA-28 (RF-33): en las pruebas de funciones, el registro de una cuenta validada va a la lista y
      avisa; aprobarlo aprueba al conductor y la tarjeta del vehículo; rechazarlo exige motivo, lo
      deja "Por corregir", pone `usuarios.solicitudConductor` en false, borra las fotos de su
      tarjeta y avisa al usuario; reenviarlo vuelve a la lista y avisa a los administradores; la
      primera decisión gana; rechazar no toca la identidad. La función de envío de la versión nueva
      rechaza sin escribir nada (ni `usuarios` ni el registro) un envío sin las dos fotos o con
      fotos de otro usuario, y si falla a mitad no queda nada escrito. Un registro escrito
      directamente en el perfil (1.0.13) se acepta marcado "Sin tarjeta de propiedad" y se aprueba
      sin aprobar ningún vehículo.
- [ ] CA-29 (RF-35): en las pruebas de funciones, la escritura que hace "Quitar conductor" del panel
      de la 1.0.13 quita la aprobación y las tarjetas y lo registra como "panel anterior": con
      `tipoUsuario` antes en conductor o sin valor, y también con `tipoUsuario` ya en cliente y
      `solicitudConductor` en true. No lo quitan: cambiar de modo a cliente (solo `rol`), también
      con `tipoUsuario` cliente heredado y con `solicitudConductor` en false; "Ser conductor"; pasar
      a modo conductor; ni el "Quitar conductor" de la 004 (no se registra dos veces). Queda fijado
      en una prueba el riesgo aceptado: con `solicitudConductor` ya en false y `tipoUsuario` ya en
      cliente, no se detecta.
- [ ] CA-30 (RF-25, RF-19): en el dispositivo, una cuenta validada en modo conductor sin registro ve
      "Envía tu registro de conductor", que abre "Ser conductor" con sus datos; al enviarlo ve "Tu
      registro de conductor está en revisión"; rechazado, "Revisa tu registro de conductor" con el
      motivo y "Corregir registro"; al aprobarlo, en menos de 1 minuto ve lo mismo que un conductor
      aprobado de la 002. La fila de Cuenta muestra los cuatro estados. Una cuenta que envió "Ser
      conductor" sin validar ve "Tu registro de conductor está en revisión", sin reenviar, en Cuenta
      y en el inicio del conductor, con la identidad sin validar, en revisión o rechazada con
      intentos; validada con rol de cliente al decidir (registro fuera de la lista), ve "Envía tu
      registro de conductor" (RF-32, respuesta 28). Si esa identidad queda bloqueada (3
      intentos), la fila de Cuenta dice "Validación bloqueada · Escribe a soporte" y abre el chat
      de soporte, no se puede abrir "Ser conductor", y el inicio del conductor solo muestra el
      aviso de identidad bloqueada, sin "Envía tu registro" ni "en revisión" (respuesta 29). Con
      el registro rechazado "por los datos" y después la identidad bloqueada por las fotos, la fila
      de Cuenta también dice "Validación bloqueada · Escribe a soporte" y abre el chat de soporte,
      no "Por corregir", y el inicio del conductor no muestra "Corregir registro" (respuesta 30). En
      las pruebas de funciones, un reintento de `envioTarjeta` con el mismo `envioId` de una
      tarjeta ya aprobada cuenta como repetido: no crea otra en revisión ni borra fotos.
- [ ] CA-31 (RF-12, respuesta 31): en las pruebas de funciones, el servidor acepta un envío sin
      confirmación de mayoría de edad con rol de cliente y de conductor, con una autorización del
      texto de la 002, del de la 004 con la casilla (marcada o no) y del nuevo. En la app, la
      autorización no muestra la casilla con ningún rol, y una cuenta que ya autorizó (con
      cualquier versión, en cualquier modo) no tiene que autorizar otra vez: autoriza en modo
      conductor sin enviar fotos, pasa a modo cliente, toca Validar y envía sin error.
- [ ] CA-32 (RF-37): en el dispositivo, un cliente recién registrado llega al inicio y ve "Valida tu
      identidad"; en cada estado (sin validar, en revisión, rechazada, bloqueada) sale la variante
      con sus textos de RF-25, con la llave encendida y apagada, y su botón lleva a donde dice; al
      aprobarlo desaparece en menos de 1 minuto y vuelve al cambiar la foto; cambia de texto en
      menos de 1 minuto al encender o apagar la llave; no se puede cerrar, no tapa la búsqueda de
      destino y no sale en modo conductor; se ve bien en teléfono pequeño, grande y tablet, con
      letra ampliada, en claro y oscuro. Una prueba de widget fija las variantes. La nota nunca
      sale a la vez que el globo de la recogida: con globo, sale al cerrarse (solo, con la X o al
      tocar la dirección); sin globo ese día, al terminar la entrada; si el globo aparece con la
      nota visible, la nota se oculta mientras dure y vuelve (respuesta 31). Una prueba lo fija.
- [ ] CA-33 (RF-20, RF-21): en las pruebas de funciones, un conductor aprobado en la 002 (con la
      marca), en modo conductor o en modo cliente, sigue recibiendo y aceptando sin ningún paso tras
      publicar, con la exigencia de tarjeta apagada; enviar "Ser conductor", cambiar de modo o
      escribir una placa no dan ni quitan la aprobación.
- [ ] CA-34 (RF-39): en el dispositivo, "Ser conductor" no se envía sin las dos fotos de la tarjeta,
      que solo salen de la cámara, con marco guía y vista previa; sin permiso o sin red no se envía
      nada y lo escrito se conserva. En las pruebas de reglas de Storage, la carpeta de tarjetas la
      leen el dueño y un administrador, no otro usuario; el dueño crea cada archivo una vez y nadie
      lo reemplaza ni lo borra desde la app; solo imágenes de menos de 5 MB. El servidor rechaza un
      registro o una tarjeta sin las dos fotos. En las pruebas de funciones, las fotos de
      `tarjetas/` sin envío registrado se borran pasado el plazo y las de un envío registrado no.
      La revisión del administrador muestra la tarjeta junto a la placa, el vehículo y su foto. En
      una tarjeta suelta, "Aprobar" está bloqueado hasta que cargan las fotos, si se intenta sale
      "Espera a que carguen las fotos de la tarjeta." y no se aprueba; "Rechazar" funciona igual
      (respuesta 28).
- [ ] CA-35 (RF-38): como CA-15, para la exigencia de tarjeta: solo un administrador, por la
      función, con confirmación, quién y cuándo; nadie escribe `config/` desde la app; sin red no
      cambia; llega en menos de 1 minuto; al encenderla deja de aceptar (y, desde la entrada en
      vigor, de recibir) quien no tiene la tarjeta del vehículo en uso, en la fase previa sigue
      viendo las abiertas, y un viaje ya aceptado sigue; vive en `config/comision` y sin el campo
      está apagada; al apagarla no se pierde
      ninguna tarjeta. Publicar reglas y funciones con el interruptor sin valor no cambia nada para
      los conductores con la 1.0.13 (CA-23).
- [ ] CA-36 (RF-41): en el dispositivo, un conductor aprobado sin tarjeta ve el aviso con la
      exigencia apagada y sigue trabajando; sube la tarjeta desde el aviso, Cuenta o "Mis
      vehículos" y ve "Tarjeta en revisión"; rechazada, el motivo y "Subir de nuevo"; aprobada, el
      aviso desaparece. En Configuración, "N conductores sin tarjeta aprobada" cuenta solo
      conductores aprobados y no deshabilitados, y baja en menos de 1 minuto al aprobar una.
- [ ] CA-37 (RF-40): en las pruebas de funciones, cambiar la placa de un vehículo aprobado (por la
      función de envío, o desde una versión vieja en `vehiculos.{tipo}` o en la placa del perfil) le
      quita la tarjeta aprobada y borra sus fotos en ese momento, dejando quién la aprobó y cuándo;
      añadir el otro vehículo no lo aprueba; cambiar la foto o el modelo lo devuelve a revisión y el color no; con la
      exigencia encendida no acepta con un vehículo en uso sin tarjeta aprobada y sí con el otro
      aprobado; borrar el vehículo borra sus fotos. En el dispositivo, "Cancelar" en el diálogo de
      la tarjeta o salir sin tomar las fotos no guarda la placa ni el vehículo nuevos, y la tarjeta
      aprobada sigue. Al cambiar la placa de un vehículo con la tarjeta aprobada, el diálogo dice
      además "Tu tarjeta aprobada deja de valer y tendrás que enviarla de nuevo."; al añadir el otro
      vehículo o cambiar la placa de uno sin tarjeta aprobada, no (respuesta 26). Al cambiar la
      placa de un vehículo con otra tarjeta en revisión sale el aviso "Ya hay una tarjeta de
      propiedad en revisión…" y no se abre la cámara; si el estado de la tarjeta no cargó o falló
      (modo avión), sale "No se pudo comprobar tu tarjeta de propiedad…" y no se guarda; añadir un
      vehículo nuevo en esos casos no se bloquea (respuesta 28).
- [ ] CA-38 (RF-40, RF-41): en las pruebas de funciones, la decisión de una tarjeta suelta: rechazar
      sin motivo se rechaza; rechazar la deja "Por corregir" con el motivo, borra sus fotos y avisa
      "Revisa tu tarjeta de propiedad"; el reenvío (con fotos nuevas) vuelve a la lista sin límite de
      veces y con push a los administradores (RF-18, cambio del 2026-12-25); aprobar guarda tipo, placa aprobada, quién y cuándo,
      pone la marca si es el vehículo en uso y avisa "Tarjeta de propiedad aprobada"; si dos
      administradores deciden a la vez, vale la primera y la segunda recibe un rechazo; no se acepta
      un segundo envío con otro en revisión para el mismo vehículo, salvo el reenvío de "Ser
      conductor" con una tarjeta suelta (respuesta 25): con la misma placa se acepta sin fotos
      nuevas, la tarjeta queda con el registro (sale de "Tarjeta de propiedad" y la aprueba o
      rechaza la decisión del registro); con otra placa se acepta con fotos nuevas y la suelta se
      borra con sus fotos; si la suelta ya se aprobó, se acepta sin fotos y sigue aprobada; si ya
      se rechazó, se rechaza sin guardar nada; una decisión
      sin la indicación de que se vio la tarjeta (panel de la 1.0.13) no la aprueba; rechazar no toca identidad,
      intentos, aprobación ni las otras tarjetas.

## Preguntas abiertas
Ninguna. Las cinco del cambio del 2026-12-23 y la de la limpieza quedaron cerradas con las
respuestas 17 a 22; las dos de la QA 1, con las respuestas 23 y 24. Quedan para el plan, marcadas:
la forma de la marca "tarjeta del vehículo en uso", cómo dice la decisión que se vio la tarjeta
(RF-16), la cuenta de lecturas por rama y el plazo exacto (≤ 24 h) del borrado de fotos sin envío.
