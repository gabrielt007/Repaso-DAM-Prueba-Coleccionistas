import 'package:flutter_test/flutter_test.dart';
import 'package:fotosygps_flutter/models/gps_metadata.dart';
import 'package:fotosygps_flutter/models/lugar_quito.dart';
import 'package:fotosygps_flutter/models/saved_photo.dart';
import 'package:fotosygps_flutter/models/visita_registrada.dart';
import 'package:fotosygps_flutter/providers/collection_provider.dart';
import 'package:fotosygps_flutter/services/visit_verification_service.dart';
import 'package:fotosygps_flutter/services/visits_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingSetPreferences implements SharedPreferences {
  _FailingSetPreferences(this._delegate, {this.throwOnSet = false});

  final SharedPreferences _delegate;
  final bool throwOnSet;

  @override
  Future<bool> setString(String key, String value) async {
    if (throwOnSet) {
      throw StateError('Fallo simulado al escribir en preferencias');
    }
    return false;
  }

  @override
  String? getString(String key) => _delegate.getString(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const place = LugarQuito(
    id: 'quito-test',
    nombre: 'Lugar de prueba',
    zona: 'Centro',
    categoria: 'Museo',
    latitud: -0.22,
    longitud: -78.51,
    radioMetros: 100,
  );
  const verifier = VisitVerificationService();
  final capturedAt = DateTime.utc(2026, 12, 12, 10);

  group('VisitVerificationService', () {
    test('colecciona con distancia, precisión y lectura GPS válidas', () {
      final result = verifier.verify(
        place: place,
        gps: GpsMetadata(
          latitude: place.latitud,
          longitude: place.longitud,
          accuracy: 10,
          timestampUtc: capturedAt.subtract(const Duration(seconds: 29)),
        ),
        capturedAt: capturedAt,
      );

      expect(result.estado, EstadoVerificacionVisita.coleccionado);
      expect(result.distanciaMetros, 0);
    });

    test(
      'respeta umbrales exactos y casos límite de precisión y antigüedad',
      () {
        // Precisión exacta de 30 m y antigüedad de 29 s (dentro del límite)
        expect(
          verifier
              .verify(
                place: place,
                gps: GpsMetadata(
                  latitude: place.latitud,
                  longitude: place.longitud,
                  accuracy: 30,
                  timestampUtc: capturedAt.subtract(const Duration(seconds: 29)),
                ),
                capturedAt: capturedAt,
              )
              .estado,
          EstadoVerificacionVisita.coleccionado,
        );

        // Precisión ligeramente superior a 30 m
        expect(
          verifier
              .verify(
                place: place,
                gps: GpsMetadata(
                  latitude: place.latitud,
                  longitude: place.longitud,
                  accuracy: 30.1,
                  timestampUtc: capturedAt,
                ),
                capturedAt: capturedAt,
              )
              .estado,
          EstadoVerificacionVisita.pendientePrecision,
        );

        // Precisión negativa o sin marca temporal GPS
        expect(
          verifier
              .verify(
                place: place,
                gps: GpsMetadata(
                  latitude: place.latitud,
                  longitude: place.longitud,
                  accuracy: -1,
                  timestampUtc: capturedAt,
                ),
                capturedAt: capturedAt,
              )
              .estado,
          EstadoVerificacionVisita.pendientePrecision,
        );
        expect(
          verifier
              .verify(
                place: place,
                gps: GpsMetadata(
                  latitude: place.latitud,
                  longitude: place.longitud,
                  accuracy: 5,
                ),
                capturedAt: capturedAt,
              )
              .estado,
          EstadoVerificacionVisita.pendienteAntiguedad,
        );

        // Timestamp GPS posterior a la captura (diferencia negativa)
        expect(
          verifier
              .verify(
                place: place,
                gps: GpsMetadata(
                  latitude: place.latitud,
                  longitude: place.longitud,
                  accuracy: 5,
                  timestampUtc: capturedAt.add(const Duration(seconds: 2)),
                ),
                capturedAt: capturedAt,
              )
              .estado,
          EstadoVerificacionVisita.pendienteAntiguedad,
        );
      },
    );

    test(
      'topa el radio permitido a maxDistanceMeters aunque el lugar tenga radio mayor',
      () {
        const widePlace = LugarQuito(
          id: 'quito-amplio',
          nombre: 'Parque amplio',
          zona: 'Norte',
          categoria: 'Parque',
          latitud: -0.1806,
          longitud: -78.4848,
          radioMetros: 500,
        );
        // ~140 m al norte: dentro de 500 m del lugar, pero fuera del tope de 100 m
        final result = verifier.verify(
          place: widePlace,
          gps: GpsMetadata(
            latitude: widePlace.latitud + 0.00126,
            longitude: widePlace.longitud,
            accuracy: 5,
            timestampUtc: capturedAt,
          ),
          capturedAt: capturedAt,
        );

        expect(result.estado, EstadoVerificacionVisita.fueraDeRango);
        expect(result.distanciaMetros, greaterThan(100));
      },
    );

    test('marca como pendiente los datos GPS faltantes o no fiables', () {
      expect(
        verifier.verify(place: place, gps: null, capturedAt: capturedAt).estado,
        EstadoVerificacionVisita.pendienteGps,
      );
      expect(
        verifier
            .verify(
              place: place,
              gps: GpsMetadata(
                latitude: place.latitud,
                longitude: place.longitud,
                accuracy: 31,
                timestampUtc: capturedAt,
              ),
              capturedAt: capturedAt,
            )
            .estado,
        EstadoVerificacionVisita.pendientePrecision,
      );
      expect(
        verifier
            .verify(
              place: place,
              gps: GpsMetadata(
                latitude: place.latitud,
                longitude: place.longitud,
                accuracy: 5,
                timestampUtc: capturedAt.subtract(const Duration(seconds: 30)),
              ),
              capturedAt: capturedAt,
            )
            .estado,
        EstadoVerificacionVisita.pendienteAntiguedad,
      );
    });

    test('marca la visita lejana y conserva distancia aproximada', () {
      final result = verifier.verify(
        place: place,
        gps: GpsMetadata(
          latitude: place.latitud + 0.005,
          longitude: place.longitud,
          accuracy: 5,
          timestampUtc: capturedAt,
        ),
        capturedAt: capturedAt,
      );

      expect(result.estado, EstadoVerificacionVisita.fueraDeRango);
      expect(result.distanciaMetros, greaterThan(500));
    });
  });

  group('CollectionProvider y VisitsRepository', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persiste visitas y cuenta lugares únicos activos por zona', () async {
      final preferences = await SharedPreferences.getInstance();
      final repository = VisitsRepository(preferences: preferences);
      final collection = CollectionProvider(visitsRepository: repository);
      collection.setCatalog([
        place,
        const LugarQuito(
          id: 'quito-test-2',
          nombre: 'Otro lugar',
          zona: 'Centro',
          categoria: 'Parque',
          latitud: -0.221,
          longitud: -78.51,
          radioMetros: 100,
        ),
        const LugarQuito(
          id: 'quito-inactivo',
          nombre: 'Inactivo',
          zona: 'Centro',
          categoria: 'Museo',
          latitud: -0.23,
          longitud: -78.51,
          radioMetros: 100,
          activo: false,
        ),
      ]);

      await collection.registerVisit(
        place: place,
        capturedAt: capturedAt,
        gps: GpsMetadata(
          latitude: place.latitud,
          longitude: place.longitud,
          accuracy: 5,
          timestampUtc: capturedAt,
        ),
      );
      await collection.registerVisit(
        place: place,
        capturedAt: capturedAt.add(const Duration(seconds: 1)),
        gps: GpsMetadata(
          latitude: place.latitud,
          longitude: place.longitud,
          accuracy: 5,
          timestampUtc: capturedAt.add(const Duration(seconds: 1)),
        ),
      );
      final pendingVisit = await collection.registerVisit(
        place: place,
        capturedAt: capturedAt.add(const Duration(seconds: 2)),
        gps: null,
      );

      expect(collection.overallProgress.collected, 1);
      expect(collection.overallProgress.total, 2);
      expect(collection.overallProgress.fraction, closeTo(0.5, 0.001));
      expect(collection.progressByZone['Centro']?.collected, 1);
      expect(collection.placeName('quito-test'), 'Lugar de prueba');
      expect(collection.placeName('id-desconocido'), 'id-desconocido');
      expect(pendingVisit.estado, EstadoVerificacionVisita.pendienteGps);
      expect(collection.visits, hasLength(3));

      final restored = CollectionProvider(visitsRepository: repository);
      await restored.load();
      expect(restored.visits, hasLength(3));
      expect(restored.collectedPlaceIds, {'quito-test'});
    });

    test(
      'registerNearestVisit ignora lugares inactivos y retorna null sin GPS o sin activos',
      () async {
        final preferences = await SharedPreferences.getInstance();
        final repository = VisitsRepository(preferences: preferences);
        final collection = CollectionProvider(visitsRepository: repository);
        final photo = SavedPhoto(
          id: 'photo-1',
          fileName: 'foto.jpg',
          lastModified: capturedAt,
          fileSizeBytes: 1200,
          exif: const PhotoExifMetadata(),
        );

        // Sin lugares activos
        collection.setCatalog([
          const LugarQuito(
            id: 'inactivo-cercano',
            nombre: 'Muy cerca pero inactivo',
            zona: 'Centro',
            categoria: 'Plaza',
            latitud: -0.2201,
            longitud: -78.5123,
            radioMetros: 100,
            activo: false,
          ),
        ]);

        final sinActivos = await collection.registerNearestVisit(
          capturedAt: capturedAt,
          gps: const GpsMetadata(
            latitude: -0.2201,
            longitude: -78.5123,
            accuracy: 5,
          ),
          photo: photo,
        );
        expect(sinActivos, isNull);

        // Con un lugar activo lejano y otro inactivo más cercano
        collection.setCatalog([
          const LugarQuito(
            id: 'inactivo-mas-cerca',
            nombre: 'Inactivo más cerca',
            zona: 'Centro',
            categoria: 'Plaza',
            latitud: -0.2201,
            longitud: -78.5123,
            radioMetros: 100,
            activo: false,
          ),
          const LugarQuito(
            id: 'activo-lejano',
            nombre: 'Activo lejano',
            zona: 'Norte',
            categoria: 'Parque',
            latitud: -0.1806,
            longitud: -78.4848,
            radioMetros: 100,
            activo: true,
          ),
        ]);

        final visit = await collection.registerNearestVisit(
          capturedAt: capturedAt,
          gps: GpsMetadata(
            latitude: -0.1806,
            longitude: -78.4848,
            accuracy: 5,
            timestampUtc: capturedAt,
          ),
          photo: photo,
        );

        expect(visit, isNotNull);
        expect(visit!.lugarId, 'activo-lejano');
        expect(visit.estado, EstadoVerificacionVisita.coleccionado);
        expect(visit.fotoId, 'photo-1');
      },
    );

    test(
      'lanza VisitsRepositoryException ante JSON corrupto y registra error al fallar guardado',
      () async {
        SharedPreferences.setMockInitialValues({
          'quito_collector.visits.v1': '{"version":1,"visits":"no-es-lista"}',
        });
        final prefs = await SharedPreferences.getInstance();
        final badRepo = VisitsRepository(preferences: prefs);
        final collection = CollectionProvider(visitsRepository: badRepo);

        await collection.load();
        expect(collection.error, isA<VisitsRepositoryException>());
        expect(collection.visits, isEmpty);

        final failingRepo = VisitsRepository(
          preferences: _FailingSetPreferences(prefs, throwOnSet: false),
        );
        final failingProvider = CollectionProvider(visitsRepository: failingRepo);

        await expectLater(
          () => failingProvider.registerVisit(
            place: place,
            capturedAt: capturedAt,
            gps: null,
          ),
          throwsA(isA<VisitsRepositoryException>()),
        );
        expect(failingProvider.error, isA<VisitsRepositoryException>());
        expect(failingProvider.visits, isEmpty);
      },
    );
  });
}