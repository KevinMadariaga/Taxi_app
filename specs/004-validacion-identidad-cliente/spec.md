# 004 — Validación de identidad del cliente
Estado: borrador, respuestas aplicadas 2026-12-22, pendiente de QA y aprobación

Petición del usuario (2026-12-22): "agrega que también haya validación para los clientes."

Decisiones del usuario que fija esta spec:
- Un cliente sin la identidad validada **no puede pedir viajes**. Puede usar el resto de la app.
  Al tocar "Pedir" ve una alerta para validarse y, al tocarla, va a tomarse las fotos. La aprueba
  un administrador, igual que con los conductores (spec 002).
- Se exige a **todos los clientes, nuevos y actuales, desde la versión siguiente a la de la 001 y
  la 002**. No hay interruptor del administrador. El usuario conoce el riesgo de que muchos
  clientes queden esperando la revisión y lo acepta (ver "Riesgo de salida").

> **Respuestas del usuario (2026-12-22):** una sola validación por cuenta; la del conductor le
> sirve para pedir y la del cliente no lo activa como conductor: un cliente validado que se
> registra como conductor no repite las fotos y el administrador solo revisa su registro
> (RF-11, RF-21, RF-22, RF-24). Un cliente validado que cambia su foto no pide hasta que aprueben
> la nueva (RF-13 a RF-15). Sale en la versión siguiente a la de la 001 y la 002, para que no
> coincidan los dos picos de revisiones (Riesgo de salida, Dependencias). La cuenta de cliente
> de la revisión de Apple se valida antes de enviar, sin lista de excepción (RF-23).
> **Decisión por defecto (el usuario puede cambiarla al aprobar):** en cuanto la versión se
> puede descargar en las dos tiendas, se sube `minimum_required_version` y se publica la regla
> de `solicitudes` a la vez (RF-19, Dependencias, paso 5).

## Problema y objetivo
Hoy cualquiera que entra con Google, Apple o su celular puede pedir un viaje. El conductor recibe a
una persona de la que solo sabe lo que ella misma escribió y la foto que ella eligió. Nadie comprueba
que el cliente sea la persona de su foto de perfil.

Objetivo: que ningún cliente pida un viaje hasta que un administrador haya comparado su foto de
perfil con fotos tomadas en el momento, con el mismo flujo, la misma revisión y las mismas
garantías de privacidad que el conductor (002), y que cambiar la foto obligue a repetir esa
revisión.

Alcance de la garantía: el mismo de la 002. Confirma que quien se tomó las fotos **es la persona de
la foto de perfil el día de la revisión**. No confirma su nombre ni sus documentos.

**Límites conocidos y aceptados** (los mismos de la 002): se valida una vez y al cambiar la foto,
no en cada viaje; la comparación es a ojo; una app modificada puede enviar fotos guardadas como si
fueran capturas.

## Quién lo usa
- **Cliente:** se toma las fotos, ve el estado de su revisión, corrige si lo rechazan y, una vez
  validado, pide viajes como hoy.
- **Administrador:** revisa a los clientes en la misma lista que a los conductores, aprueba o
  rechaza con un motivo, y desbloquea.
- **Conductor:** no hace nada nuevo. Si su cuenta pide viajes como cliente, su validación le sirve
  (RF-21). Si era cliente validado, se registra sin repetir las fotos (RF-22, RF-24).

## Definiciones
Valen las de la 002 (foto de perfil propuesta, foto aprobada, capturas, envío, intento, ciclo). Además:
- **Pedir:** crear una solicitud nueva, para ahora o programada ("Pedir para más tarde"), desde
  cualquier entrada: inicio, búsqueda de destino, atajos, favoritos, recientes o "Detalle de la
  solicitud". Todas terminan en la misma acción de crear.
- **Identidad de la cuenta:** un solo estado por cuenta, el de la 002, con los mismos valores. Lo
  comparten el modo cliente y el modo conductor de una misma cuenta (RF-21).
- **Versión nueva:** la primera versión de la app que trae esta spec.

| Estado de identidad | ¿Puede pedir? | Qué ve al tocar Pedir |
|---|---|---|
| Sin validar (también sin estado) | No | Alerta "Valida tu identidad para pedir viajes" |
| En revisión | No | Alerta "Tus fotos están en revisión" |
| Rechazada | No | Alerta "Corrige tu validación para pedir viajes" |
| Bloqueada | No | Alerta "Tu validación está bloqueada" |
| Validada | Sí | Nada nuevo: pide como hoy |

## Requisitos funcionales

