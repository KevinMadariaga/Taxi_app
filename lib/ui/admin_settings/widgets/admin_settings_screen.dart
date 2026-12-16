import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/admin_profile.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

/// Cuenta del administrador y cerrar sesión.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  // Una sola lectura, sin nada más que guardar: no necesita ViewModel.
  late final Future<Result<AdminProfile>> _profile = context
      .read<ManagedUserRepository>()
      .adminProfile(context.read<AuthRepository>().currentUserId ?? '');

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
        child: FutureBuilder(
          future: _profile,
          builder: (context, snapshot) {
            final profile = switch (snapshot.data) {
              Ok(:final value) => value,
              _ => const AdminProfile(),
            };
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
