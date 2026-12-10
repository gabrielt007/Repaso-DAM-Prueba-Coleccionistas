import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/saved_photo.dart';
import 'photo_processor_service.dart';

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

/// Manages persisting processed JPEG photos locally and exporting them to the device gallery.
class PhotoStorageService {
  const PhotoStorageService({
    this.processor = const PhotoProcessorService(),
  });

  final PhotoProcessorService processor;

  static const String _albumName = 'FotosYGps';

  Future<Directory> _getPhotosDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final photosDir = Directory(p.join(appDir.path, 'fotosygps_photos'));
    if (!await photosDir.exists()) {
      await photosDir.create(recursive: true);
    }
    return photosDir;
  }

  Future<SavePhotoOutcome> saveProcessedJpeg({
    required Uint8List jpegBytes,
    required bool exportToDeviceGallery,
  }) async {
    final dir = await _getPhotosDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now());
    final fileName = 'FOTO_GPS_$stamp.jpg';
    final file = File(p.join(dir.path, fileName));

    await file.writeAsBytes(jpegBytes, flush: true);

    var exported = false;
    String? exportError;

    if (exportToDeviceGallery) {
      try {
        final hasAccess = await Gal.hasAccess(toAlbum: true);
        if (!hasAccess) {
          await Gal.requestAccess(toAlbum: true);
        }
        await Gal.putImage(file.path, album: _albumName);
        exported = true;
      } catch (error) {
        exportError = error.toString();
      }
    }

    final stat = await file.stat();
    final exif = processor.readMetadataFromBytes(jpegBytes);

    return SavePhotoOutcome(
      savedPhoto: SavedPhoto(
        file: file,
        fileName: fileName,
        lastModified: stat.modified,
        fileSizeBytes: stat.size,
        exif: exif,
      ),
      exportedToDeviceGallery: exported,
      galleryExportError: exportError,
    );
  }

  Future<List<SavedPhoto>> loadSavedPhotos() async {
    final dir = await _getPhotosDirectory();
    if (!await dir.exists()) return const [];

    final entities = await dir.list().toList();
    final jpegFiles = entities
        .whereType<File>()
        .where((f) {
          final ext = p.extension(f.path).toLowerCase();
          return ext == '.jpg' || ext == '.jpeg';
        })
        .toList();

    final photos = <SavedPhoto>[];
    for (final file in jpegFiles) {
      try {
        final stat = await file.stat();
        final exif = await processor.readMetadataFromFile(file);
        photos.add(
          SavedPhoto(
            file: file,
            fileName: p.basename(file.path),
            lastModified: stat.modified,
            fileSizeBytes: stat.size,
            exif: exif,
          ),
        );
      } catch (_) {
        // Skip unreadable/corrupted files cleanly.
      }
    }

    photos.sort((a, b) => b.lastModified.compareTo(a.lastModified));
    return photos;
  }

  Future<void> deletePhoto(SavedPhoto photo) async {
    if (await photo.file.exists()) {
      await photo.file.delete();
    }
  }
}