### Quién puede pedir
- RF-1: MIENTRAS la identidad de la cuenta no esté validada, el sistema NO DEBE crear una solicitud
  nueva, para ahora ni programada. Lo garantiza el servidor, no solo la app: la creación se rechaza
  también con una versión vieja o una app modificada (RF-19).
- RF-2: MIENTRAS el cliente no esté validado, el sistema DEBE dejarle usar todo lo demás: inicio,
  búsqueda de lugares, favoritos, historial, cuenta, soporte, notificaciones y promociones.
- RF-3: SI el cliente deja de estar validado con un viaje en curso, una búsqueda abierta o un viaje
  programado ya creado, ENTONCES el sistema DEBE dejarlo seguir hasta terminar: aceptar ofertas o
  contraofertas, cambiar la oferta, cancelar, calificar y chatear como hoy. Solo se bloquea crear
  una solicitud nueva.

### Alerta al pedir
- RF-4: CUANDO un cliente sin la identidad validada toca Pedir (o "Pedir para más tarde"), el
  sistema NO DEBE crear la solicitud y DEBE mostrarle un diálogo según su estado. Lo que había
  elegido (destino, paradas, vehículo, oferta, comentario, método de pago) se conserva al cerrar el
  diálogo y al volver de la validación. Botón secundario a la izquierda, principal a la derecha:

  | Estado | Título | Texto | Botones |
  |---|---|---|---|
  | Sin validar | Valida tu identidad para pedir viajes | "Por la seguridad de todos, un administrador de Ride comprueba que eres la persona de tu foto de perfil. Te pediremos 3 fotos de tu cara con la cámara." | **Ahora no** · **Validar identidad** |
  | Rechazada | Corrige tu validación para pedir viajes | "Un administrador revisó tus fotos y hay algo por corregir. Mira el motivo y envíalas de nuevo." | **Ahora no** · **Corregir** |
  | En revisión | Tus fotos están en revisión | "Podrás pedir viajes cuando un administrador las apruebe. Te avisaremos cuando termine." | **Entendido** · **Ver estado** |
  | Bloqueada | Tu validación está bloqueada | "Usaste los 3 intentos. Escríbenos por el chat de soporte para continuar." | **Ahora no** · **Escribir a soporte** |

  "Validar identidad", "Corregir" y "Ver estado" llevan a la pantalla de validar identidad (la de la
  002); "Escribir a soporte", al chat de soporte. En revisión no se ofrece enviar otra vez.
- RF-5: SI la app no conoce el estado (sin red), ENTONCES no muestra el diálogo, intenta crear la
  solicitud y decide el servidor. SI el servidor la rechaza por la identidad, ENTONCES el sistema
  DEBE mostrar el diálogo de RF-4 según el estado, no un error genérico.
- RF-6: El sistema NO DEBE mostrar una alerta al entrar a la app ni en cada pantalla: solo al tocar
  Pedir. La pantalla de validar identidad DEBE estar también en Cuenta, con el estado visible, para
  quien quiera validarse antes, ver un rechazo o retirar la autorización.
- RF-7: CUANDO un administrador aprueba al cliente, el sistema DEBE dejarlo pedir en menos de 1
  minuto, sin reiniciar la app, y avisarle (RF-16).

### Flujo de validación (reutiliza la 002)
- RF-8: El sistema DEBE usar para el cliente el mismo flujo de la 002, con los textos propios de
  RF-16: autorización expresa versionada (RF-8 y RF-9 de la 002), foto de perfil que se pueda
  comparar (RF-10), 3 capturas con la cámara en el momento y sin galería (RF-11, RF-12), envío "En
  revisión" (RF-13), fallos de cámara o red sin gastar intento (RF-14).
- RF-9: **Foto de referencia.** SI el cliente no tiene foto de perfil, o la suya no está guardada en
  Ride (por ejemplo, la de Google o Apple de una cuenta vieja), o no muestra exactamente una cara
  clara, ENTONCES el sistema DEBE pedirle una antes de las capturas, con el mismo control de cara de
  hoy, sin contarlo como intento. Puede tomarla con la cámara o elegirla de la galería, como en el
  registro y en editar perfil: lo que se compara con ella son las 3 capturas, que solo salen de la
  cámara. La foto que se compara es la que el cliente tiene en Ride en el momento del envío.
- RF-10: El sistema DEBE aplicar al cliente la revisión del administrador de la 002: pendientes de
  la más antigua a la más reciente (RF-15), foto propuesta junto a las capturas, sus datos, los
  intentos usados y los motivos anteriores (RF-16), la foto aprobada anterior si existe (RF-17),
  rechazo con motivo por las fotos o por los datos y solo el de fotos gasta intento (RF-19),
  bloqueo al tercer rechazo por las fotos (RF-21), desbloqueo con 3 intentos nuevos sin aprobar
  (RF-22), registro de quién decidió (RF-23) y primera decisión gana (RF-24). Al cliente no se le
  muestran ni piden vehículo ni placa.
