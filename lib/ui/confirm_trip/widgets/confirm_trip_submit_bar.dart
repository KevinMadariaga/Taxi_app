import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/helpers/responsive_helper.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'identity_required_dialog.dart';
import 'vehicle_type_sheet.dart';

/// Botón "Buscar conductor" a todo el ancho. Pago y nota viven en
/// `TripOptionsRow`, justo arriba. [onCreated] navega a la
/// pantalla de búsqueda — la vista es quien decide a dónde ir, esta fila
/// solo dispara la creación.
///
/// El tipo de vehículo ya no tiene su propio selector fijo en la pantalla:
/// "Buscar conductor" abre primero la modal de vehículo
/// (`showVehicleTypeSheet`) y solo sigue con la creación si el usuario
/// confirmó ahí — si cierra la modal sin confirmar, el tap completo se
/// cancela sin tocar Firestore. Si el vehículo ya venía elegido del inicio
/// ("Elige tu vehículo") se salta la modal y busca directo.
class ConfirmTripSubmitBar extends StatelessWidget {
  const ConfirmTripSubmitBar({super.key, required this.onCreated});

  final ValueChanged<String> onCreated;

  /// Alto compartido con [PedirMasTardeBoton], que va al lado.
  static double altura(BuildContext context) =>
      ResponsiveHelper.hp(context, 6.5).clamp(50.0, 62.0);

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConfirmTripViewModel>();
    final buttonHeight = altura(context);

    return SizedBox(
      width: double.infinity,
      height: buttonHeight,
      child: ElevatedButton(
        onPressed: vm.isSubmitting
            ? null
            : () async {
                if (!vm.vehicleChosen) {
                  final confirmado = await showVehicleTypeSheet(context, vm);
                  if (confirmado != true || !context.mounted) return;
                }

                final messenger = ScaffoldMessenger.of(context);
                await vm.create.execute();
                final result = vm.create.result;
                vm.create.clearResult();
                if (!context.mounted) return;

                switch (result) {
                  case Ok(value: TripCreated(:final requestId)):
                    onCreated(requestId);
                  case Ok(value: TripAlreadyActive(:final requestId)):
                    // No se creó otra: avisar en vez de llevarlo en
                    // silencio a un viaje distinto del que acaba de armar.
                    final continuar = await _confirmarViajeEnCurso(context);
                    if (continuar == true) onCreated(requestId);
                  case Ok(value: TripNeedsIdentity(:final state)):
                    // Lo elegido sigue en el ViewModel: al volver está igual.
                    final navigator = Navigator.of(context);
                    switch (await showIdentityRequiredDialog(context, state)) {
                      case IdentityDialogChoice.validate:
                        unawaited(
                          navigator.pushNamed(RutasApp.validarIdentidad),
                        );
                      case IdentityDialogChoice.support:
                        unawaited(
                          navigator.pushNamed(
                            RutasApp.soporteChat,
                            arguments: {'userType': 'cliente'},
                          ),
                        );
                      case null:
                        break;
                    }
                  case Error(:final error):
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          error is AppException
                              ? error.message
                              : 'No se pudo crear la solicitud. Intenta de nuevo.',
                        ),
                      ),
                    );
                  case null:
                    break;
                }
              },
        child: vm.isSubmitting
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: controlColors(context).onDisabled,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Buscar conductor',
                  style: TextStyle(
                    fontSize: ResponsiveHelper.sp(context, 16),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
      ),
    );
  }
}

/// Explica que ya hay un viaje en curso y deja elegir entre ir a verlo o
/// quedarse para cancelarlo primero.
Future<bool?> _confirmarViajeEnCurso(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Ya tienes un viaje en curso'),
      content: const Text(
        'No se creó una solicitud nueva. Puedes ir a ver el viaje que ya '
        'tienes activo, o quedarte aquí y cancelarlo primero.',
      ),
      actions: [
        DialogActions(
          cancel: 'Quedarme aquí',
          action: 'Ver viaje activo',
          onCancel: () => Navigator.of(ctx).pop(false),
          onAction: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
}
