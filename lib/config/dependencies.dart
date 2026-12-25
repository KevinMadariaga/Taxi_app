import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/core/services/app_remote_config_service.dart';
import 'package:taxi_app/core/theme/theme_controller.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository_firebase.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository_firebase.dart';
import 'package:taxi_app/data/services/ads/ads_firestore_service.dart';
import 'package:taxi_app/data/services/stats/stats_firestore_service.dart';
import 'package:taxi_app/data/repositories/stats/stats_repository.dart';
import 'package:taxi_app/data/repositories/stats/stats_repository_firebase.dart';
import 'package:taxi_app/data/services/promotions/promotions_firestore_service.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository_firebase.dart';
import 'package:taxi_app/data/repositories/app_feedback/app_feedback_repository.dart';
import 'package:taxi_app/data/repositories/app_feedback/app_feedback_repository_firebase.dart';
import 'package:taxi_app/data/repositories/app_info/app_info_repository.dart';
import 'package:taxi_app/data/repositories/app_info/app_info_repository_device.dart';
import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/data/repositories/app_update/app_update_repository_device.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository_firebase.dart';
import 'package:taxi_app/data/repositories/client_rating/client_rating_repository.dart';
import 'package:taxi_app/data/repositories/client_rating/client_rating_repository_firebase.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository_firebase.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository_firebase.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository_firebase.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository_firebase.dart';
import 'package:taxi_app/data/services/driver_status/driver_status_firestore_service.dart';
import 'package:taxi_app/data/services/identity/identity_service.dart';
import 'package:taxi_app/data/services/vehicle_card/vehicle_card_service.dart';
import 'package:taxi_app/data/services/wallet/wallet_service.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository_device.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository_firebase.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository_firebase.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository_firebase.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository_firebase.dart';
import 'package:taxi_app/data/repositories/place_search/place_search_repository.dart';
import 'package:taxi_app/data/repositories/place_search/place_search_repository_firebase.dart';
import 'package:taxi_app/data/repositories/recent_places/recent_places_repository.dart';
import 'package:taxi_app/data/repositories/recent_places/recent_places_repository_local.dart';
import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/data/repositories/report/report_repository_firebase.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository_firebase.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository_firebase.dart';
import 'package:taxi_app/data/repositories/trip_cache/trip_cache_repository.dart';
import 'package:taxi_app/data/repositories/trip_cache/trip_cache_repository_local.dart';
import 'package:taxi_app/data/repositories/trip_chat/trip_chat_repository.dart';
import 'package:taxi_app/data/repositories/trip_chat/trip_chat_repository_firebase.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository_firebase.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository_legacy.dart';
import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository.dart';
import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository_device.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository_local.dart';
import 'package:taxi_app/data/services/admin_inbox/admin_inbox_service.dart';
import 'package:taxi_app/data/services/managed_user/managed_user_firestore_service.dart';
import 'package:taxi_app/data/services/membership/membership_firestore_service.dart';
import 'package:taxi_app/data/services/client_rating/client_rating_firestore_service.dart';
import 'package:taxi_app/data/services/driver_pause/driver_pause_firestore_service.dart';
import 'package:taxi_app/data/services/driver_presence/driver_presence_firestore_service.dart';
import 'package:taxi_app/data/services/penalty/penalty_firestore_service.dart';
import 'package:taxi_app/data/services/report/report_firestore_service.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/data/services/trip/trip_route_cache_service.dart';
import 'package:taxi_app/data/services/trip_chat/trip_chat_firestore_service.dart';
import 'package:taxi_app/data/services/trip_request/driver_request_firestore_service.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository_device.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository_local.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository_firebase.dart';
import 'package:taxi_app/data/services/app_feedback/app_feedback_service.dart';
import 'package:taxi_app/data/services/app_info/app_info_service.dart';
import 'package:taxi_app/data/services/app_update/app_update_service.dart';
import 'package:taxi_app/data/services/auth/apple_sign_in_service.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/auth/google_sign_in_service.dart';
import 'package:taxi_app/data/services/external/external_app_service.dart';
import 'package:taxi_app/data/services/favorite_places/favorite_places_firestore_service.dart';
import 'package:taxi_app/data/services/place_search/place_search_service.dart';
import 'package:taxi_app/data/services/recent_places/recent_places_service.dart';
import 'package:taxi_app/data/services/route/route_service.dart';
import 'package:taxi_app/data/services/location/background_tracking_service.dart';
import 'package:taxi_app/data/services/location/device_location_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';
import 'package:taxi_app/data/services/user/profile_image_storage_service.dart';
import 'package:taxi_app/data/repositories/notification_settings/notification_settings_repository.dart';
import 'package:taxi_app/data/repositories/notification_settings/notification_settings_repository_device.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository_firebase.dart';
import 'package:taxi_app/data/services/notification_settings/notification_settings_service.dart';
import 'package:taxi_app/data/services/support_chat/support_chat_service.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/domain/use_cases/complete_profile_use_case.dart';
import 'package:taxi_app/domain/use_cases/create_trip_use_case.dart';
import 'package:taxi_app/domain/use_cases/resolve_startup_use_case.dart';
import 'package:taxi_app/domain/use_cases/restore_session_use_case.dart';
import 'package:taxi_app/domain/use_cases/sign_in_use_case.dart';
import 'package:taxi_app/domain/use_cases/update_profile_use_case.dart';
import 'package:taxi_app/ui/core/client_ratings.dart';