- RF-11: CUANDO el administrador aprueba a un cliente, el sistema DEBE validar su identidad y
  guardar su foto aprobada. **No lo activa como conductor** ni le da nada del conductor. Es la
  única excepción a "no existe identidad aprobada sin activar" de la 002 (RF-20 de la 002): vale
  solo para una cuenta con rol de cliente en el momento de la aprobación.
- RF-12: El administrador DEBE ver a clientes y conductores en la misma lista de pendientes, con una
  etiqueta "Cliente" o "Conductor" en cada uno y un filtro "Todos · Conductores · Clientes". El
  orden sigue siendo por antigüedad. Descartado: una pestaña aparte, porque duplica la pantalla y
  el aviso de pendientes, y el filtro ya permite atender primero a los conductores el día de mayor
  carga.

### Cambio de foto de perfil
- RF-13: ANTES de que un cliente validado confirme una foto nueva, el sistema DEBE avisarle que no
  podrá pedir viajes hasta que un administrador la apruebe, y permitirle desistir (texto en RF-16).
- RF-14: CUANDO confirma el cambio, el sistema DEBE dejarlo "Sin validar" y no dejarlo pedir hasta
  que un administrador apruebe la nueva. Si la foto cambia por otro camino (versión vieja o
  app modificada), pasa lo mismo: nunca queda validado con una foto distinta de la aprobada (RF-31
  de la 002). 3 intentos nuevos solo si parte de una identidad validada (RF-32 de la 002).
- RF-15: MIENTRAS el cliente tenga un viaje en curso o un envío en revisión, el sistema NO DEBE
  permitirle cambiar la foto, y DEBE explicar que podrá hacerlo al terminar (RF-29 y RF-30 de la
  002). Una búsqueda abierta o un viaje programado no lo impiden: siguen por RF-3.

### Textos (aptos para la revisión de Apple, Guideline 5.1.1)
- RF-16: El sistema DEBE mostrar al cliente estos textos. Dicen para qué son las fotos, quién las ve,
  cuánto se guardan y que no hay reconocimiento automático. Ninguno menciona membresía, comisión,
  saldo, pagos ni "solicitudes" de conductor. El texto de la autorización lo revisa un abogado.

  | Dónde | Texto para el cliente |
  |---|---|
  | Autorización, título | **Valida tu identidad** |
  | Autorización, para qué | "Para cuidar a conductores y pasajeros, en Ride cada persona que pide un viaje confirma que es la de su foto de perfil." |
  | Autorización, qué haremos | "Te tomarás 3 fotos de tu cara con la cámara, en este momento. Un administrador de Ride las comparará a ojo con tu foto de perfil. No usamos reconocimiento facial automático." |
  | Autorización, quién las ve | "Solo los administradores de Ride. No las ven los conductores ni otros usuarios, y no las compartimos con nadie." |
  | Autorización, cuánto se guardan | "Borramos estas fotos en cuanto el administrador decide. Guardamos tu foto de perfil aprobada mientras tengas tu cuenta." |
  | Autorización, retirar | "Puedes retirar tu autorización cuando quieras desde Cuenta. Si lo haces, borraremos las fotos y no podrás pedir viajes hasta validarte de nuevo." |
  | Autorización, botones | **No autorizo** · **Autorizo y continuar** |
  | "No autorizo" | **Sin autorización no podemos validarte** · "No tomaremos ni enviaremos ninguna foto. Sin validar tu identidad no puedes pedir viajes, pero puedes seguir usando el resto de Ride. Si tienes dudas, escríbenos por el chat de soporte." |
  | Retirar autorización | **¿Retirar tu autorización?** · "Borraremos las fotos que enviaste para validar tu identidad. No podrás pedir viajes hasta que vuelvas a autorizar y un administrador te valide. Los intentos que ya usaste no se recuperan." |
  | Pantalla, en revisión | **Tus fotos están en revisión** · "Un administrador las comparará con tu foto de perfil y te avisaremos cuando termine. Mientras tanto puedes usar Ride, pero no pedir viajes." |
  | Pantalla, validada | **Identidad validada** · "Ya puedes pedir viajes." |
  | Cuenta, fila | **Validar identidad** con el estado: "Sin validar", "En revisión", "Por corregir", "Bloqueada" o "Validada" |
  | Cambiar foto (RF-13) | **¿Cambiar tu foto de perfil?** · "Si cambias tu foto, no podrás pedir viajes hasta que un administrador apruebe la nueva y valide tu identidad otra vez." · **Cancelar** · **Cambiar foto** |
  | Aviso push, aprobada | **Identidad validada** · "Ya puedes pedir viajes en Ride." |
  | Aviso push, rechazada | El de hoy (002): **Revisa tu validación de identidad** · "Abre Ride para ver qué corregir. Te quedan N intentos." |
  | Aviso push, desbloqueada | El de hoy (002): **Puedes validar tu identidad** · "Abre Ride y envía tus fotos de nuevo." |
  | Aviso push al administrador | **Nuevo cliente por validar** · "{nombre} envió sus fotos para validar su identidad." (sin nombre: "Un cliente envió sus fotos…") |
  | Revisión del administrador, aprobada | "Ya puede pedir viajes." |
  | Permiso de cámara (iPhone) | "Usamos la cámara para tu foto de perfil y para validar tu identidad." (hoy termina en "como conductor") |

  Los textos de fotos, capturas, rechazo en pantalla, intentos y bloqueo en pantalla son los de la
  002. En una cuenta con rol de conductor se usan los de la 002; con rol de cliente, estos.

