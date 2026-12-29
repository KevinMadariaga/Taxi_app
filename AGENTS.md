# AGENTS.md — Ride

App móvil de transporte bajo demanda (carro o moto) en Flutter para iOS y Android: el
**cliente** pide un viaje y sigue al conductor en el mapa en tiempo real, el **conductor**
recibe solicitudes, contraoferta y acepta, y un **administrador** gestiona usuarios,
activaciones y soporte. **Enfoque: producción** — publicada en Google Play y App Store con
usuarios reales. **Fase actual: reestructuración** del código hacia la arquitectura de la
guía oficial de Flutter, feature por feature (mover, renombrar, ajustar y eliminar).

Este archivo manda en estructura, arquitectura y forma de trabajar. `CLAUDE.md` es
referencia extendida (colecciones, auditorías, riesgos); si contradice a este, vale este.
El progreso de la reestructuración se lleva en `MEMORY.md`.

## Stack y estructura
- Flutter 3.44 / Dart ≥3.12. Android `com.taxiya.taxiapp`, iOS `com.taxiya.app`
  (**ids de tienda: no se cambian nunca**). Paquete Dart: `taxi_app`.
- Estado: `provider` + `ChangeNotifier`. Versiones reales de paquetes: `pubspec.lock`.
- Backend 100 % Firebase (`aplicacion-taxi-fd0a7`): Auth (Google, Apple, OTP),
  Firestore, Storage, FCM, Crashlytics, Remote Config, App Check. Cloud Functions Node 22
  en `functions/`. Reglas en `firestore.rules` / `storage.rules`, tests en `rules-tests/`.

### Estructura objetivo (guía oficial de Flutter, app Compass)
`data/` se organiza **por tipo** (compartido entre features); `ui/` **por feature**.

```
lib/
├── config/dependencies.dart        # MultiProvider: services, repositorios, casos de uso
├── data/
│   ├── services/                   # ÚNICO lugar que importa Firebase y plugins
│   │   └── <servicio>/<nombre>_service.dart
│   └── repositories/
│       └── <recurso>/
│           ├── <recurso>_repository.dart           # contrato abstracto
│           └── <recurso>_repository_firebase.dart  # implementación
├── domain/
│   ├── models/                     # inmutables, sin imports de Firebase
│   └── use_cases/                  # opcional (ver regla 3)
├── routing/                        # rutas, nombres de ruta, resolver de arranque
├── ui/
│   ├── core/{themes,widgets}/      # tema y widgets compartidos
│   └── <feature>/
│       ├── view_models/<feature>_view_model.dart
│       └── widgets/<feature>_screen.dart (+ widgets propios)
├── utils/{command,result,app_exception}.dart
└── main.dart
test/                               # espejo de lib/
testing/fakes/                      # Fake<Recurso>Repository reutilizables
```

