import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/visita_registrada.dart';

class VisitsRepositoryException implements Exception {
  const VisitsRepositoryException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'VisitsRepositoryException: $message';
}

class VisitsRepository {
  VisitsRepository({required this.preferences});

  static const _storageKey = 'quito_collector.visits.v1';

  final SharedPreferences preferences;

  Future<List<VisitaRegistrada>> loadVisits() async {
    try {
      final content = preferences.getString(_storageKey);
      if (content == null) return const [];

      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != 1 ||
          decoded['visits'] is! List) {
        throw const FormatException('Estructura de visitas desconocida.');
      }

      final visits = <VisitaRegistrada>[];
      for (final item in decoded['visits'] as List) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException(
            'Cada visita almacenada debe ser un objeto JSON.',
          );
        }
        visits.add(VisitaRegistrada.fromJson(item));
      }
      return List.unmodifiable(visits);
    } on VisitsRepositoryException {
      rethrow;
    } on Exception catch (error) {
      throw VisitsRepositoryException(
        'No se pudieron leer las visitas almacenadas.',
        cause: error,
      );
    }
  }

  Future<void> saveVisits(List<VisitaRegistrada> visits) async {
    final content = jsonEncode({
      'version': 1,
      'visits': visits.map((visit) => visit.toJson()).toList(),
    });
    try {
      final saved = await preferences.setString(_storageKey, content);
      if (!saved) {
        throw const VisitsRepositoryException(
          'El dispositivo no pudo guardar las visitas.',
        );
      }
    } on VisitsRepositoryException {
      rethrow;
    } on Exception catch (error) {
      throw VisitsRepositoryException(
        'No se pudieron guardar las visitas.',
        cause: error,
      );
    }
  }
}
