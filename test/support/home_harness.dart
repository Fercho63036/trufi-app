import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:trufi_core_home_screen/trufi_core_home_screen.dart';
import 'package:trufi_core_interfaces/trufi_core_interfaces.dart'
    show TrufiLocation;
import 'package:trufi_core_maps/trufi_core_maps.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart' as routing;
import 'package:trufi_core_search_locations/trufi_core_search_locations.dart'
    show SearchLocationsLocalizations;

/// In-memory planner and map harness for the app-owned startup adapter.

const homeFrom = TrufiLocation(
  description: 'Origen',
  latitude: -12.0464,
  longitude: -77.0428,
);
const homeTo = TrufiLocation(
  description: 'Destino',
  latitude: -12.1000,
  longitude: -77.0000,
);

class MemoryHomeRepository implements HomeScreenRepository {
  routing.Plan? plan;
  routing.Itinerary? selected;
  TrufiLocation? from;
  TrufiLocation? to;

  @override
  Future<void> initialize() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<void> saveFromPlace(TrufiLocation? data) async => from = data;
  @override
  Future<TrufiLocation?> getFromPlace() async => from;
  @override
  Future<void> saveToPlace(TrufiLocation? data) async => to = data;
  @override
  Future<TrufiLocation?> getToPlace() async => to;
  @override
  Future<void> savePlan(routing.Plan? data) async => plan = data;
  @override
  Future<routing.Plan?> getPlan() async => plan;
  @override
  Future<void> saveSelectedItinerary(routing.Itinerary? data) async =>
      selected = data;
  @override
  Future<routing.Itinerary?> getSelectedItinerary() async => selected;
  @override
  Future<void> clear() async {
    plan = null;
    selected = null;
    from = null;
    to = null;
  }
}

/// Throws [failure] while it is set, otherwise answers [plan]; counts calls.
class ScriptedPlanService implements RequestPlanService {
  ScriptedPlanService({this.failure, this.plan});
  Object? failure;
  routing.Plan? plan;
  int calls = 0;

  @override
  Future<routing.Plan> fetchPlan({
    required TrufiLocation from,
    required TrufiLocation to,
    String? locale,
    required DateTime dateTime,
    bool arriveBy = false,
  }) async {
    calls++;
    final error = failure;
    if (error != null) throw error;
    return plan!;
  }
}

/// Every call the screen makes on the map's controller.
class MapMoves {
  final List<TrufiCameraPosition> moves = [];
  List<TrufiLayer> layers = const [];
  final List<LatLngBounds> fits = [];

  /// The map's own camera report, as when the user pans it.
  ValueChanged<TrufiCameraPosition>? onCameraChanged;
}

class _RecordingEngine extends ITrufiMapEngine {
  _RecordingEngine(this.moves);
  final MapMoves moves;

  @override
  String get id => 'fake';
  @override
  String get name => 'Fake';
  @override
  String get description => 'Fake map';

  @override
  Widget buildMap({
    TrufiMapController? controller,
    required TrufiCameraPosition initialCamera,
    TrufiCameraPosition? camera,
    ValueChanged<TrufiCameraPosition>? onCameraChanged,
    void Function(LatLng)? onMapClick,
    void Function(LatLng)? onMapLongClick,
    List<TrufiLayer> layers = const [],
    List<WidgetMarker> widgetMarkers = const [],
  }) {
    moves.onCameraChanged = onCameraChanged;
    moves.layers = layers;
    return _RecordingMap(controller: controller, moves: moves);
  }
}

class _RecordingMap extends StatefulWidget {
  const _RecordingMap({required this.controller, required this.moves});
  final TrufiMapController? controller;
  final MapMoves moves;

  @override
  State<_RecordingMap> createState() => _RecordingMapState();
}

class _RecordingMapState extends State<_RecordingMap>
    implements TrufiMapDelegate {
  TrufiCameraPosition _camera = const TrufiCameraPosition(
    target: LatLng(0, 0),
    zoom: 1,
  );

  @override
  void initState() {
    super.initState();
    widget.controller?.attach(this);
  }

  @override
  void dispose() {
    widget.controller?.detach(this);
    super.dispose();
  }

  @override
  TrufiCameraPosition get cameraPosition => _camera;
  @override
  void moveCamera(TrufiCameraPosition position) {
    _camera = position;
    widget.moves.moves.add(position);
  }

  @override
  void fitBounds(
    LatLngBounds bounds, {
    EdgeInsets padding = EdgeInsets.zero,
    double minZoom = 2.0,
    double maxZoom = 20.0,
  }) => widget.moves.fits.add(bounds);

  @override
  List<TrufiMarker> pickMarkersAt(
    LatLng tap, {
    double hitboxPx = 24.0,
    int? perLayerLimit,
    int? globalLimit,
  }) => const [];

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void installHomeTestDefaults() {
  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async => false,
    );
  });
}

/// Pumps the real [HomeScreen] (phone size) and returns what it does to the
/// map.
Future<MapMoves> pumpHome(
  WidgetTester tester,
  RoutePlannerCubit cubit, {
  required WidgetBuilder homeBuilder,
  Locale? locale,
  bool dark = false,
  double textScale = 1,
  LatLng defaultCenter = const LatLng(-12.0464, -77.0428),
  double defaultZoom = 14,
  Size physicalSize = const Size(1080, 2424),
  double devicePixelRatio = 2.625,
}) async {
  tester.view.physicalSize = physicalSize;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final moves = MapMoves();
  final manager = MapEngineManager(
    engines: [_RecordingEngine(moves)],
    defaultCenter: defaultCenter,
    defaultZoom: defaultZoom,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<MapEngineManager>.value(value: manager),
        BlocProvider<RoutePlannerCubit>.value(value: cubit),
      ],
      child: MaterialApp(
        locale: locale,
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        localizationsDelegates: [
          ...HomeScreenLocalizations.localizationsDelegates,
          MapsLocalizations.delegate,
          SearchLocationsLocalizations.delegate,
          routing.RoutingLocalizations.delegate,
        ],
        supportedLocales: HomeScreenLocalizations.supportedLocales,
        home: Builder(builder: homeBuilder),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return moves;
}
