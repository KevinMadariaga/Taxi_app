import 'package:flutter/widgets.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/features/admin/admin_home_screen.dart';
import 'package:taxi_app/ui/auth/account_disabled/widgets/account_disabled_screen.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/complete_profile_screen.dart';
import 'package:taxi_app/ui/auth/login/widgets/login_screen.dart';
import 'package:taxi_app/ui/client_home/widgets/client_home_screen.dart';
import 'package:taxi_app/ui/client_trip/widgets/client_trip_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_screen.dart';
import 'package:taxi_app/ui/driver_trip/widgets/driver_trip_screen.dart';

/// La pantalla con que abre la app.
Widget startupScreen(StartupSession session) {
  if (session.trip case final trip?) {
    return trip.asDriver
        ? DriverTripScreen(tripId: trip.id)
        : ClientTripScreen(tripId: trip.id, currentUserId: session.userId);
  }
  return switch (session.destination) {
    null => const LoginScreen(),
    AuthDestination.accountDisabled => const AccountDisabledScreen(),
    AuthDestination.completeProfile => CompleteProfileScreen(
      uid: session.userId,
      initialFirstName: session.user?.firstName,
      initialLastName: session.user?.lastName,
      initialPhone: session.user?.phone,
    ),
    AuthDestination.adminHome => AdminHomeScreen(adminId: session.userId),
    AuthDestination.driverHome => const DriverHomeScreen(),
    AuthDestination.clientHome => const ClientHomeScreen(),
  };
}
