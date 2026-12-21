import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:trufi/config/trufibol_integration.dart';
import 'package:trufi/main.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart';
import 'package:trufi_core_trufibol/trufi_core_trufibol.dart';

// Explicitly synthetic; this value cannot access a real service.
const _testSettings = TrufiBolSettings(
  enabled: true,
  apiKey: 'tt_0000000000000000000000000000000000000000',
);
const _gpsSettings = TrufiBolSettings(
  enabled: true,
  apiKey: 'tt_0000000000000000000000000000000000000000',
  gpsTrackingEnabled: true,
);

class FakeRepository extends Mock implements TrufiBolRepository {
  FakeRepository(this.events);
  final List<String> events;
  @override
  void dispose() => events.add('repository');
}

class FakeV2Repository extends FakeRepository
    implements TrufiBolNoticesV2Repository {
  FakeV2Repository() : super([]);
}

class FakeGeometryResolver extends Mock implements TrufiBolGeometryResolver {}

class FakeItineraryGeometryResolver extends Mock
    implements TrufiBolGeometryResolver, TrufiBolItineraryResolver {}

class FakePlanner extends Mock implements TrufiPlannerProvider {}

class FakeDataSource extends Mock implements TrufiPlannerDataSource {}

class RecordingClient extends TrufiBolApiClient {
  RecordingClient(TrufiBolConfig config, this.events) : super(config: config);
  final List<String> events;
  @override
  void dispose() {
    events.add('client');
    super.dispose();
  }
}

