import 'package:flutter/foundation.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_interfaces/trufi_core_interfaces.dart'
    show DeviceIdService;
import 'package:trufi_core_trufibol/trufi_core_trufibol.dart';
import 'package:trufi_core_utils/trufi_core_utils.dart'
    show SharedPreferencesDeviceIdService;

/// Host-only switches. Credentials must come from private test configuration.
class TrufiBolSettings {
  const TrufiBolSettings({
    this.enabled = false,
    this.apiKey = '',
    this.gpsTrackingEnabled = false,
    this.noticesEnabled = false,
    this.municipio,
  });

  factory TrufiBolSettings.fromEnvironment() => kIsWeb
      ? const TrufiBolSettings()
      : TrufiBolSettings(
          enabled: const bool.fromEnvironment('TRUFIBOL_ENABLED'),
          apiKey: const String.fromEnvironment('TRUFIBOL_API_KEY'),
          gpsTrackingEnabled: const bool.fromEnvironment(
            'TRUFIBOL_GPS_ENABLED',
          ),
          noticesEnabled: const bool.fromEnvironment(
            'TRUFIBOL_NOTICES_ENABLED',
          ),
          municipio: int.tryParse(
            const String.fromEnvironment('TRUFIBOL_MUNICIPIO'),
          ),
        );

  final bool enabled;
  final String apiKey;
  final bool gpsTrackingEnabled;
  final bool noticesEnabled;
  final int? municipio;

  bool isEligible({required bool isWeb, required TargetPlatform platform}) =>
      enabled &&
      !isWeb &&
      (platform == TargetPlatform.android ||
          (platform == TargetPlatform.iOS && gpsTrackingEnabled)) &&
      RegExp(r'^tt_[0-9a-fA-F]{40}$').hasMatch(apiKey);
}

/// One host-owned set of services, shared across every HomeScreen panel.
class TrufiBolIntegration {
  TrufiBolIntegration._(this.homeConfig, this._repository, this._client);

  factory TrufiBolIntegration.create({
    required TrufiBolSettings settings,
    required bool isWeb,
    required TargetPlatform platform,
    TrufiBolClock? clock,
    DeviceIdService? deviceIdService,
    TrufiBolApiClient Function(TrufiBolConfig)? clientFactory,
    TrufiBolRepository Function(TrufiBolApiClient)? repositoryFactory,
    // Called once after eligibility; shared by every panel session.
    TrufiBolGeometryResolver Function()? geometryResolverFactory,
  }) {
    if (!settings.isEligible(isWeb: isWeb, platform: platform)) {
      return TrufiBolIntegration._(null, null, null);
    }
    final config = TrufiBolConfig(
      authorizationProvider: () => settings.apiKey,
      deviceIdProvider: trufiBolDeviceIdProvider(
        service: deviceIdService ?? SharedPreferencesDeviceIdService(),
      ),
      clock: clock,
    );
    final client =
        clientFactory?.call(config) ?? TrufiBolApiClient(config: config);
    final repository =
        repositoryFactory?.call(client) ??
        TrufiBolRepositoryImpl(client: client);
    final geometryResolver = geometryResolverFactory?.call();
    return TrufiBolIntegration._(
      HomeScreenTrufiBolConfig(
        repository: repository,
        geometryResolver: geometryResolver,
        gpsTrackingEnabled:
            settings.gpsTrackingEnabled &&
            geometryResolver is TrufiBolItineraryResolver,
        pollingInterval: config.pollingInterval,
        clock: config.clock,
        notices: _noticesConfig(settings, repository),
      ),
      repository,
      client,
    );
  }

  static TrufiBolNoticesConfig? _noticesConfig(
    TrufiBolSettings settings,
    TrufiBolRepository repository,
  ) {
    if (!settings.noticesEnabled) return null;
    if (repository is TrufiBolNoticesV2Repository) {
      return TrufiBolNoticesConfig.v2();
    }
    final municipio = settings.municipio;
    if (municipio == null || municipio <= 0 || municipio > 9007199254740991) {
      return null;
    }
    return TrufiBolNoticesConfig(municipio: municipio);
  }

  final HomeScreenTrufiBolConfig? homeConfig;
  final TrufiBolRepository? _repository;
  final TrufiBolApiClient? _client;
  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      _repository?.dispose();
    } finally {
      _client?.dispose();
    }
  }
}
