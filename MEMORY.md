# MEMORY.md — Ride

Memoria del proyecto entre sesiones. Máximo ~50 líneas: resume o elimina lo que ya no aporte.
Reglas y estructura → `AGENTS.md`. Aquí solo estado, decisiones y lecciones.

## Estado actual
- v1.0.12+77 en Google Play y App Store, con usuarios reales. Trabajo en rama `dev`.
- Inicio de la reestructuración hacia la guía oficial de Flutter (2026-12-13).
- Migración por feature (☐ pendiente · ◐ en curso · ☑ hecha):
  - ◐ 1. Autenticación + sesión persistente — plan: `docs/plans/auth-session-migration.md`
    (fases 0-3 ☑; falta verificación manual completa: Apple, modo avión, admin/conductor)
  - ☑ Inicio del cliente → `ui/client_home/` (probado en dispositivo 2026-12-14)
  - ☑ Búsqueda de lugar → `ui/location_search/` (una pantalla para "¿A dónde vamos?",
    "¿Dónde te recogemos?" y editar recogida/destino; probado 2026-12-14)
  - ◐ Mapa con pin → `ui/map_picker/` y "Detalle de la solicitud" → `ui/confirm_trip/`
    (2026-12-14; falta probar en dispositivo)
  - ◐ 2. Solicitud de viaje: "Buscando conductor" → `ui/trip_search/` (2026-12-14; falta
    probar en dispositivo). "Editar oferta" ya no es pantalla: reutiliza la modal de
    vehículo (`ui/core/widgets/vehicle_fare_sheet.dart`). Crear la
    solicitud → `CreateTripUseCase` (2026-12-16; falta probar). `confirmar_solicitud/` y
    `seleccion_destino/` ya no existen
  - ◐ Arranque (2026-12-15; falta probar en dispositivo): `main.dart`, splash, aviso de versión
    nueva, rutas y restauración del viaje (`ResolveStartupUseCase`, `routing/`, `ui/splash/`).
    `routes/` y `presentation/` ya no existen
  - ◐ 3. Presencia y despacho del conductor: inicio → `ui/driver_home/` (2026-12-15; rediseño
    "A" aplicado: mapa completo, hoja inferior y barra Inicio/Viajes/Comentarios/Cuenta;
    falta probar en dispositivo). Activar el
    servicio → `ui/driver_activation/` (2026-12-16; falta probar). `screens/` ya no existe
  - ◐ Viaje en curso → `ui/client_trip/`, `ui/driver_trip/` y `ui/trip_chat/` (2026-12-15,
    diseño "A"; chat, espera y ayuda probados por el usuario 2026-12-15). Confirmar antes
    de publicar: GPS del conductor con la pantalla apagada. Más tiempo de espera = mover
    `esperaIniciadaEn` (el cliente una vez: `esperaAmpliadaPorCliente`).
  - ◐ Fin del viaje → `ui/trip_summary/` (2026-12-15, diseño "B"; falta probar en
    dispositivo), con viaje pendiente, pausa por cancelaciones y promedio del cliente.
    Calificar es obligatorio para los dos; al conductor solo se le pide la última carrera.
    Falta publicar los índices `cliente.id`/`conductor.id + estado + completedAt`
    (`firestore:indexes`): sin ellos, con más de 20 viajes puede pedir uno viejo
  - GPS del viaje: en segundo plano solo hasta recoger al cliente; hacia el destino, solo
    con la app abierta (menos escrituras: van juntos). Se apaga al terminar o cancelar
    (decisión del usuario, 2026-12-15, confirmada 2026-12-19)
  - ◐ Llegada en vivo en la pantalla de bloqueo del cliente (2026-12-19, diseño A): Android
    listo (notificación de progreso de la app + `functions/llegada_en_vivo.js`, push cada
    30 s/100 m; falta probar en dispositivo y publicar la función). iPhone: Live Activity
    (`live_activities` 2.5.1: la 2.6 pide permission_handler 13). Dart, función e Info.plist
    listos; falta el target `RideLiveActivity` en Xcode y el App Group
    `group.com.taxiya.app.liveactivity` (los hace el usuario)
  - La bandeja de notificaciones se vacía al abrir la app (decisión del usuario, 2026-12-15)
  - ◐ Penalización del 10 % por cancelar en ruta (2026-12-15): la cobra
    `functions/penalizaciones.js`. Publicar primero funciones y reglas, después la app
  - ◐ Cuenta → `ui/account/` (2026-12-15, cliente y conductor; falta probar en
    dispositivo), con vehículos, registro de conductor, membresía, seguridad, ayuda y
    chat, notificaciones y eliminar cuenta. Sigue legacy: el panel
    admin y `SoporteChatService` (lo comparten). Eliminar cuenta solo borra el perfil:
    los viajes, reportes y fotos quedan (borrarlos necesita una función en el servidor)
  - ◐ 4. Historial → `ui/trip_history/`, `ui/driver_earnings/` y `ui/driver_comments/`
    (2026-12-15; falta probar en dispositivo). Los tres leen `TripRepository.watchCompleted`.
    El promedio del conductor se guarda una vez por pantalla: en vivo, el servidor contaría
    dos veces la calificación recién llegada
  - ◐ 5. Notificaciones, GPS y cierre de sesión → `data/services/{notifications,location,permissions,session}`
    (2026-12-16; falta probar en dispositivo: push con la app abierta, en segundo plano y cerrada;
    GPS con la pantalla apagada; cerrar sesión). Sigue legacy: `disponibilidad_conductores/`
  - ◐ 6. Panel de administrador → `ui/admin_*` (2026-12-16, diseño "B": mapa en vivo; falta
    probar en dispositivo): aprobar con comprobante, membresías y pagos, ficha del conductor.
    Publicar primero reglas (Firestore y Storage) y funciones, después la app. Bandeja
    (reportes, mensajes, sugerencias) → `ui/admin_inbox/` (2026-12-17; falta probar en
    dispositivo); `features/` ya no existe. Anuncios → `ui/admin_ads/` y promociones →
    `ui/admin_promotions/` (2026-12-17; falta probar en dispositivo). Estadísticas → `ui/admin_stats/` (2026-12-17;
    falta probar). Panel migrado completo.
    Pendiente del usuario: precio de la membresía (`activationPrice` = 1.000). Ideas sin
    hacer: 4 reportes con seguimiento, 5 viajes en vivo e historial, 6 SOS

