import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Un pago guardado. Al tocarlo se ve su comprobante, si lo envió.
class PaymentTile extends StatelessWidget {
  const PaymentTile(this.payment, {super.key, this.showDriver = true});

  final MembershipPayment payment;
  final bool showDriver;

  @override
  Widget build(BuildContext context) {
    final paidAt = payment.paidAt;
    final when = [
      if (paidAt != null) dateText(paidAt),
      daysText(payment.days),
    ].join(' · ');
    return FilaOpcion(
      icono: payment.receiptUrl.isEmpty
          ? Icons.payments_outlined
          : Icons.receipt_long_outlined,
      titulo: showDriver ? payment.driverName : when,
      subtitulo: showDriver
          ? when
          : payment.receiptUrl.isEmpty
          ? 'Sin comprobante'
          : 'Ver comprobante',
      trailing: Text(
        amountText(payment.amount),
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: context.palette.textPrimary,
        ),
      ),
      onTap: payment.receiptUrl.isEmpty
          ? null
          : () => mostrarFotoPantallaCompleta(context, payment.receiptUrl),
    );
  }
}