#### Ya migrado (archivos reales)
```
lib/
├── config/dependencies.dart
├── data/
│   ├── services/
│   │   ├── startup/app_startup_service.dart            # Firebase, errores, mapas y permisos al arrancar
│   │   ├── functions/callable.dart                     # llamar a una función invocable y leer su error
│   │   ├── storage/photo_upload.dart                   # comprimir a WebP y subir (identidad y tarjeta)
│   │   ├── firestore_fields.dart                       # leer campos que pueden faltar (texto, números, fechas)
│   │   ├── auth/{firebase_auth,google_sign_in,apple_sign_in}_service.dart
│   │   ├── user/{user_firestore,profile_image_storage}_service.dart
│   │   ├── managed_user/managed_user_firestore_service.dart  # usuarios, del lado del administrador
│   │   ├── membership/membership_firestore_service.dart  # solo leer pagos_membresia (historial)
│   │   ├── admin_inbox/admin_inbox_service.dart        # reportes y sugerencias, y cuántos sin revisar
│   │   ├── admin_content/admin_content.dart            # subir imágenes del admin y sus mensajes de error
│   │   ├── ads/ads_firestore_service.dart              # anuncios del carrusel
│   │   ├── promotions/promotions_firestore_service.dart  # promociones: enviar, vistas y la pedida
│   │   ├── stats/stats_firestore_service.dart          # estadisticas_diarias (las escriben funciones)
│   │   ├── session/session_cache_service.dart          # SharedPreferences: rol, nombre y viaje en curso
│   │   ├── notifications/push_service.dart             # FCM: token, promociones y qué se muestra
│   │   ├── notifications/local_notifications_service.dart  # avisos que dibuja la app
│   │   ├── notifications/notification_inbox_service.dart   # lo que muestra la campana
│   │   ├── notifications/support_alerts_service.dart   # avisos de soporte con la app abierta
│   │   ├── notifications/shown_{events,requests}_store.dart  # para no repetir ni dejar avisos viejos
│   │   ├── permissions/permissions_service.dart        # ubicación, avisos y batería
│   │   ├── location/{driver_tracking,background_tracking}_service.dart  # GPS del viaje; apagar el servicio viejo
│   │   ├── location/mock_location_detector.dart        # GPS falso, solo se reporta
│   │   ├── location/device_location_service.dart       # GPS, geocoding
│   │   ├── place_search/{place_search,map_link}_service.dart   # Google Places y enlaces de mapas pegados
│   │   ├── favorite_places/favorite_places_firestore_service.dart  # usuarios/{uid}/favoritos
│   │   ├── recent_places/recent_places_service.dart    # últimos destinos en el teléfono
│   │   ├── route/route_service.dart                    # ruta por calles (Directions y OSRM)
│   │   ├── external/external_app_service.dart          # url_launcher
│   │   ├── app_update/app_update_service.dart          # ¿hay versión nueva? (tienda y Remote Config)
│   │   ├── app_info/app_info_service.dart              # versión instalada
│   │   ├── notification_settings/notification_settings_service.dart  # permiso y avisos elegidos
│   │   ├── support_chat/support_chat_service.dart      # chat con soporte, del usuario y del admin
│   │   ├── driver_presence/driver_presence_firestore_service.dart  # publicar posición
│   │   ├── trip/trip_firestore_service.dart            # viaje en curso y código de recogida
│   │   ├── trip/trip_route_cache_service.dart          # última ruta del viaje en el teléfono
│   │   ├── penalty/penalty_firestore_service.dart      # 10 % por cancelar en ruta
│   │   ├── driver_pause/driver_pause_firestore_service.dart    # pausa por cancelaciones
│   │   ├── client_rating/client_rating_firestore_service.dart  # promedio del cliente
│   │   ├── app_feedback/app_feedback_service.dart      # "¿Qué opinas de Ride?" (sugerencias)
│   │   ├── report/report_firestore_service.dart        # reportes
│   │   ├── trip_chat/trip_chat_firestore_service.dart  # solicitudes/{id}/mensajes
│   │   ├── trip_request/{trip_request,driver_request}_firestore_service.dart  # lado cliente / lado conductor (aceptar y contraofertar: funciones)
│   │   ├── driver_status/driver_status_firestore_service.dart  # conductores_estado y config/comision
│   │   ├── wallet/wallet_service.dart                  # saldo, movimientos, recargas Wompi y ajustes
│   │   ├── identity/identity_service.dart              # validar identidad: capturas, envío y decisión
│   │   └── vehicle_card/vehicle_card_service.dart      # subir la tarjeta de propiedad y enviarla (tarjetaEnviar)
│   └── repositories/
│       ├── auth/auth_repository{,_firebase}.dart
│       ├── user/user_repository{,_firebase}.dart
│       ├── managed_user/managed_user_repository{,_firebase}.dart  # usuarios, para el administrador
│       ├── membership/membership_repository{,_firebase}.dart
│       ├── admin_inbox/admin_inbox_repository{,_firebase}.dart
│       ├── ads/ads_repository{,_firebase}.dart
│       ├── promotions/promotions_repository{,_firebase}.dart
│       ├── stats/stats_repository{,_firebase}.dart
│       ├── session/session_repository{,_local}.dart     # _local: no usa Firebase
│       ├── location/location_repository{,_device}.dart
│       ├── recent_places/recent_places_repository{,_local}.dart  # historial local (pantalla de recogida)
│       ├── place_search/place_search_repository{,_firebase}.dart    # Places + guardadas
│       ├── external_apps/external_apps_repository{,_device}.dart
│       ├── app_info/app_info_repository{,_device}.dart
│       ├── app_update/app_update_repository{,_device}.dart
│       ├── notification_settings/notification_settings_repository{,_device}.dart
│       ├── support_chat/support_chat_repository{,_firebase}.dart
│       ├── favorite_places/favorite_places_repository{,_firebase}.dart
│       ├── route/route_repository{,_firebase}.dart         # ruta por calles
│       ├── trip_request/trip_request_repository{,_firebase}.dart  # crear, seguir, ofertas, cancelar; conductor: abiertas, aceptar, contraofertar
│       ├── trip/trip_repository{,_firebase}.dart         # viaje en curso: seguir, llegada, código, terminar, cancelar
│       ├── trip_cache/trip_cache_repository{,_local}.dart  # reabrir el viaje si se cierra la app
│       ├── trip_chat/trip_chat_repository{,_firebase}.dart
│       ├── penalty/penalty_repository{,_firebase}.dart    # penalización pendiente
│       ├── driver_pause/driver_pause_repository{,_firebase}.dart
│       ├── client_rating/client_rating_repository{,_firebase}.dart
│       ├── app_feedback/app_feedback_repository{,_firebase}.dart
│       ├── report/report_repository{,_firebase}.dart      # problemas con el conductor
│       ├── driver_tracking/driver_tracking_repository{,_device}.dart  # GPS del conductor en el viaje
│       ├── driver_presence/driver_presence_repository{,_legacy}.dart  # conductores_conectados
│       ├── trip_alerts/trip_alerts_repository{,_local}.dart  # avisos locales del viaje
│       ├── driver_status/driver_status_repository{,_firebase}.dart  # puede recibir/aceptar, activar comisión
│       ├── wallet/wallet_repository{,_firebase}.dart      # saldo prepago y recargas
│       └── identity/identity_repository{,_firebase}.dart  # validación de identidad del conductor
├── domain/
│   ├── models/{trip_history,app_user,auth_identity,auth_flow_result,user_snapshot,
│   │           startup_session,resumed_trip,app_update,auth_cancelled_exception,
│   │           coordinates,favorite_place,recent_place,place_suggestion,
│   │           route_info,trip_stop,trip_draft,trip_client,fare_rules,create_trip_outcome,
│   │           trip_search,connected_driver,driver_profile,
│   │           open_trip_request,driver_request_exceptions,
│   │           account_profile,inbox_notification,profile_changes,vehicle,notification_topic,
│   │           managed_user,membership_payment,live_trip,admin_profile,
│   │           trip,pending_trip,driver_pause,client_rating,penalty,pickup_code,waiting_countdown,server_clock,chat_message,
│   │           payment_accounts,trip_report,app_suggestion,support_chat_summary,
│   │           ad,promotion,day_stats,driver_status,wallet_movement,recharge,identity_review,
│   │           vehicle_card}.dart
│   └── use_cases/{sign_in,complete_profile,restore_session,resolve_startup,update_profile,create_trip}_use_case.dart
├── ui/
│   ├── core/completed_trips_view_model.dart  # base de historial, ganancias y comentarios
│   ├── core/trip_metrics.dart                # tiempo de llegada y Coordinates ↔ LatLng
│   ├── core/membership_text.dart             # "30 días", "hace 2 h" (pagos de membresía viejos)
│   ├── core/client_ratings.dart              # promedios de clientes leídos en la sesión
│   ├── core/widgets/paged_list.dart          # lista de 10 en 10 (panel del administrador)
│   ├── core/widgets/verified_badge.dart     # insignia azul de identidad validada
│   ├── core/widgets/client_rating_badge.dart # "★ 4.8 (12)" o "Nuevo"
│   ├── core/trip_route_math.dart             # distancias y avance sobre la ruta
│   ├── core/vehicle_form.dart                # revisar los datos y elegir la foto de un vehículo
│   ├── core/widgets/vehicle_form_fields.dart # formulario del vehículo (registro y Mis vehículos)
│   ├── core/widgets/chat_widgets.dart        # burbuja y cuadro de escribir, viaje y soporte
│   ├── core/widgets/stars.dart               # estrellas, solo para mostrar
│   ├── core/widgets/completed_trips_body.dart # carga, error y vacío de esas tres pantallas
│   ├── core/widgets/load_error.dart          # no se pudo cargar + Reintentar
│   ├── core/widgets/app_button.dart          # botón de Ride para pantallas nuevas
│   ├── core/widgets/map_button_colors.dart   # botones sobre un mapa, claro y oscuro
│   ├── core/widgets/dialog_actions.dart      # las dos acciones de un diálogo
│   ├── core/widgets/fare_field.dart          # campo del valor en pesos (modales de oferta)
│   ├── core/widgets/trip_map.dart            # mapa en vivo del viaje, cliente y conductor
│   ├── core/widgets/trip_layout.dart         # pantalla del viaje: mapa, tiempo arriba y hoja
│   ├── core/widgets/trip_details_sheet.dart  # detalles del viaje, cliente y conductor
│   ├── core/widgets/waiting_sheet.dart       # espera en la recogida, cliente y conductor
│   ├── core/widgets/payment_method_sheet.dart # con qué se paga, al pedir y durante el viaje
│   ├── core/widgets/party_avatar.dart        # foto o iniciales del cliente o conductor
│   ├── core/widgets/reason_tile.dart         # motivo que se marca (reporte, terminar en otro lugar)
│   ├── core/widgets/cancel_trip_sheet.dart   # motivo y confirmación de cancelar el viaje
│   ├── core/widgets/pending_rating_dialog.dart # no olvides calificar tu última carrera
│   ├── core/widgets/penalty_notice.dart      # aviso y nota de la penalización
│   ├── core/widgets/sos_button.dart          # llamar al 123
│   ├── core/promotion_listener_view_model.dart # qué promoción mostrar en el inicio
│   ├── core/ads_carousel_view_model.dart     # anuncios vigentes para quien mira
│   ├── core/widgets/{ads_carousel,ad_detail}.dart  # carrusel de anuncios y su ventana
│   ├── core/widgets/audience_picker.dart     # clientes, conductores o todos
│   ├── core/widgets/{ad_card,promotion_popup,promotion_listener}.dart  # anuncio, ventana y escucha de promociones
│   ├── core/widgets/hint_balloon.dart        # globo de ayuda con punta (recogida, medios de pago)
│   ├── core/widgets/leg_camera.dart          # cámara mirando del vehículo a su destino
│   ├── core/widgets/vehicle_fare_sheet.dart  # carro/moto + valor (detalle y editar oferta)
│   ├── splash/                               # marca mientras se decide con qué pantalla abre
│   │   ├── view_models/splash_view_model.dart
│   │   └── widgets/splash_screen.dart
│   ├── app_update/                           # aviso de versión nueva, al arrancar y al volver
│   │   ├── view_models/app_update_view_model.dart
│   │   └── widgets/{app_update_gate,update_available_dialog,mandatory_update_screen}.dart
│   ├── startup_error/widgets/startup_error_app.dart  # Firebase no pudo iniciar
│   ├── auth/
│   │   ├── login/
│   │   │   ├── view_models/login_view_model.dart
│   │   │   └── widgets/{login_screen,social_sign_in_button,login_error_banner}.dart
│   │   ├── complete_profile/
│   │   │   ├── view_models/{complete_profile_view_model,profile_form_validator}.dart
│   │   │   └── widgets/{complete_profile_screen,avatar_picker,profile_text_field,
│   │   │                step_progress,step_header,photo_tips,shake}.dart
│   │   └── account_disabled/
│   │       ├── view_models/account_disabled_view_model.dart
│   │       └── widgets/account_disabled_screen.dart
│   ├── map_picker/                           # elegir un punto moviendo el mapa bajo un pin
│   │   ├── view_models/map_picker_view_model.dart
│   │   └── widgets/map_picker_screen.dart
│   ├── confirm_trip/                         # "Detalle de la solicitud"
│   │   ├── view_models/confirm_trip_view_model.dart
│   │   └── widgets/{confirm_trip_screen,confirm_trip_submit_bar,route_map_card,
│   │                route_stops_card,trip_options_row,
│   │                comment_sheet,vehicle_type_sheet,identity_required_dialog}.dart
│   ├── trip_search/                          # "Buscando conductor"
│   │   ├── view_models/trip_search_view_model.dart
│   │   └── widgets/{trip_search_screen,trip_search_map,driver_glides,search_status_panel,
│   │                change_offer_dialog,counteroffers_dialog}.dart
│   ├── location_search/                      # buscar lugar: destino, recogida, editar
│   │   ├── view_models/location_search_view_model.dart
│   │   └── widgets/{location_search_screen,destination_panel,favorite_name_dialog}.dart
│   ├── driver_home/                          # inicio del conductor
│   │   ├── view_models/{driver_home,driver_pause}_view_model.dart
│   │   └── widgets/{driver_home_screen,driver_home_navigation,driver_home_dialogs,
│   │                driver_header,driver_idle_map,driver_sheet,sonar_wave,price_tag_icon,price_tag_layout,
│   │                home_entry_cover,driver_pause_overlay,
│   │                incoming_requests_list,driver_bottom_bar,request_preview_card,
│   │                request_preview_map,counteroffer_sheet}.dart
│   ├── account/                              # pestaña Cuenta y Ajustes, cliente y conductor
│   │   ├── view_models/{account,edit_profile,payment_accounts,settings,notifications,delete_account}_view_model.dart
│   │   └── widgets/{account_screen,account_navigation,account_options,account_header,
│   │                identity_card,driver_info_screen,payment_accounts_screen,profile_fields,
│   │                profile_info_screen,edit_profile_screen,
│   │                settings_screen,notifications_screen,delete_account_screen,
│   │                legal_documents_screen}.dart
│   ├── admin_home/                           # panel del administrador: mapa en vivo y pendientes
│   │   ├── view_models/admin_home_view_model.dart
│   │   └── widgets/{admin_home_screen,admin_live_view,admin_map,pending_list,
│   │                request_sheet,admin_more_view,admin_navigation}.dart
│   ├── admin_users/                          # conductores y clientes
│   │   ├── view_models/admin_users_view_model.dart
│   │   └── widgets/{admin_users_view,managed_user_tile,client_sheet}.dart
│   ├── admin_driver/                         # ficha del conductor: validación, saldo, recargas, ajuste y pagos viejos
│   │   ├── view_models/admin_driver_view_model.dart
│   │   └── widgets/{admin_driver_screen,validation_section,driver_account_section,
│   │                payment_tile}.dart
│   ├── admin_identity/                       # revisar identidad, registros y tarjetas de propiedad
│   │   ├── view_models/admin_identity_view_model.dart
│   │   └── widgets/{admin_identity_list_view,admin_identity_review_screen,
│   │                admin_vehicle_review_screen}.dart
│   ├── admin_inbox/                          # reportes, mensajes de soporte y sugerencias
│   │   ├── view_models/{admin_inbox,admin_chat}_view_model.dart
│   │   └── widgets/{admin_inbox_screen,admin_chat_screen,inbox_tile}.dart
│   ├── admin_settings/                       # cuenta, cerrar sesión y "Activar comisión"
│   │   ├── view_models/admin_settings_view_model.dart
│   │   └── widgets/admin_settings_screen.dart
│   ├── admin_stats/                          # estadísticas de solicitudes por día y hora
│   │   ├── view_models/admin_stats_view_model.dart
│   │   └── widgets/{admin_stats_screen,stats_charts}.dart
│   ├── admin_ads/                            # anuncios del inicio del cliente
│   │   ├── view_models/{admin_ads,ad_editor}_view_model.dart
│   │   └── widgets/{admin_ads_screen,ad_editor_screen}.dart
│   ├── admin_promotions/                     # promociones: enviadas, detalle y crear
│   │   ├── view_models/{admin_promotions,promotion_editor}_view_model.dart
│   │   └── widgets/{admin_promotions_screen,promotion_editor_screen}.dart
│   ├── admin_message/                        # mensaje libre a todos, a un grupo o a los elegidos
│   │   ├── view_models/admin_message_view_model.dart
│   │   └── widgets/{admin_message_screen,message_recipients_screen,testers_field}.dart
│   ├── vehicles/                             # Mis vehículos del conductor
│   │   ├── view_models/vehicles_view_model.dart
│   │   └── widgets/vehicles_screen.dart
│   ├── driver_wallet/                        # saldo del conductor y recargas
│   │   ├── view_models/driver_wallet_view_model.dart
│   │   └── widgets/{driver_wallet_screen,driver_movements_screen,movement_detail_sheet,
│   │                wallet_movement_tile}.dart
│   ├── identity_validation/                  # validar identidad, cliente y conductor (cámara)
│   │   ├── view_models/identity_validation_view_model.dart
│   │   └── widgets/{identity_validation_screen,identity_status_banner}.dart
│   ├── driver_registration/                  # "Ser conductor"
│   │   ├── view_models/driver_registration_view_model.dart
│   │   └── widgets/driver_registration_screen.dart
│   ├── vehicle_card/                         # fotos de la tarjeta de propiedad (frente y reverso)
│   │   ├── view_models/vehicle_card_view_model.dart
│   │   └── widgets/vehicle_card_screen.dart
│   ├── safety/                               # seguridad y contactos de emergencia
│   │   ├── view_models/safety_view_model.dart
│   │   └── widgets/safety_screen.dart
│   ├── support/                              # ayuda y chat con soporte
│   │   ├── view_models/support_chat_view_model.dart
│   │   └── widgets/{help_screen,faqs,support_chat_screen}.dart
│   ├── trip_chat/                            # chat del viaje, cliente y conductor
│   │   ├── view_models/trip_chat_view_model.dart
│   │   └── widgets/{trip_chat_screen,chat_shortcut}.dart
│   ├── trip_summary/                         # fin del viaje y calificación, cliente y conductor
│   │   ├── view_models/trip_summary_view_model.dart
│   │   └── widgets/{trip_summary_screen,trip_summary_header,star_rating,app_feedback_sheet}.dart
│   ├── trip_history/                         # historial de viajes, cliente y conductor
│   │   ├── view_models/trip_history_view_model.dart
│   │   └── widgets/{trip_history_screen,trip_history_card}.dart
│   ├── driver_earnings/                      # "Mis ganancias"
│   │   ├── view_models/driver_earnings_view_model.dart
│   │   └── widgets/{driver_earnings_screen,earnings_charts}.dart
│   ├── driver_comments/                      # comentarios de los pasajeros
│   │   ├── view_models/driver_comments_view_model.dart
│   │   └── widgets/driver_comments_screen.dart
│   ├── client_trip/                          # viaje en curso del cliente
│   │   ├── view_models/{client_trip_view_model,driver_movement,driver_report_view_model}.dart
│   │   └── widgets/{client_trip_screen,client_trip_card,driver_vehicle_info,
│   │                pickup_code_banner,trip_help_sheet,trip_status_screen,
│   │                driver_report_screen}.dart
│   ├── driver_trip/                          # viaje en curso del conductor
│   │   ├── view_models/{driver_trip_view_model,driver_leg,pickup_wait,trip_simulation}.dart
│   │   └── widgets/{driver_trip_screen,driver_trip_card,client_header,trip_confirm_sheets,
│   │                pickup_code_sheet}.dart
│   └── client_home/                          # inicio del cliente
│       ├── view_models/client_home_view_model.dart
│       └── widgets/{client_home_screen,client_home_navigation,home_header,
│                    destination_search_box,favorites_section,
│                    for_you_section,services_tab,ride_services,
│                    home_bottom_nav_bar,advertise_business,
│                    welcome_dialog,pending_trip_banner,identity_note}.dart
├── routing/
│   ├── app_routes.dart                        # rutas con nombre (los nombres: core/constants/rutas_app.dart)
│   ├── startup_screen.dart                    # con qué pantalla abre la app
│   └── notification_tap_handler.dart          # a qué pantalla va cada notificación
├── main.dart                                  # arrancar y armar la app
└── utils/{command,result,app_exception,colombia_time,phone,contact_links}.dart
test/domain/  test/data/  test/ui/{admin,admin_inbox,admin_ads,admin_promotions,admin_stats,admin_identity,core,driver_wallet,identity_validation,trip_history,driver_earnings,driver_comments,splash,startup_error,trip_summary,auth,account,vehicles,driver_registration,vehicle_card,safety,support,client_home,driver_home,location_search,map_picker,confirm_trip,trip_search,client_trip,driver_trip,trip_chat}/  test/utils/
testing/fakes/fake_create_trip_use_case.dart
testing/fakes/functions_error.dart              # error de una función invocable, para los fakes
testing/fakes/fake_{admin_inbox,ads,promotions,stats,managed_user,membership,app_update,app_feedback,client_rating,driver_pause,app_info,notification_settings,support_chat,auth,user,session,location,favorite_places,recent_places,place_search,
                external_apps,route,driver_tracking,report,trip,trip_cache,trip_chat,trip_request,driver_presence,trip_alerts,
                driver_status,wallet,identity}_repository.dart
```
Auth migrada (plan: `docs/plans/auth-session-migration.md`). Con qué abre la app lo
decide `ResolveStartupUseCase` (sesión, rol, perfil y viaje en curso) y `routing/startup_screen.dart`
lo pasa a pantalla.

