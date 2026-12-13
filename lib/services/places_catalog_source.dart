import '../models/lugar_quito.dart';

abstract interface class PlacesCatalogSource {
  /// Throws a [CatalogException] when the remote source cannot be used.
  Future<List<LugarQuito>> fetchPlaces();
}

enum CatalogErrorCode {
  timeout,
  network,
  http,
  invalidJson,
  invalidData,
  cache,
  asset,
  noResults,
}

class CatalogException implements Exception {
  const CatalogException({
    required this.code,
    required this.message,
    this.cause,
    this.statusCode,
  });

  final CatalogErrorCode code;
  final String message;
  final Object? cause;
  final int? statusCode;

  @override
  String toString() => 'CatalogException($code): $message';
}
