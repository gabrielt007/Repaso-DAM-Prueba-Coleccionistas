import 'package:flutter/foundation.dart';

import '../models/gps_metadata.dart';
import '../models/lugar_quito.dart';
import '../models/saved_photo.dart';
import '../models/visita_registrada.dart';
import '../services/visits_repository.dart';
import '../services/visit_verification_service.dart';

class CollectionProgress {
  const CollectionProgress({required this.collected, required this.total});

  final int collected;
  final int total;

  double get fraction => total == 0 ? 0 : collected / total;
}

class CollectionProvider extends ChangeNotifier {
  CollectionProvider({
    required this.visitsRepository,
    this.verificationService = const VisitVerificationService(),
  });

  final VisitsRepository visitsRepository;
  final VisitVerificationService verificationService;

  List<VisitaRegistrada> _visits = const [];
  List<LugarQuito> _catalogPlaces = const [];
  VisitsRepositoryException? _error;
  bool _isLoading = false;

  List<VisitaRegistrada> get visits => _visits;
  VisitsRepositoryException? get error => _error;
  bool get isLoading => _isLoading;
  String placeName(String placeId) {
    for (final place in _catalogPlaces) {
      if (place.id == placeId) return place.nombre;
    }
    return placeId;
  }

  Set<String> get collectedPlaceIds => Set.unmodifiable(
    _visits
        .where((visit) => visit.estado == EstadoVerificacionVisita.coleccionado)
        .map((visit) => visit.lugarId),
  );

  CollectionProgress get overallProgress =>
      _progressFor(_catalogPlaces.where((place) => place.activo));

  Map<String, CollectionProgress> get progressByZone {
    final placesByZone = <String, List<LugarQuito>>{};
    for (final place in _catalogPlaces.where((place) => place.activo)) {
      placesByZone.putIfAbsent(place.zona, () => []).add(place);
    }
    return Map.unmodifiable({
      for (final entry in placesByZone.entries)
        entry.key: _progressFor(entry.value),
    });
  }

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _visits = await visitsRepository.loadVisits();
    } on VisitsRepositoryException catch (error) {
      _error = error;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setCatalog(List<LugarQuito> places) {
    if (listEquals(_catalogPlaces, places)) return;
    _catalogPlaces = List.unmodifiable(places);
    notifyListeners();
  }

  Future<VisitaRegistrada> registerVisit({
    required LugarQuito place,
    required DateTime capturedAt,
    required GpsMetadata? gps,
    SavedPhoto? photo,
  }) async {
    final verification = verificationService.verify(
      place: place,
      gps: gps,
      capturedAt: capturedAt,
    );
    final visit = VisitaRegistrada(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_visits.length}',
      lugarId: place.id,
      fecha: capturedAt,
      estado: verification.estado,
      latitud: gps?.latitude,
      longitud: gps?.longitude,
      precisionMetros: gps?.accuracy,
      gpsTimestampUtc: gps?.timestampUtc,
      distanciaMetros: verification.distanciaMetros,
      fotoId: photo?.id,
    );
    final updatedVisits = List<VisitaRegistrada>.unmodifiable([
      visit,
      ..._visits,
    ]);

    try {
      await visitsRepository.saveVisits(updatedVisits);
    } on VisitsRepositoryException catch (error) {
      _error = error;
      notifyListeners();
      rethrow;
    }

    _visits = updatedVisits;
    _error = null;
    notifyListeners();
    return visit;
  }

  Future<VisitaRegistrada?> registerNearestVisit({
    required DateTime capturedAt,
    required GpsMetadata? gps,
    required SavedPhoto photo,
  }) {
    if (gps == null) return Future.value(null);
    LugarQuito? nearest;
    var nearestDistance = double.infinity;
    for (final place in _catalogPlaces.where((place) => place.activo)) {
      final distance = verificationService.distanceToPlace(
        place: place,
        gps: gps,
      );
      if (distance < nearestDistance) {
        nearest = place;
        nearestDistance = distance;
      }
    }
    if (nearest == null) return Future.value(null);
    return registerVisit(
      place: nearest,
      capturedAt: capturedAt,
      gps: gps,
      photo: photo,
    );
  }

  CollectionProgress _progressFor(Iterable<LugarQuito> places) {
    final activePlaces = places.toList();
    final activeIds = activePlaces.map((place) => place.id).toSet();
    final collected = collectedPlaceIds.intersection(activeIds).length;
    return CollectionProgress(collected: collected, total: activePlaces.length);
  }
}
