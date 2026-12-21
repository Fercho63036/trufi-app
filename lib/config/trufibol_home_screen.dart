import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_interfaces/trufi_core_interfaces.dart'
    show TrufiLocation;
import 'package:trufi_core_routing/trufi_core_routing.dart'
    show Itinerary, Plan;
import 'package:trufi_core_search_locations/trufi_core_search_locations.dart'
    show LinesAlongStreetCallback;
import 'package:trufi_core_utils/trufi_core_utils.dart' show LocationService;

/// Reads restore the planner normally; only a new saved selection enables
/// arrivals. This is session activity, not a stored privacy decision.
class TrufiBolHomeRepository implements HomeScreenRepository {
  TrufiBolHomeRepository(this._delegate);

  final HomeScreenRepository _delegate;
  final _selection = ValueNotifier<Itinerary?>(null);
  bool _disposed = false;

  Listenable get activity => _selection;

  bool canQuery(RoutePlannerState state) =>
      _selection.value != null &&
      !state.isLoading &&
      state.isPlacesDefined &&
      state.selectedItinerary == _selection.value &&
      (state.plan?.itineraries?.contains(_selection.value) ?? false);

  @override
  Future<void> initialize() => _delegate.initialize();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _selection.dispose();
    await _delegate.dispose();
  }

  @override
  Future<TrufiLocation?> getFromPlace() => _delegate.getFromPlace();
  @override
  Future<void> saveFromPlace(TrufiLocation? data) =>
      _delegate.saveFromPlace(data);
  @override
  Future<TrufiLocation?> getToPlace() => _delegate.getToPlace();
  @override
  Future<void> saveToPlace(TrufiLocation? data) => _delegate.saveToPlace(data);
  @override
  Future<Plan?> getPlan() => _delegate.getPlan();
  @override
  Future<void> savePlan(Plan? data) => _delegate.savePlan(data);
  // Restoring a saved selection must not mark this session as active.
  @override
  Future<Itinerary?> getSelectedItinerary() => _delegate.getSelectedItinerary();

  @override
  Future<void> saveSelectedItinerary(Itinerary? data) async {
    await _delegate.saveSelectedItinerary(data);
    if (!_disposed) _selection.value = data;
  }

  @override
  Future<void> clear() async {
    await _delegate.clear();
    if (!_disposed) _selection.value = null;
  }
}

/// Keeps the existing home module, providers and navigation. Restored trips
/// remain visible without starting TrufiBol requests when the app opens.
class TrufiBolHomeScreen extends HomeScreenTrufiScreen {
  factory TrufiBolHomeScreen({
    required HomeScreenConfig config,
    HomeScreenTrufiBolConfig? trufiBol,
    HomeScreenRepository? repository,
    void Function(BuildContext, Itinerary, LocationService)? onStartNavigation,
    void Function(BuildContext, String)? onRouteTap,
    LinesAlongStreetCallback? onLinesAlongStreet,
  }) => TrufiBolHomeScreen._(
    config: config,
    trufiBol: trufiBol,
    repository: TrufiBolHomeRepository(
      repository ?? HomeScreenRepositoryImpl(),
    ),
    onStartNavigation: onStartNavigation,
    onRouteTap: onRouteTap,
    onLinesAlongStreet: onLinesAlongStreet,
  );

  TrufiBolHomeScreen._({
    required super.config,
    super.trufiBol,
    required TrufiBolHomeRepository repository,
    required super.onStartNavigation,
    required super.onRouteTap,
    super.onLinesAlongStreet,
  }) : _session = repository,
       super(repository: repository);

  final TrufiBolHomeRepository _session;

  @visibleForTesting
  TrufiBolHomeRepository get sessionRepository => _session;

  @override
  Widget Function(BuildContext) get builder =>
      (context) => ListenableBuilder(
        listenable: _session.activity,
        builder: (context, _) =>
            BlocBuilder<RoutePlannerCubit, RoutePlannerState>(
              builder: (context, state) => HomeScreen(
                onMenuPressed: () => Scaffold.of(context).openDrawer(),
                config: config,
                trufiBol: trufiBol,
                trufiBolArrivalsActive: _session.canQuery(state),
                onItineraryDetails: onItineraryDetails,
                onStartNavigation: onStartNavigation,
                onRouteTap: onRouteTap,
                onLinesAlongStreet: onLinesAlongStreet,
              ),
            ),
      );
}
