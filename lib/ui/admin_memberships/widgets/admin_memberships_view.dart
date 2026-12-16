import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_navigation.dart';
import 'package:taxi_app/ui/admin_memberships/view_models/admin_memberships_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

import 'payment_tile.dart';

const _months = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', //
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Sección "Membresías" del panel: a quién se le vence, avisarle, renovarle y
/// los pagos del mes.
class AdminMembershipsView extends StatefulWidget {
  const AdminMembershipsView({super.key});

  @override
  State<AdminMembershipsView> createState() => _AdminMembershipsViewState();
}

class _AdminMembershipsViewState extends State<AdminMembershipsView> {
  late final _vm = AdminMembershipsViewModel(
    users: context.read(),
    memberships: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _remind() async {
    final count = _vm.drivers.length;
    final confirmed = await mostrarConfirmacion(
      context,
      titulo: 'Enviar recordatorio',
      mensaje: count == 1
          ? 'Le llega un aviso al teléfono con la fecha en que vence.'
          : 'A los $count les llega un aviso al teléfono con la fecha en que '
                'vence.',
      accion: 'Enviar',
      icono: Icons.notifications_active_outlined,
    );
    if (!confirmed) return;
    await _vm.remind.execute();
    if (!mounted) return;
    switch (_vm.remind.result) {
      case Ok(value: 0):
        mostrarAvisoAdvertencia(
          context,
          titulo: 'No le llegó a nadie',
          mensaje: 'Ninguno tiene los avisos activos en su teléfono.',
        );
      case Ok(:final value):
        mostrarAvisoExito(
          context,
          titulo: 'Recordatorio enviado',
          mensaje: value == count
              ? 'Les llegó a todos.'
              : 'Le llegó a $value de $count.',
        );
      case Error(:final error):
        mostrarAvisoAdvertencia(
          context,
          titulo: 'No se envió',
          mensaje: '$error',
        );
      case null:
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Membresías'),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => _vm.isLoading
              ? const Center(child: CircularProgressIndicator())
              : _vm.failed
              ? SingleChildScrollView(
                  child: LoadError(
                    title: 'No se pudieron cargar las membresías',
                    loading: false,
                    onRetry: _vm.retry,
                  ),
                )
              : _content(context),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) {
    final drivers = _vm.drivers;
    final now = _vm.now;
    final month = _months[colombiaTime(now).month - 1];
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              spacing: 8,
              children: [
                for (final (group, text) in const [
                  (MembershipGroup.expiring, 'Por vencer'),
                  (MembershipGroup.expired, 'Vencidas'),
                  (MembershipGroup.active, 'Activas'),
                ])
                  ChipSeleccion(
                    texto: '$text ${_vm.driversIn(group).length}',
                    seleccionado: _vm.group == group,
                    onSeleccionar: () => _vm.select(group),
                  ),
              ],
            ),
          ),
        ),
        if (drivers.isEmpty)
          SliverToBoxAdapter(
            child: EmptyTrips(
              icon: Icons.workspace_premium_outlined,
              title: switch (_vm.group) {
                MembershipGroup.expiring => 'Ninguna está por vencer',
                MembershipGroup.expired => 'Ninguna está vencida',
                MembershipGroup.active => 'No hay membresías activas',
              },
              message: switch (_vm.group) {
                MembershipGroup.expiring =>
                  'Aquí salen las que vencen en los próximos '
                      '${ManagedUser.expiringDays} días.',
                MembershipGroup.expired =>
                  'Aquí salen los conductores que no han renovado.',
                MembershipGroup.active =>
                  'Aquí salen los conductores que pueden recibir viajes.',
              },
            ),
          ),
        if (drivers.isNotEmpty && _vm.group == MembershipGroup.expiring)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: AppButton(
                label: drivers.length == 1
                    ? 'Enviarle un recordatorio'
                    : 'Enviar recordatorio a los ${drivers.length}',
                leading: Icons.notifications_active_outlined,
                loading: _vm.remind.running,
                onPressed: _remind,
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: DecoratedSliver(
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.palette.borderSubtle),
            ),
            sliver: SliverList.separated(
              itemCount: drivers.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 1, color: context.palette.divider),
              itemBuilder: (_, i) => _row(context, drivers[i], now),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 26, 16, 28),
          sliver: SliverToBoxAdapter(
            child: SeccionAgrupada(
              titulo: 'Pagos de $month · ${amountText(_vm.monthTotal)}',
              children: [
                if (_vm.payments.isEmpty)
                  const FilaOpcion(
                    icono: Icons.payments_outlined,
                    titulo: 'Aún no hay pagos este mes',
                    subtitulo: 'Se guardan solos al aprobar o renovar.',
                  ),
                for (final payment in _vm.payments) PaymentTile(payment),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, ManagedUser driver, DateTime now) =>
      Material(
        type: MaterialType.transparency,
        child: ManagedUserTile(
          user: driver,
          detail: driver.vehicleText,
          tag: StatusTag(
            membershipText(driver, now),
            color: switch (_vm.group) {
              MembershipGroup.expiring => AppColores.primary,
              MembershipGroup.expired => context.palette.errorText,
              MembershipGroup.active => context.palette.successText,
            },
          ),
          trailing: TextButton(
            onPressed: () => AdminNavigation.toActivation(context, driver),
            child: const Text('Renovar'),
          ),
          onTap: () => AdminNavigation.toDriver(context, driver.id),
        ),
      );
}
