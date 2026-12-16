import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/admin_driver/view_models/admin_driver_view_model.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_navigation.dart';
import 'package:taxi_app/ui/admin_home/widgets/pending_list.dart'
    show showAdminSheet;
import 'package:taxi_app/ui/admin_memberships/widgets/payment_tile.dart';
import 'package:taxi_app/ui/admin_users/widgets/client_sheet.dart'
    show confirmDisable;
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/ui/driver_comments/widgets/driver_comments_screen.dart';
import 'package:taxi_app/ui/trip_history/widgets/trip_history_screen.dart';
import 'package:taxi_app/utils/colombia_time.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Ficha del conductor para el administrador.
class AdminDriverScreen extends StatefulWidget {
  const AdminDriverScreen({super.key, required this.driverId});

  final String driverId;

  @override
  State<AdminDriverScreen> createState() => _AdminDriverScreenState();
}

class _AdminDriverScreenState extends State<AdminDriverScreen> {
  late final _vm = AdminDriverViewModel(
    driverId: widget.driverId,
    auth: context.read(),
    users: context.read(),
    pauses: context.read(),
    memberships: context.read(),
    trips: context.read(),
    reports: context.read(),
    externalApps: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _contact(Future<bool> Function() open) async {
    if (await open() || !mounted) return;
    mostrarAvisoAdvertencia(
      context,
      titulo: 'No se pudo abrir',
      mensaje: 'Su celular: ${_vm.driver?.profile.phone ?? '—'}',
    );
  }

  /// `true` si se guardó.
  bool _told(Command<void> command, String done) {
    if (!mounted) return false;
    if (command.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se guardó',
        mensaje: '$error',
      );
      return false;
    }
    mostrarAvisoExito(context, titulo: done, mensaje: _vm.driver?.name ?? '');
    return true;
  }

  Future<void> _revoke(ManagedUser driver) async {
    if (!await mostrarConfirmacion(
      context,
      titulo: 'Revocar membresía',
      mensaje:
          '${driver.name} dejará de recibir viajes enseguida y perderá los '
          'días que le quedan.',
      accion: 'Revocar',
      peligro: true,
    )) {
      return;
    }
    await _vm.act.execute(DriverAction.revokeMembership);
    _told(_vm.act, 'Membresía revocada');
  }

