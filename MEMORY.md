# MEMORY.md — Ride

Memoria del proyecto entre sesiones. Máximo ~50 líneas: resume o elimina lo que ya no aporte.
Reglas y estructura → `AGENTS.md`. Aquí solo estado, decisiones y lecciones.

## Estado actual
- v1.0.12+77 en Google Play y App Store, con usuarios reales. Trabajo en rama `dev`.
- Inicio de la reestructuración hacia la guía oficial de Flutter (2026-12-13).
- Migración por feature (☐ pendiente · ◐ en curso · ☑ hecha):
  - ◐ 1. Autenticación + sesión persistente — plan: `docs/plans/auth-session-migration.md`
    (fase 0 ☑ base; fase 1 ☑ services/repos/modelos/casos de uso; fase 2-3 ☐ UI y arranque)
  - ☐ 2. Solicitud de viaje (crear, buscar conductor, contraofertas)
  - ☐ 3. Presencia y despacho del conductor
  - ☐ 4. Historial (cliente, conductor, perfil, comentarios)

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
- Auth ya está en `data/` + `domain/` (fase 1). Queda legacy: la UI en
  `caracteristicas/autenticacion/presentacion/` y `core/services/auth_service.dart`
  (logout y sesión: `SessionRepositoryLocal` lo reutiliza hasta migrar "sesión/logout").
- Casos de uso dependen de repositorios (`data/repositories`), nunca de services ni de UI:
  así lo fija `arquitectura_capas_test`.
- Debug apunta a Firebase de producción: probar solo con cuentas de prueba.
- Hot reload no relee `env.json` / `--dart-define`: reinicio completo.

## Próximos pasos
- Fase 2 del plan de auth: pantallas en `ui/auth/` con ViewModels + `Command`.
- Fase 3: `initial_screen_resolver` usa `RestoreSessionUseCase` (ya existe y tiene tests).
