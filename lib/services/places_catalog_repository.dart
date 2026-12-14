import 'dart:convert';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/gps_metadata.dart';
import '../models/lugar_quito.dart';
import 'places_catalog_source.dart';
import 'visit_verification_service.dart';

enum CatalogOrigin { asset, cache, remote }

class CatalogSnapshot {
  const CatalogSnapshot({
    required this.places,
    required this.origin,
    this.updatedAt,
    this.warning,
  });

  final List<LugarQuito> places;
  final CatalogOrigin origin;
  final DateTime? updatedAt;
  final CatalogException? warning;
}

class PlacesCatalogRepository {
  PlacesCatalogRepository({
    required this.remoteSource,
    required this.preferences,
    AssetBundle? assetBundle,
  }) : _assetBundle = assetBundle ?? rootBundle;

  static const assetPath = 'assets/data/lugares_quito.json';
  static const _cacheKey = 'quito_collector.catalog.v1';

  final PlacesCatalogSource remoteSource;
  final SharedPreferences preferences;
  final AssetBundle _assetBundle;

  Future<CatalogSnapshot> loadCatalog() async {
    CatalogException? warning;
    try {
      final cached = await _readCache();
      if (cached != null) return cached;
    } on CatalogException catch (error) {
      warning = error;
    }

    final seeded = await _readAsset();
    return CatalogSnapshot(
      places: seeded,
      origin: CatalogOrigin.asset,
      warning: warning,
    );
  }

  Future<CatalogSnapshot> refreshCatalog() async {
    final fallback = await loadCatalog();

    try {
      final remotePlaces = await remoteSource.fetchPlaces();
      if (remotePlaces.isEmpty) {
        throw const CatalogException(
          code: CatalogErrorCode.noResults,
          message:
              'La fuente remota no encontró lugares; se conserva el catálogo local.',
        );
      }

      final merged = _mergeById(fallback.places, remotePlaces);
      final updatedAt = DateTime.now().toUtc();
      try {
        await _writeCache(merged, updatedAt);
      } on CatalogException catch (error) {
        return CatalogSnapshot(
          places: merged,
          origin: CatalogOrigin.remote,
          updatedAt: updatedAt,
          warning: error,
        );
      }
      return CatalogSnapshot(
        places: merged,
        origin: CatalogOrigin.remote,
        updatedAt: updatedAt,
      );
    } on CatalogException catch (error) {
      return CatalogSnapshot(
        places: fallback.places,
        origin: fallback.origin,
        updatedAt: fallback.updatedAt,
        warning: error,
      );
    }
  }

  Future<List<LugarQuito>> _readAsset() async {
    late final String content;
    try {
      content = await _assetBundle.loadString(assetPath);
    } on FlutterError catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.asset,
        message: 'No se pudo cargar el catálogo inicial de lugares.',
        cause: error,
      );
    } on FormatException catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.invalidJson,
        message: 'El catálogo local contiene texto con codificación inválida.',
        cause: error,
      );
    } on Exception catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.asset,
        message: 'No se pudo cargar el catálogo inicial de lugares.',
        cause: error,
      );
    }
    return _decodePlaces(content, source: 'local');
  }

  Future<CatalogSnapshot?> _readCache() async {
    late final String? content;
    try {
      content = preferences.getString(_cacheKey);
    } on Exception catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.cache,
        message: 'No se pudo leer la caché del catálogo.',
        cause: error,
      );
    }
    if (content == null) return null;

    try {
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != 1 ||
          decoded['places'] is! List ||
          decoded['updatedAt'] is! String) {
        throw const FormatException('Estructura de caché no reconocida.');
      }
      final places = _parsePlaces(decoded['places'] as List);
      final updatedAt = DateTime.tryParse(decoded['updatedAt'] as String);
      if (places.isEmpty || updatedAt == null) {
        throw const FormatException(
          'La caché está vacía o tiene fecha inválida.',
        );
      }
      return CatalogSnapshot(
        places: places,
        origin: CatalogOrigin.cache,
        updatedAt: updatedAt,
      );
    } on FormatException catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.invalidData,
        message:
            'La caché del catálogo está dañada; se usará el catálogo inicial.',
        cause: error,
      );
    }
  }

  List<LugarQuito> _decodePlaces(String content, {required String source}) {
    try {
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != 1 ||
          decoded['places'] is! List) {
        throw const FormatException('Estructura del catálogo no reconocida.');
      }
      final places = _parsePlaces(decoded['places'] as List);
      if (places.isEmpty) {
        throw const FormatException('El catálogo no contiene lugares.');
      }
      return places;
    } on FormatException catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.invalidJson,
        message: 'El catálogo $source tiene JSON inválido o datos incorrectos.',
        cause: error,
      );
    }
  }

  List<LugarQuito> _parsePlaces(List values) {
    final places = <LugarQuito>[];
    final ids = <String>{};
    for (final value in values) {
      if (value is! Map<String, dynamic>) {
        throw const FormatException('Cada lugar debe ser un objeto JSON.');
      }
      final place = LugarQuito.fromJson(value);
      if (!ids.add(place.id)) {
        throw FormatException('El catálogo repite el id "${place.id}".');
      }
      places.add(place);
    }
    return places;
  }

  Future<void> _writeCache(List<LugarQuito> places, DateTime updatedAt) async {
    final content = jsonEncode({
      'version': 1,
      'updatedAt': updatedAt.toIso8601String(),
      'places': places.map((place) => place.toJson()).toList(),
    });
    try {
      final saved = await preferences.setString(_cacheKey, content);
      if (!saved) {
        throw const CatalogException(
          code: CatalogErrorCode.cache,
          message: 'El dispositivo no pudo guardar la caché del catálogo.',
        );
      }
    } on CatalogException {
      rethrow;
    } on Exception catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.cache,
        message: 'No se pudo guardar la caché del catálogo.',
        cause: error,
      );
    }
  }

  List<LugarQuito> _mergeById(List<LugarQuito> base, List<LugarQuito> remote) {
    final merged = List<LugarQuito>.from(base);
    final indexById = <String, int>{
      for (var i = 0; i < merged.length; i++) merged[i].id: i,
    };

    for (final place in remote) {
      final existingIndex = indexById[place.id];
      if (existingIndex != null) {
        merged[existingIndex] = place;
        continue;
      }

      final duplicateIndex = _findNearDuplicateIndex(merged, place);
      if (duplicateIndex != null) {
        final current = merged[duplicateIndex];
        merged[duplicateIndex] = LugarQuito(
          id: current.id,
          nombre: current.nombre,
          zona: current.zona,
          categoria: current.categoria,
          latitud: current.latitud,
          longitud: current.longitud,
          radioMetros: current.radioMetros,
          activo: current.activo,
          fuente: current.fuente,
          descripcion: current.descripcion ?? place.descripcion,
        );
        continue;
      }

      indexById[place.id] = merged.length;
      merged.add(place);
    }
    return List.unmodifiable(merged);
  }

  int? _findNearDuplicateIndex(List<LugarQuito> candidates, LugarQuito incoming) {
    const verifier = VisitVerificationService();
    final incomingName = _normalizeName(incoming.nombre);
    final incomingGps = GpsMetadata(
      latitude: incoming.latitud,
      longitude: incoming.longitud,
    );

    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      if (_normalizeName(candidate.nombre) != incomingName) continue;
      final distance = verifier.distanceToPlace(
        place: candidate,
        gps: incomingGps,
      );
      if (distance <= 120.0) {
        return i;
      }
    }
    return null;
  }

  String _normalizeName(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9áéíóúüñ\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}