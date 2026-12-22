# MEMORY.md — Ride

Memoria del proyecto entre sesiones. Máximo ~50 líneas: resume o elimina lo que ya no aporte.
Reglas y estructura → `AGENTS.md`. Aquí solo estado, decisiones y lecciones.

## Estado actual
- v1.0.12+77 en Google Play y App Store, con usuarios reales. Trabajo en rama `dev`.
- Reestructuración (desde 2026-12-13): migrado a `data/`, `domain/` y `ui/` todo menos
  `disponibilidad_conductores/`, `widgets/`, tema y fotos (`core/services/`). Probados en
  dispositivo solo el inicio del cliente y la búsqueda de lugar; lo demás falta probarlo.
  Auth: falta la verificación manual (Apple, modo avión, admin, conductor).
- ◐ Specs 001 (comisión con saldo prepago) y 002 (validación de identidad), con el cambio del
  2026-12-22 (fase previa, aceptar exige validación, "Terminar membresías", aviso de
  actualización C): código completo, sin publicar. Plan: `specs/001-comision-por-carrera/plan.md`
  sección 14. Falta lo manual: CA-45 a CA-55 (001) y CA-25 a CA-33 (002), plan 14.6.
- ☐ Spec 003 (primera carrera gratis para el cliente): solo spec. ☐ Spec 004 (validación de
  identidad del cliente): para la versión siguiente a la 1.0.13.
- Otros pendientes de publicar o probar: índices `cliente.id`/`conductor.id + estado +
  completedAt`; llegada en vivo (en iPhone falta el target `RideLiveActivity` y el App Group
  `group.com.taxiya.app.liveactivity` en Xcode); penalización del 10 %; GPS con pantalla apagada.

## Publicar 001+002 (orden obligatorio, plan 14.8; "Activar comisión" no se deshace)
0. Antes: confirmar la regla de Apple y Google sobre la pasarela externa; secretos de Wompi de
   pruebas (`firebase functions:secrets:set`); crear `config/comision` (Wompi 0.0265 + 700,
   IVA 0.19, `bonosActivos: false`, `pruebas`) sin `entradaEnVigor` ni `finMembresia`.
1. Reglas e índices → funciones (confirmar borrar `expirarMembresiasVencidas`). Después,
   volver a guardar `pruebas` en la consola (lo copia `onConfigComisionEscrita`) y revisar
   `conductores_estado/{uid}.pruebaDesde` de una cuenta de prueba.
2. 1.0.13 aprobada en las dos tiendas, retenida. 3. Liberarla al 100 % en las dos.
4. Crear `update_title` y `update_message` y subir `minimum_required_version` a 1.0.13.
5. Unas horas después (caché ~6 h): "Terminar membresías" en Configuración.
6. Más adelante, con conductores validados: "Activar comisión". 7. Wompi a producción.
8. Bonos tras la aprobación de Apple. Hasta el paso 5 se puede volver atrás; después no.

## Decisiones (y por qué)
- Estructura = guía oficial de Flutter, feature por feature: la app está en producción.
  Ids de tienda (`com.taxiya.*`) y paquete `taxi_app` no se cambian.
- Comisión: 10 % con saldo prepago, mínimo $2.000 o la comisión si es mayor; recargas
  2k/5k/10k/15k/20k (elegida 10k), sin bonos; la primera carrera no paga. Sin saldo recibe
  pero no acepta. Aceptar y contraofertar van por funciones invocables.
- Fase previa (hasta "Activar comisión"): sin membresía ni saldo, aceptar exige identidad
  validada (rechazo `motivo: 'identidad'`); "Mi saldo" oculto. La membresía deja de contar en
  reglas y funciones con `config/comision.finMembresia` o la entrada en vigor.
- Identidad: la valida un administrador, 3 intentos; cambiar la foto = validar de nuevo.
- Remote Config sigue en el servicio legacy `core/services/` (con `update_title`/`update_message`).
- GPS del viaje en segundo plano solo hasta recoger al cliente. Calificar es obligatorio.

## Aprendizajes y errores a evitar
- Casos de uso dependen de repositorios, nunca de services ni de UI (`arquitectura_capas_test`).
- Debug apunta a Firebase de producción: solo cuentas de prueba. Hot reload no relee `env.json`.
- No llamar `dispose()` de un `Command` en el `dispose()` del ViewModel: solo `removeListener`.
- `resumed` llega también tras un `inactive` corto: refrescar solo si antes hubo `paused`.
- Un `set()` con `await` sin red no termina hasta que vuelve la conexión: no esperarlo si
  la UI queda en carga, o ponerle `timeout`.
- Desconectado, el conductor no publica posición: el cliente lo vería disponible.
- `npm run test:emulador` y `rules-tests` no corren solos sin Java 21 + firebase-tools.