  Future<void> _removeDriver(ManagedUser driver) async {
    if (!await mostrarConfirmacion(
      context,
      titulo: 'Quitar como conductor',
      mensaje:
          '${driver.name} volverá a ser cliente y perderá su membresía. Para '
          'conducir otra vez tendrá que pedirlo de nuevo.',
      accion: 'Quitar',
      peligro: true,
    )) {
      return;
    }
    await _vm.act.execute(DriverAction.removeDriver);
    if (_told(_vm.act, 'Ya no es conductor') && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _setDisabled(ManagedUser driver, bool disabled) async {
    if (disabled && !await confirmDisable(context, driver.name)) return;
    await _vm.act.execute(
      disabled ? DriverAction.disable : DriverAction.enable,
    );
    _told(_vm.act, disabled ? 'Usuario deshabilitado' : 'Usuario habilitado');
  }

  Future<void> _pause(Duration duration) async {
    await _vm.pauseFor.execute(duration);
    _told(
      _vm.pauseFor,
      duration == Duration.zero ? 'Pausa quitada' : 'Conductor en pausa',
    );
  }

  void _choosePause() => showAdminSheet(
    context,
    title: '¿Cuánto tiempo?',
    listenable: _vm,
    builder: (sheet) => Column(
      children: [
        for (final (text, duration) in const [
          ('1 hora', Duration(hours: 1)),
          ('24 horas', Duration(hours: 24)),
          ('7 días', Duration(days: 7)),
        ])
          FilaOpcion(
            icono: Icons.pause_circle_outline_rounded,
            titulo: text,
            onTap: () {
              Navigator.of(sheet).pop();
              _pause(duration);
            },
          ),
      ],
    ),
  );

  void _showPayments() => showAdminSheet(
    context,
    title: 'Pagos de membresía',
    listenable: _vm,
    builder: (_) => Column(
      children: [
        for (final payment in _vm.payments)
          PaymentTile(payment, showDriver: false),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Conductor'),
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final driver = _vm.driver;
        if (driver == null) {
          return _vm.isLoading
              ? const Center(child: CircularProgressIndicator())
              : const SingleChildScrollView(
                  child: EmptyTrips(
                    icon: Icons.person_off_outlined,
                    title: 'No se pudo ver este conductor',
                    message:
                        'Revisa tu conexión. Puede que ya no exista la cuenta.',
                  ),
                );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 18,
                  children: [
                    _Header(driver, pausedUntil: _vm.pausedUntil),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: AppButton(
                            label: 'Llamar',
                            leading: Icons.call_rounded,
                            secondary: true,
                            height: 48,
                            onPressed: () => _contact(_vm.call),
                          ),
                        ),
                        Expanded(
                          child: AppButton(
                            label: 'WhatsApp',
                            leading: Icons.chat_rounded,
                            secondary: true,
                            height: 48,
                            onPressed: () => _contact(_vm.write),
                          ),
                        ),
                      ],
                    ),
                    _Stats(_vm, driver),
                    _Membership(
                      driver,
                      now: _vm.now,
                      busy: _vm.isBusy,
                      onRenew: () =>
                          AdminNavigation.toActivation(context, driver),
                      onRevoke: () => _revoke(driver),
                    ),
                    _history(driver),
                    _actions(driver),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _history(ManagedUser driver) => SeccionAgrupada(
    titulo: 'Historial',
    children: [
      FilaOpcion(
        icono: Icons.route_outlined,
        titulo: 'Sus viajes',
        onTap: () =>
            _push(TripHistoryScreen(asDriver: true, driverId: driver.id)),
      ),
      FilaOpcion(
        icono: Icons.rate_review_outlined,
        titulo: 'Comentarios',
        onTap: () => _push(DriverCommentsScreen(driverId: driver.id)),
      ),
      FilaOpcion(
        icono: Icons.receipt_long_outlined,
        titulo: 'Pagos de membresía',
        subtitulo: _vm.payments.isEmpty
            ? 'Ninguno guardado todavía'
            : '${_vm.payments.length} · el último, ${amountText(_vm.payments.first.amount)}',
        onTap: _vm.payments.isEmpty ? null : _showPayments,
      ),
    ],
  );

  Widget _actions(ManagedUser driver) {
    final busy = _vm.isBusy;
    return SeccionAgrupada(
      titulo: 'Acciones',
      children: [
        if (_vm.pausedUntil == null)
          FilaOpcion(
            icono: Icons.pause_circle_outline_rounded,
            titulo: 'Pausar',
            subtitulo: 'Deja de recibir solicitudes por un tiempo',
            onTap: busy ? null : _choosePause,
          )
        else
          FilaOpcion(
            icono: Icons.play_circle_outline_rounded,
            titulo: 'Quitar la pausa',
            onTap: busy ? null : () => _pause(Duration.zero),
          ),
        if (driver.isDisabled)
          FilaOpcion(
            icono: Icons.lock_open_rounded,
            titulo: 'Habilitar',
            subtitulo: 'Podrá volver a entrar a la app',
            onTap: busy ? null : () => _setDisabled(driver, false),
          )
        else
          FilaOpcion(
            icono: Icons.block_rounded,
            titulo: 'Deshabilitar',
            subtitulo: 'No podrá entrar a la app',
            peligro: true,
            onTap: busy ? null : () => _setDisabled(driver, true),
          ),
        FilaOpcion(
          icono: Icons.person_remove_outlined,
          titulo: 'Quitar como conductor',
          peligro: true,
          onTap: busy ? null : () => _removeDriver(driver),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.driver, {required this.pausedUntil});

  final ManagedUser driver;
  final DateTime? pausedUntil;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final photo = driver.profile.photoUrl;
    final pausedUntil = this.pausedUntil;
    return Column(
      spacing: 6,
      children: [
        Semantics(
          button: photo.isNotEmpty,
          label: 'Foto de ${driver.name}',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: photo.isEmpty
                ? null
                : () => mostrarFotoPantallaCompleta(context, photo),
            child: PartyAvatar(name: driver.name, photoUrl: photo, radius: 44),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          driver.name,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
        for (final text in [driver.vehicleText, driver.profile.phone])
          if (text.isNotEmpty)
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, color: palette.textSecondary),
            ),
        if (driver.isDisabled)
          StatusTag('Deshabilitado', color: palette.errorText),
        if (pausedUntil != null)
          StatusTag(
            'En pausa hasta el '
            '${DateFormat('d/MM, h:mm a').format(colombiaTime(pausedUntil))}',
            color: AppColores.primary,
          ),
      ],
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats(this.vm, this.driver);

  final AdminDriverViewModel vm;
  final ManagedUser driver;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final profile = driver.profile.driver;
    Widget stat(String value, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Row(
        children: [
          stat(
            profile.ratingCount > 0 ? profile.rating.toStringAsFixed(1) : '–',
            'Calificación',
          ),
          stat('${vm.tripCount ?? '–'}', 'Viajes'),
          stat('${vm.cancellations}', 'Canceló hoy'),
          stat('${vm.reportCount ?? '–'}', 'Reportes'),
        ],
      ),
    );
  }
}

class _Membership extends StatelessWidget {
  const _Membership(
    this.driver, {
    required this.now,
    required this.busy,
    required this.onRenew,
    required this.onRevoke,
  });

  final ManagedUser driver;
  final DateTime now;
  final bool busy;
  final VoidCallback onRenew;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final profile = driver.profile.driver;
    final active = profile.hasMembershipAt(now);
    final expires = profile.membershipExpiresAt;
    final days = profile.membershipDays ?? 0;
    final left = driver.membershipDaysLeft(now) ?? 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'Membresía',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              StatusTag(
                membershipText(driver, now),
                color: !active
                    ? palette.errorText
                    : driver.isExpiringAt(now)
                    ? AppColores.primary
                    : palette.successText,
              ),
            ],
          ),
          if (active && days > 0 && expires != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: (left / days).clamp(0, 1).toDouble(),
                minHeight: 8,
                backgroundColor: palette.grey200,
                color: AppColores.primary,
                semanticsLabel: 'Días que le quedan',
              ),
            ),
          if (expires != null)
            Text(
              '${expires.isAfter(now) ? 'Hasta el' : 'Terminó el'} '
              '${dateText(expires)}'
              '${days > 0 ? ' · plan de ${daysText(days)}' : ''}',
              style: TextStyle(fontSize: 14, color: palette.textSecondary),
            ),
          if (driver.statusAt(now) == DriverStatus.pending)
            Text(
              driver.receiptUrl.isEmpty
                  ? 'Pidió activarse y no ha enviado el comprobante.'
                  : 'Envió un comprobante que falta revisar.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          Row(
            spacing: 10,
            children: [
              if (active)
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      style: dangerOutlinedStyle(context),
                      onPressed: busy ? null : onRevoke,
                      child: const FittedBox(child: Text('Revocar')),
                    ),
                  ),
                ),
              Expanded(
                child: AppButton(
                  label: active ? 'Renovar' : 'Activar',
                  height: 48,
                  onPressed: busy ? null : onRenew,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
