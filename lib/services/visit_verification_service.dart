import 'dart:math' as math;

import '../models/gps_metadata.dart';
import '../models/lugar_quito.dart';
import '../models/visita_registrada.dart';

class VisitVerificationResult {
  const VisitVerificationResult({required this.estado, this.distanciaMetros});

  final EstadoVerificacionVisita estado;
  final double? distanciaMetros;
}

class VisitVerificationService {
  const VisitVerificationService({
    this.maxDistanceMeters = 100,
    this.maxAccuracyMeters = 30,
    this.maxGpsAge = const Duration(seconds: 30),
  });

  final double maxDistanceMeters;
  final double maxAccuracyMeters;
  final Duration maxGpsAge;

  VisitVerificationResult verify({
    required LugarQuito place,
    required GpsMetadata? gps,
    required DateTime capturedAt,
  }) {
    if (gps == null) {
      return const VisitVerificationResult(
        estado: EstadoVerificacionVisita.pendienteGps,
      );
    }

    final distance = distanceToPlace(place: place, gps: gps);
    final accuracy = gps.accuracy;
    if (accuracy == null ||
        !accuracy.isFinite ||
        accuracy < 0 ||
        accuracy > maxAccuracyMeters) {
      return VisitVerificationResult(
        estado: EstadoVerificacionVisita.pendientePrecision,
        distanciaMetros: distance,
      );
    }

    final timestamp = gps.timestampUtc;
    if (timestamp == null) {
      return VisitVerificationResult(
        estado: EstadoVerificacionVisita.pendienteAntiguedad,
        distanciaMetros: distance,
      );
    }

    final age = capturedAt.toUtc().difference(timestamp.toUtc());
    if (age.isNegative || age >= maxGpsAge) {
      return VisitVerificationResult(
        estado: EstadoVerificacionVisita.pendienteAntiguedad,
        distanciaMetros: distance,
      );
    }

    final allowedDistance = math.min(place.radioMetros, maxDistanceMeters);
    return VisitVerificationResult(
      estado: distance <= allowedDistance
          ? EstadoVerificacionVisita.coleccionado
          : EstadoVerificacionVisita.fueraDeRango,
      distanciaMetros: distance,
    );
  }

  double distanceToPlace({
    required LugarQuito place,
    required GpsMetadata gps,
  }) {
    const earthRadiusMeters = 6371000.0;
    final latitudeDelta = _radians(place.latitud - gps.latitude);
    final longitudeDelta = _radians(place.longitud - gps.longitude);
    final startLatitude = _radians(gps.latitude);
    final endLatitude = _radians(place.latitud);
    final haversine =
        math.pow(math.sin(latitudeDelta / 2), 2) +
        math.cos(startLatitude) *
            math.cos(endLatitude) *
            math.pow(math.sin(longitudeDelta / 2), 2);
    return 2 *
        earthRadiusMeters *
        math.asin(math.sqrt(haversine.clamp(0.0, 1.0)));
  }

  double _radians(double degrees) => degrees * math.pi / 180;
}