### Integridad y privacidad (las de la 002, también para el cliente)
- RF-17: Solo el servidor o un administrador DEBEN poder escribir el estado, los intentos, el
  bloqueo, la decisión y la foto aprobada del cliente; el cliente solo inicia un envío y consulta su
  estado y sus motivos (RF-33 de la 002). Capturas y copia de referencia solo las leen los
  administradores, el dueño no las reemplaza ni borra (RF-34), se borran al decidir cada envío
  (RF-38) y nunca van en avisos ni registros (RF-39). Borrar y recrear el perfil conserva estado,
  intentos y bloqueo (RF-35).
- RF-18: CUANDO el cliente elimina su cuenta o retira su autorización, el sistema DEBE borrar sus
  capturas y la copia de referencia, sacar su envío de la lista y dejarlo sin validar (RF-37 de la
  002). Al eliminar la cuenta borra además su foto aprobada. Retirar no quita un bloqueo ni devuelve
  intentos.

### Versiones viejas y salida
- RF-19: Las versiones viejas no tienen la alerta ni el flujo. Desde que el servidor exige la
  validación para crear solicitudes, una versión vieja sin validar no puede pedir y ve el error
  genérico de su versión, que no se puede cambiar. Por eso la versión mínima requerida DEBE subirse
  a la versión nueva **a la vez** que el servidor empieza a exigirla, en cuanto la versión nueva se
  pueda descargar en las dos tiendas (decisión por defecto; orden en "Dependencias").
- RF-20: El sistema NO DEBE pedir la validación a un cliente por tener viajes anteriores ni darle
  plazo de gracia: desde la versión nueva todos, nuevos y actuales, la necesitan para pedir. Se
  logra sin escritura masiva en producción: no tener estado de identidad equivale a "Sin validar".

### Cuenta que es cliente y conductor
- RF-21: La identidad es **una por cuenta**: la que validó un administrador como conductor le
  sirve para pedir viajes en modo cliente, y la del cliente vale como identidad si después se
  registra como conductor. Cambiar la foto en cualquiera de los dos modos la deja sin validar en
  los dos.
- RF-22: SI un cliente validado se registra como conductor, ENTONCES el sistema NO DEBE activarlo
  como conductor solo por eso, NO DEBE pedirle otra vez las fotos ni la autorización, y NO DEBE
  responderle "Tu identidad ya está validada" como si no hubiera nada que revisar. Al terminar
  "Ser conductor" su registro entra a la lista del administrador (RF-24) y, mientras tanto, sigue
  pudiendo pedir viajes. Hasta que lo activen, como conductor está igual que uno sin validar: en
  la fase previa de la 002 recibe pero no acepta ni contraoferta; desde la entrada en vigor no
  recibe. Poder aceptar exige estar **activado**, no solo tener la identidad validada.
