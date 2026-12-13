import 'package:flutter_test/flutter_test.dart';
import 'package:fotosygps_flutter/models/gps_metadata.dart';
import 'package:fotosygps_flutter/models/lugar_quito.dart';
import 'package:fotosygps_flutter/models/visita_registrada.dart';
import 'package:fotosygps_flutter/providers/collection_provider.dart';
import 'package:fotosygps_flutter/services/visits_repository.dart';
import 'package:fotosygps_flutter/services/visit_verification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  group('CollectionProvider', () {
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
      expect(collection.progressByZone['Centro']?.collected, 1);
      expect(pendingVisit.estado, EstadoVerificacionVisita.pendienteGps);
      expect(collection.visits, hasLength(3));

      final restored = CollectionProvider(visitsRepository: repository);
      await restored.load();
      expect(restored.visits, hasLength(3));
      expect(restored.collectedPlaceIds, {'quito-test'});
    });
  });
}
