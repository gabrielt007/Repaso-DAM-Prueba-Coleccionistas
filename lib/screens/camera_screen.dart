import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/gps_metadata.dart';
import '../models/lugar_quito.dart';
import '../models/photo_effect.dart';
import '../models/saved_photo.dart';
import '../models/visita_registrada.dart';
import '../providers/collection_provider.dart';
import '../providers/places_catalog_provider.dart';
import '../services/location_service.dart';
import '../services/photo_processor_service.dart';
import '../services/photo_storage_service.dart';
import '../services/visits_repository.dart';
import '../widgets/effect_preview_wrapper.dart';
import '../widgets/effect_selector_bar.dart';
import '../widgets/gps_status_pill.dart';

import 'photo_editor_screen.dart';

/// Live camera screen with real-time filter preview, continuous GPS HUD,
/// flash/lens controls, and gallery import fallback.
class CameraScreen extends StatefulWidget {
  const CameraScreen({
    super.key,
    required this.locationService,
    required this.processorService,
    required this.storageService,
    required this.latestPhoto,
    required this.onPhotoSaved,
    required this.onOpenGallery,
  });

  final LocationService locationService;
  final PhotoProcessorService processorService;
  final PhotoStorageService storageService;
  final SavedPhoto? latestPhoto;
  final ValueChanged<SavedPhoto> onPhotoSaved;
  final VoidCallback onOpenGallery;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  FlashMode _flashMode = kIsWeb ? FlashMode.off : FlashMode.auto;
  PhotoEffect _selectedEffect = PhotoEffect.original;

  bool _isInitializingCamera = true;
  bool _isCapturing = false;
  String? _cameraError;

