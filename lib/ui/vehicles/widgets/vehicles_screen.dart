import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/vehicle_form.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/ui/core/widgets/vehicle_form_fields.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/elegir_origen_imagen_sheet.dart';

import '../view_models/vehicles_view_model.dart';

/// Mis vehículos: datos del carro y de la moto, y cuál está en uso.
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key});

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

typedef _Fields = ({
  TextEditingController plate,
  TextEditingController model,
  TextEditingController color,
});

class _VehiclesScreenState extends State<VehiclesScreen> {
  late final _vm = VehiclesViewModel(
    auth: context.read(),
    users: context.read(),
  );

  // Un juego por vehículo: al cambiar de carro a moto no se pierde lo escrito.
  final Map<VehicleType, _Fields> _fields = {
    for (final type in VehicleType.values)
      type: (
        plate: TextEditingController(),
        model: TextEditingController(),
        color: TextEditingController(),
      ),
  };

  @override
  void initState() {
    super.initState();
    _vm.load.addListener(_fill);
  }

  void _fill() {
    if (!_vm.load.completed) return;
    for (final MapEntry(key: type, value: f) in _fields.entries) {
      final saved = _vm.savedOf(type);
      f.plate.text = saved.plate;
      f.model.text = saved.model;
      f.color.text = saved.color;
    }
  }

  @override
  void dispose() {
    _vm.load.removeListener(_fill);
    _vm.dispose();
    for (final f in _fields.values) {
      f.plate.dispose();
      f.model.dispose();
      f.color.dispose();
    }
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

  Future<void> _save({required bool use}) async {
    final f = _fields[_vm.selected]!;
    final VehicleForm form = (
      plate: f.plate.text,
      model: f.model.text,
      color: f.color.text,
    );
    if (!_vm.validate(form)) {
      HapticFeedback.mediumImpact();
      return;
    }
    final label = _vm.selected.label;
    await _vm.save.execute((form: form, use: use));
    if (!mounted) return;
    if (_vm.save.error) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo guardar',
        mensaje: 'Revisa tu conexión e inténtalo de nuevo.',
      );
    } else if (use) {
      mostrarAvisoExito(
        context,
        titulo: 'Ahora conduces ${label.toLowerCase()}',
        mensaje: 'Recibirás solicitudes para este vehículo.',
      );
      Navigator.pop(context);
    } else {
      mostrarAvisoExito(
        context,
        titulo:
            '$label ${_vm.selected == VehicleType.moto ? 'guardada' : 'guardado'}',
        mensaje: _vm.selectedInUse
            ? 'Así te verán los pasajeros desde ahora.'
            : 'Tus datos quedaron registrados.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) {
      final loaded = _vm.inUse != null;
      return Scaffold(
        backgroundColor: context.palette.background,
        appBar: appBarNeutra(context, titulo: 'Mis vehículos'),
        bottomNavigationBar: loaded ? _buttons(context) : null,
        body: loaded
            ? _form(context)
            : Center(
                child: _vm.load.error
                    ? LoadError(
                        title: 'No pudimos cargar tus vehículos',
                        loading: _vm.load.running,
                        onRetry: _vm.load.execute,
                      )
                    : const CircularProgressIndicator(),
              ),
      );
    },
  );

  Widget _form(BuildContext context) {
    final type = _vm.selected;
    final f = _fields[type]!;
    final busy = _vm.save.running;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormSectionTitle(
                'Tus vehículos',
                'Registra carro y moto por separado. Solo recibes solicitudes '
                    'del que tengas en uso.',
              ),
              VehicleTypeSelector(
                selected: type,
                onSelected: busy ? null : _vm.select,
                status: _status,
              ),
              const SizedBox(height: 26),
              VehicleFormFields(
                // La key evita que carro y moto compartan estado.
                key: ValueKey(type),
                type: type,
                photo: _vm.photo,
                photoUrl: _vm.savedOf(type).photoUrl,
                plate: f.plate,
                model: f.model,
                color: f.color,
                errors: _vm.errors,
                enabled: !busy,
                onPickPhoto: _pickPhoto,
                onChanged: _vm.clearErrors,
              ),
              if (!_vm.selectedInUse) ...[
                const SizedBox(height: 20),
                Text(
                  '"Guardar" registra los datos sin cambiar el vehículo en '
                  'uso. "Usar" los guarda y empiezas a recibir viajes con él.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: context.palette.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _status(VehicleType type) => _vm.inUse == type
      ? _Badge('En uso', acentoMarca(context))
      : _vm.isRegistered(type)
      ? const _Badge('Registrado', AppColores.success)
      : _Badge('Sin datos', context.palette.textSecondary);

  Widget _buttons(BuildContext context) {
    final running = _vm.save.running;
    if (_vm.selectedInUse) {
      return BarraAccionInferior(
        texto: 'Guardar cambios',
        icono: Icons.check_rounded,
        cargando: running,
        onPressed: () => _save(use: false),
      );
    }
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(top: BorderSide(color: palette.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Guardar',
                    secondary: true,
                    onPressed: running ? null : () => _save(use: false),
                  ),
                ),
                Expanded(
                  child: AppButton(
                    label: 'Usar ${_vm.selected.label.toLowerCase()}',
                    loading: running,
                    onPressed: () => _save(use: true),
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

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
    ),
  );
}
