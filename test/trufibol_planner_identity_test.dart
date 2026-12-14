@Timeout(Duration(minutes: 3))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trufi/main.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'real feed identity survives old index rejection and cache restore',
    () async {
      final cache = await Directory.systemTemp.createTemp('trufibol-app-4b-');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getApplicationCacheDirectory') return cache.path;
        throw MissingPluginException();
      });
      final providers = <TrufiPlannerProvider>[];
      addTearDown(() async {
        for (final provider in providers) {
          await provider.dataSource.pendingSnapshotWrite;
          provider.clear();
        }
        messenger.setMockMethodCallHandler(channel, null);
        await cache.delete(recursive: true);
      });

      Future<TrufiPlannerProvider> load() async {
        final provider = TrufiPlannerProvider(config: cochabambaPlannerConfig);
        providers.add(provider);
        await provider.initialize();
        await provider.dataSource.pendingSnapshotWrite;
        return provider;
      }

      Future<List<Leg>> legs(TrufiPlannerProvider provider) async {
        final plan = await provider.fetchPlan(
          from: const RoutingLocation(
            position: LatLng(-17.3838933, -66.1587556),
            description: 'Test origin',
          ),
          to: const RoutingLocation(
            position: LatLng(-17.4280795, -66.1323526),
            description: 'Test destination',
          ),
          numItineraries: 20,
          dateTime: DateTime(2026, 12, 14, 12),
        );
        return [
          for (final itinerary in plan.itineraries ?? <Itinerary>[])
            for (final leg in itinerary.legs)
              if (leg.transitLeg) leg,
        ];
      }

      final fresh = await load();
      expect(fresh.dataSource.lastIndexLoad!.source, PlannerIndexSource.built);
      final before = await legs(fresh);
      expect(before, isNotEmpty);
      final signatures = [
        for (final leg in before) (leg.candidateTripIds.join(','), leg.shapeId),
      ];
      final snapshot =
          (await cache
                      .list(recursive: true)
                      .where((f) => f.path.endsWith('.idx'))
                      .toList())
                  .single
              as File;
      final bytes = await snapshot.readAsBytes();
      expect(ByteData.sublistView(bytes).getUint32(4, Endian.host), 3);
      // Emulate an earlier installed cache header; rejection occurs before payload decoding.
      ByteData.sublistView(bytes).setUint32(4, 2, Endian.host);
      await snapshot.writeAsBytes(bytes, flush: true);
      final rebuilt = await load();
      expect(
        rebuilt.dataSource.lastIndexLoad!.source,
        PlannerIndexSource.built,
      );
      expect(
        rebuilt.dataSource.lastIndexLoad!.rejectedBecause,
        contains('format version 2, expected 3'),
      );
      final restored = await load();
      expect(
        restored.dataSource.lastIndexLoad!.source,
        PlannerIndexSource.cache,
      );
      final after = await legs(restored);
      expect([
        for (final leg in after) (leg.candidateTripIds.join(','), leg.shapeId),
      ], signatures);

      final resolver = createCochabambaGeometryResolver(restored);
      var validated = 0;
      for (final leg in after) {
        expect(leg.candidateTripIds, isNotEmpty);
        expect(leg.shapeId, isNotNull);
        final data = restored.dataSource.data!;
        for (final id in leg.candidateTripIds) {
          expect(data.trips[id]!.routeId, leg.route!.gtfsId ?? leg.route!.id);
        }
        final identity = await resolver.resolveLeg(leg);
        if (identity != null) {
          validated++;
          expect(
            resolver.validatedTripsByOsm[identity.osm],
            containsAll(leg.candidateTripIds),
          );
          expect(identity.geometry!.points, data.shapes[leg.shapeId]!.polyline);
        }
        final oldJson = leg.toJson()
          ..remove('candidateTripIds')
          ..remove('tripId')
          ..remove('shapeId');
        expect(await resolver.resolveLeg(Leg.fromJson(oldJson)), isNull);
        expect(
          await resolver.resolveLeg(
            leg.copyWith(candidateTripIds: ['unvalidated-trip']),
          ),
          isNull,
        );
        expect(
          await resolver.resolveLeg(leg.copyWith(transitLeg: false)),
          isNull,
        );
        expect(
          await resolver.resolveLeg(
            leg.copyWith(shapeId: 'contradictory-shape'),
          ),
          isNull,
        );
      }
      expect(validated, greaterThan(0));
    },
  );
}