## Decisiones (y por qué)
- Estructura = guía oficial de Flutter (`data/` por tipo, `ui/` por feature):
  `caracteristicas/` repetía repositorios por pantalla (historial ×4,
  `conductores_conectados` ×3, solicitud ×4).
- Migrar feature por feature, no de golpe: la app está en producción y un movimiento
  masivo rompe imports y ramas abiertas.
- Nombres en inglés; comentarios y textos en español.
- `CLAUDE.md` importa `AGENTS.md` en su primera línea: si existe `CLAUDE.md`, Claude Code no
  lee `AGENTS.md` por su cuenta.
- Ids de tienda (`com.taxiya.*`) y paquete Dart `taxi_app` se quedan: cambiarlos rompe
  Play Store, App Store y Firebase.

## Aprendizajes y errores a evitar
- Auth ya está en `data/` + `domain/` + `ui/auth/`; el arranque decide rol/perfil con
  `RestoreSessionUseCase`.
- Casos de uso dependen de repositorios (`data/repositories`), nunca de services ni de UI:
  así lo fija `arquitectura_capas_test`.
- Debug apunta a Firebase de producción: probar solo con cuentas de prueba.
- Hot reload no relee `env.json` / `--dart-define`: reinicio completo.

- No llamar `dispose()` de un `Command` en el `dispose()` del ViewModel: si la vista se
  cierra con el Command corriendo, su `notifyListeners` final revienta. Solo `removeListener`.
- `AppLifecycleState.resumed` llega también tras un `inactive` corto (diálogos,
  cortina, foco): refrescar datos solo si antes hubo `paused` (segundo plano real).
- Fotos de perfil (ImagePicker, cropper, ML Kit) siguen en `core/services/`: migrarlas
  a `data/services/` con la feature "fotos".
- Un `set()` de Firestore con `await` sin red no termina hasta que vuelve la conexión:
  no esperarlo si la UI queda en carga (pasaba en el inicio del cliente y del conductor),
  o ponerle `timeout` y darlo por hecho: queda guardado y sale después (calificación).
- Desconectado, el conductor no publica posición: el cliente lo vería disponible en el mapa.
- Inicio del cliente rediseñado (2026-12-14): sin mapa; pestañas Inicio, Servicios,
  Actividad (historial) y Cuenta (perfil + ayuda/seguridad/bandeja). Bienvenida solo la
  primera vez (`bienvenida_vista_$uid`); el recorrido sale solo si pide ayuda.
  Siguiente: funciones nuevas en Cuenta/perfil.

## Próximos pasos
- Cerrar auth: verificación manual del plan (Apple en iPhone, modo avión, admin, conductor).
- Siguiente:
  `disponibilidad_conductores/` y componentes compartidos (`widgets/`, tema).
