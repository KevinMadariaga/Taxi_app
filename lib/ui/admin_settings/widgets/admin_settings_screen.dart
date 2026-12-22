import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/ui/admin_settings/view_models/admin_settings_view_model.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

/// Cuenta del administrador, activar la comisión y cerrar sesión.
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
              'Todos los conductores pasan a pagar el 10 % de cada carrera '
              'con su saldo. Ninguno recibe solicitudes hasta que apruebes su '
              'identidad.',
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
            valor:
                'Activa desde el '
                '${DateFormat('d/MM/yyyy, h:mm a').format(colombiaTime(startsAt))}',
          )
        else
          FilaOpcion(
            icono: Icons.percent_rounded,
            titulo: 'Activar comisión',
            subtitulo: 'El 10 % por carrera para todos. No se deshace.',
            peligro: true,
            onTap: _vm.activate.running ? null : _activate,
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
