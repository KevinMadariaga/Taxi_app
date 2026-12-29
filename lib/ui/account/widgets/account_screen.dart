import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/ui/core/client_ratings.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/identity_validation/widgets/identity_status_banner.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import '../view_models/account_view_model.dart';
import 'account_header.dart';
import 'account_navigation.dart';
import 'account_options.dart';
import 'driver_info_screen.dart';
import 'identity_card.dart';
import 'profile_info_screen.dart';
import 'settings_screen.dart';

/// Pestaña "Cuenta" del cliente y del conductor: mismo diseño; el
/// conductor suma "Datos del conductor" y, con la comisión activa, su saldo.
class AccountScreen extends StatefulWidget {
  const AccountScreen({
    super.key,
    required this.isDriver,
    this.revealIdentity = false,
  });

  final bool isDriver;

  /// Al abrir, baja hasta el cuadro "Validar identidad" (viene del globo del
  /// inicio): con letra grande queda detrás de la barra.
  final bool revealIdentity;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late final _vm = AccountViewModel(
    isDriver: widget.isDriver,
    auth: context.read(),
    users: context.read(),
    session: context.read(),
    trips: context.read(),
    requests: context.read(),
    appInfo: context.read(),
    status: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _switchRole() async {
    await _vm.switchRole.execute();
    if (!mounted) return;
    if (_vm.switchRole.completed) {
      Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
        widget.isDriver ? RutasApp.clienteInicio : RutasApp.conductorInicio,
        (_) => false,
      );
    } else if (_vm.switchRole.error) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo cambiar de modo',
        mensaje: 'Revisa tu conexión e inténtalo de nuevo.',
      );
    }
  }

  static String _driverInfoSubtitle(int pending) => switch (pending) {
    0 => 'Identidad, vehículo, tarjeta y cobro',
    1 => '1 pendiente · Identidad, vehículo, tarjeta y cobro',
    _ => '$pending pendientes · Identidad, vehículo, tarjeta y cobro',
  };

  void _toRegistration() => AccountNavigation.toDriverRegistration(context);

  /// El motivo, para quien está en modo cliente: el aviso completo y el botón
  /// de corregir salen en modo conductor.
  String? get _rejectedRegistration =>
      _vm.registration == RegistrationState.rejected
      ? 'Corrige tu registro: ${_vm.registrationRejection ?? 'revisa tus datos'}'
      : null;

  /// Primero la identidad y después el vehículo. Con las fotos ya enviadas no
  /// espera a que las aprueben. Un registro rechazado va directo a corregirse:
  /// al enviarlo se piden las fotos si faltan.
  Future<void> _becomeDriver() async {
    if (_vm.registration != RegistrationState.rejected &&
        _vm.needsIdentityFirst) {
      await Navigator.of(context).pushNamed(RutasApp.validarIdentidad);
      if (!mounted || _vm.needsIdentityFirst) return;
    }
    _toRegistration();
  }

  static double? _driverRating(AccountProfile profile) =>
      profile.driver.ratingCount > 0 ? profile.driver.rating : null;

  /// Calificación que los conductores le han dado al cliente.
  double? _clientRating(BuildContext context) {
    final uid = _vm.userId;
    if (uid == null) return null;
    return context.watch<ClientRatings?>()?.of(uid)?.average;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _vm.profile == null && !_vm.load.error
          ? const Center(child: CircularProgressIndicator())
          : _body(context),
    ),
  );

  Widget _body(BuildContext context) {
    final isDriver = widget.isDriver;
    final profile = _vm.profile;
    final version = _vm.version;
    return SafeArea(
      // El borde de abajo va dentro de la lista: en el cliente la barra flota
      // encima y el contenido pasa por detrás.
      bottom: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (profile == null)
                  // Debajo siguen Ayuda y Ajustes, para poder cerrar sesión.
                  LoadError(
                    title: 'No pudimos cargar tu perfil',
                    loading: _vm.load.running,
                    onRetry: _vm.load.execute,
                  )
                else ...[
                  AccountHeader(
                    isDriver: isDriver,
                    name: profile.displayName,
                    photoUrl: profile.photoUrl,
                    photoPending: _vm.photoPending,
                    verified: _vm.identity == IdentityState.verified,
                    trips: _vm.completedTrips,
                    rating: isDriver
                        ? _driverRating(profile)
                        : _clientRating(context),
                  ),
                  if (isDriver && _vm.registration != null)
                    if (registrationNotice(
                          _vm.registration!,
                          reason: _vm.registrationRejection,
                        )
                        case final notice?)
                      StatusBanner(notice: notice, onTap: _toRegistration),
                  if (_vm.walletAvailable)
                    _BalanceCard(
                      balance: _vm.balance,
                      low: _vm.lowBalance,
                      onTap: () => AccountNavigation.toWallet(context),
                    ),
                  if (_vm.identity case final identity?
                      when !isDriver && identity != IdentityState.verified)
                    IdentityCard(
                      reveal: widget.revealIdentity,
                      identity: identity,
                      onTap: () => Navigator.of(
                        context,
                      ).pushNamed(RutasApp.validarIdentidad),
                    ),
                  AccountGroup([
                    AccountOption(
                      icon: Icons.person_outline_rounded,
                      title: 'Información del perfil',
                      subtitle: 'Nombre, celular y foto',
                      onTap: () => AccountNavigation.push<void>(
                        context,
                        ProfileInfoScreen(viewModel: _vm),
                      ),
                    ),
                    if (isDriver)
                      AccountOption(
                        icon: Icons.badge_outlined,
                        title: 'Datos del conductor',
                        subtitle: _driverInfoSubtitle(_vm.pendingDriverSteps),
                        onTap: () => AccountNavigation.push<void>(
                          context,
                          DriverInfoScreen(viewModel: _vm),
                        ),
                      ),
                  ]),
                ],
                AccountGroup([
                  AccountOption(
                    icon: Icons.shield_outlined,
                    title: 'Seguridad',
                    subtitle: 'Emergencias y consejos',
                    onTap: () =>
                        AccountNavigation.toSafety(context, isDriver: isDriver),
                  ),
                  AccountOption(
                    icon: Icons.help_outline_rounded,
                    title: 'Ayuda y soporte',
                    subtitle: 'Preguntas o escríbenos',
                    onTap: () =>
                        AccountNavigation.toHelp(context, isDriver: isDriver),
                  ),
                ]),
                AccountGroup([
                  AccountOption(
                    icon: Icons.settings_outlined,
                    title: 'Ajustes',
                    subtitle: 'Notificaciones, tema y sesión',
                    onTap: () => AccountNavigation.push<void>(
                      context,
                      SettingsScreen(isDriver: isDriver),
                    ),
                  ),
                ]),
                if (profile != null)
                  AccountGroup([
                    if (isDriver)
                      AccountOption(
                        icon: Icons.swap_horiz_rounded,
                        title: 'Volver a ser cliente',
                        subtitle: 'Pide viajes como pasajero',
                        highlighted: true,
                        loading: _vm.switchRole.running,
                        onTap: _switchRole,
                      )
                    else if (profile.isRegisteredDriver)
                      AccountOption(
                        icon: Icons.local_taxi_rounded,
                        title: 'Modo conductor',
                        subtitle:
                            _rejectedRegistration ?? 'Entra como conductor',
                        highlighted: true,
                        loading: _vm.switchRole.running,
                        onTap: _switchRole,
                      )
                    else
                      AccountOption(
                        icon: Icons.local_taxi_rounded,
                        title: 'Ser conductor',
                        subtitle:
                            _rejectedRegistration ?? 'Empieza a recibir viajes',
                        highlighted: true,
                        onTap: _becomeDriver,
                      ),
                  ]),
                if (version != null)
                  Text(
                    'Ride · Versión $version',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: context.palette.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Mi saldo": el saldo para comisiones de carreras, con aviso si le falta
/// para aceptar.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.low,
    required this.onTap,
  });

  /// `null` mientras carga.
  final int? balance;
  final bool low;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final amount = balance;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: low
            ? const BorderSide(color: AppColores.error, width: 1.4)
            : BorderSide(color: palette.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            spacing: 12,
            children: [
              Icon(
                low
                    ? Icons.error_rounded
                    : Icons.account_balance_wallet_outlined,
                size: 26,
                color: low ? AppColores.error : AppColores.primary,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    // Con letra grande el monto baja a otra línea.
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(
                          'Mi saldo',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        if (amount != null)
                          Text(
                            pesos(amount),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: palette.textPrimary,
                            ),
                          ),
                      ],
                    ),
                    Text(
                      low
                          ? 'Recarga saldo para aceptar nuevas solicitudes'
                          : 'Saldo para comisiones de carreras',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