Flujo: Firebase → `data/services` → `data/repositories` → (`domain/use_cases`) →
`ui/<feature>/view_models` → `ui/<feature>/widgets`. Nunca al revés ni saltando capas.

**Legacy** (sigue en producción, se vacía feature por feature): `caracteristicas/`,
`core/`, `widgets/`. No se agrega nada nuevo ahí. Este árbol se amplía con cada
feature migrada (carpetas y archivos reales).

## Comandos
- `make run`: desarrollo (= `flutter run --dart-define-from-file=env.json`). VS Code: config "Ride".
- `make build-android` / `make build-ios` / `make build-ipa`: release ofuscado; luego `make upload-symbols`.
- `flutter analyze` · `flutter test` · `cd functions && npm test` (y `npm run test:emulador`:
  dos aceptaciones a la vez; no corre en la CI) · `cd rules-tests && npm test`
  (estos dos necesitan el emulador: Java 21 + firebase-tools).
- `env.json`: copiar de `env.json.example` (no está en git). **Un release sin él sale con la
  key del mapa estático vacía y solo se arregla publicando otra versión.**
- Los `--dart-define` no se recargan con hot reload: reinicio completo.

## Convenciones
- **Idioma:** carpetas, archivos, clases, métodos y variables **en inglés**
  (`snake_case` archivos, `PascalCase` clases, `camelCase` miembros). Comentarios,
  documentación, textos de interfaz, logs y commits **en español**. El legacy en español
  se renombra solo al migrarlo.
