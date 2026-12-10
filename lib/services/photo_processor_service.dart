import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../models/gps_metadata.dart';
import '../models/photo_effect.dart';

class _ProcessRequest {
  const _ProcessRequest({
    required this.sourceBytes,
    required this.effectId,
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.accuracy,
    required this.gpsTimestampMs,
    required this.capturedAtMs,
    required this.note,
    required this.jpegQuality,
  });

  final Uint8List sourceBytes;
  final String effectId;
  final double? latitude;
  final double? longitude;
  final double? altitude;
  final double? accuracy;
  final int? gpsTimestampMs;
  final int capturedAtMs;
  final String? note;
  final int jpegQuality;
}

/// Applies photo effects and writes/reads EXIF 2.3 GPS metadata inside JPEG images.
class PhotoProcessorService {
  const PhotoProcessorService();

  static const String appSoftwareName = 'FotosYGps Flutter';

  /// Processes [sourceBytes] in a background isolate, applying [effect] and
  /// embedding [gps] plus capture metadata as standard EXIF 2.3 tags.
  Future<Uint8List> processAndEmbedMetadata({
    required Uint8List sourceBytes,
    required PhotoEffect effect,
    GpsMetadata? gps,
    String? note,
    DateTime? capturedAt,
    int jpegQuality = 92,
  }) {
    final request = _ProcessRequest(
      sourceBytes: sourceBytes,
      effectId: effect.id,
      latitude: gps?.latitude,
      longitude: gps?.longitude,
      altitude: gps?.altitude,
      accuracy: gps?.accuracy,
      gpsTimestampMs: gps?.timestampUtc?.millisecondsSinceEpoch,
      capturedAtMs: (capturedAt ?? DateTime.now()).millisecondsSinceEpoch,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
      jpegQuality: jpegQuality,
    );
    return compute(_processInIsolate, request);
  }

  /// Synchronous variant useful for unit testing or direct isolate execution.
  Uint8List processAndEmbedMetadataSync({
    required Uint8List sourceBytes,
    required PhotoEffect effect,
    GpsMetadata? gps,
    String? note,
    DateTime? capturedAt,
    int jpegQuality = 92,
  }) {
    final request = _ProcessRequest(
      sourceBytes: sourceBytes,
      effectId: effect.id,
      latitude: gps?.latitude,
      longitude: gps?.longitude,
      altitude: gps?.altitude,
      accuracy: gps?.accuracy,
      gpsTimestampMs: gps?.timestampUtc?.millisecondsSinceEpoch,
      capturedAtMs: (capturedAt ?? DateTime.now()).millisecondsSinceEpoch,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
      jpegQuality: jpegQuality,
    );
    return _processInIsolate(request);
  }

  /// Reads EXIF GPS and custom capture metadata directly from a JPEG file.
  Future<PhotoExifMetadata> readMetadataFromFile(File file) async {
    final bytes = await file.readAsBytes();
    return readMetadataFromBytes(bytes);
  }

  /// Reads EXIF GPS and custom capture metadata directly from JPEG bytes.
  PhotoExifMetadata readMetadataFromBytes(Uint8List jpegBytes) {
    final exif = img.decodeJpgExif(jpegBytes);
    final info = img.JpegDecoder().startDecode(jpegBytes);

    if (exif == null) {
      return PhotoExifMetadata(
        width: info?.width,
        height: info?.height,
      );
    }

    final gpsIfd = exif.gpsIfd;
    final imageIfd = exif.imageIfd;
    final exifIfd = exif.exifIfd;

    final latitude = _parseGpsCoordinate(
      gpsIfd[0x0002],
      gpsIfd[0x0001]?.toString(),
      negativeRef: 'S',
    );
    final longitude = _parseGpsCoordinate(
      gpsIfd[0x0004],
      gpsIfd[0x0003]?.toString(),
      negativeRef: 'W',
    );

    double? altitude;
    final altVal = gpsIfd[0x0006];
    if (altVal != null) {
      final rawAlt = altVal.toDouble();
      final altRef = gpsIfd[0x0005]?.toInt() ?? 0;
      altitude = altRef == 1 ? -rawAlt : rawAlt;
    }

    final gpsDateStr = gpsIfd[0x001D]?.toString();
    final gpsTimeVal = gpsIfd[0x0007];
    final gpsTimestampUtc = _parseGpsDateTimeUtc(gpsDateStr, gpsTimeVal);

    String? effectId;
    String? effectLabel;
    String? note;
    double? accuracyMeters;

    final userCommentRaw = exifIfd[0x9286]?.toData();
    if (userCommentRaw != null && userCommentRaw.isNotEmpty) {
      final decodedComment = utf8.decode(userCommentRaw, allowMalformed: true);
      try {
        final parsed = jsonDecode(decodedComment);
        if (parsed is Map<String, dynamic>) {
          effectId = parsed['effectId'] as String?;
          effectLabel = parsed['effectLabel'] as String?;
          note = parsed['note'] as String?;
          final acc = parsed['accuracyMeters'];
          if (acc is num) accuracyMeters = acc.toDouble();
        }
      } catch (_) {
        // Ignore non-JSON user comments from external photos.
      }
    }

    final gps = (latitude != null && longitude != null)
        ? GpsMetadata(
            latitude: latitude,
            longitude: longitude,
            altitude: altitude,
            accuracy: accuracyMeters,
            timestampUtc: gpsTimestampUtc,
          )
        : null;

    final dateTimeOriginal =
        exifIfd[0x9003]?.toString() ?? imageIfd[0x0132]?.toString();

    return PhotoExifMetadata(
      gps: gps,
      dateTimeOriginal: dateTimeOriginal,
      software: imageIfd.software,
      effectId: effectId,
      effectLabel: effectLabel,
      note: note,
      accuracyMeters: accuracyMeters,
      width: info?.width,
      height: info?.height,
    );
  }
}

