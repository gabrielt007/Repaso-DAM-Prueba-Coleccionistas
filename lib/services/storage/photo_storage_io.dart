import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/saved_photo.dart';
import '../photo_processor_service.dart';
import '../photo_storage_service.dart';

const String _albumName = 'FotosYGps';

Future<Directory> _getPhotosDirectory() async {
  final appDir = await getApplicationDocumentsDirectory();
  final photosDir = Directory(p.join(appDir.path, 'fotosygps_photos'));
  if (!await photosDir.exists()) {
    await photosDir.create(recursive: true);
  }
  return photosDir;
}

Future<SavePhotoOutcome> saveProcessedJpegPlatform({
  required Uint8List jpegBytes,
  required bool exportToDeviceGallery,
  required PhotoProcessorService processor,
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
      id: file.path,
      filePath: file.path,
      fileName: fileName,
      lastModified: stat.modified,
      fileSizeBytes: stat.size,
      exif: exif,
    ),
    exportedToDeviceGallery: exported,
    galleryExportError: exportError,
  );
}

Future<List<SavedPhoto>> loadSavedPhotosPlatform({
  required PhotoProcessorService processor,
}) async {
  final dir = await _getPhotosDirectory();
  if (!await dir.exists()) return const [];

  final entities = await dir.list().toList();
  final jpegFiles = entities.whereType<File>().where((f) {
    final ext = p.extension(f.path).toLowerCase();
    return ext == '.jpg' || ext == '.jpeg';
  }).toList();

  final photos = <SavedPhoto>[];
  for (final file in jpegFiles) {
    try {
      final stat = await file.stat();
      final bytes = await file.readAsBytes();
      final exif = processor.readMetadataFromBytes(bytes);
      photos.add(
        SavedPhoto(
          id: file.path,
          filePath: file.path,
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

Future<void> deletePhotoPlatform(SavedPhoto photo) async {
  final path = photo.filePath;
  if (path == null) return;
  final file = File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

Future<bool> exportPhotoPlatform(SavedPhoto photo) async {
  final path = photo.filePath;
  if (path == null) return false;
  final hasAccess = await Gal.hasAccess(toAlbum: true);
  if (!hasAccess) {
    await Gal.requestAccess(toAlbum: true);
  }
  await Gal.putImage(path, album: _albumName);
  return true;
}

Widget buildPhotoImagePlatform(
  SavedPhoto photo, {
  BoxFit fit = BoxFit.cover,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  if (photo.bytes != null) {
    return Image.memory(
      photo.bytes!,
      fit: fit,
      errorBuilder: errorBuilder,
    );
  }
  if (photo.filePath != null) {
    return Image.file(
      File(photo.filePath!),
      fit: fit,
      errorBuilder: errorBuilder,
    );
  }
  return const Center(child: Icon(Icons.broken_image_outlined, size: 36));
}