- Lints: `flutter_lints`. Comentar solo el *por qué* cuando no sea obvio.
- Responsive con `flutter_screenutil` (base 390×844: `.w`, `.h`, `.sp`); cada cambio de UI
  debe verse bien en teléfono pequeño, grande y tablet, y en modo oscuro.

### Reglas de pantallas (obligatorias en toda pantalla nueva o modificada)
Se revisan en **cada** cambio de UI antes de darlo por terminado:
1. **Responsiva:** se acomoda a teléfono pequeño, grande y tablet sin cortes ni overflow.
2. **Contenido centrado:** en pantallas anchas el contenido va centrado con ancho máximo
   (`Center` + `ConstrainedBox`), no estirado de borde a borde.
3. **Teclado sin romper la pantalla:** al abrir el teclado no hay overflow ni la pantalla
   se alza: el contenido va anclado arriba y no sube ni se desplaza. El campo con foco
   sigue visible (solo se desplaza el área con scroll si el teclado lo tapa) y los botones
   fijos de abajo no suben pegados al teclado: se ocultan mientras está abierto y se
   continúa con la acción del teclado ("Siguiente"/"Listo").
4. **Estilo de Ride, no el de Material por defecto:** colores de `AppColores` y
   `context.palette` (nunca colores sueltos ni los morados/teal por defecto), botones con
   `ui/core/widgets/app_button.dart`, radios de 16, títulos en `w800`, y modo claro y
   oscuro, según el "Estándar visual" de abajo. Las
   pantallas de terceros que se pueden configurar (recortar foto, selectores) también se
   ajustan a esos colores. Referencia visual: `ui/auth/complete_profile/`.
