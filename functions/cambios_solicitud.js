// Lo que reacciona a cada cambio de `solicitudes/{id}`, detrás de un solo
// disparador (`onSolicitudActualizada`).
//
// Con un disparador por tarea, cada posición del conductor (una cada pocos
// segundos) ejecutaba nueve funciones que casi siempre salían sin hacer nada.

/** `[nombre, tarea]`, en el orden en que se registran. */
const tareas = [];

/**
 * Registra [tarea] para cada cambio de una solicitud. [nombre] solo sale en el
 * registro de errores. Debe salir pronto si el cambio no es el suyo: corre con
 * cada posición del conductor.
 */
function alCambiarSolicitud(nombre, tarea) {
  tareas.push([nombre, tarea]);
}

/** Corre todas a la vez; la que falla queda en el registro y no detiene a las demás. */
async function atenderCambio(event, lista = tareas) {
  await Promise.all(lista.map(async ([nombre, tarea]) => {
    try {
      await tarea(event);
    } catch (err) {
      console.error(`❌ ${nombre} (solicitud ${event.params.solicitudId}):`, err);
    }
  }));
  return null;
}

module.exports = { tareas, alCambiarSolicitud, atenderCambio };
