import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trufi/l10n/app_localizations.dart';
import 'package:trufi/trufibol_notices_screen.dart';
import 'package:trufi_core_interfaces/trufi_core_interfaces.dart';
import 'package:trufi_core_routing/trufi_core_routing.dart';

class _Client extends TrufiBolClient {
  _Client(this.load) : super(baseUrl: Uri.parse('https://example.org/api'));
  final Future<TrufiBolNotices> Function() load;
  @override
  Future<TrufiBolNotices> notices({
    TrufiLatLng? position,
    double? radiusKm,
    int? municipio,
    int? department,
  }) => load();
}

void main() {
  Future<void> showScreen(WidgetTester tester, _Client client) async {
    final screen = TrufiBolNoticesScreen(client: client);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Builder(builder: screen.builder)),
      ),
    );
  }

  testWidgets('muestra lista vacía cuando no hay avisos', (tester) async {
    final client = _Client(
      () async => TrufiBolNotices(time: DateTime(2026), notices: []),
    );
    addTearDown(client.close);
    await showScreen(tester, client);
    await tester.pumpAndSettle();
    expect(
      find.text('No hay avisos de transporte para esta zona.'),
      findsOneWidget,
    );
  });

  testWidgets('muestra detalles de un aviso', (tester) async {
    final client = _Client(
      () async => TrufiBolNotices(
        time: DateTime(2026),
        notices: [
          TrufiBolNotice(
            id: 1,
            kind: 'closure',
            title: 'Calle cerrada',
            validFrom: DateTime(2026, 12, 12),
            active: true,
            authority: 'Municipio',
            municipioId: 1,
            municipio: 'Cochabamba',
            departmentId: 3,
            department: 'Cochabamba',
            text: 'Desvío temporal',
          ),
        ],
      ),
    );
    addTearDown(client.close);
    await showScreen(tester, client);
    await tester.pumpAndSettle();
    expect(find.text('Calle cerrada'), findsOneWidget);
    expect(find.text('Desvío temporal'), findsOneWidget);
    expect(find.text('Vigente'), findsOneWidget);
  });

  testWidgets('permite reintentar después de un error', (tester) async {
    var attempts = 0;
    final client = _Client(() async {
      if (attempts++ == 0) throw const TrufiBolException('unavailable');
      return TrufiBolNotices(time: DateTime(2026), notices: []);
    });
    addTearDown(client.close);
    await showScreen(tester, client);
    await tester.pumpAndSettle();
    expect(find.text('No se pudieron cargar los avisos.'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(
      find.text('No hay avisos de transporte para esta zona.'),
      findsOneWidget,
    );
  });
}
