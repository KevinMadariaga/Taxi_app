import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/validators/vehiculo_validator.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/account_view_model.dart';
import 'account_navigation.dart';
import 'account_options.dart';
import 'identity_card.dart';
import 'payment_accounts_screen.dart';

/// "Datos del conductor": identidad, registro, tarjeta de propiedad,
/// vehículo y datos de cobro, con el estado de cada uno. Comparte el ViewModel de Cuenta.
class DriverInfoScreen extends StatelessWidget {
  const DriverInfoScreen({super.key, required this.viewModel});

  final AccountViewModel viewModel;

  Future<void> _openVehicles(BuildContext context) async {
    await AccountNavigation.toVehicles(context);
    if (context.mounted) await viewModel.load.execute();
  }

  Future<void> _openPayments(
    BuildContext context,
    PaymentAccounts accounts,
  ) async {
    final saved = await AccountNavigation.push<bool>(
      context,
      PaymentAccountsScreen(userId: viewModel.userId!, accounts: accounts),
    );
    if (saved == true && context.mounted) await viewModel.load.execute();
  }

  static String _paymentsDetail(PaymentAccounts accounts) => accounts.isEmpty
      ? 'Sin registrar'
      : [
          if (accounts.nequi.isNotEmpty) 'Nequi ${accounts.nequi}',
          if (accounts.account.isNotEmpty)
            '${accounts.bank} ${accounts.account}'.trim(),
        ].join(' · ');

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

  /// Sin foto o modelo el servidor no recibe la tarjeta: primero el vehículo.
  void _toCard(BuildContext context, String type) =>
      viewModel.profile?.driver.isVehicleComplete ?? false
      ? Navigator.of(
          context,
        ).pushNamed(RutasApp.tarjetaPropiedad, arguments: {'tipo': type})
      : AccountNavigation.toVehicles(context);

  static String _cardLabel(CardState state) => switch (state) {
    CardState.approved => 'Aprobada',
    CardState.inReview => 'En revisión',
    CardState.rejected => 'Por corregir',
    CardState.none => 'Por enviar',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Datos del conductor'),
    body: ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) => SingleChildScrollView(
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
            child: AccountGroup([
              AccountOption(
                icon: Icons.verified_user_outlined,
                title: 'Validar identidad',
                // Debajo y no al lado: con letra grande no cabe.
                subtitle: identityLabel(viewModel.identity),
                onTap: () =>
                    Navigator.of(context).pushNamed(RutasApp.validarIdentidad),
              ),
              if (viewModel.registration != null)
                _RegistrationOption(viewModel: viewModel),
              if (viewModel.card case final card?)
                AccountOption(
                  icon: Icons.badge_outlined,
                  title: 'Tarjeta de propiedad',
                  subtitle: _cardLabel(card.state),
                  onTap: switch (card.state) {
                    CardState.none ||
                    CardState.rejected => () => _toCard(context, card.type),
                    _ => null,
                  },
                ),
              if (viewModel.profile case final profile?) ...[
                AccountOption(
                  icon: profile.driver.isMoto
                      ? Icons.two_wheeler_rounded
                      : Icons.directions_car_outlined,
                  title: 'Vehículo',
                  subtitle: _vehicleDetail(profile),
                  onTap: () => _openVehicles(context),
                ),
                AccountOption(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Datos de cobro',
                  subtitle: _paymentsDetail(profile.payments),
                  onTap: () => _openPayments(context, profile.payments),
                ),
              ],
            ]),
          ),
        ),
      ),
    ),
  );
}

/// Fila "Registro de conductor"; solo con [AccountViewModel.registration].
class _RegistrationOption extends StatelessWidget {
  const _RegistrationOption({required this.viewModel});

  final AccountViewModel viewModel;

  /// 004 RF-25, "Cuenta, fila del registro". Sin validar ni registro, por
  /// enviar.
  static String _registrationLabel(RegistrationState state) => switch (state) {
    RegistrationState.pending => 'En revisión',
    RegistrationState.rejected => 'Por corregir',
    RegistrationState.approved => 'Aprobado',
    RegistrationState.unconfirmed || RegistrationState.none => 'Por enviar',
    RegistrationState.blocked => 'Validación bloqueada · Escribe a soporte',
  };

  @override
  Widget build(BuildContext context) => AccountOption(
    icon: Icons.assignment_outlined,
    title: 'Registro de conductor',
    subtitle: _registrationLabel(viewModel.registration!),
    onTap: switch (viewModel.registration!) {
      RegistrationState.pending || RegistrationState.approved => null,
      RegistrationState.blocked => () => AccountNavigation.toSupportChat(
        context,
        isDriver: viewModel.isDriver,
      ),
      _ => () => AccountNavigation.toDriverRegistration(context),
    },
  );
}
