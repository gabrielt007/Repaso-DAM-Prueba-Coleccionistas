class LugarQuito {
  const LugarQuito({
    required this.id,
    required this.nombre,
    required this.zona,
    required this.categoria,
    required this.latitud,
    required this.longitud,
    required this.radioMetros,
    this.activo = true,
    this.fuente = 'curado',
    this.descripcion,
  });

  final String id;
  final String nombre;
  final String zona;
  final String categoria;
  final double latitud;
  final double longitud;
  final double radioMetros;
  final bool activo;
  final String fuente;
  final String? descripcion;

  factory LugarQuito.fromJson(Map<String, dynamic> json) {
    final activo = json['activo'];
    final fuente = json['fuente'];
    final descripcion = json['descripcion'];
    if (activo != null && activo is! bool) {
      throw const FormatException('El campo "activo" debe ser booleano.');
    }
    if (fuente != null && fuente is! String) {
      throw const FormatException('El campo "fuente" debe ser texto.');
    }
    if (descripcion != null && descripcion is! String) {
      throw const FormatException('El campo "descripcion" debe ser texto.');
    }

    final lugar = LugarQuito(
      id: _requiredString(json, 'id'),
      nombre: _requiredString(json, 'nombre'),
      zona: _requiredString(json, 'zona'),
      categoria: _requiredString(json, 'categoria'),
      latitud: _requiredNumber(json, 'latitud'),
      longitud: _requiredNumber(json, 'longitud'),
      radioMetros: _requiredNumber(json, 'radioMetros'),
      activo: activo as bool? ?? true,
      fuente: fuente as String? ?? 'curado',
      descripcion: descripcion as String?,
    );
    lugar.validate();
    return lugar;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'nombre': nombre,
    'zona': zona,
    'categoria': categoria,
    'latitud': latitud,
    'longitud': longitud,
    'radioMetros': radioMetros,
    'activo': activo,
    'fuente': fuente,
    if (descripcion != null) 'descripcion': descripcion,
  };

  void validate() {
    if (id.trim().isEmpty ||
        nombre.trim().isEmpty ||
        zona.trim().isEmpty ||
        categoria.trim().isEmpty ||
        fuente.trim().isEmpty) {
      throw const FormatException(
        'Los campos de texto del lugar no pueden estar vacíos.',
      );
    }
    if (!latitud.isFinite || latitud < -90 || latitud > 90) {
      throw const FormatException('La latitud del lugar está fuera de rango.');
    }
    if (!longitud.isFinite || longitud < -180 || longitud > 180) {
      throw const FormatException('La longitud del lugar está fuera de rango.');
    }
    if (!radioMetros.isFinite || radioMetros <= 0 || radioMetros > 5000) {
      throw const FormatException(
        'El radio del lugar debe estar entre 1 y 5000 metros.',
      );
    }
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('El campo "$key" debe ser un texto no vacío.');
    }
    return value.trim();
  }

  static double _requiredNumber(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! num) {
      throw FormatException('El campo "$key" debe ser numérico.');
    }
    return value.toDouble();
  }
}
