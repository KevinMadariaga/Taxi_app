import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/admin_activation/view_models/admin_activation_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/fare_field.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/utils/phone.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Aprobar o renovar a un conductor con su comprobante a la vista.
class AdminActivationScreen extends StatefulWidget {
  const AdminActivationScreen({super.key, required this.driver});

  final ManagedUser driver;

  @override
  State<AdminActivationScreen> createState() => _AdminActivationScreenState();
}

class _AdminActivationScreenState extends State<AdminActivationScreen> {
  late final _vm = AdminActivationViewModel(
    driver: widget.driver,
    auth: context.read(),
    memberships: context.read(),
  );
  final _amount = TextEditingController();
  final _days = TextEditingController();

  @override
  void dispose() {
    _vm.dispose();
    _amount.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _vm.approve.execute();
    if (!mounted) return;
    if (_vm.approve.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se aprobó',
        mensaje: '$error',
      );
      return;
    }
    mostrarAvisoExito(
      context,
      titulo: _vm.isRenewal ? 'Membresía renovada' : 'Membresía activada',
      mensaje: '${widget.driver.name} · ${daysText(_vm.days)}',
    );
    Navigator.of(context).pop();
  }

  Future<void> _write() async {
    final opened = await context.read<ExternalAppsRepository>().openWhatsApp(
      phone: whatsAppNumber(widget.driver.profile.phone),
      message:
          'Hola ${widget.driver.profile.firstName}, te escribimos de Ride por '
          'tu membresía.',
    );
    if (opened || !mounted) return;
    mostrarAvisoAdvertencia(
      context,
      titulo: 'No se pudo abrir WhatsApp',
      mensaje: 'Su celular: ${widget.driver.profile.phone}',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(
      context,
      titulo: _vm.isRenewal ? 'Renovar membresía' : 'Revisar activación',
    ),
    // Con el teclado abierto se continúa con "Listo".
    bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : _footer(context),
    body: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [
                _Who(widget.driver),
                _Vehicle(widget.driver),
                _Receipt(widget.driver.receiptUrl),
                ListenableBuilder(
                  listenable: _vm,
                  builder: (context, _) => _form(context),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _form(BuildContext context) {
    final ends = _vm.endsAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Question('¿Cuántos días?'),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final days in AdminActivationViewModel.suggestedDays)
              ChipSeleccion(
                texto: '$days',
                seleccionado: !_vm.isCustom && _vm.days == days,
                onSeleccionar: () => _vm.chooseDays(days),
              ),
            ChipSeleccion(
              texto: 'Otro',
              seleccionado: _vm.isCustom,
              onSeleccionar: () {
                _vm.chooseCustom();
                _vm.writeDays(_days.text);
              },
            ),
          ],
        ),
        if (_vm.isCustom) ...[
          const SizedBox(height: 12),
          Center(
            child: SizedBox(
              width: 150,
              child: TextField(
                controller: _days,
                autofocus: true,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                onChanged: _vm.writeDays,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
                decoration: const InputDecoration(hintText: 'Días'),
              ),
            ),
          ),
        ],
        const SizedBox(height: 22),
        const _Question('¿Cuánto pagó?'),
        const SizedBox(height: 10),
        FareField(
          controller: _amount,
          error: null,
          hint: '0',
          onChanged: () => _vm.writeAmount(_amount.text),
          onSubmitted: () => FocusManager.instance.primaryFocus?.unfocus(),
        ),
        const SizedBox(height: 14),
        Text(
          ends == null
              ? 'Escribe entre 1 y ${AdminActivationViewModel.maxDays} días.'
              : 'Vence el ${dateText(ends)}. '
                    '${_vm.hasAmount ? 'El pago queda guardado.' : 'Escribe el valor; si fue gratis, 0.'}',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: context.palette.textSecondary),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.palette.surface,
      border: Border(top: BorderSide(color: context.palette.borderSubtle)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Row(
            spacing: 10,
            children: [
              Expanded(
                child: AppButton(
                  label: 'Escribirle',
                  leading: Icons.chat_rounded,
                  secondary: true,
                  onPressed: _write,
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: Listenable.merge([_vm, _vm.approve]),
                  builder: (context, _) => AppButton(
                    label: _vm.isRenewal ? 'Renovar' : 'Aprobar',
                    leading: Icons.check_rounded,
                    loading: _vm.approve.running,
                    onPressed: _vm.canApprove ? _approve : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w800,
      color: context.palette.textPrimary,
    ),
  );
}

class _Who extends StatelessWidget {
  const _Who(this.driver);

  final ManagedUser driver;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final asked = driver.activationRequestedAt;
    final status = driver.statusAt(now);
    return Row(
      spacing: 14,
      children: [
        PartyAvatar(
          name: driver.name,
          photoUrl: driver.profile.photoUrl,
          radius: 32,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                driver.name,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: context.palette.textPrimary,
                ),
              ),
              Text(
                [
                  if (driver.profile.phone.isNotEmpty) driver.profile.phone,
                  if (status == DriverStatus.pending && asked != null)
                    'lo pidió ${agoText(asked, now)}',
                ].join(' · '),
                style: TextStyle(
                  fontSize: 14,
                  color: context.palette.textSecondary,
                ),
              ),
              status == DriverStatus.pending
                  ? const StatusTag('Pendiente', color: AppColores.primary)
                  : StatusTag(membershipText(driver, now)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Vehicle extends StatelessWidget {
  const _Vehicle(this.driver);

  final ManagedUser driver;

  @override
  Widget build(BuildContext context) {
    final profile = driver.profile.driver;
    final vehicle = '${profile.vehicleModel} ${profile.vehicleColor}'.trim();
    final photo = profile.vehiclePhotoUrl ?? '';
    return SeccionAgrupada(
      titulo: 'Vehículo',
      children: [
        FilaDato(
          icono: profile.isMoto
              ? Icons.two_wheeler_rounded
              : Icons.directions_car_outlined,
          etiqueta: profile.isMoto ? 'Moto' : 'Carro',
          valor: vehicle.isEmpty ? 'Sin modelo ni color' : vehicle,
        ),
        FilaDato(
          icono: Icons.pin_outlined,
          etiqueta: 'Placa',
          valor: (profile.plate ?? '').isEmpty
              ? 'Sin placa'
              : profile.plate!.toUpperCase(),
        ),
        FilaOpcion(
          icono: Icons.photo_outlined,
          titulo: photo.isEmpty
              ? 'Sin foto del vehículo'
              : 'Ver la foto del vehículo',
          onTap: photo.isEmpty
              ? null
              : () => mostrarFotoPantallaCompleta(context, photo),
        ),
      ],
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt(this.url);

  final String url;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (url.isEmpty) {
      return const SeccionAgrupada(
        titulo: 'Comprobante',
        children: [
          FilaDato(
            icono: Icons.receipt_long_outlined,
            etiqueta: 'No lo envió por la app',
            valor: 'Revisa si lo mandó por WhatsApp.',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const _Question('Comprobante'),
        Semantics(
          button: true,
          label: 'Ampliar el comprobante',
          child: Material(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => mostrarFotoPantallaCompleta(context, url),
              child: Image.network(
                url,
                height: 320,
                fit: BoxFit.contain,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        height: 320,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'No se pudo cargar el comprobante. Revisa tu conexión.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
