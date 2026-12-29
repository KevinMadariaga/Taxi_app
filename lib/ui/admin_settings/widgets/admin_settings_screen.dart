import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/admin_settings/view_models/admin_settings_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart'
    show StatusTag;
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

/// Cuenta del administrador, activar la comisión, terminar membresías y
/// cerrar sesión.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  late final _vm = AdminSettingsViewModel(
    auth: context.read(),
    users: context.read(),
    status: context.read(),
    identity: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  /// No se deshace: dos confirmaciones (RF-64).
  Future<void> _activate() async {
    if (!await mostrarConfirmacion(
          context,
          titulo: 'Activar comisión',
          mensaje:
              'Todos los conductores pasan a pagar el ${DriverStatus.commissionPercent} % de cada carrera '
              'con su saldo. Los que ya validaron su identidad siguen '
              'recibiendo solicitudes; los demás, desde ahora, solo cuando '
              'apruebes su identidad.'
              '${_vm.program?.membershipEndedAt == null ? ' Si todavía no '
                        'tocaste «Terminar membresías», también se terminan '
                        'las membresías: las versiones viejas de la app '
                        'dejan de aceptar con ellas.' : ''}',
          accion: 'Continuar',
          peligro: true,
          icono: Icons.percent_rounded,
        ) ||
        !mounted) {
      return;
    }
    if (!await mostrarConfirmacion(
          context,
          titulo: '¿Activarla ahora?',
          mensaje:
              'No se puede deshacer. Hazlo a una hora de poca demanda y con '
              'administradores revisando identidades.',
          accion: 'Activar comisión',
          peligro: true,
          icono: Icons.warning_amber_rounded,
        ) ||
        !mounted) {
      return;
    }
    await _vm.activate.execute();
    if (!mounted) return;
    if (_vm.activate.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se activó',
        mensaje: '$error',
      );
      return;
    }
    mostrarAvisoExito(
      context,
      titulo: 'Comisión activada',
      mensaje: 'Desde ahora rige para todos los conductores.',
    );
  }

  /// No se deshace: dos confirmaciones; el rojo solo en la última (RF-72).
  Future<void> _terminate() async {
    if (!await mostrarConfirmacion(
          context,
          titulo: 'Terminar membresías',
          mensaje:
              'Las versiones viejas de la app ya no podrán aceptar sin '
              'identidad validada. Hazlo después de subir la versión mínima.',
          accion: 'Continuar',
          icono: Icons.card_membership_rounded,
        ) ||
        !mounted) {
      return;
    }
    if (!await mostrarConfirmacion(
          context,
          titulo: '¿Terminarlas ahora?',
          mensaje:
              'No se puede deshacer. Comprueba que ya subiste la versión '
              'mínima y que pasaron unas horas desde entonces.',
          accion: 'Terminar membresías',
          peligro: true,
          icono: Icons.warning_amber_rounded,
        ) ||
        !mounted) {
      return;
    }
    await _vm.terminate.execute();
    if (!mounted) return;
    if (_vm.terminate.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se terminaron',
        mensaje: '$error',
      );
      return;
    }
    mostrarAvisoExito(
      context,
      titulo: 'Membresías terminadas',
      mensaje:
          'Desde ahora nadie acepta sin identidad validada, tampoco con '
          'versiones viejas.',
    );
  }

  Widget _memberships(CommissionProgram program) {
    final endedAt = program.membershipEndedAt;
    if (endedAt == null && program.startsAt == null) {
      return FilaOpcion(
        icono: Icons.card_membership_rounded,
        titulo: 'Terminar membresías',
        subtitulo:
            'Las versiones viejas dejan de aceptar sin identidad validada. '
            'No se deshace.',
        peligro: true,
        onTap: _vm.terminate.running ? null : _terminate,
      );
    }
    return FilaDato(
      icono: Icons.card_membership_rounded,
      etiqueta: 'Membresías terminadas',
      valor: endedAt == null
          ? 'Terminaron al activar la comisión'
          : 'Desde el ${_dateTime(endedAt)}',
    );
  }

  static String _dateTime(DateTime d) =>
      DateFormat('d/MM/yyyy, h:mm a').format(colombiaTime(d));

  Widget _commission() {
    final program = _vm.program;
    final startsAt = program?.startsAt;
    return SeccionAgrupada(
      titulo: 'Comisión',
      children: [
        if (program == null)
          const FilaDato(
            icono: Icons.percent_rounded,
            etiqueta: 'Comisión por carrera',
            valor: 'Revisando…',
          )
        else if (startsAt != null)
          FilaDato(
            icono: Icons.percent_rounded,
            etiqueta: 'Comisión por carrera',
            valor: 'Activa desde el ${_dateTime(startsAt)}',
          )
        else
          FilaOpcion(
            icono: Icons.percent_rounded,
            titulo: 'Activar comisión',
            subtitulo:
                'El ${DriverStatus.commissionPercent} % por carrera para todos. No se deshace.',
            peligro: true,
            onTap: _vm.activate.running ? null : _activate,
          ),
        if (program != null) _memberships(program),
      ],
    );
  }

  /// Las dos exigencias se encienden y apagan cuantas veces haga falta, con
  /// una confirmación (RF-2, RF-38). Los textos son los de RF-25.
  Future<void> _toggle({
    required Command1<void, bool> command,
    required bool on,
    required String title,
    required String message,
    required String action,
  }) async {
    if (!await mostrarConfirmacion(
          context,
          titulo: title,
          mensaje: message,
          accion: action,
          icono: on ? Icons.verified_user_outlined : Icons.toggle_off_outlined,
        ) ||
        !mounted) {
      return;
    }
    await command.execute(on);
    if (!mounted) return;
    if (command.result is Error) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se cambió',
        mensaje: 'No se pudo cambiar. Revisa tu conexión e intenta de nuevo.',
      );
      return;
    }
    mostrarAvisoExito(
      context,
      titulo: 'Cambio guardado',
      mensaje: on ? 'Desde ahora se exige.' : 'Ya no se exige.',
    );
  }

  Future<void> _toggleCard(bool on) {
    final missing = _vm.missingCards;
    return _toggle(
      command: _vm.setCardRequirement,
      on: on,
      title: on
          ? '¿Exigir la tarjeta de propiedad?'
          : '¿Dejar de exigir la tarjeta?',
      message: on
          ? 'Los conductores sin la tarjeta aprobada del vehículo que usan no '
                'podrán ${_vm.commissionStarted ? 'recibir ni aceptar' : 'aceptar'} '
                'solicitudes. Hoy faltan ${missing ?? '…'}. Puedes apagarlo '
                'cuando quieras.'
          : 'Los conductores aprobados podrán trabajar sin la tarjeta '
                'aprobada. Las tarjetas enviadas no se pierden.',
      action: on ? 'Exigir' : 'Dejar de exigir',
    );
  }

  Future<void> _toggleClients(bool on) => _toggle(
    command: _vm.setClientRequirement,
    on: on,
    title: on
        ? '¿Exigir la validación a los clientes?'
        : '¿Dejar de exigir la validación?',
    message: on
        ? 'Los clientes sin identidad validada no podrán pedir viajes. '
              'Puedes apagarlo cuando quieras.'
        : 'Los clientes podrán pedir viajes sin validar su identidad. Las '
              'validaciones hechas y las pendientes no se pierden.',
    action: on ? 'Exigir' : 'Dejar de exigir',
  );

  /// "Encendida" o "Apagada"; mientras cambia, la carga.
  Widget _state(bool? on, Command<void> command) {
    if (command.running || on == null) {
      return const SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2.4),
      );
    }
    return on
        ? const StatusTag('Encendida', color: AppColores.primary)
        : const StatusTag('Apagada');
  }

  Widget _requirements() {
    final card = _vm.program?.requiresCard;
    final clients = _vm.clientRequirement;
    final missing = _vm.missingCards;
    final busy =
        _vm.setCardRequirement.running || _vm.setClientRequirement.running;
    return SeccionAgrupada(
      titulo: 'Exigencias',
      children: [
        FilaOpcion(
          icono: Icons.credit_card_outlined,
          titulo: 'Exigir tarjeta de propiedad',
          subtitulo: [
            switch (missing) {
              null => 'Contando conductores sin tarjeta…',
              1 => '1 conductor sin tarjeta aprobada.',
              _ => '$missing conductores sin tarjeta aprobada.',
            },
            'Enciéndela al subir la versión mínima a la versión nueva.',
          ].join(' '),
          trailing: _state(card, _vm.setCardRequirement),
          onTap: card == null || busy ? null : () => _toggleCard(!card),
        ),
        FilaOpcion(
          icono: Icons.verified_user_outlined,
          titulo: 'Exigir validación a clientes',
          subtitulo: 'Enciéndela unas 6 h después de subir la versión mínima.',
          trailing: _state(clients, _vm.setClientRequirement),
          onTap: clients == null || busy
              ? null
              : () => _toggleClients(!clients),
        ),
      ],
    );
  }

  Future<void> _logout() async {
    final confirmed = await mostrarConfirmacion(
      context,
      titulo: 'Cerrar sesión',
      mensaje: '¿Quieres cerrar sesión en esta cuenta de administrador?',
      accion: 'Cerrar sesión',
      peligro: true,
      icono: Icons.logout_rounded,
    );
    if (!confirmed || !mounted) return;
    final session = context.read<SessionRepository>();
    // Primero salir: al desmontar el panel se apagan sus lecturas en vivo, que
    // sin sesión fallarían por permisos.
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(RutasApp.login, (route) => false);
    await session.logout();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Configuración'),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) {
            final profile = _vm.profile;
            final name = profile.name.isEmpty ? 'Administrador' : profile.name;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                Center(
                  child: PartyAvatar(
                    name: name,
                    photoUrl: profile.photoUrl,
                    radius: 48,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: context.palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 24),
                SeccionAgrupada(
                  titulo: 'Cuenta',
                  children: [
                    const FilaDato(
                      icono: Icons.shield_outlined,
                      etiqueta: 'Rol',
                      valor: 'Administrador',
                    ),
                    if (profile.email.isNotEmpty)
                      FilaDato(
                        icono: Icons.alternate_email_rounded,
                        etiqueta: 'Correo',
                        valor: profile.email,
                      ),
                    if (profile.guild.isNotEmpty)
                      FilaDato(
                        icono: Icons.groups_outlined,
                        etiqueta: 'Gremio',
                        valor: profile.guild,
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _commission(),
                const SizedBox(height: 18),
                _requirements(),
                const SizedBox(height: 18),
                SeccionAgrupada(
                  titulo: 'Sesión',
                  children: [
                    FilaOpcion(
                      icono: Icons.logout_rounded,
                      titulo: 'Cerrar sesión',
                      peligro: true,
                      onTap: _logout,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
