import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/ui/admin_home/view_models/admin_home_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/client_sheet.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'pending_list.dart';

/// Una solicitud del mapa: quién pide, de dónde a dónde, por cuánto y desde
/// hace cuánto.
Future<void> showRequestSheet(
  BuildContext context,
  AdminHomeViewModel vm,
  String tripId,
) {
  // Una sola lectura en vivo aunque la hoja se vuelva a dibujar.
  final clientId = vm.requestOf(tripId)?.trip.client.id ?? '';
  final verified = clientId.isEmpty ? null : vm.watchVerified(clientId);
  return showAdminSheet(
    context,
    title: 'Solicitud',
    listenable: vm,
    builder: (sheet) {
      final request = vm.requestOf(tripId);
      if (request == null) {
        return const FilaOpcion(
          icono: Icons.check_rounded,
          titulo: 'Ya no busca conductor',
          subtitulo: 'La aceptaron o se canceló',
        );
      }
      return _Request(vm: vm, request: request, verified: verified);
    },
  );
}

class _Request extends StatefulWidget {
  const _Request({
    required this.vm,
    required this.request,
    required this.verified,
  });

  final AdminHomeViewModel vm;
  final LiveTrip request;
  final Stream<bool>? verified;

  @override
  State<_Request> createState() => _RequestState();
}

class _RequestState extends State<_Request> {
  bool _opening = false;

  Future<void> _openClient() async {
    setState(() => _opening = true);
    final client = await widget.vm.findUser(widget.request.trip.client.id);
    if (!mounted) return;
    setState(() => _opening = false);
    if (client == null) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se pudo abrir',
        mensaje: 'Revisa tu conexión. Puede que ya no exista la cuenta.',
      );
      return;
    }
    await showClientSheet(context, widget.vm.setClientDisabled, client);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final trip = widget.request.trip;
    final client = trip.client;
    final name = client.name.isEmpty ? 'Cliente' : client.name;
    final offers = widget.request.offerCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 12,
          children: [
            PartyAvatar(name: name, photoUrl: client.photoUrl, radius: 28),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  StreamBuilder<bool>(
                    stream: widget.verified,
                    // Sin poder leerlo no se dice nada.
                    builder: (_, snapshot) => switch (snapshot.data) {
                      true => const VerifiedTag('Cliente validado'),
                      false => const StatusTag('Sin validar'),
                      null => const SizedBox.shrink(),
                    },
                  ),
                ],
              ),
            ),
            if (trip.fare > 0)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        pesos(trip.fare),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      Text(
                        'ofrece',
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Column(
          children: [
            FilaDato(
              icono: Icons.place_outlined,
              etiqueta: 'Recogida',
              valor: client.address.isEmpty ? '—' : client.address,
            ),
            FilaDato(
              icono: Icons.flag_outlined,
              etiqueta: 'Destino',
              valor: trip.destinationAddress.isEmpty
                  ? '—'
                  : trip.destinationAddress,
            ),
            FilaDato(
              icono: Icons.schedule_rounded,
              etiqueta: [
                trip.isMoto ? 'Moto' : 'Carro',
                if (trip.paymentMethod.isNotEmpty) trip.paymentMethod,
              ].join(' · '),
              valor: [
                'Busca hace '
                    '${widget.request.searchingFor(widget.vm.now).inMinutes} '
                    'min',
                if (offers > 0) offers == 1 ? '1 oferta' : '$offers ofertas',
              ].join(' · '),
            ),
          ],
        ),
        if (client.id.isNotEmpty)
          AppButton(
            label: 'Ver ficha del cliente',
            secondary: true,
            height: 48,
            loading: _opening,
            onPressed: _openClient,
          ),
      ],
    );
  }
}
