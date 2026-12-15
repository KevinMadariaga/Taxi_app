import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

enum TripHelpOption { status, payment, driverProblem, details, cancel }

/// Menú de ayuda del viaje; `null` si se cerró sin elegir.
Future<TripHelpOption?> showTripHelpSheet(BuildContext context) {
  return showModalBottomSheet<TripHelpOption>(
    context: context,
    backgroundColor: context.palette.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) {
      final palette = context.palette;
      Widget option(TripHelpOption value, IconData icon, String text) {
        final danger = value == TripHelpOption.cancel;
        return ListTile(
          leading: Icon(
            icon,
            color: danger ? palette.errorText : palette.textPrimary,
          ),
          title: Text(
            text,
            style: danger ? TextStyle(color: palette.errorText) : null,
          ),
          trailing: danger ? null : const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).pop(value),
        );
      }

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: palette.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Text(
                  '¿En qué te ayudamos?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              option(
                TripHelpOption.status,
                Icons.help_outline,
                '¿Cuál es el estado de mi solicitud?',
              ),
              option(
                TripHelpOption.payment,
                Icons.payments_outlined,
                'Revisar o modificar mi pago',
              ),
              option(
                TripHelpOption.driverProblem,
                Icons.report_problem_outlined,
                'Problemas con el conductor',
              ),
              option(
                TripHelpOption.details,
                Icons.info_outline,
                'Ver detalles del viaje',
              ),
              const Divider(height: 1),
              option(
                TripHelpOption.cancel,
                Icons.close_rounded,
                'Cancelar viaje',
              ),
            ],
          ),
        ),
      );
    },
  );
}