TrufiBolIntegration _create({
  TrufiBolSettings settings = _testSettings,
  bool web = false,
  TargetPlatform platform = TargetPlatform.android,
  FakeRepository? repository,
  List<String>? events,
  TrufiBolGeometryResolver Function()? geometryResolverFactory,
}) => TrufiBolIntegration.create(
  settings: settings,
  isWeb: web,
  platform: platform,
  geometryResolverFactory: geometryResolverFactory,
  repositoryFactory: (client) {
    events?.add('created');
    return repository ?? FakeRepository(events ?? []);
  },
  clientFactory: (config) => RecordingClient(config, events ?? []),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('geometry borrows the planner feed and caches across lookups', () async {
    final planner = TrufiPlannerProvider(config: cochabambaPlannerConfig);
    final resolver = createCochabambaGeometryResolver(planner);
    final results = await Future.wait([
      resolver.resolve(10692381),
      resolver.resolve(9124195),
      resolver.resolve(10692381),
    ]);
    final data = planner.dataSource.data!;
    expect(
      results[0]!.points,
      data.shapes[data.trips['10692381']!.shapeId]!.polyline,
    );
    expect(results[1], isNotNull);
    expect(results[2], same(results[0]));
    expect(await resolver.resolve(99999999), isNull);
    await planner.dataSource.preload();
    expect(planner.dataSource.data, same(data));
    expect(await resolver.resolve(10692381), same(results[0]));
    planner.clear();
  });

  test(
    'missing planner data stays optional without repeated preload',
    () async {
      final planner = FakePlanner();
      final source = FakeDataSource();
      when(() => planner.dataSource).thenReturn(source);
      when(() => source.preload()).thenAnswer((_) async {});
      when(() => source.data).thenReturn(null);
      final resolver = createCochabambaGeometryResolver(planner);
      expect(await resolver.resolve(10692381), isNull);
      expect(await resolver.resolve(9124195), isNull);
      verify(() => source.preload()).called(1);
      verifyNever(() => planner.clear());
    },
  );

  test('failed preload stays optional and cached', () async {
    final planner = FakePlanner();
    final source = FakeDataSource();
    when(() => planner.dataSource).thenReturn(source);
    when(
      () => source.preload(),
    ).thenAnswer((_) async => throw StateError('test'));
    final resolver = createCochabambaGeometryResolver(planner);
    expect(await resolver.resolve(10692381), isNull);
    expect(await resolver.resolve(10692381), isNull);
    verify(() => source.preload()).called(1);
    verifyNever(() => source.data);
  });

  testWidgets('one resolver is shared by home across rebuilds', (tester) async {
    var creates = 0;
    final resolver = FakeItineraryGeometryResolver();
    final integration = _create(
      geometryResolverFactory: () {
        creates++;
        return resolver;
      },
    );
    for (var i = 0; i < 2; i++) {
      final config = createAppConfiguration(integration);
      expect(
        config.screens
            .whereType<HomeScreenTrufiScreen>()
            .single
            .trufiBol!
            .geometryResolver,
        same(resolver),
      );
      expect(
        integration.homeConfig!.effectiveItineraryResolver,
        same(resolver),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [config.providers.first],
          child: SizedBox(key: ValueKey(i)),
        ),
      );
    }
    expect(creates, 1);
    verifyZeroInteractions(resolver);
    await tester.pumpWidget(const SizedBox());
  });

  for (final entry in <String, TrufiBolSettings>{
    'disabled': const TrufiBolSettings(
      apiKey: 'tt_0000000000000000000000000000000000000000',
    ),
    'missing key': const TrufiBolSettings(enabled: true),
    'delivery key': const TrufiBolSettings(
      enabled: true,
      apiKey: 'tb_synthetic',
    ),
    'empty token': const TrufiBolSettings(enabled: true, apiKey: 'tt_'),
    'whitespace': const TrufiBolSettings(enabled: true, apiKey: 'tt_bad key'),
    'too short': const TrufiBolSettings(
      enabled: true,
      apiKey: 'tt_000000000000000000000000000000000000000',
    ),
    'too long': const TrufiBolSettings(
      enabled: true,
      apiKey: 'tt_00000000000000000000000000000000000000000',
    ),
    'non-hex': const TrufiBolSettings(
      enabled: true,
      apiKey: 'tt_000000000000000000000000000000000000000g',
    ),
  }.entries) {
    test('${entry.key}: normal app without creating private services', () {
      final events = <String>[];
      final integration = _create(
        settings: entry.value,
        events: events,
        geometryResolverFactory: () => throw StateError('Disabled'),
      );
      final config = createAppConfiguration(integration);
      expect(
        config.screens.whereType<HomeScreenTrufiScreen>().single.trufiBol,
        isNull,
      );
      integration.dispose();
      expect(events, isEmpty);
    });
  }

  test('consumer key accepts uppercase and lowercase hexadecimal', () {
    const settings = TrufiBolSettings(
      enabled: true,
      apiKey: 'tt_aAbBcCdDeEfF0123456789aAbBcCdDeEfF012345',
    );
    expect(
      settings.isEligible(isWeb: false, platform: TargetPlatform.android),
      isTrue,
    );
  });

  test('web and unvalidated native platforms remain disabled', () {
    final events = <String>[];
    final web = _create(
      web: true,
      events: events,
      geometryResolverFactory: () => throw StateError('Android only'),
    );
    expect(web.homeConfig, isNull);
    web.dispose();
    for (final platform in TargetPlatform.values) {
      if (platform == TargetPlatform.android) continue;
      final integration = _create(
        platform: platform,
        events: events,
        geometryResolverFactory: () => throw StateError('Android only'),
      );
      expect(integration.homeConfig, isNull);
      integration.dispose();
    }
    expect(events, isEmpty);
  });

  test('only opted-in mobile builds with a feed resolver enable GPS', () {
    final resolver = FakeItineraryGeometryResolver();
    for (final platform in TargetPlatform.values) {
      final integration = _create(
        platform: platform,
        settings: _gpsSettings,
        geometryResolverFactory: () => resolver,
      );
      if (platform == TargetPlatform.android ||
          platform == TargetPlatform.iOS) {
        expect(integration.homeConfig!.gpsTrackingEnabled, isTrue);
        expect(
          integration.homeConfig!.effectiveItineraryResolver,
          same(resolver),
        );
      } else {
        expect(integration.homeConfig, isNull);
      }
      integration.dispose();
    }
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      final web = _create(
        web: true,
        platform: platform,
        settings: _gpsSettings,
        geometryResolverFactory: () => throw StateError('Web is disabled'),
      );
      expect(web.homeConfig, isNull);
      web.dispose();
    }
    final arrivalsOnly = _create(geometryResolverFactory: () => resolver);
    final missingIdentity = _create(
      settings: _gpsSettings,
      geometryResolverFactory: FakeGeometryResolver.new,
    );
    expect(arrivalsOnly.homeConfig!.gpsTrackingEnabled, isFalse);
    expect(missingIdentity.homeConfig!.gpsTrackingEnabled, isFalse);
    arrivalsOnly.dispose();
    missingIdentity.dispose();
  });

  test(
    'injected GPS client honors Retry-After without a second request',
    () async {
      var now = DateTime.utc(2026, 12, 15);
      final requests = <http.Request>[];
      final transport = MockClient((request) async {
        requests.add(request);
        if (requests.length == 1) {
          return http.Response('', 429, headers: {'retry-after': '45'});
        }
        return http.Response(
          jsonEncode({
            'type': 'FeatureCollection',
            'generated': now.toIso8601String(),
            'features': [],
          }),
          200,
        );
      });
      final integration = TrufiBolIntegration.create(
        settings: _gpsSettings,
        isWeb: false,
        platform: TargetPlatform.android,
        clock: () => now,
        clientFactory: (config) =>
            TrufiBolApiClient(config: config, httpClient: transport),
        geometryResolverFactory: FakeItineraryGeometryResolver.new,
      );
      addTearDown(transport.close);
      addTearDown(integration.dispose);
      final repository = integration.homeConfig!.repository;
      final retryAt = now.add(const Duration(seconds: 45));
      final limited = throwsA(
        isA<TrufiBolException>()
            .having(
              (error) => error.kind,
              'kind',
              TrufiBolErrorKind.rateLimited,
            )
            .having((error) => error.retryAt, 'retryAt', retryAt),
      );
      await expectLater(repository.getVehiclePositions(osm: 101), limited);
      now = now.add(const Duration(seconds: 44));
      await expectLater(
        repository.getVehiclePositions(osm: 101, refresh: true),
        limited,
      );
      expect(requests, hasLength(1));
      now = retryAt;
      expect(
        (await repository.getVehiclePositions(osm: 101)).data.vehicles,
        isEmpty,
      );
      expect(requests, hasLength(2));
      expect(requests.last.url.path, '/v1/vehicles.geojson');
      expect(requests.last.url.queryParameters, {'osm': '101'});
    },
  );

  test(
    'single existing home receives shared repository and defaults',
    () async {
      final events = <String>[];
      final repository = FakeRepository(events);
      final integration = _create(repository: repository, events: events);
      final config = createAppConfiguration(integration);
      final home = config.screens.whereType<HomeScreenTrufiScreen>().single;
      expect(home.trufiBol, same(integration.homeConfig));
      expect(home.trufiBol!.repository, same(repository));
      expect(home.trufiBol!.radius, 300);
      expect(home.trufiBol!.pollingInterval, const Duration(seconds: 20));
      expect(home.trufiBol!.departuresEnabled, isTrue);
      expect(home.trufiBol!.notices, isNull);
      expect(home.config.appName, 'Trufi Cochabamba');
      expect(home.config.shareBaseUrl, 'https://planner.trufi.app');
      expect(home.config.poiLayersManager, isNotNull);
      expect(home.onStartNavigation, isNotNull);
      expect(home.onRouteTap, isNotNull);
      expect(home.onLinesAlongStreet, isNotNull);
      expect(config.routingTimeOverride, const TimeOfDay(hour: 12, minute: 0));
      expect(
        config.screens.map((s) => s.id).toSet().length,
        config.screens.length,
      );
      final disabled = _create(settings: const TrufiBolSettings());
      expect(
        config.screens.map((s) => s.id).toList(),
        createAppConfiguration(disabled).screens.map((s) => s.id).toList(),
      );
      verifyZeroInteractions(repository);
      integration.dispose();
      disabled.dispose();
      expect(events, ['created', 'repository', 'client']);
    },
  );

  test('host passes exactly the data config clock and interval', () {
    final now = DateTime.utc(2026, 12, 14);
    DateTime clock() => now;
    TrufiBolConfig? dataConfig;
    final integration = TrufiBolIntegration.create(
      settings: _testSettings,
      isWeb: false,
      platform: TargetPlatform.android,
      clock: clock,
      clientFactory: (config) {
        dataConfig = config;
        return TrufiBolApiClient(config: config);
      },
      repositoryFactory: (_) => FakeRepository([]),
    );
    expect(integration.homeConfig!.clock, same(dataConfig!.clock));
    expect(integration.homeConfig!.clock(), now);
    expect(
      integration.homeConfig!.pollingInterval,
      dataConfig!.pollingInterval,
    );
    integration.dispose();
  });

  test('creates one shared client, repository, and resolver in order', () {
    final events = <String>[];
    late RecordingClient client;
    late FakeRepository repository;
    final resolver = FakeItineraryGeometryResolver();
    final integration = TrufiBolIntegration.create(
      settings: _testSettings,
      isWeb: false,
      platform: TargetPlatform.android,
      clientFactory: (config) {
        events.add('client created');
        return client = RecordingClient(config, events);
      },
      repositoryFactory: (createdClient) {
        expect(createdClient, same(client));
        events.add('repository created');
        return repository = FakeRepository(events);
      },
      geometryResolverFactory: () {
        events.add('resolver created');
        return resolver;
      },
    );
    expect(events, [
      'client created',
      'repository created',
      'resolver created',
    ]);
    expect(integration.homeConfig!.repository, same(repository));
    expect(integration.homeConfig!.geometryResolver, same(resolver));
    integration.dispose();
    expect(events, [
      'client created',
      'repository created',
      'resolver created',
      'repository',
      'client',
    ]);
  });

  for (final municipio in <int?>[null, -1, 0, 9007199254740992, 42]) {
    test('V1 notices require explicit valid municipio: $municipio', () {
      final integration = _create(
        settings: TrufiBolSettings(
          enabled: true,
          apiKey: 'tt_0000000000000000000000000000000000000000',
          noticesEnabled: true,
          municipio: municipio,
        ),
      );
      expect(integration.homeConfig!.departuresEnabled, isTrue);
      expect(
        integration.homeConfig!.notices?.municipio,
        municipio == 42 ? 42 : null,
      );
      integration.dispose();
    });

    test('V2 notices do not require municipio: $municipio', () {
      final integration = _create(
        repository: FakeV2Repository(),
        settings: TrufiBolSettings(
          enabled: true,
          apiKey: 'tt_0000000000000000000000000000000000000000',
          noticesEnabled: true,
          municipio: municipio,
        ),
      );
      expect(integration.homeConfig!.departuresEnabled, isTrue);
      expect(integration.homeConfig!.notices, isNotNull);
      expect(integration.homeConfig!.notices!.municipio, isNull);
      integration.dispose();
    });
  }

  test('municipio alone does not enable notices', () {
    final integration = _create(
      settings: const TrufiBolSettings(
        enabled: true,
        apiKey: 'tt_0000000000000000000000000000000000000000',
        municipio: 42,
      ),
    );
    expect(integration.homeConfig!.notices, isNull);
    integration.dispose();
  });

  testWidgets('provider owns services across rebuilds and disposes in order', (
    tester,
  ) async {
    final events = <String>[];
    final integration = _create(events: events);
    final config = createAppConfiguration(integration);
    Widget host(String text) => MultiProvider(
      providers: [config.providers.first],
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            expect(context.read<TrufiBolIntegration>(), same(integration));
            return Text(text);
          },
        ),
      ),
    );
    await tester.pumpWidget(host('first'));
    await tester.pumpWidget(host('rebuilt'));
    expect(events, ['created']);
    await tester.pumpWidget(const SizedBox());
    expect(events, ['created', 'repository', 'client']);
    integration.dispose();
    expect(events, ['created', 'repository', 'client']);
  });
}
