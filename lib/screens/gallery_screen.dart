import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/saved_photo.dart';
import '../services/photo_storage_service.dart';
import 'photo_detail_screen.dart';

/// Displays all photos captured by the app with their embedded EXIF GPS & effect badges.
class GalleryScreen extends StatelessWidget {
  const GalleryScreen({
    super.key,
    required this.photos,
    required this.isLoading,
    required this.storageService,
    required this.onRefresh,
    required this.onDeletePhoto,
    required this.onGoToCamera,
  });

  final List<SavedPhoto> photos;
  final bool isLoading;
  final PhotoStorageService storageService;
  final Future<void> Function() onRefresh;
  final Future<void> Function(SavedPhoto photo) onDeletePhoto;
  final VoidCallback onGoToCamera;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Galería con GPS'),
        actions: [
          IconButton(
            tooltip: 'Actualizar galería',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: isLoading && photos.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : photos.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.photo_library_outlined,
                          size: 64,
                          color: scheme.primary.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Aún no has guardado fotos',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Toma una fotografía, elige un efecto y guarda las coordenadas GPS incrustadas en su metadata EXIF.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: onGoToCamera,
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Ir a la cámara'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: onRefresh,
                  child: GridView.builder(
                    padding: const EdgeInsets.all(14),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.76,
                        ),
                    itemCount: photos.length,
                    itemBuilder: (context, index) {
                      final photo = photos[index];
                      return _PhotoCard(
                        photo: photo,
                        storageService: storageService,
                        onTap: () async {
                          final deleted = await Navigator.of(context)
                              .push<bool>(
                                MaterialPageRoute(
                                  builder: (_) => PhotoDetailScreen(
                                    photo: photo,
                                    storageService: storageService,
                                    onDelete: onDeletePhoto,
                                  ),
                                ),
                              );
                          if (deleted == true) {
                            await onRefresh();
                          }
                        },
                      );
                    },
                  ),
                ),
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    required this.photo,
    required this.storageService,
    required this.onTap,
  });

  final SavedPhoto photo;
  final PhotoStorageService storageService;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final gps = photo.exif.gps;
    final dateFmt = DateFormat('dd/MM HH:mm');

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            storageService.buildPhotoImage(
              photo,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                color: scheme.surfaceContainerHighest,
                child: const Icon(Icons.broken_image_outlined, size: 36),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  photo.exif.effectLabel ?? 'Original',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 24, 10, 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          gps != null ? Icons.location_on : Icons.location_off,
                          size: 14,
                          color: gps != null
                              ? const Color(0xFF34D399)
                              : Colors.white54,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            gps != null
                                ? '${gps.latitude.toStringAsFixed(4)}, ${gps.longitude.toStringAsFixed(4)}'
                                : 'Sin GPS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateFmt.format(photo.lastModified),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