5. **Barra de estado del color de la pantalla:** la franja de la hora y las notificaciones
   nunca sale en el amarillo de marca. El `AppBarTheme` de la app es amarillo: en pantallas
   nuevas usar `appBarNeutra` (`widgets/ajustes_ui.dart`) en vez de un `AppBar` suelto, y
   en pantallas sin AppBar envolver en `AnnotatedRegion<SystemUiOverlayStyle>` con el
   color de fondo (no `SystemChrome.setSystemUIOverlayStyle`: no se reaplica al volver
   de otra pantalla). Íconos oscuros en claro, claros en oscuro.
6. **Sin huecos arriba:** sin AppBar, el contenido empieza pegado a la barra de estado
   (solo `SafeArea`); revisar que botones de 48 px no agreguen espacio de más. Para
   centrar con ancho máximo usar `Align(alignment: Alignment.topCenter)`, no `Center`:
   con poco contenido `Center` también lo centra en vertical y deja un hueco arriba.
7. **Botones visibles en claro y en oscuro:** ningún botón puede confundirse con lo que
   tiene detrás. En oscuro, `palette.surface` es casi igual al mapa y a las hojas: los
   botones sobre un mapa usan `mapButtonColors` (`ui/core/widgets/map_button_colors.dart`)
   y los demás `AppButton`, que ya se adapta. Texto e ícono con contraste mínimo de 4,5:1
   sobre el botón, y el botón (relleno o borde) de 3:1 sobre su fondo en oscuro.
   Revisar cada botón en los dos modos.