  GpsMetadata? _latestGps;
  LocationAccessStatus? _gpsStatus;
  bool _isAcquiringGps = true;
  StreamSubscription<GpsMetadata>? _gpsSubscription;

  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    _initGpsTracking();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gpsSubscription?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      controller.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed) {
      if (_cameras.isNotEmpty) {
        _startCameraController(_cameras[_selectedCameraIndex]);
      }
      _initGpsTracking();
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _isInitializingCamera = true;
      _cameraError = null;
    });

    try {
      final cameras = await availableCameras();
      if (!mounted) return;

      if (cameras.isEmpty) {
        setState(() {
          _cameras = const [];
          _isInitializingCamera = false;
          _cameraError =
              'No se detectó ninguna cámara disponible en este dispositivo.';
        });
        return;
      }

      final backIndex = cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      _cameras = cameras;
      _selectedCameraIndex = backIndex >= 0 ? backIndex : 0;
      await _startCameraController(_cameras[_selectedCameraIndex]);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _cameraError = 'No se pudo iniciar la cámara: $error';
      });
    }
  }

  Future<void> _startCameraController(CameraDescription description) async {
    final previous = _controller;
    _controller = null;
    await previous?.dispose();

    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await controller.initialize();
      if (!kIsWeb) {
        try {
          await controller.setFlashMode(_flashMode);
        } catch (_) {
          // Some lenses (e.g. front cameras) do not support flash modes.
        }
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _isInitializingCamera = false;
        _cameraError = null;
      });
    } catch (error) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _cameraError = 'Error al abrir la cámara: $error';
      });
    }
  }

  Future<void> _initGpsTracking() async {
    setState(() => _isAcquiringGps = true);
    final status = await widget.locationService.ensurePermission();
    if (!mounted) return;

    setState(() => _gpsStatus = status);

    if (status != LocationAccessStatus.granted) {
      setState(() => _isAcquiringGps = false);
      return;
    }

    await _gpsSubscription?.cancel();
    _gpsSubscription = widget.locationService.positionStream().listen(
      (gps) {
        if (!mounted) return;
        setState(() {
          _latestGps = gps;
          _isAcquiringGps = false;
        });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() => _isAcquiringGps = false);
      },
    );

    final initial = await widget.locationService.getCurrentLocation();
    if (!mounted) return;
    setState(() {
      if (initial.hasLocation) {
        _latestGps = initial.gps;
      }
      _gpsStatus = initial.status;
      _isAcquiringGps = false;
    });
  }

  Future<void> _handleGpsPillTap() async {
    if (kIsWeb &&
        (_gpsStatus == LocationAccessStatus.serviceDisabled ||
            _gpsStatus == LocationAccessStatus.deniedForever)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Habilita el permiso de ubicación en la barra de direcciones del navegador y toca de nuevo.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _initGpsTracking();
      return;
    }

    if (_gpsStatus == LocationAccessStatus.serviceDisabled) {
      await widget.locationService.openLocationSettings();
      return;
    }
    if (_gpsStatus == LocationAccessStatus.deniedForever) {
      await widget.locationService.openAppSettings();
      return;
    }
    await _initGpsTracking();
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final nextMode = switch (_flashMode) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.auto,
    };

    try {
      await controller.setFlashMode(nextMode);
      if (!mounted) return;
      setState(() => _flashMode = nextMode);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Esta cámara no soporta control de flash.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    setState(() {
      _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
      _isInitializingCamera = true;
    });
    await _startCameraController(_cameras[_selectedCameraIndex]);
  }

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }

    setState(() => _isCapturing = true);
    try {
      final capturedAt = DateTime.now();
      if (!kIsWeb) {
        try {
          await controller.setFlashMode(_flashMode);
        } catch (_) {
          // Ignore unsupported flash/torch mode during capture.
        }
      }
      final xFile = await controller.takePicture();
      final bytes = await xFile.readAsBytes();

      var gps = _latestGps;
      if (gps == null && _gpsStatus == LocationAccessStatus.granted) {
        final quickFix = await widget.locationService.getCurrentLocation();
        gps = quickFix.gps;
      }

      if (!mounted) return;
      await _openEditor(bytes, gps, capturedAt);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo tomar la foto: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 96,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      var gps = _latestGps;
      if (gps == null) {
        final fix = await widget.locationService.getCurrentLocation();
        gps = fix.gps;
      }

      if (!mounted) return;
      await _openEditor(bytes, gps, DateTime.now());
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo importar la imagen: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openEditor(
    Uint8List bytes,
    GpsMetadata? gps,
    DateTime capturedAt,
  ) async {
    final editorResult = await Navigator.of(context).push<PhotoEditorResult>(
      MaterialPageRoute(
        builder: (_) => PhotoEditorScreen(
          sourceBytes: bytes,
          initialEffect: _selectedEffect,
          initialGps: gps,
          capturedAt: capturedAt,
          locationService: widget.locationService,
          processorService: widget.processorService,
          storageService: widget.storageService,
        ),
      ),
    );

    if (editorResult != null && mounted) {
      final saved = editorResult.savedPhoto;
      final effectiveCapturedAt = editorResult.effectiveCapturedAt;
      widget.onPhotoSaved(saved);
      try {
        final collection = context.read<CollectionProvider>();
        final effectiveGps = saved.exif.gps ?? editorResult.gps;
        final VisitaRegistrada? visit;
        if (effectiveGps == null) {
          final catalog = context.read<PlacesCatalogProvider>();
          var places = catalog.activePlaces;
          if (places.isEmpty) {
            await catalog.load();
            places = catalog.activePlaces;
          }
          if (!mounted) return;
          if (places.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'La foto se guardó, pero no hay lugares activos para asociar la visita.',
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }
          final selectedPlace = await _selectPlaceWithoutGps(places);
          if (!mounted || selectedPlace == null) return;
          visit = await collection.registerVisit(
            place: selectedPlace,
            capturedAt: effectiveCapturedAt,
            gps: null,
            photo: saved,
          );
        } else {
          visit = await collection.registerNearestVisit(
            capturedAt: effectiveCapturedAt,
            gps: effectiveGps,
            photo: saved,
          );
        }
        if (!mounted || visit == null) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _visitMessage(visit, collection.placeName(visit.lugarId)),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } on VisitsRepositoryException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('La foto se guardó, pero ${error.message}'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<LugarQuito?> _selectPlaceWithoutGps(List<LugarQuito> places) {
    return showDialog<LugarQuito>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Qué lugar visitaste?'),
        content: SizedBox(
          width: 360,
          height: 320,
          child: ListView.builder(
            itemCount: places.length,
            itemBuilder: (context, index) {
              final place = places[index];
              return ListTile(
                title: Text(place.nombre),
                subtitle: Text('${place.zona} · ${place.categoria}'),
                onTap: () => Navigator.of(dialogContext).pop(place),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  String _visitMessage(VisitaRegistrada visit, String placeName) {
    switch (visit.estado) {
      case EstadoVerificacionVisita.coleccionado:
        return 'Coleccionaste $placeName.';
      case EstadoVerificacionVisita.fueraDeRango:
        return 'Estás a aproximadamente '
            '${visit.distanciaMetros?.round() ?? '?'} m de $placeName.';
      case EstadoVerificacionVisita.pendienteGps:
        return 'Visita de $placeName pendiente: falta GPS.';
      case EstadoVerificacionVisita.pendientePrecision:
        return 'Visita de $placeName pendiente: precisión GPS insuficiente.';
      case EstadoVerificacionVisita.pendienteAntiguedad:
        return 'Visita de $placeName pendiente: lectura GPS antigua.';
    }
  }

  IconData get _flashIcon => switch (_flashMode) {
    FlashMode.always => Icons.flash_on,
    FlashMode.off => Icons.flash_off,
    _ => Icons.flash_auto,
  };

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final hasCamera = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (hasCamera)
            Center(
              child: EffectPreviewWrapper(
                effect: _selectedEffect,
                child: CameraPreview(controller),
              ),
            )
          else if (_isInitializingCamera)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text(
                    'Iniciando cámara...',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            )
          else
            _CameraUnavailableView(
              message:
                  _cameraError ??
                  'La cámara no está disponible en este momento.',
              onRetry: _initCamera,
              onImportGallery: _pickFromGallery,
            ),

          // Top overlay HUD: Flash + Live GPS Pill + Switch Camera
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    _HudIconButton(
                      icon: _flashIcon,
                      tooltip: kIsWeb
                          ? 'Flash no disponible en navegador'
                          : 'Modo de flash',
                      onPressed: (hasCamera && !kIsWeb) ? _toggleFlash : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Center(
                        child: GpsStatusPill(
                          gps: _latestGps,
                          isLoading: _isAcquiringGps,
                          status: _gpsStatus,
                          onTap: _handleGpsPillTap,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _HudIconButton(
                      icon: Icons.cameraswitch_outlined,
                      tooltip: 'Cambiar cámara',
                      onPressed: _cameras.length > 1 ? _switchCamera : null,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom controls: Live Effect Selector + Capture Row
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.only(top: 14, bottom: 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75),
                    Colors.black.withValues(alpha: 0.92),
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EffectSelectorBar(
                    selected: _selectedEffect,
                    onSelected: (effect) =>
                        setState(() => _selectedEffect = effect),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _HudIconButton(
                          icon: Icons.add_photo_alternate_outlined,
                          tooltip: 'Importar imagen y etiquetar con GPS',
                          size: 48,
                          onPressed: _pickFromGallery,
                        ),
                        GestureDetector(
                          onTap: hasCamera && !_isCapturing
                              ? _capturePhoto
                              : null,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: 76,
                            height: 76,
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: hasCamera
                                    ? Colors.white
                                    : Colors.white30,
                                width: 4,
                              ),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _isCapturing
                                    ? Colors.white54
                                    : (hasCamera
                                          ? Colors.white
                                          : Colors.white24),
                              ),
                              child: _isCapturing
                                  ? const Padding(
                                      padding: EdgeInsets.all(18),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.black,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: widget.onOpenGallery,
                          child: Container(
                            width: 48,
                            height: 48,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.4),
                                width: 1.5,
                              ),
                            ),
                            child: widget.latestPhoto != null
                                ? widget.storageService.buildPhotoImage(
                                    widget.latestPhoto!,
                                    fit: BoxFit.cover,
                                  )
                                : const Icon(
                                    Icons.photo_library_outlined,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HudIconButton extends StatelessWidget {
  const _HudIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 42,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              color: onPressed != null ? Colors.white : Colors.white38,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraUnavailableView extends StatelessWidget {
  const _CameraUnavailableView({
    required this.message,
    required this.onRetry,
    required this.onImportGallery,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onImportGallery;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.no_photography_outlined,
              color: Colors.white54,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 15),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
                FilledButton.icon(
                  onPressed: onImportGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Elegir foto y etiquetar GPS'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}