- RF-24: **Registro de conductor de una cuenta ya validada.** El sistema DEBE mostrarlo en la misma
  lista de pendientes, con la etiqueta "Conductor", por antigüedad, sin capturas: la foto aprobada
  junto a la foto de perfil actual (deben ser la misma), sus datos, su vehículo y su placa. El
  administrador:
  - **Aprueba:** el sistema DEBE activarlo como conductor, con la misma decisión registrada (quién,
    cuándo) y el mismo aviso de aprobación de la 002, sin tocar su identidad ni sus intentos.
  - **Rechaza por los datos, el vehículo o la placa:** con motivo, sin gastar intento (RF-19 de la
    002); el conductor corrige y vuelve a enviar su registro, también sin fotos. Sigue pudiendo
    pedir viajes.
  - No hay rechazo por las fotos en este registro, porque no las hay. Si el administrador duda de
    la persona, lo trata por soporte (fuera de alcance de esta spec).
  Vale la primera decisión (RF-24 de la 002). SI la foto de perfil cambia antes de decidir,
  ENTONCES la identidad queda sin validar (RF-14) y el registro sale de la lista: tendrá que
  validarse por el flujo de conductor de la 002, con fotos, y esa aprobación lo activa.
  Descartado: devolverlo a "Sin validar" al registrarse para reutilizar tal cual el flujo de la
  002, porque le haría repetir las fotos que ya se aprobaron y le quitaría poder pedir mientras
  tanto.

### Revisión de las tiendas
- RF-23: La cuenta de cliente que se da a la revisión de Apple y Google DEBE estar validada por un
  administrador antes de enviar la versión, igual que la de conductor. No hay lista de excepción.

## Riesgo de salida
**El día que sale la versión nueva ningún cliente puede pedir hasta que un administrador lo
apruebe**: nadie está validado todavía, porque el flujo solo existe en esa versión. Cada cliente
que actualiza queda sin poder pedir hasta la revisión, y los que no actualizan quedan igual en
cuanto sube la versión mínima. Por eso sale en la **versión siguiente** a la de la 001 y la 002: el
pico de los conductores (que en la fase previa de la 002 no pueden aceptar sin validarse) ya pasó y
los administradores no revisan a todos a la vez. Los conductores ya validados piden sin más pasos
(RF-21), así que tampoco entran en este pico.

El usuario lo conoce y lo acepta. Sin cambiar la decisión, lo reducen:
1. **Horario:** publicar y liberar en una hora de poca demanda, con administradores disponibles
   para revisar en las horas siguientes.
2. **Varios administradores:** dar de alta más cuentas de administrador antes de la salida (se hace
   en la consola, sin código) y repartir turnos. La lista ya impide que dos decidan el mismo envío.
3. **Conductores primero:** con el filtro de RF-12, revisar primero a los conductores que sigan
   pendientes de la 002 y los registros de RF-24; sin ellos nadie acepta, aunque los clientes
   estén validados.
4. **Avisar antes con promociones:** días antes, una promoción a todos: "Pronto validaremos la
   identidad de quienes piden viajes. Ten lista una foto de perfil tuya, de frente y con buena luz."
   Así llegan con la foto lista y hay menos rechazos.
5. **Lanzamiento escalonado:** liberar la versión de forma gradual (Google Play por porcentaje,
   App Store por fases) para que las revisiones lleguen en olas y no todas el mismo día.
6. **Momento de la versión mínima:** por defecto se sube con la regla en cuanto la versión está en
   las dos tiendas (RF-19). Si el usuario lo cambia al aprobar, puede esperar a que la lista baje;
   mientras tanto, quien no actualiza sigue pidiendo sin validar.

## Casos límite
- **Sin red al tocar Pedir:** si la app no conoce el estado, decide el servidor (RF-5).
- **Lo aprueban con "Detalle de la solicitud" abierto:** puede pedir en menos de 1 minuto sin
  perder lo elegido (RF-4, RF-7).
- **Viaje en curso o búsqueda abierta al instalar la versión nueva:** sigue hasta terminar (RF-3).
  Al terminar, para pedir otro necesita validarse.
- **Viaje programado creado antes de la versión nueva o antes de perder la validación:** sale a su
  hora como hoy (RF-3). Uno nuevo exige estar validado.
- **Viaje pendiente de calificar:** puede calificar aunque no esté validado.
- **App cerrada durante la captura o después de enviar:** como en la 002.
- **Permiso de cámara negado, sin cámara frontal, gafas, poca luz:** como en la 002.
- **Cuenta vieja con la foto de Google o Apple:** primero sube una foto a Ride (RF-9). La de Google
  no se puede comparar porque no se guarda en Ride.
- **Cuenta vieja sin foto:** la pone primero (RF-9).
- **Cambia la foto con una búsqueda abierta:** la búsqueda sigue; no puede pedir otra hasta la
  aprobación (RF-14, RF-15).
- **Cancela y quiere volver a pedir sin estar validado:** no puede; ve la alerta.
- **Rechazos repetidos y bloqueo:** como en la 002; el bloqueado va al chat de soporte.
- **Ningún administrador revisa:** sigue esperando. No se aprueba por tiempo.
- **Dos administradores a la vez:** vale la primera decisión.
- **Cuenta deshabilitada:** no cambia nada; aprobar no la habilita.
- **Elimina la cuenta y crea otra con el mismo Google o Apple:** cuenta nueva, sin validar, con 3
  intentos. Riesgo aceptado, como en la 002.
