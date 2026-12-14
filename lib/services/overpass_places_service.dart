import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/lugar_quito.dart';
import 'places_catalog_source.dart';

class OverpassPlacesService implements PlacesCatalogSource {
  OverpassPlacesService({
    required this.client,
    Uri? endpoint,
    this.requestTimeout = const Duration(seconds: 35),
  }) : _endpoint =
           endpoint ?? Uri.parse('https://overpass-api.de/api/interpreter');

  static const _south = -0.36;
  static const _west = -78.58;
  static const _north = 0.02;
  static const _east = -78.35;

  final http.Client client;
  final Uri _endpoint;
  final Duration requestTimeout;

  @override
  Future<List<LugarQuito>> fetchPlaces() async {
    late final http.Response response;
    try {
      response = await client
          .post(
            _endpoint,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'QuitoCollector/1.0 (educational app)',
            },
            body: {'data': _query},
          )
          .timeout(requestTimeout);
    } on TimeoutException catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.timeout,
        message: 'Overpass tardó demasiado en responder.',
        cause: error,
      );
    } on http.ClientException catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.network,
        message: 'No se pudo conectar con Overpass.',
        cause: error,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CatalogException(
        code: CatalogErrorCode.http,
        message: 'Overpass respondió con HTTP ${response.statusCode}.',
        statusCode: response.statusCode,
      );
    }

    late final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException catch (error) {
      throw CatalogException(
        code: CatalogErrorCode.invalidJson,
        message: 'Overpass devolvió JSON inválido.',
        cause: error,
      );
    }

    if (decoded is! Map<String, dynamic> || decoded['elements'] is! List) {
      throw const CatalogException(
        code: CatalogErrorCode.invalidData,
        message: 'La respuesta de Overpass no contiene una lista de elementos.',
      );
    }

    final elements = decoded['elements'] as List;
    final places = <LugarQuito>[];
    var invalidElements = 0;
    for (final element in elements) {
      final place = _parseElement(element);
      if (place == null) {
        invalidElements++;
      } else {
        places.add(place);
      }
    }
    if (places.isEmpty && elements.isNotEmpty && invalidElements > 0) {
      throw const CatalogException(
        code: CatalogErrorCode.invalidData,
        message:
            'Overpass devolvió elementos, pero ninguno tenía nombre y coordenadas válidos.',
      );
    }
    return places;
  }

  LugarQuito? _parseElement(Object? element) {
    if (element is! Map<String, dynamic>) return null;
    final type = element['type'];
    final id = element['id'];
    final tags = element['tags'];
    if (type is! String || id == null || tags is! Map<String, dynamic>) {
      return null;
    }

    final name = tags['name:es'] ?? tags['name'];
    if (name is! String || name.trim().isEmpty) return null;

    final centerValue = element['center'];
    final center = centerValue is Map ? centerValue : const {};
    final latitude = element['lat'] ?? center['lat'];
    final longitude = element['lon'] ?? center['lon'];
    if (latitude is! num || longitude is! num) return null;

    final latDouble = latitude.toDouble();
    final lonDouble = longitude.toDouble();

    final place = LugarQuito(
      id: 'osm:$type:$id',
      nombre: name.trim(),
      zona: _resolveZone(tags, latDouble, lonDouble),
      categoria: _categoryFor(tags),
      latitud: latDouble,
      longitud: lonDouble,
      radioMetros: 100,
      fuente: 'OpenStreetMap',
    );
    try {
      place.validate();
    } on FormatException {
      return null;
    }
    return place;
  }

  String _resolveZone(Map<String, dynamic> tags, double lat, double lon) {
    for (final key in const [
      'addr:district',
      'addr:suburb',
      'addr:neighbourhood',
      'is_in:district',
      'is_in:suburb',
    ]) {
      final raw = tags[key];
      if (raw is String && raw.trim().isNotEmpty) {
        return raw.trim();
      }
    }

    if (lat >= -0.04 && lat <= 0.02 && lon >= -78.52 && lon <= -78.42) {
      return 'Noroccidente';
    }
    if (lat >= -0.232 && lat <= -0.210 && lon >= -78.525 && lon <= -78.504) {
      return 'Centro Histórico';
    }
    if (lat >= -0.232 && lat <= -0.205 && lon > -78.504 && lon <= -78.485) {
      return 'Centro';
    }
    if (lat > -0.210 && lat < -0.04 && lon >= -78.53 && lon <= -78.455) {
      return lon > -78.475 ? 'Centro-norte' : 'Norte';
    }
    if (lat < -0.232 && lat >= -0.36 && lon >= -78.58 && lon <= -78.47) {
      return 'Sur';
    }
    if (lon > -78.455 && lon <= -78.35 && lat >= -0.36 && lat <= 0.02) {
      return 'Valle / Este';
    }
    return 'Quito';
  }

  String _categoryFor(Map<String, dynamic> tags) {
    final tourism = tags['tourism'];
    if (tourism == 'museum') return 'Museo';
    if (tourism == 'viewpoint') return 'Mirador';
    if (tourism == 'attraction') return 'Atracción';
    if (tags['historic'] != null) return 'Patrimonio histórico';
    if (tags['leisure'] == 'park') return 'Parque';
    return 'Lugar de interés';
  }

  String get _query {
    final bounds = '($_south,$_west,$_north,$_east)';
    return '''
[out:json][timeout:25];
(
  node["tourism"~"^(attraction|museum|viewpoint)"]$bounds;
  way["tourism"~"^(attraction|museum|viewpoint)"]$bounds;
  relation["tourism"~"^(attraction|museum|viewpoint)"]$bounds;
  node["historic"~"^(monument|memorial|archaeological_site)"]$bounds;
  way["historic"~"^(monument|memorial|archaeological_site)"]$bounds;
  relation["historic"~"^(monument|memorial|archaeological_site)"]$bounds;
  node["leisure"="park"]$bounds;
  way["leisure"="park"]$bounds;
  relation["leisure"="park"]$bounds;
);
out center tags;
''';
  }
}