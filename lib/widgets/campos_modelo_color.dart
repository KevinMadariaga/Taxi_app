import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Colores más comunes, en una lista desplegable. "Otro" deja escribirlo.
const List<(String, Color)> _coloresRapidos = [
  ('Blanco', Color(0xFFF5F5F5)),
  ('Negro', Color(0xFF1C1C1C)),
  ('Gris', Color(0xFF8A8F98)),
  ('Plata', Color(0xFFC9CDD2)),
  ('Rojo', Color(0xFFD32F2F)),
  ('Azul', Color(0xFF1E5BD8)),
  ('Verde', Color(0xFF2E7D32)),
  ('Amarillo', Color(0xFFF9C80E)),
  ('Naranja', Color(0xFFEF6C00)),
  ('Café', Color(0xFF6D4C41)),
  ('Beige', Color(0xFFD8C3A5)),
  ('Vinotinto', Color(0xFF7B1E2B)),
];

const _otro = 'Otro';

/// Campos "Modelo" y "Color" del vehículo (registro de conductor, Mis
/// vehículos, Editar perfil): mismo aspecto y mismas ayudas en todos lados.
class CamposModeloColor extends StatefulWidget {
  const CamposModeloColor({
    super.key,
    required this.modeloController,
    required this.colorController,
    required this.tipo,
    this.errorModelo,
    this.errorColor,
    this.enabled = true,
    this.onChanged,
  });

  final TextEditingController modeloController;
  final TextEditingController colorController;

  /// "carro" / "moto", para los textos de ayuda.
  final String tipo;
  final String? errorModelo;
  final String? errorColor;
  final bool enabled;
  final VoidCallback? onChanged;

  @override
  State<CamposModeloColor> createState() => _CamposModeloColorState();
}

class _CamposModeloColorState extends State<CamposModeloColor> {
  /// Eligió "Otro": el campo de texto se muestra aunque aún esté vacío.
  bool _escribiendoOtro = false;

  /// Foco del cuadro de "Otro": distingue lo que escribe la persona de lo
  /// que llega de afuera (el perfil cargado).
  final _focoOtro = FocusNode();

  /// Lo elegido en la lista según el texto guardado: el color si está en
  /// ella, "Otro" si es uno escrito, o nada si está vacío.
  String? get _elegido {
    if (_escribiendoOtro) return _otro;
    final actual = widget.colorController.text.trim().toLowerCase();
    if (actual.isEmpty) return null;
    for (final (nombre, _) in _coloresRapidos) {
      if (nombre.toLowerCase() == actual) return nombre;
    }
    return _otro;
  }

  /// Lo que muestra la lista ahora; se recalcula al cambiar el texto.
  late String? _mostrado = _elegido;

  @override
  void initState() {
    super.initState();
    widget.colorController.addListener(_alCambiarTexto);
  }

  @override
  void didUpdateWidget(CamposModeloColor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.colorController != widget.colorController) {
      oldWidget.colorController.removeListener(_alCambiarTexto);
      widget.colorController.addListener(_alCambiarTexto);
      _alCambiarTexto();
    }
  }

  @override
  void dispose() {
    widget.colorController.removeListener(_alCambiarTexto);
    _focoOtro.dispose();
    super.dispose();
  }

  /// El perfil puede llegar después: la lista sigue al texto guardado. Al
  /// escribir en "Otro" no cambia lo elegido y no se reconstruye nada.
  void _alCambiarTexto() {
    // Llegó un color sin que estuviera escribiendo (el perfil cargó después
    // de elegir "Otro"): la lista vuelve a seguir al texto.
    if (_escribiendoOtro &&
        !_focoOtro.hasFocus &&
        widget.colorController.text.trim().isNotEmpty) {
      _escribiendoOtro = false;
    }
    final elegido = _elegido;
    if (elegido != _mostrado) setState(() => _mostrado = elegido);
  }

  void _elegir(String? valor) {
    // Volver a tocar lo ya elegido no cambia nada (en "Otro" borraría lo
    // escrito).
    if (valor == null || valor == _mostrado) return;
    _escribiendoOtro = valor == _otro;
    widget.colorController.text = valor == _otro ? '' : valor;
    // Si el texto no cambió (ya vacío), el aviso del controlador no llega.
    _alCambiarTexto();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Etiqueta(
          'Marca y modelo',
          'Como lo reconocería el pasajero. Ej. '
              '${widget.tipo == 'moto' ? 'Yamaha NMAX' : 'Chevrolet Spark'}.',
        ),
        _Campo(
          controller: widget.modeloController,
          hint: widget.tipo == 'moto'
              ? 'Ej. Yamaha NMAX'
              : 'Ej. Chevrolet Spark',
          icono: widget.tipo == 'moto'
              ? Icons.two_wheeler_rounded
              : Icons.directions_car_outlined,
          error: widget.errorModelo,
          enabled: widget.enabled,
          capitalizacion: TextCapitalization.words,
          formatters: [LengthLimitingTextInputFormatter(40)],
          onChanged: widget.onChanged,
        ),
        _Error(widget.errorModelo),
        const SizedBox(height: 18),
        const _Etiqueta('Color', 'Elígelo de la lista o escríbelo si es otro.'),
        _ListaColores(
          elegido: _mostrado,
          error: _mostrado == _otro ? null : widget.errorColor,
          enabled: widget.enabled,
          onChanged: _elegir,
        ),
        if (_mostrado == _otro) ...[
          const SizedBox(height: 10),
          _Campo(
            controller: widget.colorController,
            hint: 'Escribe el color',
            focusNode: _focoOtro,
            icono: Icons.palette_outlined,
            error: widget.errorColor,
            enabled: widget.enabled,
            capitalizacion: TextCapitalization.words,
            formatters: [LengthLimitingTextInputFormatter(20)],
            onChanged: widget.onChanged,
          ),
        ],
        _Error(widget.errorColor),
      ],
    );
  }
}

