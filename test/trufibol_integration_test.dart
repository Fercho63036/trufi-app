import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:trufi/config/trufibol_consent.dart';
import 'package:trufi/config/trufibol_integration.dart';
import 'package:trufi/l10n/app_localizations.dart';
import 'package:trufi/main.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart';
import 'package:trufi_core_trufibol/trufi_core_trufibol.dart';

// Explicitly synthetic; this value cannot access a real service.
const _testSettings = TrufiBolSettings(
  enabled: true,
  apiKey: 'tt_synthetic_test',
);

class FakeRepository extends Mock implements TrufiBolRepository {
  FakeRepository(this.events);
  final List<String> events;
  @override
  void dispose() => events.add('repository');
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
  bool consent = true,
  bool web = false,
  TargetPlatform platform = TargetPlatform.android,
  FakeRepository? repository,
  List<String>? events,
  TrufiBolGeometryResolver Function()? geometryResolverFactory,
}) => TrufiBolIntegration.create(
  settings: settings,
  consentGranted: consent,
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
    'disabled': const TrufiBolSettings(apiKey: 'tt_synthetic_test'),
    'missing key': const TrufiBolSettings(enabled: true),
    'delivery key': const TrufiBolSettings(
      enabled: true,
      apiKey: 'tb_synthetic',
    ),
    'empty token': const TrufiBolSettings(enabled: true, apiKey: 'tt_'),
    'whitespace': const TrufiBolSettings(enabled: true, apiKey: 'tt_bad key'),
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

  test('without consent no private services are constructed', () {
    final events = <String>[];
    final integration = _create(
      consent: false,
      events: events,
      geometryResolverFactory: () => throw StateError('Consent required'),
    );
    expect(integration.homeConfig, isNull);
    integration.dispose();
    expect(events, isEmpty);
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
      final disabled = _create(consent: false);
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
      consentGranted: true,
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

  for (final municipio in <int?>[null, -1, 0, 9007199254740992, 42]) {
    test('notices require explicit valid municipio: $municipio', () {
      final integration = _create(
        settings: TrufiBolSettings(
          enabled: true,
          apiKey: 'tt_synthetic_test',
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
  }

  test('municipio alone does not enable notices', () {
    final integration = _create(
      settings: const TrufiBolSettings(
        enabled: true,
        apiKey: 'tt_synthetic_test',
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

  for (final accepted in [true, false]) {
    testWidgets('consent $accepted is explicit and session only', (
      tester,
    ) async {
      final decisions = <bool>[];
      await tester.pumpWidget(TrufiBolConsentApp(onDecision: decisions.add));
      await tester.pumpAndSettle();
      expect(decisions, isEmpty);
      final l10n = lookupAppLocalizations(const Locale('es'));
      expect(find.text(l10n.trufiBolConsentBody), findsOneWidget);
      final button = find.text(
        accepted ? l10n.trufiBolConsentAccept : l10n.trufiBolConsentDecline,
      );
      await tester.tap(button);
      await tester.pump();
      expect(decisions, [accepted]);
      await tester.tap(button);
      expect(decisions, [accepted]);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(TrufiBolConsentApp(onDecision: decisions.add));
      await tester.pumpAndSettle();
      expect(find.text(l10n.trufiBolConsentAccept), findsOneWidget);
      expect(decisions, [accepted]);
    });
  }
}
