import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trufi/config/trufibol_integration.dart';
import 'package:trufi_core_trufibol/trufi_core_trufibol.dart';
import 'package:trufi_core_utils/trufi_core_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('V2 requests share the persisted Core device identity', () async {
    const channel = MethodChannel('plugins.flutter.io/shared_preferences');
    final storage = <String, Object>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getAll' ||
              call.method == 'getAllWithParameters') {
            return storage;
          }
          if (call.method == 'setString') {
            final args = Map<String, Object>.from(call.arguments as Map);
            storage[args['key']! as String] = args['value']!;
            return true;
          }
          throw MissingPluginException(call.method);
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final requests = <http.Request>[];
    final transport = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/v2/departure') {
        return http.Response(
          jsonEncode({
            'ok': true,
            'time': '2026-12-18T00:00:00Z',
            'origin': {'lat': -17, 'lon': -66},
            'next_update_s': 15,
            'results': [
              {'osm': 101, 'error': 'unknown_osm'},
            ],
          }),
          200,
        );
      }
      if (request.url.path == '/v2/avisos') {
        return http.Response(
          jsonEncode({
            'ok': true,
            'time': '2026-12-18T00:00:00Z',
            'municipio': null,
            'avisos': <Object>[],
          }),
          200,
        );
      }
      return http.Response('{}', 200);
    });
    var now = DateTime.utc(2026, 12, 18);
    late TrufiBolApiClient client;
    final integration = TrufiBolIntegration.create(
      settings: const TrufiBolSettings(
        enabled: true,
        apiKey: 'tt_0000000000000000000000000000000000000000',
      ),
      isWeb: false,
      platform: TargetPlatform.android,
      clock: () => now,
      clientFactory: (config) =>
          client = TrufiBolApiClient(config: config, httpClient: transport),
    );
    addTearDown(integration.dispose);
    addTearDown(transport.close);
    expect(
      integration.homeConfig!.repository,
      isA<TrufiBolDeparturesV2Repository>(),
    );
    expect(
      integration.homeConfig!.repository,
      isA<TrufiBolNoticesV2Repository>(),
    );
    expect(
      integration.homeConfig!.repository,
      isA<TrufiBolMailboxRepository>(),
    );

    final id = await SharedPreferencesDeviceIdService().getDeviceId();
    expect(storage['flutter.trufi.device_id'], id);
    expect(
      id,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    final repository = integration.homeConfig!.repository;
    final departures = await (repository as TrufiBolDeparturesV2Repository)
        .getDeparturesV2(lat: -17, lon: -66, osm: [101]);
    expect(departures.data.results.single.osm, 101);
    now = now.add(const Duration(seconds: 20));
    final notices = await (repository as TrufiBolNoticesV2Repository)
        .getNoticesV2(lat: -17, lon: -66);
    expect(notices.data.notices, isEmpty);
    await client.get(TrufiBolEndpoint.mailboxTypes, {});
    expect(await SharedPreferencesDeviceIdService().getDeviceId(), id);
    expect(
      requests.map((request) => request.headers['X-Device-Id']),
      everyElement(id),
    );
    expect(requests.map((request) => request.method), everyElement('GET'));
  });
}