Uint8List _processInIsolate(_ProcessRequest request) {
  final decoded = img.decodeImage(request.sourceBytes);
  if (decoded == null) {
    throw const FormatException('No se pudo decodificar la imagen capturada.');
  }

  // Bake EXIF orientation so portrait/landscape photos save upright everywhere.
  final image = img.bakeOrientation(decoded);
  final effect = PhotoEffect.fromId(request.effectId);

  if (effect != PhotoEffect.original) {
    _applyColorMatrix(image, effect.matrix);
    if (effect.hasVignette) {
      _applyVignette(image, strength: 0.42);
    }
  }

  final exif = img.ExifData();
  final capturedAt = DateTime.fromMillisecondsSinceEpoch(request.capturedAtMs);
  final formattedLocalDate = _formatExifDateTime(capturedAt);

  exif.imageIfd.software = PhotoProcessorService.appSoftwareName;
  exif.imageIfd[0x0132] = img.IfdValueAscii(formattedLocalDate); // DateTime
  exif.exifIfd[0x9003] = img.IfdValueAscii(formattedLocalDate); // DateTimeOriginal
  exif.exifIfd[0x9004] = img.IfdValueAscii(formattedLocalDate); // DateTimeDigitized

  final descriptionParts = <String>[
    'Effect: ${effect.id}',
    if (request.note != null) request.note!,
  ];
  exif.imageIfd.imageDescription = _toAsciiSafe(descriptionParts.join(' | '));

  final metadataPayload = <String, Object?>{
    'app': PhotoProcessorService.appSoftwareName,
    'effectId': effect.id,
    'effectLabel': effect.label,
    if (request.note != null) 'note': request.note,
    if (request.accuracy != null)
      'accuracyMeters': double.parse(request.accuracy!.toStringAsFixed(2)),
  };
  exif.exifIfd[0x9286] = img.IfdValueUndefined.list(
    utf8.encode(jsonEncode(metadataPayload)),
  );

  if (request.latitude != null && request.longitude != null) {
    final lat = request.latitude!;
    final lng = request.longitude!;
    final gpsIfd = exif.gpsIfd;

    // EXIF 2.3 GPS IFD standard tags
    gpsIfd[0x0000] = img.IfdByteValue.list(Uint8List.fromList([2, 3, 0, 0]));
    gpsIfd[0x0001] = img.IfdValueAscii(lat < 0 ? 'S' : 'N');
    gpsIfd[0x0002] = _decimalToDmsRational(lat.abs());
    gpsIfd[0x0003] = img.IfdValueAscii(lng < 0 ? 'W' : 'E');
    gpsIfd[0x0004] = _decimalToDmsRational(lng.abs());

    if (request.altitude != null && request.altitude!.isFinite) {
      final alt = request.altitude!;
      gpsIfd[0x0005] = img.IfdByteValue(alt < 0 ? 1 : 0);
      gpsIfd[0x0006] = img.IfdValueRational((alt.abs() * 100).round(), 100);
    }

    final utc = request.gpsTimestampMs != null
        ? DateTime.fromMillisecondsSinceEpoch(
            request.gpsTimestampMs!,
            isUtc: true,
          )
        : capturedAt.toUtc();

    gpsIfd[0x0007] = img.IfdValueRational.list([
      img.Rational(utc.hour, 1),
      img.Rational(utc.minute, 1),
      img.Rational(utc.second, 1),
    ]);
    gpsIfd[0x0012] = img.IfdValueAscii('WGS-84');
    gpsIfd[0x001D] = img.IfdValueAscii(
      '${utc.year}:${_pad2(utc.month)}:${_pad2(utc.day)}',
    );
  }

  image.exif = exif;
  return Uint8List.fromList(img.encodeJpg(image, quality: request.jpegQuality));
}