8. Verificar en dispositivo real abriendo y cerrando el teclado en cada campo.
9. **Estándar visual:** botones, modales y cuadros de texto siguen "Negro y ámbar, forma
   Suave" (sección siguiente). No se inventan variantes por pantalla.

### Estándar visual: Negro y ámbar, forma Suave (obligatorio en pantallas nuevas)
Elegido el 2026-12-15. Manda sobre el estilo de las pantallas que aún no se han ajustado:
no copiar de ellas el botón naranja con texto negro. Los colores están en
`core/theme/control_colors.dart` y el tema ya los aplica: un botón de Material sin estilo
propio sale bien (peligro y WhatsApp: `dangerButtonStyle`, `whatsAppButtonStyle`). En
pantallas nuevas se usan los widgets de `ui/core/widgets/`; si uno todavía no cumple el estándar, se ajusta el widget compartido
(avisando antes), no se crea una copia en la pantalla.

**Botones** (radio 16; texto `w800`)

| Tipo | Claro | Oscuro |
|---|---|---|
| Principal | fondo `#101418`, texto blanco, ícono ámbar | fondo `#2B3138`, texto blanco, ícono y borde de 2 ámbar |
| Secundario | fondo blanco, borde de 1,5 `#878E98`, texto negro | fondo `#333941`, borde `#8B93A0`, texto claro |
| Peligro (no se deshace) | fondo `#D32F2F`, texto blanco | igual |
| Peligro secundario | borde y texto `#B3261E` | borde y texto `#FF8A84` |
| WhatsApp | fondo `#15803D`, texto blanco | igual |
| Solo texto | `#101418`, o `#A85600` si es un enlace | `#F2F3F5`, o ámbar si es un enlace |
| Bloqueado | fondo `#E2E5EA`, texto `#5C6570` | fondo `#2E343B`, texto `#9098A3` |