- **Conductor validado que pide como cliente:** pide sin más pasos (RF-21).
- **Conductor sin validar que pide como cliente:** no puede pedir; ve la alerta del cliente. Al
  validarse por el flujo de conductor, ya puede pedir también.
- **Cliente validado que se registra como conductor:** no repite las fotos; sigue pidiendo; para
  aceptar espera que el administrador apruebe su registro (RF-22, RF-24).
- **Le rechazan el registro de conductor por la placa:** la corrige y lo envía de nuevo, sin fotos
  ni gastar intento; sigue pidiendo (RF-24).
- **Cambia la foto con el registro de conductor pendiente:** queda sin validar, no puede pedir y el
  registro sale de la lista; se valida con fotos por la 002 (RF-24).
- **Cliente validado que vuelve a modo cliente sin terminar "Ser conductor":** sigue validado y
  pidiendo; no aparece nada en la lista del administrador.
- **Cliente con versión vieja:** hasta que sube la versión mínima pide como hoy si el servidor
  todavía no lo exige; después ve la actualización obligatoria (RF-19).
- **Versión vieja y servidor ya exigiéndolo:** si no ve la actualización obligatoria, su pedido
  falla con el error genérico de su versión.
- **Promociones y anuncios:** los sigue viendo; si una promoción lleva a pedir, al tocar Pedir ve
  la alerta.
- **Primera carrera gratis (003):** se aplica cuando el cliente ya está validado y pide; validarse
  no la gasta.
- **Cliente que nunca va a validarse:** usa el resto de la app, pero no pide.
- **Revisor de Apple que crea una cuenta nueva en vez de usar la dada:** no puede pedir hasta que un
  administrador lo apruebe; por eso las notas de revisión lo explican y dan la cuenta validada.

## Fuera de alcance
- Validar en cada viaje, a diario o por vencimiento.
- Comparación automática, prueba de vida o verificar cédula.
- Un interruptor del administrador para activar o apagar esta exigencia (decisión del usuario).
- Plazo de gracia o excepción para clientes con viajes anteriores.
- Lista de excepción de clientes, también para la revisión de las tiendas (RF-23).
- Rechazar por las fotos un registro de conductor sin fotos (RF-24); las dudas de identidad en ese
  caso van por soporte.
- Que el conductor vea la foto aprobada del cliente en vez de la que la app copia hoy a la
  solicitud. Hoy el cliente controla esa copia; propuesta para una spec aparte.
- Distintivo de "cliente verificado".
- Cambiar la validación del conductor (002), la comisión (001) o la primera carrera gratis (003).

## Dependencias
- **Spec 002, ya publicada (requisito previo):** esta spec sale en la versión siguiente y exige que
  la de la 001 y la 002 ya esté en las dos tiendas, con su fase previa en marcha: todos los
  conductores reciben, solo los validados aceptan y contraofertan, sin membresía. Reutiliza su
  flujo, sus pantallas, su revisión del administrador, sus funciones del servidor y su estado, que
  hoy exigen el rol de conductor y pasan a aceptar también al cliente. Cambia dos cosas de la 002:
  la aprobación de un cliente valida sin activar (RF-11), y el registro de conductor de una cuenta
  ya validada se aprueba sin fotos (RF-24). Lo demás de la 002 no cambia.
- **Spec 001:** la versión mínima requerida y el grupo de prueba de `config/comision.pruebas` no
  cambian por esta spec; la cuenta de cliente de prueba debe estar validada (RF-23). No depende de
  que la comisión esté activada: puede salir antes o después de "Activar comisión".
- **Spec 003:** se aplica después de la validación; no cambia.
- **Orden de publicación** (lo hace el usuario; empieza cuando la versión de la 001 y la 002 ya está
  en las dos tiendas):
  1. Funciones del servidor que aceptan al cliente (enviar, decidir, desbloquear, retirar, cuenta
     eliminada, cambio de foto y registro de conductor sin fotos), antes de enviar la versión a
     revisión: la versión nueva y el revisor de Apple las necesitan. No deben cambiar nada para los
     conductores con la versión de la 002.
  2. Validar por la app la cuenta de cliente de prueba (RF-23).
  3. Notas de revisión, política de privacidad y declaraciones de datos en las tiendas actualizadas.
  4. Enviar la versión nueva a las tiendas y liberarla (escalonada, si el usuario quiere).
  5. Con la versión disponible en las dos tiendas, a la vez (decisión por defecto): subir
     `minimum_required_version` y publicar la regla que exige la identidad validada para crear
     solicitudes. Nunca la regla antes de la versión mínima. Antes de este paso, solo la versión
     nueva lo exige.

