import 'dart:typed_data';

import 'gps_metadata.dart';

/// Represents a photo saved by the application together with its EXIF metadata.
/// Platform-agnostic: uses [filePath] on mobile/desktop and [bytes] on Web.
class SavedPhoto {
  const SavedPhoto({
    required this.id,
    required this.fileName,
    required this.lastModified,
    required this.fileSizeBytes,
    required this.exif,
    this.filePath,
    this.bytes,
  });

  final String id;
  final String fileName;
  final DateTime lastModified;
  final int fileSizeBytes;
  final PhotoExifMetadata exif;
  final String? filePath;
  final Uint8List? bytes;

  String get formattedSize {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
