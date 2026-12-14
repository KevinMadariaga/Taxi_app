# Plan de implementación — Autenticación y sesión persistente

Primera feature migrada a la estructura objetivo (`AGENTS.md`, "Estructura objetivo").
Progreso general en `MEMORY.md`. Rama: `dev`.

## Flujo que debe cumplir

1. El cliente se registra o inicia sesión con **Google** o **Apple** (Firebase Auth).
2. Si es nuevo, se crea `usuarios/{uid}` con `rol: 'cliente'`.
3. Va primero a **completar registro**; al terminar, a la **pantalla principal del cliente**.
4. **Sesión persistente:** al cerrar y reabrir la app, el usuario logueado entra directo a
   su pantalla (también sin red, usando la caché local como respaldo).
5. Admin y conductor llegan a sus pantallas; cuenta deshabilitada → pantalla de bloqueo.

## Reglas para esta migración
- No cambian: ids de tienda, `firebase_options.dart`, archivos nativos, colecciones y
  campos de Firestore, claves de `SharedPreferences` (`user_role`, `profile_complete`,
  `is_logged_in`, `user_uid`), nombres de ruta (`RutasApp`).
- `AuthService` (`core/services/`) se queda: sesión y logout se migran en un paso aparte.
  Solo se borra su método muerto `loginWithEmailAndPassword`.
- Cada fase termina con `flutter analyze` limpio y `flutter test` en verde.

## Fase 0 — Base (sin cambios visibles)
- [x] `lib/utils/result.dart` — `Result<T>` = `Ok` | `Error` (guía oficial).
- [x] `lib/utils/command.dart` — `Command0` / `Command1` (guía oficial).
- [x] `lib/utils/app_exception.dart` — `AppException` + `NoConnectionException`.
- [x] `lib/config/dependencies.dart` — providers de `main.dart`, sin cambios de comportamiento.
- [x] `lib/main.dart` — usa `buildProviders(...)`.
- [x] `test/arquitectura_capas_test.dart` — reglas de la estructura objetivo.
- [x] `test/utils/command_test.dart`.

## Fase 1 — Datos y dominio de auth y sesión (sin cambios visibles)
- [x] Services: `data/services/auth/{firebase_auth,google_sign_in,apple_sign_in}_service.dart`,
      `data/services/user/{user_firestore,profile_image_storage}_service.dart`,
      `data/services/session/session_cache_service.dart`.
- [x] Repositorios: `data/repositories/{auth,user,session}/` (contrato + implementación).
- [x] Modelos: `domain/models/{auth_identity,app_user,user_snapshot,auth_flow_result,
      startup_session,auth_cancelled_exception}.dart`.
- [x] Casos de uso: `domain/use_cases/{sign_in,complete_profile,restore_session}_use_case.dart`.
- [x] Fakes en `testing/fakes/` + tests de casos de uso y de `user_firestore_service`.
- [x] Ajustar consumidores: `home_auth_controller`, `home_screen`, `complete_profile_controller`,
      `config/dependencies.dart`, usos de `ClientUserEntity` → `AppUser`, tests.
- [x] Borrar: `caracteristicas/autenticacion/{datos,dominio}/` (menos
      `dominio/validar_perfil_cliente.dart`, que se mueve en la fase 2 con la UI),
      `core/services/apple_sign_in_service.dart`, `features/client/` (solo tenía `firebaseDB.dart`),
      `presentation/viewmodels/auth_view_model.dart`, `AuthService.loginWithEmailAndPassword`,
      `test/test_helpers/{fake_client_auth_repository,widget_test_wrapper}.dart`.
- [x] Bug: la caché guardaba `user_role: 'cliente'` también para admin y conductor.

## Fase 2 — Pantallas en `ui/auth/` (se ven igual)
- [x] `ui/auth/login/` — `login_view_model` (Command), `login_screen`, `social_sign_in_button`,
      `login_error_banner`.
- [x] `ui/auth/complete_profile/` — `complete_profile_view_model` (sin `BuildContext`),
      `complete_profile_screen` + widgets extraídos (`avatar_picker`, `profile_text_field`,
      `step_progress`, `step_header`, `photo_tips`, `shake`).
- [x] `ui/auth/account_disabled/` — screen + view_model (cierra sesión con
      `AuthRepository.signOut`, sin importar Firebase en la UI).
- [x] Mover `caracteristicas/autenticacion/dominio/validar_perfil_cliente.dart` a
      `ui/auth/complete_profile/view_models/profile_form_validator.dart` (validación de formulario, la usa solo esa pantalla).
- [x] Ajustar `routes/app_routes.dart` y quienes abren el login.
- [x] Borrar `caracteristicas/autenticacion/` completa.
- [x] Reglas de pantallas (AGENTS.md): login centrado en tablet; completar perfil sin
      subir contenido con el teclado (barra inferior oculta mientras está abierto).

## Fase 3 — Sesión persistente al reabrir
- [x] `routes/initial_screen_resolver.dart`: rol/perfil/deshabilitado → `RestoreSessionUseCase`
      (inyectado desde `splash_view`). La restauración de viaje activo no se toca.
- [x] `UserFirestoreService.parseRole` alineado con el resolver legacy (`rol` vacío o
      desconocido cae a `tipoUsuario`) y reporte a Crashlytics de fallos que no son de red.
- [x] Borrar `AuthService.marcarPerfilCompleto` (sin uso: la caché la escribe `SessionRepositoryLocal`).
- [x] `caracteristicas/autenticacion/` ya se borró en la fase 2.
- [x] Actualizar `MEMORY.md` y el árbol de `AGENTS.md`.

## Verificación manual (al cerrar la fase 3) — Android probado 2026-12-13
- [x] Cuenta nueva con Google → completar perfil → home del cliente.
- [ ] Cuenta nueva con Apple → igual.
- [x] Cerrar la app por completo y reabrir → entra directo al home.
- [x] Reabrir en modo avión → entra al home, sin pedir completar perfil.
- [x] Registro a medias + modo avión → vuelve a completar perfil (caché `profile_complete: false`).
- [x] Cerrar a mitad de "completar perfil" y reabrir → vuelve a completar perfil.
- [ ] Cancelar el selector de Google / Apple → sin error rojo.
- [ ] Admin y conductor → sus pantallas. Cuenta deshabilitada → bloqueo.