- Altos: 54 el normal, 48 en modales con dos botones, 44 el compacto. Nunca menos de 44.
- Un solo botón principal por pantalla o modal. El rojo solo para lo que no se puede
  deshacer y para emergencias; "Aprobar", "Ya llegué" o "Enviar reporte" van en principal.
- Opciones para elegir (valores sugeridos): alto 44, radio 12; la elegida, con los colores
  del botón principal.
- Ámbar = `AppColores.primary` (`#FFAD3B`): solo íconos, bordes en oscuro y detalles.
  Nunca texto blanco sobre ámbar ni texto ámbar sobre fondo claro (no se leen).
- Google y Apple conservan sus colores.

**Cuadros de texto** (radio 16; alto 54; borde de 1,5 `#878E98` claro / `#8B93A0` oscuro)
- El ancho es el del dato, no el de la pantalla: valor en pesos, días, placa, celular y
  códigos van en cuadros cortos. Ancho completo solo para nombres, búsquedas, mensajes y
  textos largos.
- Valor en pesos: cuadro compacto centrado, alto 64, número de 32 `w800`, `$` más pequeño
  en gris, con el título centrado encima. Crece con el número y no se corta.
- Código de verificación: una casilla de 60×64 por dígito.
- Con foco: borde de 2, negro en claro y ámbar en oscuro, con halo ámbar suave.
- Error: borde de 2 y mensaje con ícono debajo, en `#C62828` claro / `#FF8A84` oscuro.
- El título va encima del cuadro, no solo como texto de ejemplo dentro.

**Modales:** diálogos con radio 24 y hojas inferiores con radio 28 arriba y agarradera;
título de 19-20 `w800` centrado; dos acciones cortas van lado a lado (secundario a la
izquierda, principal o peligro a la derecha) y, si el texto no cabe, apiladas con la
principal arriba.

**Textos grandes:** con la letra del sistema ampliada los cuadros de texto crecen y el texto
de los botones se ajusta al botón; nada se corta.

### Reglas de arquitectura (obligatorias)
1. Todo archivo nuevo o migrado va en su carpeta de la estructura objetivo.
2. Solo `data/services/` importa Firebase (`cloud_firestore`, `firebase_auth`,
   `firebase_storage`, `firebase_messaging`) y plugins (`google_sign_in`,
   `sign_in_with_apple`, `geolocator`…). Lo verifica `test/arquitectura_capas_test.dart`.
3. Caso de uso **solo si** combina 2+ repositorios, la lógica es compleja o lo usan 2+
   ViewModels. Si no, el ViewModel llama al repositorio abstracto.
4. Un repositorio **por recurso, no por pantalla**. Antes de crear uno, buscar en
   `data/repositories/`.
5. El ViewModel recibe **interfaces** por constructor, expone estado y `Command`s, sin
   lógica de negocio. La View solo habla con su ViewModel.
6. Tiempo real = `Stream` desde el repositorio; el ViewModel cancela en `dispose()`.
7. Acciones que escriben (iniciar sesión, aceptar, cancelar…) = `Command` que devuelve
   `Result`; nada de `throw` hacia la UI.
8. Modelos de `domain/models/` inmutables (`final`, `const`, `copyWith`).

## Datos
- `usuarios/{uid}`: perfil de cliente, conductor **y** admin; el rol lo decide
  `usuarios/{uid}.rol`. `solicitudes`: viajes (`estado`, `cliente{}`, `conductor{}`,
  `tarifa{}`, `destino{}`). `conductores_conectados/{uid}`: posición en vivo del conductor.
