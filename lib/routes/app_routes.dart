import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/ui/trip_search/widgets/trip_search_screen.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/presentation/screens/splash/splash_view.dart';
import 'package:taxi_app/presentation/viewmodels/splash/splash_viewmodel.dart';
import 'package:taxi_app/ui/auth/login/widgets/login_screen.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/utils/transicion_pagina.dart';
import 'package:taxi_app/ui/client_home/widgets/client_home_screen.dart';
import 'package:taxi_app/ui/trip_summary/widgets/trip_summary_screen.dart';
import 'package:taxi_app/features/admin/admin_home_screen.dart';
import 'package:taxi_app/features/phone_auth/screens/admin_hub_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_screen.dart';
import 'package:taxi_app/ui/support/widgets/support_chat_screen.dart';

/// Construye las rutas; los nombres viven en [RutasApp].
class AppRoutes {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final args = settings.arguments is Map
        ? (settings.arguments as Map).cast<String, dynamic>()
        : const <String, dynamic>{};

    switch (settings.name) {
      case RutasApp.splash:
        return MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider(
            create: (_) => SplashViewModel(),
            child: const SplashView(),
          ),
        );
      case RutasApp.login:
        return MaterialPageRoute(builder: (_) => const LoginScreen());
      case RutasApp.soporteChat:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => SupportChatScreen(
            isDriver: switch (args['userType']) {
              final String type => type == 'conductor',
              _ => null,
            },
          ),
        );
      case RutasApp.adminHome:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) =>
              AdminHomeScreen(adminId: (args['adminId'] ?? '').toString()),
        );
      case RutasApp.adminHub:
        final tab = args['initialTab'];
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => AdminHubScreen(initialTab: tab is int ? tab : 0),
        );
      case RutasApp.conductorInicio:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) =>
              DriverHomeScreen(showWelcome: args['mostrarBienvenida'] == true),
        );
      case RutasApp.clienteInicio:
        final authUid = args['authUid'] as String?;
        if (args['transicionInicio'] == true) {
          return transicionInicioCliente(ClientHomeScreen(authUid: authUid));
        }
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => ClientHomeScreen(authUid: authUid),
        );
      case RutasApp.buscandoTaxi:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => TripSearchScreen(
            requestId: (args['solicitudId'] ?? '').toString(),
            pickup: args['initialClientLocation'] as LatLng?,
          ),
        );
      case RutasApp.resumenCliente:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => TripSummaryScreen(
            tripId: (args['solicitudId'] ?? '').toString(),
            asDriver: false,
            pending: args['pendiente'] == true,
          ),
        );
      case RutasApp.resumenConductor:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => TripSummaryScreen(
            tripId: (args['solicitudId'] ?? '').toString(),
            asDriver: true,
            pending: args['pendiente'] == true,
          ),
        );

      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Ruta no encontrada')),
            body: Center(child: Text('No existe la ruta: ${settings.name}')),
          ),
        );
    }
  }
}
