import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/vehicle_form.dart';
import 'package:taxi_app/ui/core/widgets/vehicle_form_fields.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/elegir_origen_imagen_sheet.dart';

import '../view_models/driver_registration_view_model.dart';

/// "Ser conductor": registra el vehículo y entra al inicio del conductor con
/// la bienvenida.
class DriverRegistrationScreen extends StatefulWidget {
  const DriverRegistrationScreen({super.key});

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
  );
  final _plate = TextEditingController();
  final _model = TextEditingController();
  final _color = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm.load.addListener(_fill);
  }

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
      Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
        RutasApp.conductorInicio,
        (_) => false,
        arguments: const {'mostrarBienvenida': true},
      );
    } else if (_vm.submit.error) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo enviar el registro',
        mensaje: 'Revisa tu conexión e inténtalo de nuevo.',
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
                Text(
                  'Registra tu vehículo',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Un administrador revisará tus datos y activará tu '
                  'membresía para que empieces a recibir viajes.',
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.4,
                    color: palette.textSecondary,
                  ),
                ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
