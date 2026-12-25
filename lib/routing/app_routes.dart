import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/ui/trip_search/widgets/trip_search_screen.dart';
import 'package:taxi_app/ui/splash/widgets/splash_screen.dart';
import 'package:taxi_app/ui/auth/login/widgets/login_screen.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/utils/transicion_pagina.dart';
import 'package:taxi_app/ui/client_home/widgets/client_home_screen.dart';
import 'package:taxi_app/ui/trip_summary/widgets/trip_summary_screen.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_home_screen.dart';
import 'package:taxi_app/ui/admin_identity/widgets/admin_identity_list_view.dart';
import 'package:taxi_app/ui/admin_inbox/widgets/admin_inbox_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_screen.dart';
import 'package:taxi_app/ui/driver_wallet/widgets/driver_wallet_screen.dart';
import 'package:taxi_app/ui/identity_validation/widgets/identity_validation_screen.dart';
import 'package:taxi_app/ui/support/widgets/support_chat_screen.dart';
import 'package:taxi_app/ui/vehicle_card/widgets/vehicle_card_screen.dart';

import 'startup_screen.dart';

/// Construye las rutas; los nombres viven en [RutasApp].
class AppRoutes {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final args = settings.arguments is Map
        ? (settings.arguments as Map).cast<String, dynamic>()
        : const <String, dynamic>{};

    switch (settings.name) {
      case RutasApp.splash:
        return MaterialPageRoute(
          builder: (_) => const SplashScreen(screenFor: startupScreen),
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
          builder: (_) => const AdminHomeScreen(),
        );
      case RutasApp.adminHub:
        final tab = args['initialTab'];
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => AdminInboxScreen(initialTab: tab is int ? tab : 0),
        );
      case RutasApp.adminIdentidad:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) =>
              AdminIdentityListView(showClients: args['clients'] == true),
        );
      case RutasApp.conductorInicio:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const DriverHomeScreen(),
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
      case RutasApp.saldoConductor:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const DriverWalletScreen(),
        );
      case RutasApp.validarIdentidad:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const IdentityValidationScreen(),
        );
      case RutasApp.tarjetaPropiedad:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => VehicleCardScreen(
            type: args['tipo'] == 'moto' ? 'moto' : 'carro',
            submits: true,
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
