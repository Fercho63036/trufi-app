import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
// Core owns this transitive dependency and the persisted rating format.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trufi/config/trufibol_home_screen.dart';
import 'package:trufi_core_home_screen/src/trufibol/trufibol_panel.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_maps/trufi_core_maps.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart' as routing;
import 'package:trufi_core_trufibol/trufi_core_trufibol.dart';

import 'support/home_harness.dart';

class ArrivalRepository extends Mock
    implements TrufiBolRepository, TrufiBolDeparturesV2Repository {}

class PassengerRepository extends ArrivalRepository
    implements TrufiBolMailboxRepository {}

class IdentityResolver implements TrufiBolItineraryResolver {
  @override
  Future<TrufiBolItineraryIdentity?> resolveLeg(routing.Leg leg) async =>
      leg.candidateTripIds.isEmpty
      ? null
      : const TrufiBolItineraryIdentity(osm: 101);
}

final _now = DateTime.utc(2026, 12, 14, 12);
routing.Itinerary trip({bool transit = true, bool compatible = true}) =>
    routing.Itinerary(
      startTime: _now,
      endTime: _now.add(const Duration(minutes: 10)),
      duration: const Duration(minutes: 10),
      walkTime: Duration.zero,
      walkDistance: 0,
      legs: [
        routing.Leg(
          mode: transit ? 'BUS' : 'WALK',
          transitLeg: transit,
          duration: const Duration(minutes: 10),
          distance: 1000,
          startTime: _now,
          endTime: _now.add(const Duration(minutes: 10)),
          candidateTripIds: compatible ? ['test-trip'] : [],
          route: const routing.Route(id: 'test', shortName: '010'),
          fromPlace: const routing.Place(
            name: 'Board',
            lat: -17.39,
            lon: -66.15,
          ),
          toPlace: const routing.Place(name: 'Exit', lat: -17.38, lon: -66.14),
          decodedPoints: const [LatLng(-17.39, -66.15), LatLng(-17.38, -66.14)],
        ),
      ],
    );

