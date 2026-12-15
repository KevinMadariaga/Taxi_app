import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Conectarse o desconectarse de las solicitudes.
class ConnectButton extends StatelessWidget {
  const ConnectButton({
    super.key,
    required this.isConnected,
    required this.isLoading,
    required this.onPressed,
  });

  final bool isConnected;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final background = isConnected
        ? AppColores.buttonPrimary
        : context.palette.grey400;
    return SizedBox(
      width: double.infinity,
      height: 56.h,
      child: ElevatedButton.icon(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: background,
          foregroundColor: colorContenidoSobre(background),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8.r),
          ),
        ),
        icon: isLoading
            ? SizedBox(
                width: 18.w,
                height: 18.h,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorContenidoSobre(context.palette.grey400),
                ),
              )
            : Icon(isConnected ? Icons.toggle_on : Icons.toggle_off, size: 28),
        label: Text(
          isConnected ? 'Conectado' : 'Desconectado',
          style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
