import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:taxi_app/caracteristicas/autenticacion/datos/repositorios/app_auth_adapter.dart';
import 'package:taxi_app/caracteristicas/autenticacion/dominio/casos_uso/complete_client_profile_usecase.dart';
import 'package:taxi_app/caracteristicas/autenticacion/dominio/casos_uso/get_client_user_usecase.dart';
import 'package:taxi_app/caracteristicas/autenticacion/dominio/casos_uso/sign_in_apple_client_usecase.dart';
import 'package:taxi_app/caracteristicas/autenticacion/dominio/casos_uso/sign_in_google_client_usecase.dart';
import 'package:taxi_app/caracteristicas/autenticacion/dominio/repositorios/client_auth_repository.dart';
import 'package:taxi_app/caracteristicas/calificacion_cliente/datos/repositorios/calificacion_cliente_repository_impl.dart';
import 'package:taxi_app/caracteristicas/calificacion_cliente/presentacion/viewmodels/calificaciones_clientes_viewmodel.dart';
import 'package:taxi_app/core/theme/theme_controller.dart';
import 'package:taxi_app/presentation/viewmodels/auth_view_model.dart';

/// Todas las dependencias globales de la app, en orden: services →
/// repositorios → casos de uso → estado global.
///
/// Cada feature migrada registra aquí sus dependencias, no en `main.dart`.
/// Las de autenticación son todavía las legacy: se reemplazan en la fase 1
/// de `docs/plans/auth-session-migration.md`.
List<SingleChildWidget> buildProviders({
  required AppAuthAdapter authAdapter,
  required ThemeController themeController,
}) {
  return [
    // Repositorios.
    Provider<ClientAuthRepository>.value(value: authAdapter),

    // Casos de uso.
    Provider<SignInGoogleClientUseCase>(
      create: (ctx) =>
          SignInGoogleClientUseCase(ctx.read<ClientAuthRepository>()),
    ),
    Provider<SignInAppleClientUseCase>(
      create: (ctx) =>
          SignInAppleClientUseCase(ctx.read<ClientAuthRepository>()),
    ),
    Provider<GetClientUserUseCase>(
      create: (ctx) => GetClientUserUseCase(ctx.read<ClientAuthRepository>()),
    ),
    Provider<CompleteClientProfileUseCase>(
      create: (ctx) =>
          CompleteClientProfileUseCase(ctx.read<ClientAuthRepository>()),
    ),

    // Estado global.
    ChangeNotifierProvider(create: (_) => AuthViewModel(authAdapter)),
    // Promedios de calificación de clientes: caché que comparten las
    // tarjetas del conductor y el perfil del cliente.
    ChangeNotifierProvider(
      create: (_) => CalificacionesClientesViewModel(
        CalificacionClienteRepositoryImpl(),
      ),
    ),
    ChangeNotifierProvider<ThemeController>.value(value: themeController),
  ];
}