/// Lista desplegable de colores, con una muestra de cada uno.
class _ListaColores extends StatelessWidget {
  const _ListaColores({
    required this.elegido,
    required this.error,
    required this.enabled,
    required this.onChanged,
  });

  final String? elegido;
  final String? error;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget muestra(Color? color) => Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: palette.grey400),
      ),
      child: color == null
          ? Icon(Icons.edit_rounded, size: 11, color: palette.textSecondary)
          : null,
    );
    DropdownMenuItem<String> opcion(String nombre, Color? color) =>
        DropdownMenuItem(
          value: nombre,
          child: Row(
            children: [
              muestra(color),
              const SizedBox(width: 12),
              Flexible(child: Text(nombre, overflow: TextOverflow.ellipsis)),
            ],
          ),
        );
    return DropdownButtonFormField<String>(
      // Sigue a `initialValue` si cambia por fuera (perfil cargado después).
      initialValue: elegido,
      isExpanded: true,
      menuMaxHeight: 360,
      borderRadius: BorderRadius.circular(16),
      dropdownColor: palette.surface,
      icon: Icon(Icons.expand_more_rounded, color: palette.textSecondary),
      style: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      hint: Text(
        'Elige el color',
        style: TextStyle(
          fontWeight: FontWeight.w400,
          color: palette.textSecondary.withValues(alpha: 0.7),
        ),
      ),
      decoration: _decoracion(
        context,
        icono: Icons.palette_outlined,
        error: error,
      ),
      items: [
        for (final (nombre, color) in _coloresRapidos) opcion(nombre, color),
        opcion(_otro, null),
      ],
      onChanged: enabled ? onChanged : null,
    );
  }
}

/// Bordes, foco y error vienen del tema (`inputDecorationTheme`). El mensaje
/// de error va aparte, con ícono ([_Error]): aquí solo se pinta el borde.
InputDecoration _decoracion(
  BuildContext context, {
  required IconData icono,
  required String? error,
  String? hint,
}) => InputDecoration(
  hintText: hint,
  hintStyle: TextStyle(
    fontWeight: FontWeight.w400,
    color: context.palette.textSecondary.withValues(alpha: 0.7),
  ),
  prefixIcon: Icon(icono),
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
  error: error == null ? null : const SizedBox.shrink(),
);

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, this.ayuda);

  final String texto;
  final String ayuda;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            texto,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            ayuda,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo({
    required this.controller,
    required this.hint,
    required this.icono,
    required this.error,
    required this.enabled,
    required this.capitalizacion,
    required this.formatters,
    required this.onChanged,
    this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final IconData icono;
  final String? error;
  final bool enabled;
  final TextCapitalization capitalizacion;
  final List<TextInputFormatter> formatters;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      textCapitalization: capitalizacion,
      inputFormatters: formatters,
      onChanged: (_) => onChanged?.call(),
      style: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      decoration: _decoracion(context, icono: icono, error: error, hint: hint),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error(this.mensaje);

  final String? mensaje;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: mensaje == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: controlColors(context).error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      mensaje!,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: controlColors(context).error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
