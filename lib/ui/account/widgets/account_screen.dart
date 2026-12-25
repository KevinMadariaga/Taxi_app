import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/ui/core/client_ratings.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/validators/vehiculo_validator.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/identity_validation/widgets/identity_status_banner.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import '../view_models/account_view_model.dart';
import 'account_header.dart';
import 'account_navigation.dart';
import 'account_options.dart';
import 'profile_info_screen.dart';
import 'settings_screen.dart';

/// Pestaña "Cuenta" del cliente y del conductor: mismo diseño; el
/// conductor suma su vehículo y, con la comisión activa, su saldo.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.isDriver});

  final bool isDriver;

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

  Future<void> _openVehicles() async {
    await AccountNavigation.toVehicles(context);
    if (mounted) await _vm.load.execute();
  }

  static String _vehicleDetail(AccountProfile profile) {
    final driver = profile.driver;
    return [
      switch (driver.vehicleType) {
        'moto' => 'Moto',
        'carro' => 'Carro',
        _ => 'Sin definir',
      },
      VehiculoValidator.descripcion(driver.vehicleModel, driver.vehicleColor),
      (driver.plate ?? '').toUpperCase(),
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  /// 004 RF-25, "Cuenta, fila".
  static String? _identityLabel(IdentityState? state) => switch (state) {
    null => null,
    IdentityState.unverified => 'Sin validar',
    IdentityState.inReview => 'En revisión',
    IdentityState.rejected => 'Por corregir',
    IdentityState.blocked => 'Bloqueada',
    IdentityState.verified => 'Validada',
  };

  /// 004 RF-25, "Cuenta, fila del registro". Sin validar ni registro, por
  /// enviar.
  static String _registrationLabel(RegistrationState state) => switch (state) {
    RegistrationState.pending => 'En revisión',
    RegistrationState.rejected => 'Por corregir',
    RegistrationState.approved => 'Aprobado',
    RegistrationState.unconfirmed || RegistrationState.none => 'Por enviar',
    RegistrationState.blocked => 'Validación bloqueada · Escribe a soporte',
  };

  static String _cardLabel(CardState state) => switch (state) {
    CardState.approved => 'Aprobada',
    CardState.inReview => 'En revisión',
    CardState.rejected => 'Por corregir',
    CardState.none => 'Por enviar',
  };

  void _toRegistration() => AccountNavigation.toDriverRegistration(context);

  /// Sin foto o modelo el servidor no recibe la tarjeta: primero el vehículo.
  void _toCard(String type) => _vm.profile?.driver.isVehicleComplete ?? false
      ? Navigator.of(
          context,
        ).pushNamed(RutasApp.tarjetaPropiedad, arguments: {'tipo': type})
      : AccountNavigation.toVehicles(context);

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
                    trips: _vm.completedTrips,
                    rating: isDriver
                        ? _driverRating(profile)
                        : _clientRating(context),
                  ),
                  if ((isDriver ||
                          profile.isRegisteredDriver ||
                          // Rechazado por el vehículo: ya no tiene foto.
                          _vm.registration == RegistrationState.rejected) &&
                      _vm.registration != null)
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
                  AccountGroup([
                    AccountOption(
                      icon: Icons.person_outline_rounded,
                      title: 'Información del perfil',
                      subtitle: isDriver
                          ? 'Nombre, celular, foto y cobro'
                          : 'Nombre, celular y foto',
                      onTap: () => AccountNavigation.push<void>(
                        context,
                        ProfileInfoScreen(viewModel: _vm),
                      ),
                    ),
                    AccountOption(
                      icon: Icons.verified_user_outlined,
                      title: 'Validar identidad',
                      // Debajo y no al lado: con letra grande no cabe.
                      subtitle: _identityLabel(_vm.identity),
                      onTap: () => Navigator.of(
                        context,
                      ).pushNamed(RutasApp.validarIdentidad),
                    ),
                    if ((isDriver ||
                            profile.isRegisteredDriver ||
                            // Rechazado por el vehículo: ya no tiene foto.
                            _vm.registration == RegistrationState.rejected) &&
                        _vm.registration != null)
                      AccountOption(
                        icon: Icons.assignment_outlined,
                        title: 'Registro de conductor',
                        subtitle: _registrationLabel(_vm.registration!),
                        onTap: switch (_vm.registration!) {
                          RegistrationState.pending ||
                          RegistrationState.approved => null,
                          RegistrationState.blocked =>
                            () => AccountNavigation.toSupportChat(
                              context,
                              isDriver: isDriver,
                            ),
                          _ => _toRegistration,
                        },
                      ),
                    if (_vm.card case final card?)
                      AccountOption(
                        icon: Icons.badge_outlined,
                        title: 'Tarjeta de propiedad',
                        subtitle: _cardLabel(card.state),
                        onTap: switch (card.state) {
                          CardState.none ||
                          CardState.rejected => () => _toCard(card.type),
                          _ => null,
                        },
                      ),
                    if (isDriver) ...[
                      AccountOption(
                        icon: profile.driver.isMoto
                            ? Icons.two_wheeler_rounded
                            : Icons.directions_car_outlined,
                        title: 'Vehículo',
                        subtitle: _vehicleDetail(profile),
                        onTap: _openVehicles,
                      ),
                      AccountOption(
                        icon: Icons.swap_horiz_rounded,
                        title: 'Volver a ser cliente',
                        subtitle: 'Pide viajes como pasajero',
                        highlighted: true,
                        loading: _vm.switchRole.running,
                        onTap: _switchRole,
                      ),
                    ] else if (profile.isRegisteredDriver)
                      AccountOption(
                        icon: Icons.local_taxi_rounded,
                        title: 'Modo conductor',
                        subtitle: 'Entra como conductor',
                        highlighted: true,
                        loading: _vm.switchRole.running,
                        onTap: _switchRole,
                      )
                    else
                      AccountOption(
                        icon: Icons.local_taxi_rounded,
                        title: 'Ser conductor',
                        subtitle: 'Empieza a recibir viajes',
                        highlighted: true,
                        onTap: () =>
                            AccountNavigation.toDriverRegistration(context),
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
