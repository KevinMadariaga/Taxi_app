import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/validators/vehiculo_validator.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';

/// Abre los detalles y los mantiene al día con [listenable]: el estado, el
/// pago o el vehículo pueden cambiar con la hoja abierta.
Future<void> showTripDetailsSheet(
  BuildContext context, {
  required Listenable listenable,
  required WidgetBuilder builder,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.palette.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => ListenableBuilder(
    listenable: listenable,
    builder: (context, _) => builder(context),
  ),
);

/// Detalles del viaje: con quién se viaja, direcciones, valor y pago.
class TripDetailsSheet extends StatelessWidget {
  const TripDetailsSheet({
    super.key,
    required this.trip,
    this.forDriver = false,
    this.destination,
    this.footer,
  });

  /// `null` mientras carga: se ve la hoja con guiones.
  final Trip? trip;

  /// El conductor ve al cliente; el cliente, al conductor y su vehículo.
  final bool forDriver;

  /// Si el viaje no trae la dirección guardada.
  final String? destination;

  /// Al final de la hoja (p. ej. "Cancelar viaje" del conductor).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final trip = this.trip;
    final person =
        (forDriver ? trip?.client : trip?.driver) ?? const TripParty();
    final role = forDriver ? 'Cliente' : 'Conductor';
    final pickup = trip?.client.address ?? '';
    final destination = this.destination ?? trip?.destinationAddress ?? '';
    final method = trip?.paymentMethod ?? '';
    // Solo el cliente: es a quien le toca transferir.
    final payTo = forDriver ? null : person.payments.numberFor(method);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.palette.grey300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Detalles del viaje',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: context.palette.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              // Persona (contraparte) + vehículo.
              Row(
                children: [
                  PartyAvatar(name: person.name, photoUrl: person.photoUrl),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          role,
                          style: TextStyle(
                            color: context.palette.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          person.name.isEmpty ? role : person.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            color: context.palette.textPrimary,
                          ),
                        ),
                        if (!forDriver) ...[
                          const SizedBox(height: 4),
                          _Stars(
                            value: person.rating,
                            total: person.ratingCount,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!forDriver) ...[
                    const SizedBox(width: 10),
                    _VehicleChip(
                      photo: person.vehiclePhotoUrl,
                      plate: person.plate,
                      description: VehiculoValidator.descripcion(
                        person.vehicleModel,
                        person.vehicleColor,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 18),
              Divider(height: 1, color: context.palette.borderSubtle),
              const SizedBox(height: 14),
              _AddressRow(
                icon: Icons.my_location,
                color: context.palette.successText,
                label: 'Recoger en',
                value: pickup.isEmpty ? '—' : pickup,
              ),
              const SizedBox(height: 12),
              _AddressRow(
                icon: Icons.location_on,
                color: context.palette.errorText,
                label: 'Destino',
                value: destination.isEmpty ? '—' : destination,
              ),
              if (trip?.finishedAt case final finished?) ...[
                const SizedBox(height: 12),
                _AddressRow(
                  icon: Icons.event_rounded,
                  color: context.palette.textSecondary,
                  label: 'Fecha del viaje',
                  value: DateFormat('d/MM/yyyy, h:mm a').format(finished),
                ),
              ],
              const SizedBox(height: 16),
              // Valor + método de pago.
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.palette.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.palette.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Valor del servicio',
                                style: TextStyle(
                                  color: context.palette.textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _currency(trip?.fare ?? 0),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 20,
                                  color: context.palette.textPrimary,
                                ),
                              ),
                              if (penaltyNote(trip?.fareAdjustment ?? 0)
                                  case final note?)
                                Text(
                                  note,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: context.palette.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        _PaymentChip(method: method),
                      ],
                    ),
                    if (payTo != null)
                      _PayTo(
                        label: method.toLowerCase().contains('nequi')
                            ? 'Nequi de ${person.name.isEmpty ? 'tu conductor' : person.name}'
                            : [
                                'Transferencia',
                                if (person.payments.bank.isNotEmpty)
                                  person.payments.bank,
                              ].join(' · '),
                        number: payTo,
                      ),
                  ],
                ),
              ),
              if (footer != null) ...[const SizedBox(height: 20), footer!],
            ],
          ),
        ),
      ),
    );
  }

  static String _currency(double value) {
    // Formatea el número y antepone el signo peso a mano: dejarle la
    // posición del símbolo al patrón de `es_CO` de NumberFormat.currency
    // podía terminar mostrándolo después del value.
    final f = NumberFormat.decimalPattern('es_CO');
    return '\$${f.format(value)}';
  }
}

