import 'package:flutter/material.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/dominio/disponibilidad_conductores.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/presentacion/tarjeta_aviso_disponibilidad.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/trip_search/view_models/trip_search_view_model.dart';

/// Panel de abajo: estado de la búsqueda, contador, la oferta (tocable para
/// editarla), el aviso para cambiar de vehículo y las salidas.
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
    final palette = context.palette;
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
        Row(
          children: [
            Expanded(
              child: Text(
                'Buscando conductor',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            _Timer(seconds: vm.seconds),
          ],
        ),
        const SizedBox(height: 10),
        _Progress(notified: vm.notifiedDrivers, views: vm.driverViews),
        if (eta != null) ...[
          const SizedBox(height: 4),
          Text(
            'Tiempo estimado: $eta',
            style: TextStyle(color: palette.textSecondary, fontSize: 13),
          ),
        ],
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
        SizedBox(height: margin),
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

class _Timer extends StatelessWidget {
  const _Timer({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColores.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$m:$s',
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: AppColores.ink900,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Puntos que laten mientras se busca. Apenas un conductor ve la solicitud
/// pasa a insignia: es la señal de que la búsqueda va bien, y da un salto
/// cada vez que sube el número.
class _Progress extends StatelessWidget {
  const _Progress({required this.notified, required this.views});

  final int? notified;
  final int views;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = textoProgresoBusqueda(notificados: notified, vistas: views);
    if (views < 1) {
      return Row(
        children: [
          const _SearchingDots(),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              AppColores.primary.withValues(alpha: 0.16),
              palette.surface,
            ),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.visibility_rounded,
                size: 18,
                color: palette.textPrimary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchingDots extends StatefulWidget {
  const _SearchingDots();

  @override
  State<_SearchingDots> createState() => _SearchingDotsState();
}

class _SearchingDotsState extends State<_SearchingDots>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColores.primary.withValues(
                  alpha: (_controller.value + i * 0.2) % 1 < 0.5 ? 1 : 0.35,
                ),
              ),
            ),
        ],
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Image.asset(
                vehicle == VehicleType.moto
                    ? 'assets/img/icon_mapa_moto.png'
                    : 'assets/img/icon_mapa.png',
                height: 40,
                width: 40,
                fit: BoxFit.contain,
              ),
              const SizedBox(width: 12),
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
                        fontSize: 12.5,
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
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (updating)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColores.primary,
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.edit_rounded,
                      size: 16,
                      color: palette.textPrimary,
                    ),
                    const SizedBox(width: 4),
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
            ],
          ),
        ),
      ),
    );
  }
}