void main() {
  installHomeTestDefaults();

  Future<(RoutePlannerCubit, ArrivalRepository, TrufiBolHomeScreen, MapMoves)>
  start(
    WidgetTester tester, {
    bool restored = false,
    bool enabled = true,
    bool unavailable = false,
    bool gpsEnabled = false,
    bool passengerFeatures = false,
    DateTime Function()? clock,
    routing.Itinerary? value,
    void Function(routing.Itinerary)? onNavigate,
  }) async {
    final itinerary = value ?? trip();
    final memory = MemoryHomeRepository()
      ..from = homeFrom
      ..to = homeTo
      ..plan = restored ? routing.Plan(itineraries: [itinerary]) : null
      ..selected = restored ? itinerary : null;
    final arrivals = passengerFeatures
        ? PassengerRepository()
        : ArrivalRepository();
    when(
      () => arrivals.getDeparturesV2(
        lat: any(named: 'lat'),
        lon: any(named: 'lon'),
        osm: any(named: 'osm'),
        fromLat: any(named: 'fromLat'),
        fromLon: any(named: 'fromLon'),
        refresh: any(named: 'refresh'),
      ),
    ).thenAnswer((_) async {
      if (unavailable) {
        throw const TrufiBolException(TrufiBolErrorKind.unauthorized);
      }
      return DataSnapshot(
        data: DepartureV2Response(
          time: _now,
          origin: const DepartureV2Point(lat: -17.39, lon: -66.15),
          nextUpdateS: 15,
          results: [
            DepartureV2Result(
              osm: 101,
              line: '010',
              ramal: 'return',
              from: 'Board',
              to: 'Test destination',
              board: const DepartureV2Point(
                lat: -17.39,
                lon: -66.15,
                distanceM: 0,
              ),
              next: const [
                DepartureV2Vehicle(
                  plate: 'TESTSIM',
                  etaMin: 3,
                  etaTime: '12:03',
                  distanceM: 100,
                  reachable: true,
                ),
              ],
            ),
          ],
        ),
        fetchedAt: _now,
        expiresAt: _now.add(const Duration(seconds: 15)),
        fromCache: false,
      );
    });
    final screen = TrufiBolHomeScreen(
      config: const HomeScreenConfig(),
      onStartNavigation: (_, itinerary, _) => onNavigate?.call(itinerary),
      repository: memory,
      trufiBol: enabled
          ? HomeScreenTrufiBolConfig(
              repository: arrivals,
              gpsTrackingEnabled: gpsEnabled,
              itineraryResolver: IdentityResolver(),
              clock: clock ?? () => _now,
              notices: passengerFeatures
                  ? TrufiBolNoticesConfig(municipio: 42)
                  : null,
            )
          : null,
    );
    // Exercise the exact repository used by the module's provider.
    final repository = screen.sessionRepository;
    final planner = RoutePlannerCubit(
      repository: repository,
      requestService: ScriptedPlanService(
        plan: routing.Plan(itineraries: [itinerary]),
      ),
    );
    await planner.initialize();
    final map = await pumpHome(tester, planner, homeBuilder: screen.builder);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await planner.close();
      await screen.dispose();
    });
    return (planner, arrivals, screen, map);
  }

  testWidgets('notices and mailbox remain accessible without a trip', (
    tester,
  ) async {
    final (_, arrivals, _, _) = await start(tester, passengerFeatures: true);
    expect(find.byIcon(Icons.campaign_outlined), findsOneWidget);
    expect(find.byTooltip('Buzón del pasajero'), findsOneWidget);
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).trufiBolArrivalsActive,
      isFalse,
    );
    verifyZeroInteractions(arrivals);
    when(() => (arrivals as PassengerRepository).getMailboxTypes()).thenAnswer(
      (_) async => throw const TrufiBolException(TrufiBolErrorKind.network),
    );
    await tester.tap(find.byTooltip('Buzón del pasajero'));
    await tester.pumpAndSettle();
    expect(find.text('Buzón del pasajero'), findsWidgets);
  });

  testWidgets('pending rating is restored without a selected trip', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'trufibol.pending_trip_rating':
          '{"osm":101,"plate":"TESTSIM","line":"010","uncertain":true}',
    });
    await start(tester, passengerFeatures: true);
    await tester.pumpAndSettle();
    expect(find.text('Calificar viaje'), findsOneWidget);
    expect(find.textContaining('No se pudo confirmar'), findsOneWidget);
  });

  testWidgets('notices open without a selected trip', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await start(tester, passengerFeatures: true);
    await tester.tap(find.byIcon(Icons.campaign_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(TrufiBolPanel), findsOneWidget);
  });

  for (final restored in [false, true]) {
    testWidgets('startup restored=$restored opens home without requests', (
      tester,
    ) async {
      final (_, arrivals, screen, _) = await start(
        tester,
        restored: restored,
        gpsEnabled: true,
      );
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).trufiBol,
        same(screen.trufiBol),
      );
      expect(
        tester
            .widget<HomeScreen>(find.byType(HomeScreen))
            .trufiBolArrivalsActive,
        isFalse,
      );
      expect(find.text('Llegadas con TrufiBol'), findsNothing);
      await tester.pump(const Duration(minutes: 1));
      verifyZeroInteractions(arrivals);
      expect(screen.trufiBol, isNotNull);
    });
  }

  testWidgets('new plan automatically enables its compatible selection', (
    tester,
  ) async {
    final (planner, arrivals, screen, _) = await start(tester);
    await planner.fetchPlan();
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).trufiBol,
      same(screen.trufiBol),
    );
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).trufiBolArrivalsActive,
      isTrue,
    );
    verify(
      () => arrivals.getDeparturesV2(
        lat: -12.0464,
        lon: -77.0428,
        osm: [101],
        refresh: false,
      ),
    ).called(1);
    expect(find.text('View upcoming arrivals'), findsOneWidget);
    expect(find.textContaining('TESTSIM'), findsOneWidget);
  });

  testWidgets(
    'GPS starts with the selected vehicle and stops on cancellation',
    (tester) async {
      var now = _now;
      final (planner, arrivals, _, map) = await start(
        tester,
        gpsEnabled: true,
        clock: () => now,
      );
      DataSnapshot<TrufiBolGpsSnapshot> position({
        required double lat,
        required DateTime timestamp,
        bool empty = false,
      }) => DataSnapshot(
        data: TrufiBolGpsSnapshot(
          generated: now,
          vehicles: [
            if (!empty)
              for (final plate in ['OTHERSIM', 'TESTSIM'])
                for (final direction in [if (plate == 'TESTSIM') 1 else 0])
                  TrufiBolVehiclePosition(
                    plate: plate,
                    osmRouteId: 101,
                    directionId: direction,
                    lat: plate == 'TESTSIM' && direction == 1 ? lat : -17.1,
                    lon: -66.15,
                    timestamp: timestamp,
                    ageSeconds: 0,
                    course: 237,
                  ),
          ],
        ),
        fetchedAt: now,
        expiresAt: now.add(const Duration(seconds: 10)),
        fromCache: false,
      );

      final pending = Completer<DataSnapshot<TrufiBolGpsSnapshot>>();
      var gpsCalls = 0;
      when(
        () => arrivals.getVehiclePositions(osm: 101, refresh: false),
      ).thenAnswer((_) async {
        gpsCalls++;
        return switch (gpsCalls) {
          1 => position(lat: -17.39, timestamp: _now),
          2 => position(lat: -17.37, timestamp: now),
          3 => position(lat: -17.36, timestamp: _now),
          4 => position(lat: -17.36, timestamp: now, empty: true),
          5 => throw const TrufiBolException(TrufiBolErrorKind.network),
          _ => pending.future,
        };
      });
      when(
        () => arrivals.getRouteGeometries(osm: 101),
      ).thenThrow(const TrufiBolException(TrufiBolErrorKind.network));
      Iterable<TrufiMarker> vehicleMarkers() => map.layers
          .where((layer) => layer.id == 'trufibol-selected-vehicle')
          .expand((layer) => layer.markers);
      Future<void> advance(int seconds) async {
        final duration = Duration(seconds: seconds);
        now = now.add(duration);
        await tester.pump(duration);
        await tester.pump();
      }

      await planner.fetchPlan();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('View upcoming arrivals'));
      await tester.tap(find.text('View upcoming arrivals'));
      await tester.pumpAndSettle();
      expect(gpsCalls, 0);
      verifyNever(() => arrivals.getRouteGeometries(osm: 101));
      await tester.ensureVisible(find.text('Wait for this vehicle'));
      await tester.tap(find.text('Wait for this vehicle'));
      await tester.pumpAndSettle();
      expect(gpsCalls, 1);
      final first = vehicleMarkers().single;
      expect(first.position, const LatLng(-17.39, -66.15));
      final badge = first.widget as Semantics;
      expect(badge.properties.label, 'TESTSIM SIM');
      expect((badge.child as VehiclePositionMarker).heading, 237);
      await advance(20);
      expect(gpsCalls, 2);
      expect(vehicleMarkers().single.id, first.id);
      expect(vehicleMarkers().single.position, const LatLng(-17.37, -66.15));
      for (var i = 0; i < 3; i++) {
        await advance(20);
        expect(vehicleMarkers().single.position, const LatLng(-17.37, -66.15));
      }
      await advance(20);
      expect(gpsCalls, 6);
      await advance(11);
      final markerExpiredWhileOffline = vehicleMarkers().isEmpty;
      await tester.ensureVisible(find.text('Stop waiting'));
      await tester.tap(find.text('Stop waiting'));
      await tester.pumpAndSettle();
      pending.complete(position(lat: -17.36, timestamp: now));
      await advance(40);
      expect(vehicleMarkers(), isEmpty);
      expect(gpsCalls, 6);
      verifyNever(() => arrivals.getRouteGeometries(osm: 101));
      expect(
        markerExpiredWhileOffline,
        isTrue,
        reason:
            'The map should remove a GPS marker after 90 seconds even '
            'when the next request is still pending.',
      );
    },
  );

  testWidgets('waiting still works without the GPS opt-in', (tester) async {
    final (planner, arrivals, _, _) = await start(tester);
    await planner.fetchPlan();
    await tester.pumpAndSettle();
    for (final label in ['View upcoming arrivals', 'Wait for this vehicle']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('Waiting for your trufi'), findsOneWidget);
    verifyNever(() => arrivals.getVehiclePositions(osm: 101, refresh: false));
    verifyNever(() => arrivals.getRouteGeometries(osm: 101));
  });

  testWidgets('reselecting the same restored trip enables arrivals', (
    tester,
  ) async {
    final (planner, arrivals, _, _) = await start(tester, restored: true);
    final restored = planner.state.selectedItinerary!;
    verifyZeroInteractions(arrivals);
    await planner.selectItinerary(restored);
    await tester.pumpAndSettle();
    expect(planner.state.selectedItinerary, same(restored));
    verify(
      () => arrivals.getDeparturesV2(
        lat: -12.0464,
        lon: -77.0428,
        osm: [101],
        refresh: false,
      ),
    ).called(1);
  });

  for (final value in [trip(transit: false), trip(compatible: false)]) {
    testWidgets(
      'incompatible itinerary keeps planner without requests: ${value.legs.first.mode}/${value.legs.first.candidateTripIds}',
      (tester) async {
        final (planner, arrivals, _, _) = await start(tester, value: value);
        await planner.fetchPlan();
        await tester.pumpAndSettle();
        expect(planner.state.plan!.hasItineraries, isTrue);
        verifyZeroInteractions(arrivals);
      },
    );
  }

  for (final enabled in [false, true]) {
    testWidgets(
      'planner works when arrivals are ${enabled ? 'unavailable' : 'disabled'}',
      (tester) async {
        final navigated = <routing.Itinerary>[];
        final (planner, arrivals, _, _) = await start(
          tester,
          onNavigate: navigated.add,
          enabled: enabled,
          unavailable: true,
        );
        await planner.fetchPlan();
        await tester.pumpAndSettle();
        expect(planner.state.plan!.hasItineraries, isTrue);
        expect(planner.state.hasError, isFalse);
        expect(find.text('Go'), findsOneWidget);
        await tester.tap(find.text('Go'));
        expect(navigated, [same(planner.state.selectedItinerary)]);
        if (enabled) {
          expect(find.text('We could not access arrivals.'), findsOneWidget);
        } else {
          verifyZeroInteractions(arrivals);
        }
      },
    );
  }

  test(
    'selection must be saved, match the current plan and finish loading',
    () async {
      final memory = MemoryHomeRepository();
      final repository = TrufiBolHomeRepository(memory);
      final value = trip();
      final state = RoutePlannerState(
        fromPlace: homeFrom,
        toPlace: homeTo,
        plan: routing.Plan(itineraries: [value]),
        selectedItinerary: value,
      );
      expect(repository.canQuery(state), isFalse);
      await repository.saveSelectedItinerary(value);
      expect(repository.canQuery(state), isTrue);
      expect(repository.canQuery(state.copyWith(isLoading: true)), isFalse);
      expect(
        repository.canQuery(
          state.copyWith(plan: routing.Plan(itineraries: [])),
        ),
        isFalse,
      );
      await repository.clear();
      expect(repository.canQuery(state), isFalse);
      await repository.dispose();
    },
  );
}
