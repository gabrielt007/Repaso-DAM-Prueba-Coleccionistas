import 'dart:js_interop';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../../models/saved_photo.dart';
import '../photo_processor_service.dart';
import '../photo_storage_service.dart';

final List<SavedPhoto> _sessionPhotos = <SavedPhoto>[];

void _triggerBrowserDownload(Uint8List jpegBytes, String fileName) {
  final blob = web.Blob(
    <JSAny>[jpegBytes.toJS].toJS,
    web.BlobPropertyBag(type: 'image/jpeg'),
  );
  final objectUrl = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = objectUrl
    ..download = fileName
    ..style.display = 'none';

  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(objectUrl);
}

Future<SavePhotoOutcome> saveProcessedJpegPlatform({
  required Uint8List jpegBytes,
  required bool exportToDeviceGallery,
  required PhotoProcessorService processor,
}) async {
  final now = DateTime.now();
  final stamp = DateFormat('yyyyMMdd_HHmmss_SSS').format(now);
  final fileName = 'FOTO_GPS_$stamp.jpg';
  final exif = processor.readMetadataFromBytes(jpegBytes);

  final photo = SavedPhoto(
    id: fileName,
    fileName: fileName,
    lastModified: now,
    fileSizeBytes: jpegBytes.lengthInBytes,
    exif: exif,
    bytes: jpegBytes,
  );

  _sessionPhotos.insert(0, photo);

  var exported = false;
  String? exportError;
  if (exportToDeviceGallery) {
    try {
      _triggerBrowserDownload(jpegBytes, fileName);
      exported = true;
    } catch (error) {
      exportError = error.toString();
    }
  }

  return SavePhotoOutcome(
    savedPhoto: photo,
    exportedToDeviceGallery: exported,
    galleryExportError: exportError,
  );
}

Future<List<SavedPhoto>> loadSavedPhotosPlatform({
  required PhotoProcessorService processor,
}) async {
  return List<SavedPhoto>.unmodifiable(_sessionPhotos);
}

Future<void> deletePhotoPlatform(SavedPhoto photo) async {
  _sessionPhotos.removeWhere((item) => item.id == photo.id);
}

Future<bool> exportPhotoPlatform(SavedPhoto photo) async {
  final bytes = photo.bytes;
  if (bytes == null) return false;
  _triggerBrowserDownload(bytes, photo.fileName);
  return true;
}

Widget buildPhotoImagePlatform(
  SavedPhoto photo, {
  BoxFit fit = BoxFit.cover,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  final bytes = photo.bytes;
  if (bytes == null) {
    return const Center(child: Icon(Icons.broken_image_outlined, size: 36));
  }
  return Image.memory(
    bytes,
    fit: fit,
    errorBuilder: errorBuilder,
  );
}
