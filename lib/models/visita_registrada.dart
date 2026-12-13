enum EstadoVerificacionVisita {
  coleccionado,
  fueraDeRango,
  pendienteGps,
  pendientePrecision,
  pendienteAntiguedad,
}

class VisitaRegistrada {
  const VisitaRegistrada({
    required this.id,
    required this.lugarId,
    required this.fecha,
    required this.estado,
    this.latitud,
    this.longitud,
    this.precisionMetros,
    this.gpsTimestampUtc,
    this.distanciaMetros,
    this.fotoId,
  });

  final String id;
  final String lugarId;
  final DateTime fecha;
  final EstadoVerificacionVisita estado;
  final double? latitud;
  final double? longitud;
  final double? precisionMetros;
  final DateTime? gpsTimestampUtc;
  final double? distanciaMetros;
  final String? fotoId;

  factory VisitaRegistrada.fromJson(Map<String, dynamic> json) {
    final estadoName = json['estado'];
    if (estadoName is! String) {
      throw const FormatException('El estado de la visita debe ser un texto.');
    }
    EstadoVerificacionVisita? estado;
    for (final candidate in EstadoVerificacionVisita.values) {
      if (candidate.name == estadoName) {
        estado = candidate;
        break;
      }
    }
    if (estado == null) {
      throw FormatException('Estado de visita desconocido: $estadoName.');
    }

    final fechaValue = json['fecha'];
    if (fechaValue is! String) {
      throw const FormatException(
        'La fecha de la visita debe ser un texto ISO-8601.',
      );
    }
    final fecha = DateTime.tryParse(fechaValue);
    if (fecha == null) {
      throw const FormatException('La fecha de la visita no es válida.');
    }

    final fotoId = json['fotoId'];
    if (fotoId != null && fotoId is! String) {
      throw const FormatException('El campo "fotoId" debe ser texto.');
    }

    final latitud = _optionalNumber(json, 'latitud');
    final longitud = _optionalNumber(json, 'longitud');
    final precisionMetros = _optionalNumber(json, 'precisionMetros');
    final distanciaMetros = _optionalNumber(json, 'distanciaMetros');
    final gpsTimestampValue = json['gpsTimestampUtc'];
    if (gpsTimestampValue != null && gpsTimestampValue is! String) {
      throw const FormatException(
        'La fecha de lectura GPS debe ser texto ISO-8601.',
      );
    }
    final gpsTimestampUtc = gpsTimestampValue == null
        ? null
        : DateTime.tryParse(gpsTimestampValue as String);
    if (gpsTimestampValue != null && gpsTimestampUtc == null) {
      throw const FormatException('La fecha de lectura GPS no es válida.');
    }
    if ((latitud == null) != (longitud == null)) {
      throw const FormatException(
        'La visita debe incluir latitud y longitud juntas.',
      );
    }
    if (latitud != null && (latitud < -90 || latitud > 90)) {
      throw const FormatException(
        'La latitud de la visita está fuera de rango.',
      );
    }
    if (longitud != null && (longitud < -180 || longitud > 180)) {
      throw const FormatException(
        'La longitud de la visita está fuera de rango.',
      );
    }
    if (precisionMetros != null && precisionMetros < 0) {
      throw const FormatException('La precisión no puede ser negativa.');
    }
    if (distanciaMetros != null && distanciaMetros < 0) {
      throw const FormatException('La distancia no puede ser negativa.');
    }

    return VisitaRegistrada(
      id: _requiredString(json, 'id'),
      lugarId: _requiredString(json, 'lugarId'),
      fecha: fecha,
      estado: estado,
      latitud: latitud,
      longitud: longitud,
      precisionMetros: precisionMetros,
      gpsTimestampUtc: gpsTimestampUtc?.toUtc(),
      distanciaMetros: distanciaMetros,
      fotoId: fotoId as String?,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'lugarId': lugarId,
    'fecha': fecha.toIso8601String(),
    'estado': estado.name,
    if (latitud != null) 'latitud': latitud,
    if (longitud != null) 'longitud': longitud,
    if (precisionMetros != null) 'precisionMetros': precisionMetros,
    if (gpsTimestampUtc != null)
      'gpsTimestampUtc': gpsTimestampUtc!.toUtc().toIso8601String(),
    if (distanciaMetros != null) 'distanciaMetros': distanciaMetros,
    if (fotoId != null) 'fotoId': fotoId,
  };

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('El campo "$key" debe ser un texto no vacío.');
    }
    return value.trim();
  }

  static double? _optionalNumber(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! num || !value.toDouble().isFinite) {
      throw FormatException('El campo "$key" debe ser numérico y finito.');
    }
    return value.toDouble();
  }
}
