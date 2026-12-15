import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotosygps_flutter/models/gps_metadata.dart';
import 'package:fotosygps_flutter/models/lugar_quito.dart';
import 'package:fotosygps_flutter/providers/collection_provider.dart';
import 'package:fotosygps_flutter/providers/places_catalog_provider.dart';
import 'package:fotosygps_flutter/screens/collection_screen.dart';
import 'package:fotosygps_flutter/services/places_catalog_repository.dart';
import 'package:fotosygps_flutter/services/places_catalog_source.dart';
import 'package:fotosygps_flutter/services/visits_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QueueRemoteSource implements PlacesCatalogSource {
  _QueueRemoteSource(this._responses);

  final List<Future<List<LugarQuito>> Function()> _responses;
  var _callIndex = 0;

  @override
  Future<List<LugarQuito>> fetchPlaces() {
    final handler = _responses[_callIndex.clamp(0, _responses.length - 1)];
    _callIndex++;
    return handler();
  }
}

class _StringAssetBundle extends CachingAssetBundle {
  _StringAssetBundle(this.content);

  final String content;

  @override
  Future<ByteData> load(String key) async {
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
  }
}

class _StorageErrorPreferences implements SharedPreferences {
  _StorageErrorPreferences(this._delegate);

  final SharedPreferences _delegate;

  @override
  String? getString(String key) => _delegate.getString(key);

  @override
  Future<bool> setString(String key, String value) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const plazaCentro = LugarQuito(
    id: 'quito-plaza',
    nombre: 'Plaza Centro',
    zona: 'Centro Histórico',
    categoria: 'Plaza histórica',
    latitud: -0.2201,
    longitud: -78.5123,
    radioMetros: 100,
  );

  const parqueNorte = LugarQuito(
    id: 'quito-norte',
    nombre: 'Parque Norte',
    zona: 'Norte',
    categoria: 'Parque',
    latitud: -0.1806,
    longitud: -78.4848,
    radioMetros: 150,
  );

  const miradorRemoto = LugarQuito(
    id: 'osm:node:101',
    nombre: 'Mirador Remoto',
    zona: 'Norte',
    categoria: 'Mirador',
    latitud: -0.175,
    longitud: -78.48,
    radioMetros: 100,
    fuente: 'OpenStreetMap',
  );

  String catalogAssetJson() => jsonEncode({
        'version': 1,
        'places': [plazaCentro.toJson(), parqueNorte.toJson()],
      });

  Widget buildTestApp({
    required PlacesCatalogProvider catalogProvider,
    required CollectionProvider collectionProvider,
    VoidCallback? onGoToCamera,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<PlacesCatalogProvider>.value(
          value: catalogProvider,
        ),
        ChangeNotifierProxyProvider<PlacesCatalogProvider, CollectionProvider>(
          create: (_) => collectionProvider,
          update: (_, catalog, collection) =>
              collection!..setCatalog(catalog.places),
        ),
      ],
      child: MaterialApp(
        home: CollectionScreen(onGoToCamera: onGoToCamera ?? () {}),
      ),
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'muestra progreso, filtra por zona y pendientes, y permite refrescar el catálogo',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();
      final repo = PlacesCatalogRepository(
        remoteSource: _QueueRemoteSource([
          () async => const [],
          () async => [miradorRemoto],
        ]),
        preferences: prefs,
        assetBundle: _StringAssetBundle(catalogAssetJson()),
      );
      final catalogProvider = PlacesCatalogProvider(repository: repo);
      final collectionProvider = CollectionProvider(
        visitsRepository: VisitsRepository(preferences: prefs),
      );

      await catalogProvider.load();
      await collectionProvider.load();

      final now = DateTime.utc(2026, 12, 12, 10);
      await collectionProvider.registerVisit(
        place: plazaCentro,
        capturedAt: now,
        gps: GpsMetadata(
          latitude: plazaCentro.latitud,
          longitude: plazaCentro.longitud,
          accuracy: 6,
          timestampUtc: now,
        ),
      );

      await tester.pumpWidget(
        buildTestApp(
          catalogProvider: catalogProvider,
          collectionProvider: collectionProvider,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Colección Quito'), findsOneWidget);
      expect(
        find.text('1 de 2 lugares activos (50%) • 1 visitas'),
        findsOneWidget,
      );
      expect(find.text('Plaza Centro'), findsWidgets);
      expect(
        find.text('Parque Norte', skipOffstage: false),
        findsOneWidget,
      );

      // Filtrar por zona Norte
      await tester.tap(find.widgetWithText(ChoiceChip, 'Norte'));
      await tester.pumpAndSettle();
      expect(find.text('Parque Norte'), findsOneWidget);
      expect(find.text('Plaza Centro'), findsNothing);

      // Volver a Todas y activar filtro Pendientes
      await tester.tap(find.widgetWithText(ChoiceChip, 'Todas'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Pendientes'));
      await tester.pumpAndSettle();
      expect(
        find.text('Parque Norte', skipOffstage: false),
        findsOneWidget,
      );

      // Refrescar catálogo manualmente desde el botón de sincronización
      await tester.tap(find.byTooltip('Refrescar catálogo'));
      await tester.pumpAndSettle();

      expect(
        find.text('Mirador Remoto', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('1 de 3 lugares activos (33%) • 1 visitas'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'muestra banner de advertencia si falla el catálogo y banner de error ante fallo de almacenamiento',
    (tester) async {
      final basePrefs = await SharedPreferences.getInstance();
      final failingPrefs = _StorageErrorPreferences(basePrefs);

      final repo = PlacesCatalogRepository(
        remoteSource: _QueueRemoteSource([
          () async => throw const CatalogException(
                code: CatalogErrorCode.network,
                message: 'Sin conexión a Overpass',
              ),
        ]),
        preferences: failingPrefs,
        assetBundle: _StringAssetBundle(catalogAssetJson()),
      );
      final catalogProvider = PlacesCatalogProvider(repository: repo);
      final collectionProvider = CollectionProvider(
        visitsRepository: VisitsRepository(preferences: failingPrefs),
      );

      await catalogProvider.load();
      await collectionProvider.load();

      await expectLater(
        () => collectionProvider.registerVisit(
          place: plazaCentro,
          capturedAt: DateTime.utc(2026, 12, 12, 10),
          gps: null,
        ),
        throwsA(isA<VisitsRepositoryException>()),
      );

      var wentToCamera = false;
      await tester.pumpWidget(
        buildTestApp(
          catalogProvider: catalogProvider,
          collectionProvider: collectionProvider,
          onGoToCamera: () => wentToCamera = true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sin conexión a Overpass'), findsOneWidget);
      expect(
        find.text('El dispositivo no pudo guardar las visitas.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Explorar'));
      await tester.pumpAndSettle();
      expect(wentToCamera, isTrue);
    },
  );
}