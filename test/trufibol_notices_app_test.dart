import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trufi/config/trufibol_integration.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_home_screen/l10n/home_screen_localizations.dart';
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
    final config = integration.homeConfig!;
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

  testWidgets('avisos desactivados o sin municipio nunca consultan', (
    tester,
  ) async {
    for (final settings in [
      const TrufiBolSettings(enabled: true, apiKey: key, municipio: 42),
      const TrufiBolSettings(enabled: true, apiKey: key, noticesEnabled: true),
      const TrufiBolSettings(
        enabled: true,
        apiKey: key,
        noticesEnabled: true,
        municipio: 0,
      ),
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
