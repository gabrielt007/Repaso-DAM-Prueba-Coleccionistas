import 'dart:io';

import 'gps_metadata.dart';

/// Represents a photo saved by the application together with its EXIF metadata.
class SavedPhoto {
  const SavedPhoto({
    required this.file,
    required this.fileName,
    required this.lastModified,
    required this.fileSizeBytes,
    required this.exif,
  });

  final File file;
  final String fileName;
  final DateTime lastModified;
  final int fileSizeBytes;
  final PhotoExifMetadata exif;

  String get formattedSize {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
