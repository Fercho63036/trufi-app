import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trufi/config/trufibol_integration.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_home_screen/src/trufibol/notices_v2_cubit.dart';
import 'package:trufi_core_home_screen/src/trufibol/notices_v2_panel.dart';
import 'package:trufi_core_interfaces/trufi_core_interfaces.dart'
    show DeviceIdService;
import 'package:trufi_core_trufibol/trufi_core_trufibol.dart';

const key = 'tt_0000000000000000000000000000000000000000';

Map<String, Object?> notice(int id, bool active) => {
  'id': id,
  'kind': 'bloqueo',
  'title': active ? 'Aviso activo' : 'Aviso programado',
  'place': null,
  'text': null,
  'authority': 'Autoridad',
  'municipio': 'Municipio',
  'department': 'Departamento',
  'municipio_id': 42,
  'department_id': 3,
  'lat': null,
  'lon': null,
  'valid_from': active ? '2026-12-01T00:00:00Z' : '2026-12-03T00:00:00Z',
  'valid_to': null,
  'active': active,
};

class TestDeviceId implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => '00000000-0000-4000-8000-000000000000';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App conecta avisos, municipio, caché y presentación sin red', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 2);
    final requests = <Uri>[];
    var response = [notice(1, true), notice(2, false)];
    var fail = false;
    String? sentKey;
    final httpClient = MockClient((request) async {
      requests.add(request.url);
      sentKey = request.headers.entries
          .where((entry) => entry.key.toLowerCase() == 'x-api-key')
          .firstOrNull
          ?.value;
      return fail
          ? http.Response('', 500)
          : http.Response(
              jsonEncode({
                'ok': true,
                'time': now.toIso8601String(),
                'notices': response,
              }),
              200,
            );
    });
    final integration = TrufiBolIntegration.create(
      settings: const TrufiBolSettings(
        enabled: true,
        apiKey: key,
        noticesEnabled: true,
        municipio: 42,
      ),
      isWeb: false,
      platform: TargetPlatform.android,
      clock: () => now,
      clientFactory: (config) =>
          TrufiBolApiClient(config: config, httpClient: httpClient),
    );
    final config = HomeScreenTrufiBolConfig(
      repository: integration.homeConfig!.repository,
      clock: () => now,
      notices: TrufiBolNoticesConfig(municipio: 42),
    );
    expect(config.departuresEnabled, isTrue);
    expect(config.gpsTrackingEnabled, isFalse);
    expect(config.pollingInterval, const Duration(seconds: 20));
    final cubit = TrufiBolNoticesCubit(config);
    expect(cubit.interval, const Duration(minutes: 3));
    cubit.setActive(true);
    await tester.pump();
    await tester.pump();
    expect(requests.single.path, '/notices');
    expect(requests.single.queryParameters, {'municipio': '42'});
    expect(sentKey, key);
    expect(cubit.state.error, isNull);
    expect(cubit.state.snapshot!.data.notices.length, 2);
    expect(
      cubit.state.snapshot!.expiresAt.difference(now),
      const Duration(seconds: 60),
    );
    final cached = await config.repository.getNotices(municipio: 42);
    expect(cached.fromCache, isTrue);
    expect(requests.length, 1);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: HomeScreenLocalizations.localizationsDelegates,
        supportedLocales: HomeScreenLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrufiBolNoticesPanel(
              state: cubit.state,
              onRefresh: () {},
              now: now,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Aviso activo'), findsOneWidget);
    expect(find.text('Aviso programado'), findsOneWidget);
    now = now.add(const Duration(minutes: 3));
    response = [];
    await tester.pump(const Duration(minutes: 3));
    await tester.pump();
    expect(requests.length, 2);
    expect(cubit.state.snapshot!.data.notices, isEmpty);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: HomeScreenLocalizations.localizationsDelegates,
        supportedLocales: HomeScreenLocalizations.supportedLocales,
        home: Scaffold(
          body: TrufiBolNoticesPanel(
            state: cubit.state,
            onRefresh: () {},
            now: now,
          ),
        ),
      ),
    );
    expect(
      find.text('No hay avisos informados para estos filtros.'),
      findsOneWidget,
    );
    fail = true;
    now = now.add(const Duration(minutes: 3));
    await tester.pump(const Duration(minutes: 3));
    await tester.pump();
    expect(requests.length, 3);
    expect(cubit.state.error, isNotNull);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: HomeScreenLocalizations.localizationsDelegates,
        supportedLocales: HomeScreenLocalizations.supportedLocales,
        home: Scaffold(
          body: TrufiBolNoticesPanel(
            state: cubit.state,
            onRefresh: () {},
            now: now,
          ),
        ),
      ),
    );
    expect(find.text('No pudimos actualizar los avisos.'), findsOneWidget);
    cubit.setActive(false);
    now = now.add(const Duration(minutes: 10));
    await tester.pump(const Duration(minutes: 10));
    expect(requests.length, 3);
    await cubit.close();
    integration.dispose();
    httpClient.close();
  });

  testWidgets('App consulta y presenta avisos V2 por coordenadas sin red', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 2, 12);
    final requests = <http.Request>[];
    var response = <Map<String, Object?>>[
      {
        'id': 1,
        'kind': 'bloqueo',
        'kind_label': 'Bloqueo',
        'title': 'Aviso V2 activo',
        'place': 'Plaza',
        'text': 'Calle cerrada',
        'authority': 'Municipio',
        'from': '2026-12-01',
        'to': null,
        'active': true,
        'lat': null,
        'lon': null,
        'distance_m': null,
      },
    ];
    var fail = false;
    final httpClient = MockClient((request) async {
      requests.add(request);
      return fail
          ? http.Response('', 500)
          : http.Response(
              jsonEncode({
                'ok': true,
                'time': now.toIso8601String(),
                'municipio': {'id': 42, 'name': 'Municipio V2'},
                'avisos': response,
              }),
              200,
            );
    });
    final integration = TrufiBolIntegration.create(
      settings: const TrufiBolSettings(
        enabled: true,
        apiKey: key,
        noticesEnabled: true,
      ),
      isWeb: false,
      platform: TargetPlatform.android,
      clock: () => now,
      deviceIdService: TestDeviceId(),
      clientFactory: (config) =>
          TrufiBolApiClient(config: config, httpClient: httpClient),
    );
    final cubit = TrufiBolNoticesV2Cubit(integration.homeConfig!);
    addTearDown(() async {
      await cubit.close();
      integration.dispose();
      httpClient.close();
    });
    for (final point in [(double.nan, 0.0), (91.0, 0.0), (0.0, 181.0)]) {
      final invalidCubit = TrufiBolNoticesV2Cubit(integration.homeConfig!);
      invalidCubit.setActive(true);
      invalidCubit.setPoint(point.$1, point.$2);
      await tester.pump();
      expect(requests, isEmpty);
      await invalidCubit.close();
    }
    cubit.setActive(true);
    await tester.pump();
    expect(requests, isEmpty);
    cubit.setPoint(-17.39, -66.15);
    await tester.pump();
    await tester.pump();
    expect(requests.single.url.path, '/v2/avisos');
    expect(double.parse(requests.single.url.queryParameters['lat']!), -17.39);
    expect(double.parse(requests.single.url.queryParameters['lon']!), -66.15);
    expect(requests.single.method, 'GET');
    expect(cubit.state.snapshot!.data.notices.single.title, 'Aviso V2 activo');

    Future<void> showPanel() => tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: HomeScreenLocalizations.localizationsDelegates,
        supportedLocales: HomeScreenLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrufiBolNoticesV2Panel(
              state: cubit.state,
              onRefresh: () {},
              now: now,
            ),
          ),
        ),
      ),
    );
    await showPanel();
    expect(find.text('Municipio V2'), findsOneWidget);
    expect(find.text('Aviso V2 activo'), findsOneWidget);
    expect(find.text('Calle cerrada'), findsOneWidget);
    now = now.add(const Duration(seconds: 60));
    response = [];
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(requests.length, 2);
    expect(cubit.state.snapshot!.data.notices, isEmpty);
    await showPanel();
    expect(
      find.text('No hay avisos informados para estos filtros.'),
      findsOneWidget,
    );
    fail = true;
    now = now.add(const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(requests.length, 3);
    expect(cubit.state.error, isNotNull);
    await showPanel();
    expect(find.text('No pudimos actualizar los avisos.'), findsOneWidget);
    cubit.setActive(false);
    now = now.add(const Duration(minutes: 3));
    await tester.pump(const Duration(minutes: 3));
    expect(requests.length, 3);
  });

  testWidgets('avisos desactivados nunca consultan', (tester) async {
    for (final settings in [
      const TrufiBolSettings(enabled: true, apiKey: key, municipio: 42),
      const TrufiBolSettings(enabled: true, apiKey: key),
    ]) {
      var calls = 0;
      final httpClient = MockClient((_) async {
        calls++;
        throw StateError('Unexpected network');
      });
      final integration = TrufiBolIntegration.create(
        settings: settings,
        isWeb: false,
        platform: TargetPlatform.android,
        clientFactory: (config) =>
            TrufiBolApiClient(config: config, httpClient: httpClient),
      );
      expect(integration.homeConfig!.notices, isNull);
      final cubit = TrufiBolNoticesCubit(integration.homeConfig!);
      cubit.setActive(true);
      await tester.pump();
      await tester.pump(const Duration(minutes: 4));
      expect(calls, 0);
      await cubit.close();
      integration.dispose();
      httpClient.close();
    }
  });
}