void _applyColorMatrix(img.Image image, List<double> m) {
  final r0 = m[0], r1 = m[1], r2 = m[2], r4 = m[4];
  final g0 = m[5], g1 = m[6], g2 = m[7], g4 = m[9];
  final b0 = m[10], b1 = m[11], b2 = m[12], b4 = m[14];

  for (final pixel in image) {
    final r = pixel.r.toDouble();
    final g = pixel.g.toDouble();
    final b = pixel.b.toDouble();

    final nr = (r * r0 + g * r1 + b * r2 + r4).clamp(0.0, 255.0).round();
    final ng = (r * g0 + g * g1 + b * g2 + g4).clamp(0.0, 255.0).round();
    final nb = (r * b0 + g * b1 + b * b2 + b4).clamp(0.0, 255.0).round();

    pixel
      ..r = nr
      ..g = ng
      ..b = nb;
  }
}

void _applyVignette(img.Image image, {required double strength}) {
  final cx = image.width / 2.0;
  final cy = image.height / 2.0;
  final maxDistSq = cx * cx + cy * cy;
  if (maxDistSq <= 0) return;

  for (final pixel in image) {
    final dx = pixel.x - cx;
    final dy = pixel.y - cy;
    final normDist = math.sqrt((dx * dx + dy * dy) / maxDistSq);
    if (normDist <= 0.45) continue;

    final t = ((normDist - 0.45) / 0.55).clamp(0.0, 1.0);
    final factor = 1.0 - (strength * t * t);

    pixel
      ..r = (pixel.r * factor).round().clamp(0, 255)
      ..g = (pixel.g * factor).round().clamp(0, 255)
      ..b = (pixel.b * factor).round().clamp(0, 255);
  }
}

img.IfdValueRational _decimalToDmsRational(double absDecimal) {
  final degrees = absDecimal.floor();
  final minutesFull = (absDecimal - degrees) * 60.0;
  final minutes = minutesFull.floor();
  final seconds = (minutesFull - minutes) * 60.0;
  final secondsScaled = (seconds * 10000).round();

  return img.IfdValueRational.list([
    img.Rational(degrees, 1),
    img.Rational(minutes, 1),
    img.Rational(secondsScaled, 10000),
  ]);
}

double? _parseGpsCoordinate(
  img.IfdValue? value,
  String? ref, {
  required String negativeRef,
}) {
  if (value == null) return null;

  double? decimal;
  if (value.length >= 3) {
    final deg = value.toDouble(0);
    final min = value.toDouble(1);
    final sec = value.toDouble(2);
    decimal = deg + (min / 60.0) + (sec / 3600.0);
  } else if (value.length == 1) {
    decimal = value.toDouble(0);
  }

  if (decimal == null || !decimal.isFinite) return null;
  final cleanRef = ref?.trim().toUpperCase();
  if (cleanRef == negativeRef) {
    return -decimal.abs();
  }
  return decimal.abs();
}

DateTime? _parseGpsDateTimeUtc(String? dateStr, img.IfdValue? timeVal) {
  if (dateStr == null || dateStr.trim().isEmpty) return null;
  final cleanDate = dateStr.replaceAll('\x00', '').trim();
  final parts = cleanDate.split(':');
  if (parts.length != 3) return null;

  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;

  var hour = 0;
  var minute = 0;
  var second = 0;
  if (timeVal != null && timeVal.length >= 3) {
    hour = timeVal.toDouble(0).round().clamp(0, 23);
    minute = timeVal.toDouble(1).round().clamp(0, 59);
    second = timeVal.toDouble(2).round().clamp(0, 59);
  }

  return DateTime.utc(year, month, day, hour, minute, second);
}

String _formatExifDateTime(DateTime dt) {
  return '${dt.year}:${_pad2(dt.month)}:${_pad2(dt.day)} '
      '${_pad2(dt.hour)}:${_pad2(dt.minute)}:${_pad2(dt.second)}';
}

String _pad2(int value) => value.toString().padLeft(2, '0');

String _toAsciiSafe(String input) {
  return input.replaceAll(RegExp(r'[^\x20-\x7E]'), '?');
}
