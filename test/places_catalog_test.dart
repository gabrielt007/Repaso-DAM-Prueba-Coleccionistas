import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotosygps_flutter/models/lugar_quito.dart';
import 'package:fotosygps_flutter/models/visita_registrada.dart';
import 'package:fotosygps_flutter/services/overpass_places_service.dart';
import 'package:fotosygps_flutter/services/places_catalog_repository.dart';
import 'package:fotosygps_flutter/services/places_catalog_source.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingWritePreferences implements SharedPreferences {
  _FailingWritePreferences(this._delegate);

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

  group('LugarQuito y VisitaRegistrada', () {
    test('valida coordenadas y radio al deserializar un lugar', () {
      expect(
        () => LugarQuito.fromJson({
          'id': 'test',
          'nombre': 'Lugar de prueba',
          'zona': 'Centro',
          'categoria': 'Museo',
          'latitud': 91,
          'longitud': -78.5,
          'radioMetros': 100,
        }),
        throwsFormatException,
      );
    });

    test('rechaza radio fuera de rango, campos vacíos o tipos inválidos en LugarQuito', () {
      expect(
        () => LugarQuito.fromJson({
          'id': 'test',
          'nombre': 'Lugar cero',
          'zona': 'Centro',
          'categoria': 'Museo',
          'latitud': -0.22,
          'longitud': -78.51,
          'radioMetros': 0,
        }),
        throwsFormatException,
      );

      expect(
        () => LugarQuito.fromJson({
          'id': 'test',
          'nombre': 'Lugar gigante',
          'zona': 'Centro',
          'categoria': 'Museo',
          'latitud': -0.22,
          'longitud': -78.51,
          'radioMetros': 6000,
        }),
        throwsFormatException,
      );

      expect(
        () => LugarQuito.fromJson({
          'id': 'test',
          'nombre': '   ',
          'zona': 'Centro',
          'categoria': 'Museo',
          'latitud': -0.22,
          'longitud': -78.51,
          'radioMetros': 100,
          'activo': 'true',
        }),
        throwsFormatException,
      );
    });

    test('serializa la visita y mantiene su estado', () {
      final visit = VisitaRegistrada(
        id: 'visit-1',
        lugarId: 'quito-plaza-grande',
        fecha: DateTime.utc(2026, 12, 12, 10),
        estado: EstadoVerificacionVisita.pendienteGps,
        fotoId: 'photo-1',
      );

      final restored = VisitaRegistrada.fromJson(visit.toJson());

      expect(restored.estado, EstadoVerificacionVisita.pendienteGps);
      expect(restored.lugarId, visit.lugarId);
      expect(restored.fotoId, visit.fotoId);
      expect(restored.fecha, visit.fecha);
    });

    test('rechaza datos inconsistentes o inválidos al deserializar VisitaRegistrada', () {
      expect(
        () => VisitaRegistrada.fromJson({
          'id': 'v1',
          'lugarId': 'quito-plaza-grande',
          'fecha': '2026-12-12T10:00:00Z',
          'estado': 'estado_inexistente',
        }),
        throwsFormatException,
      );

      // Latitud presente sin longitud
      expect(
        () => VisitaRegistrada.fromJson({
          'id': 'v2',
          'lugarId': 'quito-plaza-grande',
          'fecha': '2026-12-12T10:00:00Z',
          'estado': 'coleccionado',
          'latitud': -0.22,
        }),
        throwsFormatException,
      );

      // Precisión negativa
      expect(
        () => VisitaRegistrada.fromJson({
          'id': 'v3',
          'lugarId': 'quito-plaza-grande',
          'fecha': '2026-12-12T10:00:00Z',
          'estado': 'pendientePrecision',
          'precisionMetros': -4,
        }),
        throwsFormatException,
      );
    });
  });

  group('PlacesCatalogRepository', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('carga catálogo curado cuando no hay caché', () async {
      final preferences = await SharedPreferences.getInstance();
      final repository = PlacesCatalogRepository(
        remoteSource: _FakeSource(() async => const []),
        preferences: preferences,
        assetBundle: _StringAssetBundle(_catalogJson([_place()])),
      );

      final snapshot = await repository.loadCatalog();

      expect(snapshot.origin, CatalogOrigin.asset);
      expect(snapshot.places.single.id, 'quito-test');
      expect(snapshot.warning, isNull);
    });

    test('recurre al asset curado y expone advertencia si la caché está corrupta', () async {
      SharedPreferences.setMockInitialValues({
        'quito_collector.catalog.v1': '{json-roto',
      });
      final preferences = await SharedPreferences.getInstance();
      final repository = PlacesCatalogRepository(
        remoteSource: _FakeSource(() async => const []),
        preferences: preferences,
        assetBundle: _StringAssetBundle(_catalogJson([_place()])),
      );

      final snapshot = await repository.loadCatalog();

      expect(snapshot.origin, CatalogOrigin.asset);
      expect(snapshot.places.single.id, 'quito-test');
      expect(snapshot.warning?.code, CatalogErrorCode.invalidData);
    });

    test('conserva catálogo local con advertencia noResults si la fuente remota devuelve vacío', () async {
      final preferences = await SharedPreferences.getInstance();
      final repository = PlacesCatalogRepository(
        remoteSource: _FakeSource(() async => const []),
        preferences: preferences,
        assetBundle: _StringAssetBundle(_catalogJson([_place()])),
      );

      final snapshot = await repository.refreshCatalog();

      expect(snapshot.origin, CatalogOrigin.asset);
      expect(snapshot.places.single.id, 'quito-test');
      expect(snapshot.warning?.code, CatalogErrorCode.noResults);
    });

    test('mantiene lugares remotos en memoria con advertencia cache si falla guardar caché', () async {
      final basePrefs = await SharedPreferences.getInstance();
      final failingPrefs = _FailingWritePreferences(basePrefs);
      final remotePlace = LugarQuito(
        id: 'osm:node:77',
        nombre: 'Mirador remoto',
        zona: 'Norte',
        categoria: 'Mirador',
        latitud: -0.18,
        longitud: -78.48,
        radioMetros: 100,
        fuente: 'OpenStreetMap',
      );
      final repository = PlacesCatalogRepository(
        remoteSource: _FakeSource(() async => [remotePlace]),
        preferences: failingPrefs,
        assetBundle: _StringAssetBundle(_catalogJson([_place()])),
      );

      final snapshot = await repository.refreshCatalog();

      expect(snapshot.origin, CatalogOrigin.remote);
      expect(snapshot.places.map((p) => p.id), contains('osm:node:77'));
      expect(snapshot.warning?.code, CatalogErrorCode.cache);
    });

    test(
      'el asset curado contiene lugares válidos de distintas zonas',
      () async {
        final preferences = await SharedPreferences.getInstance();
        final repository = PlacesCatalogRepository(
          remoteSource: _FakeSource(() async => const []),
          preferences: preferences,
        );

        final snapshot = await repository.loadCatalog();

        expect(snapshot.places.length, greaterThanOrEqualTo(10));
        expect(
          snapshot.places.map((place) => place.zona).toSet(),
          containsAll(['Centro Histórico', 'Norte', 'Sur']),
        );
      },
    );

    test(
      'mantiene catálogo local y expone error recuperable si falla la red',
      () async {
        final preferences = await SharedPreferences.getInstance();
        final repository = PlacesCatalogRepository(
          remoteSource: _FakeSource(
            () async => throw const CatalogException(
              code: CatalogErrorCode.timeout,
              message: 'Timeout simulado',
            ),
          ),
          preferences: preferences,
          assetBundle: _StringAssetBundle(_catalogJson([_place()])),
        );

        final snapshot = await repository.refreshCatalog();

        expect(snapshot.places.single.id, 'quito-test');
        expect(snapshot.origin, CatalogOrigin.asset);
        expect(snapshot.warning?.code, CatalogErrorCode.timeout);
      },
    );

    test('guarda actualización remota y la reutiliza desde caché', () async {
      final preferences = await SharedPreferences.getInstance();
      final remotePlace = LugarQuito(
        id: 'osm:node:5',
        nombre: 'Mirador distinto',
        zona: 'Norte',
        categoria: 'Mirador',
        latitud: -0.1806,
        longitud: -78.4848,
        radioMetros: 100,
        fuente: 'OpenStreetMap',
      );
      final repository = PlacesCatalogRepository(
        remoteSource: _FakeSource(() async => [remotePlace]),
        preferences: preferences,
        assetBundle: _StringAssetBundle(_catalogJson([_place()])),
      );

      final refreshed = await repository.refreshCatalog();
      final loaded = await repository.loadCatalog();

      expect(refreshed.origin, CatalogOrigin.remote);
      expect(refreshed.places, hasLength(2));
      expect(loaded.origin, CatalogOrigin.cache);
      expect(loaded.places.map((place) => place.id), contains('osm:node:5'));
    });

    test(
      'actualiza los campos de lugares ya existentes al refrescar',
      () async {
        final preferences = await SharedPreferences.getInstance();
        final repository = PlacesCatalogRepository(
          remoteSource: _FakeSource(
            () async => [
              LugarQuito(
                id: 'quito-test',
                nombre: 'Nombre actualizado',
                zona: 'Norte',
                categoria: 'Mirador',
                latitud: -0.21,
                longitud: -78.5,
                radioMetros: 80,
              ),
            ],
          ),
          preferences: preferences,
          assetBundle: _StringAssetBundle(_catalogJson([_place()])),
        );

        final snapshot = await repository.refreshCatalog();

        expect(snapshot.places, hasLength(1));
        expect(snapshot.places.single.nombre, 'Nombre actualizado');
        expect(snapshot.places.single.zona, 'Norte');
      },
    );

    test(
      'evita duplicar lugares cercanos con el mismo nombre al refrescar',
      () async {
        final preferences = await SharedPreferences.getInstance();
        final basePlace = LugarQuito(
          id: 'quito-plaza-grande',
          nombre: 'Plaza Grande',
          zona: 'Centro Histórico',
          categoria: 'Plaza histórica',
          latitud: -0.2201,
          longitud: -78.5123,
          radioMetros: 100,
        );
        final duplicateOsm = LugarQuito(
          id: 'osm:node:999',
          nombre: 'plaza grande',
          zona: 'Centro Histórico',
          categoria: 'Atracción',
          latitud: -0.22015,
          longitud: -78.51235,
          radioMetros: 100,
          fuente: 'OpenStreetMap',
        );
        final repository = PlacesCatalogRepository(
          remoteSource: _FakeSource(() async => [duplicateOsm]),
          preferences: preferences,
          assetBundle: _StringAssetBundle(_catalogJson([basePlace])),
        );

        final snapshot = await repository.refreshCatalog();

        expect(snapshot.places, hasLength(1));
        expect(snapshot.places.single.id, 'quito-plaza-grande');
        expect(snapshot.places.single.zona, 'Centro Histórico');
      },
    );

    test(
      'reporta el catálogo local mal formado en vez de devolver lista vacía',
      () async {
        final preferences = await SharedPreferences.getInstance();
        final repository = PlacesCatalogRepository(
          remoteSource: _FakeSource(() async => const []),
          preferences: preferences,
          assetBundle: _StringAssetBundle('{not-json'),
        );

        await expectLater(
          repository.loadCatalog(),
          throwsA(
            isA<CatalogException>().having(
              (error) => error.code,
              'code',
              CatalogErrorCode.invalidJson,
            ),
          ),
        );
      },
    );
  });

  group('OverpassPlacesService', () {
    test(
      'convierte un elemento way usando sus coordenadas center y asigna zona',
      () async {
        final client = MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.host, 'overpass-api.de');
          return http.Response(
            jsonEncode({
              'elements': [
                {
                  'type': 'way',
                  'id': 42,
                  'center': {'lat': -0.2201, 'lon': -78.5123},
                  'tags': {'name': 'Plaza de prueba', 'tourism': 'attraction'},
                },
              ],
            }),
            200,
          );
        });
        final service = OverpassPlacesService(client: client);

        final places = await service.fetchPlaces();

        expect(places.single.id, 'osm:way:42');
        expect(places.single.nombre, 'Plaza de prueba');
        expect(places.single.categoria, 'Atracción');
        expect(places.single.zona, 'Centro Histórico');
        expect(places.single.latitud, -0.2201);
      },
    );

    test('lanza invalidData si elements no es una lista o todos los elementos carecen de datos válidos', () async {
      final missingElementsService = OverpassPlacesService(
        client: MockClient((_) async => http.Response('{"ok":true}', 200)),
      );
      await expectLater(
        missingElementsService.fetchPlaces(),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.code,
            'code',
            CatalogErrorCode.invalidData,
          ),
        ),
      );

      final invalidElementsService = OverpassPlacesService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'elements': [
                {'type': 'node', 'id': 1, 'lat': -0.22, 'lon': -78.51, 'tags': {}},
                {'type': 'node', 'id': 2, 'tags': {'name': 'Sin coordenadas'}},
              ],
            }),
            200,
          ),
        ),
      );
      await expectLater(
        invalidElementsService.fetchPlaces(),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.code,
            'code',
            CatalogErrorCode.invalidData,
          ),
        ),
      );
    });

    test(
      'prioriza etiqueta de zona de OSM cuando está disponible',
      () async {
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'elements': [
                {
                  'type': 'node',
                  'id': 77,
                  'lat': -0.1806,
                  'lon': -78.4848,
                  'tags': {
                    'name': 'Parque de prueba',
                    'leisure': 'park',
                    'addr:suburb': 'La Carolina',
                  },
                },
              ],
            }),
            200,
          );
        });
        final service = OverpassPlacesService(client: client);

        final places = await service.fetchPlaces();

        expect(places.single.zona, 'La Carolina');
      },
    );

    test('expone status HTTP no exitoso como error recuperable', () async {
      final service = OverpassPlacesService(
        client: MockClient((_) async => http.Response('unavailable', 503)),
      );

      await expectLater(
        service.fetchPlaces(),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.statusCode,
            'statusCode',
            503,
          ),
        ),
      );
    });

    test('clasifica JSON remoto inválido', () async {
      final service = OverpassPlacesService(
        client: MockClient((_) async => http.Response('{broken', 200)),
      );

      await expectLater(
        service.fetchPlaces(),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.code,
            'code',
            CatalogErrorCode.invalidJson,
          ),
        ),
      );
    });

    test('convierte timeout en error recuperable', () async {
      final service = OverpassPlacesService(
        client: MockClient((_) => Completer<http.Response>().future),
        requestTimeout: const Duration(milliseconds: 5),
      );

      await expectLater(
        service.fetchPlaces(),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.code,
            'code',
            CatalogErrorCode.timeout,
          ),
        ),
      );
    });
  });
}

LugarQuito _place({String id = 'quito-test'}) => LugarQuito(
  id: id,
  nombre: 'Lugar de prueba',
  zona: 'Centro',
  categoria: 'Museo',
  latitud: -0.22,
  longitud: -78.51,
  radioMetros: 100,
);

String _catalogJson(List<LugarQuito> places) => jsonEncode({
  'version': 1,
  'places': places.map((p) => p.toJson()).toList(),
});

class _FakeSource implements PlacesCatalogSource {
  _FakeSource(this.onFetch);

  final Future<List<LugarQuito>> Function() onFetch;

  @override
  Future<List<LugarQuito>> fetchPlaces() => onFetch();
}

class _StringAssetBundle extends CachingAssetBundle {
  _StringAssetBundle(this.content);

  final String content;

  @override
  Future<ByteData> load(String key) async {
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
  }
}