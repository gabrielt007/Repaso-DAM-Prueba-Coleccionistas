import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/gps_metadata.dart';
import '../models/photo_effect.dart';
import '../models/saved_photo.dart';
import '../services/location_service.dart';
import '../services/photo_processor_service.dart';
import '../services/photo_storage_service.dart';
import '../widgets/effect_preview_wrapper.dart';
import '../widgets/effect_selector_bar.dart';

/// Result returned when the user saves a photo from [PhotoEditorScreen].
class PhotoEditorResult {
  const PhotoEditorResult({
    required this.savedPhoto,
    required this.effectiveCapturedAt,
    required this.gps,
  });

  final SavedPhoto savedPhoto;
  final DateTime effectiveCapturedAt;
  final GpsMetadata? gps;
}

/// Post-capture screen where the user can change/preview effects, review or refresh
/// GPS coordinates, add an optional note, and save the JPEG with embedded EXIF metadata.
class PhotoEditorScreen extends StatefulWidget {
  const PhotoEditorScreen({
    super.key,
    required this.sourceBytes,
    required this.initialEffect,
    required this.initialGps,
    required this.capturedAt,
    required this.locationService,
    required this.processorService,
    required this.storageService,
  });

  final Uint8List sourceBytes;
  final PhotoEffect initialEffect;
  final GpsMetadata? initialGps;
  final DateTime capturedAt;
  final LocationService locationService;
  final PhotoProcessorService processorService;
  final PhotoStorageService storageService;

  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  late PhotoEffect _selectedEffect;
  late DateTime _effectiveCapturedAt;
  GpsMetadata? _gps;
  bool _isRefreshingGps = false;
  bool _isSaving = false;
  bool _saveToDeviceGallery = true;
  String? _gpsMessage;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedEffect = widget.initialEffect;
    _effectiveCapturedAt = widget.capturedAt;
    _gps = widget.initialGps;
    if (_gps == null) {
      _refreshGps();
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _refreshGps() async {
    if (_isRefreshingGps) return;
    setState(() {
      _isRefreshingGps = true;
      _gpsMessage = null;
    });

    final result = await widget.locationService.getCurrentLocation();
    if (!mounted) return;

    setState(() {
      _isRefreshingGps = false;
      if (result.hasLocation) {
        _gps = result.gps;
        _effectiveCapturedAt = DateTime.now();
      } else {
        _gpsMessage = result.errorMessage ?? 'No se pudo obtener ubicación GPS.';
      }
    });
  }

  Future<void> _savePhoto() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final processedBytes = await widget.processorService
          .processAndEmbedMetadata(
            sourceBytes: widget.sourceBytes,
            effect: _selectedEffect,
            gps: _gps,
            note: _noteController.text,
            capturedAt: _effectiveCapturedAt,
          );

      final outcome = await widget.storageService.saveProcessedJpeg(
        jpegBytes: processedBytes,
        exportToDeviceGallery: _saveToDeviceGallery,
      );

      if (!mounted) return;

      final String message;
      if (kIsWeb) {
        if (_saveToDeviceGallery && outcome.exportedToDeviceGallery) {
          message = _gps != null
              ? 'Foto guardada y JPEG descargado con efecto y metadata GPS.'
              : 'Foto guardada y JPEG descargado con efecto (sin señal GPS).';
        } else {
          message = _gps != null
              ? 'Foto guardada en la galería de la sesión con metadata GPS.'
              : 'Foto guardada en la galería de la sesión (sin señal GPS).';
        }
      } else if (_saveToDeviceGallery && outcome.exportedToDeviceGallery) {
        message = _gps != null
            ? 'Foto guardada con efecto y metadata GPS en la app y en tu galería.'
            : 'Foto guardada con efecto en la app y en tu galería (sin señal GPS).';
      } else if (_saveToDeviceGallery && !outcome.exportedToDeviceGallery) {
        message =
            'Guardada en la app con metadata EXIF (no se pudo exportar a la galería del sistema).';
      } else {
        message = _gps != null
            ? 'Foto guardada en la app con metadata GPS.'
            : 'Foto guardada en la app (sin señal GPS).';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );

      Navigator.of(context).pop<PhotoEditorResult>(
        PhotoEditorResult(
          savedPhoto: outcome.savedPhoto,
          effectiveCapturedAt: _effectiveCapturedAt,
          gps: _gps,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al procesar la foto: $error'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar y guardar'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _savePhoto,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_alt, size: 18),
              label: Text(_isSaving ? 'Guardando...' : 'Guardar'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    color: Colors.black,
                    width: double.infinity,
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: Center(
                        child: EffectPreviewWrapper(
                          effect: _selectedEffect,
                          child: Image.memory(
                            widget.sourceBytes,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            EffectSelectorBar(
              selected: _selectedEffect,
              onSelected: (effect) => setState(() => _selectedEffect = effect),
            ),
            const SizedBox(height: 10),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _gps != null
                            ? Icons.location_on
                            : Icons.location_searching,
                        size: 20,
                        color: _gps != null
                            ? const Color(0xFF34D399)
                            : const Color(0xFFFBBF24),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _gps != null
                                  ? 'Metadata GPS lista para EXIF'
                                  : (_isRefreshingGps
                                        ? 'Capturando coordenadas GPS...'
                                        : 'Sin coordenadas GPS'),
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            if (_gps != null)
                              Text(
                                '${_gps!.formattedDecimal}'
                                '${_gps!.altitude != null ? ' • Alt: ${_gps!.altitude!.toStringAsFixed(1)}m' : ''}'
                                '${_gps!.accuracy != null ? ' • ±${_gps!.accuracy!.round()}m' : ''}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              )
                            else if (_gpsMessage != null)
                              Text(
                                _gpsMessage!,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.error),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualizar GPS',
                        onPressed: _isRefreshingGps ? null : _refreshGps,
                        icon: _isRefreshingGps
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.my_location),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteController,
                    maxLength: 80,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      isDense: true,
                      counterText: '',
                      hintText: 'Nota o etiqueta en metadata EXIF (opcional)',
                      prefixIcon: const Icon(Icons.edit_note, size: 20),
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.6,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      kIsWeb
                          ? 'Descargar archivo JPEG con metadata EXIF'
                          : 'Guardar también en galería del dispositivo',
                    ),
                    value: _saveToDeviceGallery,
                    onChanged: _isSaving
                        ? null
                        : (v) => setState(() => _saveToDeviceGallery = v),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}