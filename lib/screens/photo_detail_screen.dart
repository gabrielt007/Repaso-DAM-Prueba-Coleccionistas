import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/saved_photo.dart';
import '../services/photo_storage_service.dart';

/// Displays a saved photo fullscreen with an EXIF metadata inspector sheet.
class PhotoDetailScreen extends StatelessWidget {
  const PhotoDetailScreen({
    super.key,
    required this.photo,
    required this.storageService,
    required this.onDelete,
  });

  final SavedPhoto photo;
  final PhotoStorageService storageService;
  final Future<void> Function(SavedPhoto photo) onDelete;

  Future<void> _exportPhoto(BuildContext context) async {
    try {
      final ok = await storageService.exportPhoto(photo);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? (kIsWeb
                      ? 'Descargando ${photo.fileName} con metadata EXIF GPS...'
                      : 'Fotografía exportada a la galería del dispositivo.')
                : 'No se pudo exportar la fotografía.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al exportar: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar fotografía'),
        content: const Text(
          'Esta acción eliminará la copia guardada dentro de la aplicación.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await onDelete(photo);
      if (context.mounted) {
        Navigator.of(context).pop(true);
      }
    }
  }

  void _copyCoordinates(BuildContext context) {
    final gps = photo.exif.gps;
    if (gps == null) return;
    Clipboard.setData(ClipboardData(text: gps.formattedDecimal));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Coordenadas copiadas: ${gps.formattedDecimal}'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showMetadataSheet(BuildContext context) {
    final exif = photo.exif;
    final gps = exif.gps;
    final scheme = Theme.of(context).colorScheme;
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm:ss');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Metadata EXIF incrustada',
                          style: Theme.of(sheetContext).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (gps != null)
                        TextButton.icon(
                          onPressed: () => _copyCoordinates(sheetContext),
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copiar GPS'),
                        ),
                    ],
                  ),
                  const Divider(height: 24),
                  if (gps != null) ...[
                    _MetadataTile(
                      icon: Icons.location_on_outlined,
                      label: 'Coordenadas decimales (EXIF GPS)',
                      value: gps.formattedDecimal,
                    ),
                    _MetadataTile(
                      icon: Icons.explore_outlined,
                      label: 'Coordenadas DMS (EXIF 2.3)',
                      value: gps.formattedDms,
                    ),
                    if (gps.altitude != null)
                      _MetadataTile(
                        icon: Icons.terrain_outlined,
                        label: 'Altitud',
                        value: '${gps.altitude!.toStringAsFixed(1)} m s.n.m.',
                      ),
                    if (gps.accuracy != null)
                      _MetadataTile(
                        icon: Icons.gps_fixed,
                        label: 'Precisión estimada',
                        value: '±${gps.accuracy!.toStringAsFixed(1)} metros',
                      ),
                    if (gps.timestampUtc != null)
                      _MetadataTile(
                        icon: Icons.schedule_outlined,
                        label: 'Marca de tiempo GPS (UTC)',
                        value: DateFormat(
                          'yyyy-MM-dd HH:mm:ss',
                        ).format(gps.timestampUtc!),
                      ),
                  ] else
                    const _MetadataTile(
                      icon: Icons.location_off_outlined,
                      label: 'Ubicación GPS',
                      value: 'Esta fotografía no contiene etiquetas GPS EXIF.',
                    ),
                  const Divider(height: 24),
                  _MetadataTile(
                    icon: Icons.auto_fix_high_outlined,
                    label: 'Efecto aplicado',
                    value: exif.effectLabel ?? 'Original',
                  ),
                  if (exif.note != null && exif.note!.isNotEmpty)
                    _MetadataTile(
                      icon: Icons.notes_outlined,
                      label: 'Nota EXIF',
                      value: exif.note!,
                    ),
                  _MetadataTile(
                    icon: Icons.calendar_today_outlined,
                    label: 'Fecha de captura (DateTimeOriginal)',
                    value:
                        exif.dateTimeOriginal ??
                        dateFmt.format(photo.lastModified),
                  ),
                  if (exif.width != null && exif.height != null)
                    _MetadataTile(
                      icon: Icons.aspect_ratio_outlined,
                      label: 'Resolución y tamaño',
                      value:
                          '${exif.width} × ${exif.height} px • ${photo.formattedSize}',
                    ),
                  _MetadataTile(
                    icon: Icons.memory_outlined,
                    label: 'Software EXIF',
                    value: exif.software ?? 'Desconocido',
                  ),
                  _MetadataTile(
                    icon: Icons.insert_drive_file_outlined,
                    label: 'Archivo',
                    value: photo.fileName,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final gps = photo.exif.gps;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.7),
        title: Text(
          photo.exif.effectLabel ?? 'Fotografía',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: kIsWeb ? 'Descargar JPEG' : 'Guardar en galería',
            onPressed: () => _exportPhoto(context),
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: 'Ver metadata EXIF',
            onPressed: () => _showMetadataSheet(context),
            icon: const Icon(Icons.info_outline),
          ),
          IconButton(
            tooltip: 'Eliminar',
            onPressed: () => _confirmDelete(context),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: storageService.buildPhotoImage(
                  photo,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: SafeArea(
              child: Material(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: () => _showMetadataSheet(context),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          gps != null ? Icons.location_on : Icons.location_off,
                          color: gps != null
                              ? const Color(0xFF34D399)
                              : Colors.white54,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                gps != null
                                    ? gps.formattedDecimal
                                    : 'Sin coordenadas GPS',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                'Toca para inspeccionar toda la metadata EXIF',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.keyboard_arrow_up,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataTile extends StatelessWidget {
  const _MetadataTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
