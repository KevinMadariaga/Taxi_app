# MEMORY.md — Ride

Memoria del proyecto entre sesiones. Máximo ~50 líneas: resume o elimina lo que ya no aporte.
Reglas y estructura → `AGENTS.md`. Aquí solo estado, decisiones y lecciones.

## Estado actual
- v1.0.12+77 en Google Play y App Store, con usuarios reales. Trabajo en rama `dev`.
- Reestructuración (desde 2026-12-13): migrado a `data/`, `domain/` y `ui/` todo menos
  `disponibilidad_conductores/`, `widgets/`, tema y fotos (`core/services/`). Probados en
  dispositivo solo el inicio del cliente y la búsqueda de lugar; lo demás falta probarlo.
  Auth: falta la verificación manual (Apple, modo avión, admin, conductor).
- ◐ Specs 001 (comisión con saldo prepago) y 002 (validación de identidad): código completo
  (2026-12-21, plan conjunto en `specs/001-comision-por-carrera/plan.md`), sin publicar.
  Membresía, activación y pestaña Membresías eliminadas; `pagos_membresia` solo se lee.
  Falta todo lo manual: sección 11 del plan conjunto (resumen abajo).
- ☐ Spec 003 (primera carrera gratis para el cliente): solo spec, sin plan.
- Otros pendientes de publicar o probar: índices `cliente.id`/`conductor.id + estado +
  completedAt`; llegada en vivo (`functions/llegada_en_vivo.js`; en iPhone falta el target
  `RideLiveActivity` y el App Group `group.com.taxiya.app.liveactivity` en Xcode);
  penalización del 10 % (`functions/penalizaciones.js`); GPS con la pantalla apagada.

## Publicar 001+002 (orden obligatorio; "Activar comisión" no se deshace)
1. Confirmar la regla de Apple y Google sobre recargar saldo con pasarela externa.
2. Secretos de Wompi en pruebas: `WOMPI_PUBLIC_KEY`, `WOMPI_PRIVATE_KEY`,
   `WOMPI_INTEGRITY_SECRET`, `WOMPI_EVENTS_SECRET` (`firebase functions:secrets:set`).
3. Crear `config/comision` (Wompi 0.0265 + 700, IVA 0.19, `bonosActivos: false`, `pruebas`
   con los uid de prueba y de revisión de Apple). Sin `entradaEnVigor`.
4. Reglas e índices → funciones (confirmar borrar `expirarMembresiasVencidas`) → URL de
   `wompiEventos` en el panel de Wompi → prueba con dos teléfonos.
5. Privacidad y declaraciones de datos en tiendas → app retenida en tiendas → Wompi a
   producción y recarga real → "Activar comisión" → liberar → subir `minimum_required_version`.

## Decisiones (y por qué)
- Estructura = guía oficial de Flutter (`data/` por tipo, `ui/` por feature), feature por
  feature: la app está en producción. Nombres en inglés; comentarios y textos en español.
- Ids de tienda (`com.taxiya.*`) y paquete `taxi_app` no se cambian (tiendas y Firebase).
- Comisión (2026-12-21): 10 % con saldo prepago, mínimo $2.000 o la comisión si es mayor;
  recargas 2k/5k/10k/15k/20k en lista compacta, elegida 10k (cambio 2026-12-22; paga
  $3.000/$6.100/$11.200/$16.400/$21.600), sin bonos; la primera carrera no paga.
  Sin saldo recibe solicitudes pero no puede aceptarlas. Aceptar y contraofertar van por
  funciones invocables. Ajuste del admin admite $0 al resolver una revisión. Recargas por
  revisar: el inicio solo cuenta 30 días. Textos pensados para la revisión de Apple.
- Identidad: la valida un administrador, 3 intentos; cambiar la foto = validar de nuevo.
- GPS del viaje en segundo plano solo hasta recoger al cliente. La bandeja de
  notificaciones se vacía al abrir la app. Calificar es obligatorio para los dos.

## Aprendizajes y errores a evitar
- Casos de uso dependen de repositorios, nunca de services ni de UI (`arquitectura_capas_test`).
- Debug apunta a Firebase de producción: solo cuentas de prueba. Hot reload no relee `env.json`.
- No llamar `dispose()` de un `Command` en el `dispose()` del ViewModel: solo `removeListener`.
- `resumed` llega también tras un `inactive` corto: refrescar solo si antes hubo `paused`.
- Un `set()` con `await` sin red no termina hasta que vuelve la conexión: no esperarlo si
  la UI queda en carga, o ponerle `timeout`.
- Desconectado, el conductor no publica posición: el cliente lo vería disponible.
- `npm run test:emulador` y `rules-tests` no corren solos sin Java 21 + firebase-tools.