- Esquema de `solicitudes` denormalizado (origen ×3, precio ×4): al leer, probar todas las
  variantes; al escribir, no cambiar claves. Contrato fijado en
  `test/esquema_solicitud_contrato_test.dart`.
- Versiones viejas de la app siguen leyendo y escribiendo lo mismo: un campo nuevo se
  agrega sin quitar el viejo.
- Campos con espacios: `'fecha de terminacion'`, `'fecha de aceptacion conductor'`.
- Sin Point-in-Time Recovery y con borrados duros: un dato borrado no se recupera.

## Reestructuración y Firebase (fácil equivocarse)
- Mover o renombrar un archivo **no** puede cambiar nombres de colecciones, campos,
  canales de notificación, claves de `SharedPreferences` ni nombres de ruta: los usan
  apps ya instaladas y el backend.
- Estados de solicitud siempre con `SolicitudEstado.normalize()`
  (`lib/core/constants/solicitud_estado.dart`); los valores llevan **espacio**
  (`en camino`), no guion bajo.
- `conductores` no es el perfil del conductor (legacy, solo lectura).
  `usuarios/{uid}.ubicacion` ya no se escribe (2026-12-17: nadie la leía; solo versiones
  viejas del inicio del cliente). La del conductor vive en `conductores_conectados/{uid}`.
- `solicitudes/{id}.conductor.nombre` es copia congelada al aceptar: el cliente no puede
  leer el `usuarios/` de otro.
- Un usuario no puede autoasignarse `rol: admin` (lo impiden las reglas).
  `usuarios/{uid}.deshabilitado` solo bloquea navegación, no es seguridad.
- Handler FCM en background: top-level con `@pragma('vm:entry-point')`; no llamar
  `Firebase.initializeApp` ahí salvo que use Firestore (corta listeners en Android).
- Canales de notificación: deben coincidir `lib/core/constants/canales_notificacion.dart`
  y `canalPara` (`functions/notificaciones.js`). Un canal creado no se modifica: id nuevo (`_v2`).
- Sign in with Apple y Google dependen del bundle id / SHA-1 registrados en Firebase y en
  las consolas: no tocar configuración nativa (`ios/`, `android/`) al migrar auth.

## Forma de trabajar
- Haz solo lo que se pide: no añadas funcionalidades por tu cuenta.
- **Alcance estricto:** modifica solo los archivos de la tarea en curso. Permitido fuera de
  eso, lo mínimo: actualizar imports de archivos movidos, registrar en
  `config/dependencies.dart` y rutas en `routing/`. Cualquier otro archivo: preguntar.
- **Migración por feature:** auditar → proponer (archivos origen → destino) → aprobar →
  mover/renombrar/ajustar → borrar los originales en el mismo cambio (sin copias
  paralelas) → `flutter analyze` y `flutter test` en verde → anotar en `MEMORY.md` y
  ampliar el árbol de "Estructura objetivo".
- Mostrar el plan antes de mover o eliminar archivos.
- Antes de usar una API de Flutter, Firebase o un paquete: versión en `pubspec.lock` y
  documentación actual (Context7).
- Al terminar, resume qué cambiaste y cualquier decisión a revisar.

## Límites
- ✅ Siempre: revisar las "Reglas de pantallas" en todo cambio de UI; `flutter analyze` limpio y `flutter test` en verde; un test por fix o feature;
  tests de `functions/` o `rules-tests/` si se tocaron; trabajar en la rama `dev`.
- ⚠️ Pregunta antes: eliminar archivos; dependencias nuevas o cambios de versión;
  `firestore.rules` / `storage.rules`; formato de `solicitudes` o `usuarios`; canales de
  notificación nuevos; tocar archivos fuera de la tarea; commits (español, Conventional Commits).
- 🚫 Nunca: cambiar `applicationId`, bundle id, `google-services.json`,
  `GoogleService-Info.plist` o `firebase_options.dart`; push o merge a `main`; desplegar
  (`firebase deploy`); borrar o editar datos de producción; commitear `env.json`,
  `android/key.properties`, `android/local.properties`, `android/gradle.properties`;
  relajar reglas de seguridad.

## Verificación
- Automática: `flutter analyze && flutter test` (+ `npm test` en `functions/` y
  `rules-tests/`). La CI (`.github/workflows/flutter-ci.yml`) corre lo mismo en push/PR a
  `dev` y `main`.
- Manual: `make run` en dispositivo real y flujo completo con dos teléfonos (cliente pide →
  conductor acepta → en espera → en ruta → completado → calificación). Tras migrar auth:
  login con Google y con Apple, cerrar sesión, reabrir la app (cold start) y cuenta nueva.
  Agente de QA: `.claude/agents/khodazz.md`.
- **Debug usa el Firebase de producción**: solo cuentas de prueba. OTP sin SMS:
  `flutter run --dart-define=PHONE_AUTH_TEST_MODE=true` (no release).
- Empezar de cero: desinstalar la app o `adb shell pm clear com.taxiya.taxiapp`. Un viaje
  atascado se cancela desde la app, no borrando el documento.
