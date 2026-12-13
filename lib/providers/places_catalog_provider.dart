import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/gps_metadata.dart';
import '../models/lugar_quito.dart';
import '../services/places_catalog_repository.dart';
import '../services/places_catalog_source.dart';
import '../services/visit_verification_service.dart';

class PlacesCatalogProvider extends ChangeNotifier {
  PlacesCatalogProvider({required this.repository});

  final PlacesCatalogRepository repository;

  List<LugarQuito> _places = const [];
  CatalogOrigin? _origin;
  DateTime? _updatedAt;
  CatalogException? _error;
  bool _isLoading = false;
  bool _isRefreshing = false;

  List<LugarQuito> get places => _places;
  CatalogOrigin? get origin => _origin;
  DateTime? get updatedAt => _updatedAt;
  CatalogException? get error => _error;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  List<LugarQuito> get activePlaces =>
      List.unmodifiable(_places.where((place) => place.activo));

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _applySnapshot(await repository.loadCatalog());
    } on CatalogException catch (error) {
      _error = error;
    } finally {
      _isLoading = false;
      notifyListeners();
      unawaited(refresh());
    }
  }

  Future<void> refresh() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    notifyListeners();
    try {
      _applySnapshot(await repository.refreshCatalog());
    } on CatalogException catch (error) {
      _error = error;
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  LugarQuito? nearestActivePlace(GpsMetadata? gps) {
    if (gps == null) return null;
    final active = _places.where((place) => place.activo);
    LugarQuito? nearest;
    var nearestDistance = double.infinity;
    const verifier = VisitVerificationService();
    for (final place in active) {
      final distance = verifier.distanceToPlace(place: place, gps: gps);
      if (distance < nearestDistance) {
        nearest = place;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  void _applySnapshot(CatalogSnapshot snapshot) {
    _places = List.unmodifiable(snapshot.places);
    _origin = snapshot.origin;
    _updatedAt = snapshot.updatedAt;
    _error = snapshot.warning;
    notifyListeners();
  }
}
