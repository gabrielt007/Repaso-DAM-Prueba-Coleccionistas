import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/saved_photo.dart';
import 'photo_processor_service.dart';
import 'storage/photo_storage_io.dart'
    if (dart.library.js_interop) 'storage/photo_storage_web.dart'
    as platform;

class SavePhotoOutcome {
  const SavePhotoOutcome({
    required this.savedPhoto,
    required this.exportedToDeviceGallery,
    this.galleryExportError,
  });

  final SavedPhoto savedPhoto;
  final bool exportedToDeviceGallery;
  final String? galleryExportError;
}

/// Platform-agnostic photo persistence service:
/// - Android / iOS: persists JPEG files in app storage and exports to device Photos via `gal`.
/// - Web: keeps JPEG photos in session memory and downloads standard EXIF JPEGs via browser Blob.
class PhotoStorageService {
  const PhotoStorageService({
    this.processor = const PhotoProcessorService(),
  });

  final PhotoProcessorService processor;

  Future<SavePhotoOutcome> saveProcessedJpeg({
    required Uint8List jpegBytes,
    required bool exportToDeviceGallery,
  }) {
    return platform.saveProcessedJpegPlatform(
      jpegBytes: jpegBytes,
      exportToDeviceGallery: exportToDeviceGallery,
      processor: processor,
    );
  }

  Future<List<SavedPhoto>> loadSavedPhotos() {
    return platform.loadSavedPhotosPlatform(processor: processor);
  }

  Future<void> deletePhoto(SavedPhoto photo) {
    return platform.deletePhotoPlatform(photo);
  }

  /// Exports a previously saved photo (downloads JPEG on Web, saves to device gallery on mobile).
  Future<bool> exportPhoto(SavedPhoto photo) {
    return platform.exportPhotoPlatform(photo);
  }

  /// Builds the appropriate Flutter image widget for [photo] on the current platform.
  Widget buildPhotoImage(
    SavedPhoto photo, {
    BoxFit fit = BoxFit.cover,
    ImageErrorWidgetBuilder? errorBuilder,
  }) {
    return platform.buildPhotoImagePlatform(
      photo,
      fit: fit,
      errorBuilder: errorBuilder,
    );
  }
}