/// Todas las dependencias globales de la app, en orden: services →
/// repositorios → casos de uso → estado global.
///
/// Cada feature migrada registra aquí sus dependencias, no en `main.dart`.
List<SingleChildWidget> buildProviders({
  required ThemeController themeController,
}) {
  return [
    // Services: los únicos que hablan con Firebase y con los plugins.
    Provider(create: (_) => FirebaseAuthService()),
    Provider(create: (_) => GoogleSignInService()),
    Provider(create: (_) => AppleSignInService()),
    Provider(create: (_) => UserFirestoreService()),
    Provider(create: (_) => ProfileImageStorageService()),
    Provider(create: (_) => SessionCacheService()),
    Provider(create: (_) => DeviceLocationService()),
    Provider(create: (_) => BackgroundTrackingService()),
    // Únicos en la app: los push también llegan sin pantallas.
    Provider.value(value: PushService.instance),
    Provider.value(value: LocalNotificationsService.instance),
    Provider(create: (_) => FavoritePlacesFirestoreService()),
    Provider(create: (_) => RecentPlacesService()),
    Provider(create: (_) => PlaceSearchService()),
    Provider(create: (_) => RouteService()),
    Provider(create: (_) => TripRequestFirestoreService()),
    Provider(create: (_) => DriverRequestFirestoreService()),
    Provider(create: (_) => TripFirestoreService()),
    Provider(create: (_) => TripRouteCacheService()),
    Provider(create: (_) => TripChatFirestoreService()),
    Provider(create: (_) => ReportFirestoreService()),
    Provider(create: (_) => PenaltyFirestoreService()),
    Provider(create: (_) => DriverPauseFirestoreService()),
    Provider(create: (_) => DriverStatusFirestoreService()),
    Provider(create: (_) => WalletService()),
    Provider(create: (_) => IdentityService()),
    Provider(create: (_) => VehicleCardService()),
    Provider(create: (_) => ClientRatingFirestoreService()),
    Provider(create: (_) => DriverPresenceFirestoreService()),
    Provider(create: (_) => ExternalAppService()),
    Provider(create: (_) => AppFeedbackService()),
    Provider(create: (_) => AppInfoService()),
    Provider(
      create: (_) => AppUpdateService.production(
        androidId: AppConstants.androidPackageId,
        iOSAppStoreId: AppConstants.iosAppStoreId,
        minimumRequiredVersionFetcher:
            AppRemoteConfigService.instance.fetchMinimumRequiredVersion,
        latestVersionFetcher:
            AppRemoteConfigService.instance.fetchLatestVersion,
        titleFetcher: AppRemoteConfigService.instance.fetchUpdateTitle,
        messageFetcher: AppRemoteConfigService.instance.fetchUpdateMessage,
      ),
    ),
    Provider(create: (_) => NotificationSettingsService()),
    Provider(create: (_) => SupportChatService()),
    Provider(create: (_) => ManagedUserFirestoreService()),
    Provider(create: (_) => MembershipFirestoreService()),
    Provider(create: (_) => AdminInboxService()),
    Provider(create: (_) => AdsFirestoreService()),
    Provider(create: (_) => PromotionsFirestoreService()),
    Provider(create: (_) => StatsFirestoreService()),

    // Repositorios: la UI y los casos de uso solo ven el contrato abstracto.
    Provider<AuthRepository>(
      create: (c) => AuthRepositoryFirebase(
        firebaseAuth: c.read(),
        google: c.read(),
        apple: c.read(),
      ),
    ),
    Provider<UserRepository>(
      create: (c) => UserRepositoryFirebase(
        users: c.read(),
        images: c.read(),
        cards: c.read(),
      ),
    ),
    Provider<SessionRepository>(
      create: (c) => SessionRepositoryLocal(
        cache: c.read(),
        auth: c.read(),
        presence: c.read(),
        oldTracking: c.read(),
        push: c.read(),
        notifications: c.read(),
      ),
    ),
    Provider<LocationRepository>(
      create: (c) => LocationRepositoryDevice(service: c.read()),
    ),
    Provider<ExternalAppsRepository>(
      create: (c) => ExternalAppsRepositoryDevice(service: c.read()),
    ),
    Provider<FavoritePlacesRepository>(
      create: (c) =>
          FavoritePlacesRepositoryFirebase(auth: c.read(), service: c.read()),
    ),
    Provider<RecentPlacesRepository>(
      create: (c) =>
          RecentPlacesRepositoryLocal(auth: c.read(), service: c.read()),
    ),
    Provider<PlaceSearchRepository>(
      create: (c) => PlaceSearchRepositoryFirebase(
        auth: c.read(),
        saved: c.read(),
        places: c.read(),
      ),
    ),
    Provider<RouteRepository>(
      create: (c) => RouteRepositoryFirebase(service: c.read()),
    ),
    Provider<DriverPresenceRepository>(
      create: (c) => DriverPresenceRepositoryLegacy(service: c.read()),
    ),
    Provider<TripAlertsRepository>(
      create: (c) => TripAlertsRepositoryLocal(
        saveLiveToken: c.read<TripFirestoreService>().saveLiveActivityToken,
      ),
    ),
    Provider<TripRequestRepository>(
      create: (c) => TripRequestRepositoryFirebase(
        service: c.read(),
        driverService: c.read(),
      ),
    ),

    Provider<TripRepository>(
      create: (c) => TripRepositoryFirebase(service: c.read()),
    ),
    Provider<DriverTrackingRepository>(
      create: (c) => DriverTrackingRepositoryDevice(
        trips: c.read(),
        device: c.read(),
        oldService: c.read(),
      ),
    ),
    Provider<TripCacheRepository>(
      create: (c) =>
          TripCacheRepositoryLocal(routes: c.read(), session: c.read()),
    ),
    Provider<TripChatRepository>(
      create: (c) => TripChatRepositoryFirebase(service: c.read()),
    ),

    Provider<ReportRepository>(
      create: (c) => ReportRepositoryFirebase(service: c.read()),
    ),

    Provider<PenaltyRepository>(
      create: (c) => PenaltyRepositoryFirebase(service: c.read()),
    ),

    Provider<AppFeedbackRepository>(
      create: (c) => AppFeedbackRepositoryFirebase(service: c.read()),
    ),

    Provider<DriverPauseRepository>(
      create: (c) => DriverPauseRepositoryFirebase(service: c.read()),
    ),

    Provider<DriverStatusRepository>(
      create: (c) => DriverStatusRepositoryFirebase(service: c.read()),
    ),

    Provider<WalletRepository>(
      create: (c) => WalletRepositoryFirebase(service: c.read()),
    ),

    Provider<IdentityRepository>(
      create: (c) => IdentityRepositoryFirebase(service: c.read()),
    ),

    Provider<ClientRatingRepository>(
      create: (c) => ClientRatingRepositoryFirebase(service: c.read()),
    ),

    Provider<AppUpdateRepository>(
      create: (c) => AppUpdateRepositoryDevice(service: c.read()),
    ),
    Provider<AppInfoRepository>(
      create: (c) => AppInfoRepositoryDevice(service: c.read()),
    ),

    Provider<SupportChatRepository>(
      create: (c) => SupportChatRepositoryFirebase(service: c.read()),
    ),

    Provider<NotificationSettingsRepository>(
      create: (c) => NotificationSettingsRepositoryDevice(service: c.read()),
    ),

    // Del administrador.
    Provider<ManagedUserRepository>(
      create: (c) => ManagedUserRepositoryFirebase(service: c.read()),
    ),
    Provider<MembershipRepository>(
      create: (c) => MembershipRepositoryFirebase(service: c.read()),
    ),
    Provider<AdminInboxRepository>(
      create: (c) => AdminInboxRepositoryFirebase(service: c.read()),
    ),

    // Anuncios del carrusel y promociones (cliente, conductor y admin).
    Provider<AdsRepository>(
      create: (c) => AdsRepositoryFirebase(service: c.read()),
    ),
    Provider<StatsRepository>(create: (c) => StatsRepositoryFirebase(c.read())),
    Provider<PromotionsRepository>(
      create: (c) => PromotionsRepositoryFirebase(service: c.read()),
    ),

    // Casos de uso: solo los que combinan más de un repositorio.
    Provider(
      create: (c) => CreateTripUseCase(
        auth: c.read(),
        users: c.read(),
        location: c.read(),
        trips: c.read(),
      ),
    ),
    Provider(
      create: (c) =>
          SignInUseCase(auth: c.read(), users: c.read(), session: c.read()),
    ),
    Provider(
      create: (c) => CompleteProfileUseCase(
        auth: c.read(),
        users: c.read(),
        session: c.read(),
      ),
    ),
    Provider(
      create: (c) => RestoreSessionUseCase(
        auth: c.read(),
        users: c.read(),
        session: c.read(),
      ),
    ),
    Provider(
      create: (c) => ResolveStartupUseCase(
        restoreSession: c.read(),
        auth: c.read(),
        session: c.read(),
        trips: c.read(),
        requests: c.read(),
        cache: c.read(),
        alerts: c.read(),
      ),
    ),

    Provider(
      create: (c) => UpdateProfileUseCase(
        auth: c.read(),
        users: c.read(),
        session: c.read(),
      ),
    ),

    // Estado global.
    ChangeNotifierProvider(create: (c) => ClientRatings(c.read())),
    ChangeNotifierProvider<ThemeController>.value(value: themeController),
  ];
}
