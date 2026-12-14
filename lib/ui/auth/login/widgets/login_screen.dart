import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/ui/auth/account_disabled/widgets/account_disabled_screen.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/complete_profile_screen.dart';
import 'package:taxi_app/ui/auth/login/view_models/login_view_model.dart';
import 'package:taxi_app/ui/auth/login/widgets/login_error_banner.dart';
import 'package:taxi_app/ui/auth/login/widgets/social_sign_in_button.dart';
import 'package:taxi_app/utils/result.dart';

/// Pantalla de inicio de sesión del cliente.
/// Diseño pulido: hero de marca + accesos sociales (Google / Apple).
/// La carga se muestra de forma sutil dentro del propio botón (sin overlay
/// que bloquee la pantalla) y la navegación es directa, sin snackbars.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => LoginViewModel(signInUseCase: context.read()),
      child: const _LoginView(),
    );
  }
}

class _LoginView extends StatelessWidget {
  const _LoginView();

  Future<void> _signIn(BuildContext context, SignInProvider provider) async {
    final vm = context.read<LoginViewModel>();
    await vm.signIn.execute(provider);
    if (!context.mounted) return;
    if (vm.signIn.result case Ok(:final value)) _navigate(context, value);
  }

  /// Navegación directa tras un login exitoso (sin diálogos ni snackbars).
  ///
  /// El destino ya lo decidió `SignInUseCase.destinationFor` (cuenta
  /// deshabilitada → rol → perfil), la misma regla que usa el arranque en
  /// frío: aquí solo se navega.
  void _navigate(BuildContext context, AuthFlowResult result) {
    final nav = Navigator.of(context);
    final user = result.user;

    switch (result.destination) {
      case AuthDestination.accountDisabled:
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AccountDisabledScreen()),
          (route) => false,
        );
      case AuthDestination.completeProfile:
        nav.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => CompleteProfileScreen(
              uid: user.id,
              initialFirstName: user.firstName,
              initialLastName: user.lastName,
              initialPhone: user.phone,
              initialEmail: user.email,
            ),
          ),
          (route) => false,
        );
      case AuthDestination.adminHome:
        nav.pushNamedAndRemoveUntil(
          RutasApp.adminHome,
          (route) => false,
          arguments: {'adminId': user.id},
        );
      case AuthDestination.driverHome:
        nav.pushNamedAndRemoveUntil(RutasApp.conductorInicio, (route) => false);
      case AuthDestination.clientHome:
        nav.pushNamedAndRemoveUntil(
          RutasApp.clienteInicio,
          (route) => false,
          arguments: {'authUid': user.id, 'transicionInicio': true},
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LoginViewModel>();
    final busy = vm.signIn.running;
    final error = vm.errorMessage;

    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double heroToActionsGap = (constraints.maxHeight * 0.18)
                .clamp(32.0, 140.0);

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              // `Center` afloja el ancho: sin él, el `maxWidth` se ignora
              // (el scroll impone ancho fijo) y en tablet los botones
              // quedaban estirados de borde a borde.
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 40,
                    maxWidth: 460,
                  ),
                  child: Column(
                    // Centra todo el bloque (logo + acciones) dentro del
                    // viewport en vez de anclarlo arriba con espacio muerto
                    // abajo.
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Hero(),
                      SizedBox(height: heroToActionsGap),

                      if (error != null) ...[
                        LoginErrorBanner(message: error),
                        const SizedBox(height: 16),
                      ],

                      // ── Google ─────────────────────────────────────────
                      SocialSignInButton(
                        label: 'Continuar con Google',
                        loading: vm.activeProvider == SignInProvider.google,
                        enabled: !busy,
                        filled: false,
                        leading: Image.asset(
                          'assets/img/icon_google.png',
                          width: 22,
                          height: 22,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.medium,
                          cacheWidth: 44,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.g_mobiledata_rounded,
                            size: 30,
                            color: Color(0xFF4285F4),
                          ),
                        ),
                        onTap: () => _signIn(context, SignInProvider.google),
                      ),
                      // ── Apple ──────────────────────────────────────────
                      // Solo en iOS: `getAppleIDCredential` se llama sin
                      // `webAuthenticationOptions`, que es obligatorio para
                      // el flujo web de Android. Mostrarlo allí era ofrecer
                      // una opción de login que fallaba siempre.
                      if (Platform.isIOS) ...[
                        const SizedBox(height: 12),
                        SocialSignInButton(
                          label: 'Continuar con Apple',
                          loading: vm.activeProvider == SignInProvider.apple,
                          enabled: !busy,
                          filled: true,
                          leading: const Icon(
                            Icons.apple,
                            size: 24,
                            color: Colors.white,
                          ),
                          onTap: () => _signIn(context, SignInProvider.apple),
                        ),
                      ],

                      const SizedBox(height: 18),
                      Text(
                        'Al continuar aceptas nuestros Términos y la\n'
                        'Política de privacidad.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.4,
                          color: context.palette.textSecondary.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hero de marca
// ─────────────────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    // El wordmark ya trae el ícono y "IDE" en un solo PNG (proporción ancha,
    // ~3:1) — se dimensiona por ancho, no por alto como el logo anterior.
    final logoWidth = (width * 0.62).clamp(180.0, 320.0);
    return Column(
      children: [
        Image.asset(
          'assets/img/RIDE_transparent.png',
          width: logoWidth,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Icon(
            Icons.local_taxi_rounded,
            size: logoWidth * 0.4,
            color: AppColores.primary,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Tu viaje, a un toque de distancia',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: context.palette.textSecondary,
          ),
        ),
      ],
    );
  }
}