## Datos afectados
- **Identidad:** una sola por cuenta, en el mismo lugar del servidor donde ya vive la del conductor
  (hoy `conductores_estado/{uid}`), con los mismos campos. Así una cuenta que es cliente y conductor
  tiene una sola validación (RF-21), y se reutilizan las funciones, las reglas de solo servidor y
  la lista del administrador sin copiar nada. Descartado: una colección nueva `clientes_estado`,
  porque la misma persona y la misma foto tendrían dos estados que pueden contradecirse, y habría
  que duplicar funciones y reglas. Se acepta que el nombre diga "conductores"; renombrarlo cambiaría
  la 001 y la 002. El plan confirma que guardar ahí un cliente no le dé nada de conductor (presencia,
  reparto, saldo, activación): aprobar a un cliente no marca la activación, y aceptar o
  contraofertar mira la activación, no solo la identidad (RF-11, RF-22).
- **Archivos:** las mismas carpetas de la 002 (`validaciones/{uid}/{envioId}/` y la de fotos
  aprobadas).
- **`usuarios`:** sin campos nuevos ni renombrados. La foto de perfil sigue donde está.
- **`solicitudes`:** mismas claves. Cambia que crear una exige la identidad validada.

## Requiere permiso expreso del usuario
Aprobar esta spec no lo autoriza; se pide en el plan, con el detalle.
1. **`firestore.rules`, creación de `solicitudes`:** exigir que la identidad de quien crea esté
   validada (para ahora y programada). Sin esta regla, una versión vieja o una app modificada pide
   sin validar y RF-1 no se cumple. Se publica en el paso 5 del orden, con la versión mínima.
2. **`firestore.rules` y `storage.rules`, si el plan lo necesita:** que el cliente lea su propio
   estado y suba sus capturas como el conductor. Hoy el dueño ya lee su estado y la carpeta de
   capturas es por uid; el plan confirma si hace falta tocar algo.
3. **Formato de `usuarios` y `solicitudes`:** no se prevé ningún cambio. Si el plan lo necesitara,
   se pregunta.
4. **`ios/Runner/Info.plist`:** el texto del permiso de cámara deja de decir "como conductor"
   (RF-16).
5. **Canal de notificación:** se prevé usar los de la 002; uno nuevo solo si no sirven.
6. **Dependencias:** ninguna nueva.
7. **Fuera del código, lo hace el usuario:** política de privacidad (fotos de los clientes, su
   revisión por administradores y los plazos de borrado), "Data safety" de Google Play y "App
   Privacy" de App Store (hoy dicen "solo conductores, no se recolecta de clientes"), notas de
   revisión de las tiendas, revisión del abogado y el orden de publicación.

## Riesgos por comprobar
- **Legal (abogado, antes de publicar):** lo mismo que la 002, ahora para todos los clientes: si
  estas fotos se consideran datos sensibles o biométricos en Colombia, el texto de autorización, si
  se puede exigir para pedir viajes y qué alternativa dar a quien no autorice, y los plazos.
- **Apple, Guideline 5.1.1:** exigir fotos de la cara para la función principal debe estar
  justificado por la seguridad del servicio y explicado antes de pedirlas (RF-16). Riesgo de
  rechazo si el revisor no puede pedir un viaje: lo cubre RF-23.
- **Google Play y App Store:** las declaraciones de datos cambian de "solo conductores" a
  "conductores y clientes".
- **Carga de revisión:** ver "Riesgo de salida". Es el riesgo principal de esta spec. Salir en la
  versión siguiente evita sumarlo al pico de los conductores, pero no lo elimina: todos los
  clientes que piden quedan pendientes el mismo día.
- **Salir antes de que termine el pico de la 002:** si la versión siguiente sale con muchos
  conductores aún pendientes, los dos picos se juntan igual. Conviene liberarla cuando la lista de
  conductores de la 002 esté casi vacía.
- **Cambio en la 002 ya publicada:** las funciones del paso 1 tocan las de la 002 en producción
  (aprobar sin activar a un cliente, registro sin fotos). Un error ahí afecta a los conductores; por
  eso CA-18 comprueba que con la versión de la 002 nada cambia.
- **Activación vs. identidad:** si en algún punto aceptar mirara solo la identidad validada, un
  cliente validado que cambia su rol a conductor aceptaría sin que nadie revise su vehículo. CA-12
  lo comprueba.
- **Clientes que se van:** algunos no querrán tomarse fotos y dejarán de usar la app.

