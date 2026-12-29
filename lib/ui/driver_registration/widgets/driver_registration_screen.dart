import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/core/vehicle_form.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/vehicle_form_fields.dart';
import 'package:taxi_app/ui/core/widgets/verified_badge.dart';
import 'package:taxi_app/ui/vehicle_card/view_models/vehicle_card_view_model.dart';
import 'package:taxi_app/ui/vehicle_card/widgets/vehicle_card_screen.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/elegir_origen_imagen_sheet.dart';

import '../view_models/driver_registration_view_model.dart';

/// Abre "Ser conductor" desde un aviso, que puede ser viejo: a quien ya es
/// conductor no, porque enviarlo otra vez devuelve su tarjeta a revisión.
Future<void> openDriverRegistration(NavigatorState navigator) async {
  final session = await navigator.context.read<SessionRepository>().read();
  if (session.role == UserRole.driver || !navigator.mounted) return;
  await navigator.push(
    MaterialPageRoute<void>(builder: (_) => const DriverRegistrationScreen()),
  );
}

/// "Ser conductor": registra el vehículo y entra al inicio del conductor con
/// la bienvenida.
class DriverRegistrationScreen extends StatefulWidget {
  const DriverRegistrationScreen({super.key, this.takeCardPhoto});

  /// Solo para pruebas: la cámara de la tarjeta de propiedad.
  final TakeCardPhoto? takeCardPhoto;

  @override
  State<DriverRegistrationScreen> createState() =>
      _DriverRegistrationScreenState();
}

class _DriverRegistrationScreenState extends State<DriverRegistrationScreen> {
  late final _vm = DriverRegistrationViewModel(
    auth: context.read(),
    users: context.read(),
    session: context.read(),
    location: context.read(),
    notifications: context.read(),
    driverStatus: context.read(),
  );
  final _plate = TextEditingController();
  final _model = TextEditingController();
  final _color = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm.load.addListener(_fill);
    _plate.addListener(_syncPlate);
  }

  void _syncPlate() => _vm.setPlate(_plate.text);

  /// Solo lo que la persona no haya empezado a escribir.
  void _fill() {
    if (_vm.load.result case Ok(:final value)) {
      if (_plate.text.isEmpty) _plate.text = value.plate;
      if (_model.text.isEmpty) _model.text = value.model;
      if (_color.text.isEmpty) _color.text = value.color;
    }
  }

  @override
  void dispose() {
    _vm.load.removeListener(_fill);
    _plate.removeListener(_syncPlate);
    _vm.dispose();
    _plate.dispose();
    _model.dispose();
    _color.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final source = await mostrarElegirOrigenImagen(context);
    if (source == null) return;
    final problem = await _vm.pickPhoto(source);
    if (problem != null && mounted) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'Esa foto no sirve',
        mensaje: problem,
      );
    }
  }

  Future<void> _takeCard() async {
    final photos = await Navigator.of(context).push<CardPhotos>(
      MaterialPageRoute(
        builder: (_) => VehicleCardScreen(
          type: _vm.type.firestoreKey,
          takePhoto: widget.takeCardPhoto,
        ),
      ),
    );
    if (photos != null) _vm.setCard(photos);
  }

  Future<void> _submit() async {
    final VehicleForm form = (
      plate: _plate.text,
      model: _model.text,
      color: _color.text,
    );
    if (!_vm.validate(form)) {
      HapticFeedback.mediumImpact();
      return;
    }
    await _vm.submit.execute(form);
    if (!mounted) return;
    if (_vm.submit.completed) {
      final navigator = Navigator.of(context, rootNavigator: true);
      // Si cierra sin enviarlas, el inicio del conductor se las sigue pidiendo.
      if (_vm.needsFacePhotos) {
        await navigator.pushNamed(RutasApp.validarIdentidad);
        if (!navigator.mounted) return;
      }
      navigator.pushNamedAndRemoveUntil(RutasApp.conductorInicio, (_) => false);
    } else if (_vm.submit.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: error is CardChangedException
            ? 'Tarjeta de propiedad'
            : 'No se pudo enviar el registro',
        mensaje: error is AppException
            ? error.message
            : 'Revisa tu conexión e inténtalo de nuevo.',
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _vm, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final palette = context.palette;
    final busy = _vm.submit.running;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Ser conductor'),
      bottomNavigationBar: BarraAccionInferior(
        texto: 'Enviar registro',
        icono: Icons.send_rounded,
        cargando: busy,
        onPressed: _submit,
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_vm.identityVerified) ...[
                  const _IdentityDone(),
                  const SizedBox(height: 20),
                ],
                Text(
                  'Registra tu vehículo',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: palette.textPrimary,
                  ),
                ),
                if (_vm.asksIdentity) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Después valida tu identidad: cuando un administrador la '
                    'apruebe, podrás aceptar viajes.',
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.4,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 26),
                const FormSectionTitle(
                  '¿Qué conduces?',
                  'Solo verás solicitudes de pasajeros para ese tipo de '
                      'vehículo.',
                ),
                VehicleTypeSelector(
                  selected: _vm.type,
                  onSelected: busy ? null : _vm.select,
                ),
                const SizedBox(height: 26),
                VehicleFormFields(
                  type: _vm.type,
                  photo: _vm.photo,
                  photoUrl: _vm.photoUrl,
                  plate: _plate,
                  model: _model,
                  color: _color,
                  errors: _vm.errors,
                  enabled: !busy,
                  onPickPhoto: _pickPhoto,
                  onChanged: _vm.clearErrors,
                ),
                const SizedBox(height: 26),
                FormSectionTitle(
                  'Tarjeta de propiedad',
                  'Toma una foto del frente y otra del reverso de la tarjeta '
                      'de propiedad (licencia de tránsito) de tu '
                      '${_vm.type.label.toLowerCase()}. Un administrador de '
                      'Ride la revisará con tu placa. Solo la ven tú y los '
                      'administradores.',
                ),
                _CardSection(
                  sent: _vm.reusableCard != null,
                  ready: _vm.card != null,
                  error: _vm.cardError,
                  onTake: busy ? null : _takeCard,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La identidad ya la validó como cliente: solo le falta el vehículo.
class _IdentityDone extends StatelessWidget {
  const _IdentityDone();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VerifiedBadge.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        spacing: 12,
        children: [
          const ExcludeSemantics(child: VerifiedBadge(size: 34)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  'Identidad validada',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  'No tienes que repetir las fotos de tu cara.',
                  style: TextStyle(fontSize: 14, color: palette.textPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta ya enviada, fotos listas o el botón para tomarlas (RF-39).
class _CardSection extends StatelessWidget {
  const _CardSection({
    required this.sent,
    required this.ready,
    required this.error,
    required this.onTake,
  });

  final bool sent;
  final bool ready;
  final String? error;
  final VoidCallback? onTake;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final error = this.error;
    if (sent || ready) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.borderSubtle),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: palette.successText),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    sent
                        ? 'Tarjeta de propiedad ya enviada'
                        : 'Fotos de la tarjeta listas',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (ready) ...[
            const SizedBox(height: 10),
            AppButton(
              label: 'Tomar de nuevo',
              secondary: true,
              height: 44,
              leading: Icons.photo_camera_outlined,
              onPressed: onTake,
            ),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: 'Tomar fotos de la tarjeta',
          secondary: true,
          leading: Icons.photo_camera_outlined,
          onPressed: onTake,
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: controlColors(context).error,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  error,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: controlColors(context).error,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
