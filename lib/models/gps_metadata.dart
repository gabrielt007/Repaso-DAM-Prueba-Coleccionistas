/// Captures GPS coordinates and telemetry to be embedded into photo EXIF metadata.
class GpsMetadata {
  const GpsMetadata({
    required this.latitude,
    required this.longitude,
    this.altitude,
    this.accuracy,
    this.timestampUtc,
  });

  final double latitude;
  final double longitude;
  final double? altitude;
  final double? accuracy;
  final DateTime? timestampUtc;

  String get latitudeRef => latitude < 0 ? 'S' : 'N';
  String get longitudeRef => longitude < 0 ? 'W' : 'E';

  String get formattedDecimal =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  String get formattedLatitudeDms => _formatDms(latitude.abs(), latitudeRef);

  String get formattedLongitudeDms => _formatDms(longitude.abs(), longitudeRef);

  String get formattedDms => '$formattedLatitudeDms  $formattedLongitudeDms';

  static String _formatDms(double absValue, String ref) {
    final degrees = absValue.floor();
    final minutesFull = (absValue - degrees) * 60.0;
    final minutes = minutesFull.floor();
    final seconds = (minutesFull - minutes) * 60.0;
    return '$degrees° $minutes\' ${seconds.toStringAsFixed(2)}" $ref';
  }
}

/// Metadata parsed back directly from a JPEG file's EXIF headers.
class PhotoExifMetadata {
  const PhotoExifMetadata({
    this.gps,
    this.dateTimeOriginal,
    this.software,
    this.effectLabel,
    this.effectId,
    this.note,
    this.accuracyMeters,
    this.width,
    this.height,
  });

  final GpsMetadata? gps;
  final String? dateTimeOriginal;
  final String? software;
  final String? effectLabel;
  final String? effectId;
  final String? note;
  final double? accuracyMeters;
  final int? width;
  final int? height;

  bool get hasGps => gps != null;
}