## Criterios de finalización
- [ ] CA-1 (RF-1, RF-20): en las pruebas de reglas, una cuenta sin estado de identidad, sin validar,
      en revisión, rechazada o bloqueada no puede crear una solicitud, para ahora ni programada; una
      validada sí, y sus escrituras de hoy (cancelar, cambiar oferta, aceptar contraoferta, calificar)
      siguen permitidas en cualquier estado de identidad.
- [ ] CA-2 (RF-4, RF-5): en los cuatro estados, al tocar Pedir y "Pedir para más tarde" sale el
      diálogo de su estado con los textos de RF-4, no se crea nada y lo elegido se conserva; cada
      botón lleva a donde dice; si el servidor rechaza por la identidad, sale el mismo diálogo.
- [ ] CA-3 (RF-2, RF-6): sin validar, el cliente usa inicio, búsqueda, favoritos, historial, cuenta,
      soporte y promociones sin ninguna alerta; en Cuenta ve la fila con su estado.
- [ ] CA-4 (RF-3): un cliente con búsqueda abierta, viaje en curso o viaje programado que deja de
      estar validado termina el viaje, acepta contraofertas, cancela y califica con normalidad.
- [ ] CA-5 (RF-7, RF-11): el administrador aprueba a un cliente y este pide en menos de 1 minuto sin
      reiniciar la app; recibe el aviso "Ya puedes pedir viajes en Ride."; no queda activado como
      conductor.
- [ ] CA-6 (RF-8, RF-9): sin autorización no se toma ni envía ninguna captura; una cuenta con foto de
      Google o sin foto debe poner una antes; las capturas no ofrecen galería.
- [ ] CA-7 (RF-10, RF-12): el cliente aparece en la lista con la etiqueta "Cliente", el filtro
      funciona, la revisión no muestra vehículo ni placa, y rechazo, bloqueo, desbloqueo y primera
      decisión funcionan como en la 002.
- [ ] CA-8 (RF-13 a RF-15): un cliente validado ve el aviso antes de cambiar la foto; desistir no
      cambia nada; confirmar lo deja sin poder pedir hasta la aprobación; no puede cambiarla en un
      viaje en curso ni con un envío en revisión.
- [ ] CA-9 (RF-16): todos los textos de RF-16 salen como están escritos; ninguno habla de comisión,
      saldo, membresía o solicitudes de conductor.
- [ ] CA-10 (RF-17, RF-18): en las pruebas de reglas el cliente no escribe su estado ni lee sus
      capturas; las capturas se borran al decidir, al retirar la autorización y al eliminar la
      cuenta, y al eliminarla también la foto aprobada.
- [ ] CA-11 (RF-19): con la versión anterior, tras subir la versión mínima se ve la actualización
      obligatoria; sin ella y con la regla publicada, no puede crear una solicitud.
- [ ] CA-12 (RF-21, RF-22, RF-24): un conductor validado pide como cliente sin más pasos; un cliente
      validado que se registra como conductor no repite fotos ni ve "Tu identidad ya está
      validada", sigue pidiendo, aparece en la lista como "Conductor" sin capturas y, en las
      pruebas de funciones y reglas, no puede aceptar ni contraofertar hasta que el administrador
      aprueba su registro; rechazarlo por la placa no gasta intento; cambiar la foto en un modo lo
      deja sin validar en los dos y saca el registro de la lista.
- [ ] CA-13 (RF-23): la cuenta de cliente de prueba está validada y pide un viaje con la versión que
      se envía a revisión.
- [ ] CA-14: pantallas y diálogos revisados en teléfono pequeño, grande y tablet, con letra
      ampliada, en claro y oscuro.
- [ ] CA-15: flujo completo en Android y iPhone reales con cuentas de prueba: cliente sin validar
      toca Pedir, se valida, el administrador aprueba y pide; rechazo, bloqueo y cambio de foto.
- [ ] CA-16: el análisis y todas las pruebas de la app, las funciones y las reglas pasan.
- [ ] CA-17: política de privacidad, declaraciones de las tiendas y notas de revisión actualizadas,
      y el abogado revisó la autorización del cliente, antes de publicar.
- [ ] CA-18 (Dependencias): con las funciones nuevas publicadas y la versión de la 001 y la 002, un
      conductor se valida, lo rechazan, lo bloquean y lo aprueban (quedando activado) igual que
      antes.

## Preguntas abiertas
Ninguna. Las cinco se respondieron el 2026-12-22 (ver el recuadro del inicio). La de cuándo se
exige en el servidor queda con la decisión por defecto, que el usuario puede cambiar al aprobar.
