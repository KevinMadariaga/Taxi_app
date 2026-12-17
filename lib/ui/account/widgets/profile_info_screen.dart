import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/account_view_model.dart';
import 'account_navigation.dart';
import 'edit_profile_screen.dart';

/// Datos del perfil, solo lectura. Los vehículos están en Cuenta → Vehículo.
///
/// Usa el ViewModel de Cuenta, que solo la abre con el perfil ya cargado:
/// leyéndolo aparte, sin red salía vacía y sin avisar.
class ProfileInfoScreen extends StatelessWidget {
  const ProfileInfoScreen({super.key, required this.viewModel});

  final AccountViewModel viewModel;

  Future<void> _edit(BuildContext context) async {
    final saved = await AccountNavigation.push<bool>(
      context,
      EditProfileScreen(
        userId: viewModel.userId!,
        profile: viewModel.profile!,
        isDriver: viewModel.isDriver,
      ),
    );
    if (saved == true) await viewModel.load.execute();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: viewModel, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final palette = context.palette;
    final profile = viewModel.profile!;
    final photo = profile.photoUrl;
    const avatar = 96.0;
    final cache = (avatar * MediaQuery.devicePixelRatioOf(context)).round();
    final noPhoto = ColoredBox(
      color: palette.grey200,
      child: Icon(Icons.person_rounded, size: 46, color: palette.textSecondary),
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Información del perfil'),
      bottomNavigationBar: BarraAccionInferior(
        texto: 'Editar datos',
        icono: Icons.edit_rounded,
        // Recargando tras guardar: editar ahora partiría de los datos viejos.
        onPressed: viewModel.load.running ? null : () => _edit(context),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ClipOval(
                      child: SizedBox.square(
                        dimension: avatar,
                        child: photo.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: photo,
                                fit: BoxFit.cover,
                                memCacheWidth: cache,
                                fadeInDuration: const Duration(
                                  milliseconds: 150,
                                ),
                                errorWidget: (_, _, _) => noPhoto,
                              )
                            : noPhoto,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    profile.displayName,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    viewModel.isDriver ? 'Conductor' : 'Pasajero',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SeccionAgrupada(
                    titulo: 'Datos personales',
                    children: [
                      FilaDato(
                        icono: Icons.person_outline_rounded,
                        etiqueta: 'Nombre',
                        valor: profile.firstName.isEmpty
                            ? '—'
                            : profile.firstName,
                      ),
                      FilaDato(
                        icono: Icons.badge_outlined,
                        etiqueta: 'Apellido',
                        valor: profile.lastName.isEmpty
                            ? '—'
                            : profile.lastName,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SeccionAgrupada(
                    titulo: 'Contacto',
                    children: [
                      FilaDato(
                        icono: Icons.phone_iphone_rounded,
                        etiqueta: 'Celular',
                        valor: profile.phone.isEmpty
                            ? 'Sin celular registrado'
                            : profile.phone,
                      ),
                      FilaDato(
                        icono: Icons.alternate_email_rounded,
                        etiqueta: 'Correo',
                        valor: profile.email.isEmpty
                            ? 'Sin correo registrado'
                            : profile.email,
                      ),
                    ],
                  ),
                  if (viewModel.isDriver) ...[
                    const SizedBox(height: 18),
                    SeccionAgrupada(
                      titulo: 'Datos de cobro',
                      children: [
                        FilaDato(
                          icono: Icons.account_balance_wallet_outlined,
                          etiqueta: 'Nequi',
                          valor: profile.payments.nequi.isEmpty
                              ? 'Sin registrar'
                              : profile.payments.nequi,
                        ),
                        FilaDato(
                          icono: Icons.account_balance_outlined,
                          etiqueta: 'Transferencia',
                          valor: profile.payments.account.isEmpty
                              ? 'Sin registrar'
                              : [
                                  profile.payments.bank,
                                  profile.payments.account,
                                ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