/// Número para transferir y el botón de copiarlo. Avisa en el mismo botón:
/// un SnackBar quedaría detrás de la hoja.
class _PayTo extends StatefulWidget {
  const _PayTo({required this.label, required this.number});
  final String label;
  final String number;

  @override
  State<_PayTo> createState() => _PayToState();
}

class _PayToState extends State<_PayTo> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.number));
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Divider(height: 1, color: palette.borderSubtle),
        const SizedBox(height: 12),
        Text(
          widget.label,
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            SelectableText(
              _grouped(widget.number),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: palette.textPrimary,
              ),
            ),
            AppButton(
              label: _copied ? 'Copiado' : 'Copiar',
              leading: _copied ? Icons.check_rounded : Icons.copy_rounded,
              secondary: true,
              expand: false,
              height: 44,
              onPressed: _copy,
            ),
          ],
        ),
      ],
    );
  }

  /// Celular de 10 dígitos como "300 123 4567"; lo demás, tal cual.
  static String _grouped(String n) => RegExp(r'^\d{10}$').hasMatch(n)
      ? '${n.substring(0, 3)} ${n.substring(3, 6)} ${n.substring(6)}'
      : n;
}

class _Stars extends StatelessWidget {
  const _Stars({required this.value, required this.total});
  final double value;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (total <= 0 && value <= 0) {
      return Text(
        'Conductor nuevo',
        style: TextStyle(fontSize: 12, color: context.palette.textSecondary),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...List.generate(5, (i) {
          IconData icon;
          if (value >= i + 1) {
            icon = Icons.star_rounded;
          } else if (value >= i + 0.5) {
            icon = Icons.star_half_rounded;
          } else {
            icon = Icons.star_outline_rounded;
          }
          return Icon(icon, size: 16, color: AppColores.primary);
        }),
        const SizedBox(width: 4),
        Text(
          value.toStringAsFixed(1),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: context.palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _VehicleChip extends StatelessWidget {
  const _VehicleChip({
    required this.photo,
    required this.plate,
    this.description = '',
  });
  final String photo;
  final String plate;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 72,
            height: 54,
            color: context.palette.grey200,
            child: photo.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: photo,
                    fit: BoxFit.cover,
                    memCacheWidth: 144,
                    memCacheHeight: 108,
                    placeholder: (context, url) => const Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    errorWidget: (context, url, error) =>
                        Icon(Icons.local_taxi, color: context.palette.grey400),
                  )
                : Icon(Icons.local_taxi, color: context.palette.grey400),
          ),
        ),
        if (plate.isNotEmpty) ...[
          const SizedBox(height: 4),
          // Sin recuadro, como en la hoja del viaje: con caja se leía mal en
          // oscuro.
          Text(
            plate.toUpperCase(),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: context.palette.ink900,
            ),
          ),
        ],
        if (description.isNotEmpty)
          SizedBox(
            width: 96,
            child: Text(
              description,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: context.palette.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: context.palette.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  color: context.palette.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PaymentChip extends StatelessWidget {
  const _PaymentChip({required this.method});
  final String method;

  @override
  Widget build(BuildContext context) {
    final lower = method.toLowerCase();
    Widget icon;
    String label;
    if (lower.contains('efectivo') || lower.contains('cash')) {
      icon = Icon(
        Icons.payments_rounded,
        color: context.palette.successText,
        size: 22,
      );
      label = 'Efectivo';
    } else if (lower.contains('nequi')) {
      icon = Image.asset(
        'assets/img/nequi.png',
        width: 24,
        height: 24,
        errorBuilder: (_, _, _) => const Icon(
          Icons.account_balance_wallet,
          color: AppColores.primary,
          size: 22,
        ),
      );
      label = 'Nequi';
    } else if (lower.contains('transfer') || lower.contains('banco')) {
      icon = Icon(
        Icons.account_balance,
        color: context.palette.infoText,
        size: 22,
      );
      label = 'Transferencia';
    } else {
      icon = Icon(
        Icons.payment,
        color: context.palette.textSecondary,
        size: 22,
      );
      label = method.isEmpty ? '—' : method;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: context.palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
