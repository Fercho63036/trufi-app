import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trufi/config/trufibol_home_screen.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart' as routing;
import 'package:trufi_core_trufibol/trufi_core_trufibol.dart';

import 'support/home_harness.dart';

class ArrivalRepository extends Mock implements TrufiBolRepository {}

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

  Future<(RoutePlannerCubit, ArrivalRepository, TrufiBolHomeScreen)> start(
    WidgetTester tester, {
    bool restored = false,
    bool enabled = true,
    bool unavailable = false,
    routing.Itinerary? value,
    void Function(routing.Itinerary)? onNavigate,
  }) async {
    final itinerary = value ?? trip();
    final memory = MemoryHomeRepository()
      ..from = homeFrom
      ..to = homeTo
      ..plan = restored ? routing.Plan(itineraries: [itinerary]) : null
      ..selected = restored ? itinerary : null;
    final arrivals = ArrivalRepository();
    when(
      () => arrivals.getDepartures(
        lat: any(named: 'lat'),
        lon: any(named: 'lon'),
        osm: any(named: 'osm'),
        refresh: any(named: 'refresh'),
      ),
    ).thenAnswer((_) async {
      if (unavailable) {
        throw const TrufiBolException(TrufiBolErrorKind.unauthorized);
      }
      return DataSnapshot(
        data: DepartureResponse(
          ok: true,
          time: _now,
          origin: DepartureOrigin(lat: -17.39, lon: -66.15, radiusM: 0),
          lines: [
            DepartureLine(
              osm: 101,
              lineId: 1,
              line: '010',
              lineType: 'MiniBus',
              dest: 'Test destination',
              direction: 'return',
              stop: BoardingPoint(
                lat: -17.39,
                lon: -66.15,
                distanceM: 0,
                bearing: null,
                walkMin: 0,
              ),
              etaMin: 3,
              time: '12:03',
              next: [
                VehicleArrival(
                  etaMin: 3,
                  plate: 'TESTSIM',
                  time: '12:03',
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
              itineraryResolver: IdentityResolver(),
              clock: () => _now,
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
    await pumpHome(tester, planner, homeBuilder: screen.builder);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await planner.close();
      await screen.dispose();
    });
    return (planner, arrivals, screen);
  }

  for (final restored in [false, true]) {
    testWidgets('startup restored=$restored opens home without requests', (
      tester,
    ) async {
      final (_, arrivals, screen) = await start(tester, restored: restored);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).trufiBol,
        isNull,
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
    final (planner, arrivals, screen) = await start(tester);
    await planner.fetchPlan();
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeScreen>(find.byType(HomeScreen)).trufiBol,
      same(screen.trufiBol),
    );
    verify(
      () => arrivals.getDepartures(
        lat: -17.39,
        lon: -66.15,
        osm: 101,
        refresh: false,
      ),
    ).called(1);
    expect(find.text('View upcoming arrivals'), findsOneWidget);
    expect(find.textContaining('TESTSIM'), findsOneWidget);
  });

  testWidgets('reselecting the same restored trip enables arrivals', (
    tester,
  ) async {
    final (planner, arrivals, _) = await start(tester, restored: true);
    final restored = planner.state.selectedItinerary!;
    verifyZeroInteractions(arrivals);
    await planner.selectItinerary(restored);
    await tester.pumpAndSettle();
    expect(planner.state.selectedItinerary, same(restored));
    verify(
      () => arrivals.getDepartures(
        lat: -17.39,
        lon: -66.15,
        osm: 101,
        refresh: false,
      ),
    ).called(1);
  });

  for (final value in [trip(transit: false), trip(compatible: false)]) {
    testWidgets(
      'incompatible itinerary keeps planner without requests: ${value.legs.first.mode}/${value.legs.first.candidateTripIds}',
      (tester) async {
        final (planner, arrivals, _) = await start(tester, value: value);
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
        final (planner, arrivals, _) = await start(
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
