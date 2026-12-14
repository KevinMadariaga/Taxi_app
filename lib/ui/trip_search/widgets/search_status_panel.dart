import 'package:flutter/material.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/dominio/disponibilidad_conductores.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/presentacion/tarjeta_aviso_disponibilidad.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/trip_search/view_models/trip_search_view_model.dart';

/// Panel de abajo, de lo más importante a lo menos: qué está pasando con la
/// búsqueda, la oferta (tocable para editarla), el aviso para cambiar de
/// vehículo y las salidas.
class SearchStatusPanel extends StatelessWidget {
  const SearchStatusPanel({
    super.key,
    required this.vm,
    required this.exiting,
    required this.margin,
    required this.onEditOffer,
    required this.onChangeVehicle,
    required this.onNotifyMe,
    required this.onCancel,
  });

  final TripSearchViewModel vm;

  /// Ya se está saliendo: los botones no responden.
  final bool exiting;
  final double margin;
  final VoidCallback onEditOffer;
  final ValueChanged<bool> onChangeVehicle;
  final VoidCallback onNotifyMe;
  final VoidCallback onCancel;

  /// `null` hasta tener con qué calcularla: sin el primer dato de
  /// conductores "ninguno" no significa que no haya.
  DisponibilidadConductores? get _availability {
    final pickup = vm.pickup;
    if (pickup == null || !vm.driversLoaded) return null;
    return calcularDisponibilidad(
      vm.activeDrivers.map(
        (d) => ConductorPresente(
          lat: d.position.latitude,
          lng: d.position.longitude,
          esMoto: d.isMoto,
          visto: d.seenAt,
        ),
      ),
      lat: pickup.latitude,
      lng: pickup.longitude,
      ahora: DateTime.now(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final availability = _availability;
    final isMoto = vm.vehicle == VehicleType.moto;
    final eta = availability == null
        ? null
        : textoTiempoEstimado(
            isMoto
                ? availability.metrosMotoMasCercana
                : availability.metrosCarroMasCercano,
          );
    // Solo si hay a qué cambiar: el "pocos conductores" ya se dijo antes.
    final notice = availability == null
        ? null
        : avisoDisponibilidad(availability, esMoto: isMoto);
    final vehicleNotice = notice?.ofrecerMoto == null ? null : notice;
    final busy = exiting || vm.cancel.running;
    final updating = vm.editOffer.running || vm.changeVehicle.running;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Status(
          vehicle: vm.vehicle,
          seconds: vm.seconds,
          notified: vm.notifiedDrivers,
          views: vm.driverViews,
          eta: eta,
        ),
        SizedBox(height: margin),
        _OfferTile(
          vehicle: vm.vehicle,
          fare: vm.fare,
          updating: updating,
          onTap: updating || busy ? null : onEditOffer,
        ),
        if (vehicleNotice != null) ...[
          const SizedBox(height: 12),
          TarjetaAvisoDisponibilidad(
            aviso: vehicleNotice,
            onCambiarVehiculo: updating || busy ? null : onChangeVehicle,
          ),
        ],
        SizedBox(height: margin + 4),
        if (vm.notifyWhenFound) ...[
          AppButton(
            label: 'Volver al inicio, avísame después',
            onPressed: busy ? null : onNotifyMe,
          ),
          const SizedBox(height: 10),
        ],
        AppButton(
          label: 'Cancelar búsqueda',
          secondary: true,
          loading: busy,
          onPressed: busy ? null : onCancel,
        ),
      ],
    );
  }
}

/// Cabecera: el vehículo latiendo (la búsqueda está viva), el título con el
/// tiempo a un lado y, debajo, qué está pasando y cuándo llegaría.
class _Status extends StatelessWidget {
  const _Status({
    required this.vehicle,
    required this.seconds,
    required this.notified,
    required this.views,
    required this.eta,
  });

  final VehicleType vehicle;
  final int seconds;
  final int? notified;
  final int views;
  final String? eta;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final eta = this.eta;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Pulse(vehicle: vehicle),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Buscando conductor',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Timer(seconds: seconds),
                ],
              ),
              const SizedBox(height: 6),
              _Progress(notified: notified, views: views),
              if (eta != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 15,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Llegada estimada $eta',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Tiempo buscando, discreto: informa sin presionar.
class _Timer extends StatelessWidget {
  const _Timer({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return Semantics(
      label: 'Tiempo buscando $m:$s',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: palette.borderSubtle),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_outlined, size: 14, color: palette.textSecondary),
            const SizedBox(width: 4),
            Text(
              '$m:$s',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Qué está pasando, en tono tranquilo. Apenas un conductor ve la solicitud
/// pasa a insignia: es la señal de que va bien, y salta al subir el número.
class _Progress extends StatelessWidget {
  const _Progress({required this.notified, required this.views});

  final int? notified;
  final int views;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = textoProgresoBusqueda(notificados: notified, vistas: views);
    if (views < 1) {
      return Text(
        text,
        style: TextStyle(
          color: palette.textSecondary,
          fontSize: 14,
          height: 1.3,
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey(views),
      tween: Tween(begin: 0.85, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 350),
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Transform.scale(
        scale: scale,
        alignment: Alignment.centerLeft,
        child: child,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            AppColores.primary.withValues(alpha: 0.18),
            palette.surface,
          ),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.visibility_rounded,
              size: 16,
              color: palette.textPrimary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El vehículo pedido con ondas suaves: la búsqueda sigue viva. Quieto si
/// el sistema pide menos animaciones.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.vehicle});

  final VehicleType vehicle;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  static const double _size = 56;

  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final core = Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.alphaBlend(
          AppColores.primary.withValues(alpha: 0.22),
          palette.surface,
        ),
      ),
      // Ilustraciones 512×512 sin fondo, más anchas que altas: se limitan
      // por ancho para que entren en el círculo.
      child: Image.asset(
        widget.vehicle == VehicleType.moto
            ? 'assets/img/moto.png'
            : 'assets/img/carro.png',
        width: 34,
        fit: BoxFit.contain,
      ),
    );
    return SizedBox.square(
      dimension: _size,
      child: AnimatedBuilder(
        animation: _controller,
        child: core,
        builder: (context, child) => Stack(
          alignment: Alignment.center,
          children: [
            for (final offset in const [0.0, 0.5])
              _Wave(progress: (_controller.value + offset) % 1),
            child!,
          ],
        ),
      ),
    );
  }
}

class _Wave extends StatelessWidget {
  const _Wave({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final size = 44 + 12 * progress;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColores.primary.withValues(alpha: 0.6 * (1 - progress)),
          width: 2,
        ),
      ),
    );
  }
}

/// La oferta con su vehículo. Tocarla abre "Editar oferta".
class _OfferTile extends StatelessWidget {
  const _OfferTile({
    required this.vehicle,
    required this.fare,
    required this.updating,
    required this.onTap,
  });

  final VehicleType vehicle;
  final double fare;
  final bool updating;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Tu oferta · ${vehicle.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '\$${formatCurrency(fare)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (updating)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColores.primary,
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      AppColores.primary.withValues(alpha: 0.18),
                      palette.surface,
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.edit_rounded,
                        size: 15,
                        color: palette.textPrimary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Editar',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
