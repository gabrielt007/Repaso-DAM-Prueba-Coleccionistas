import 'package:material_ui/material_ui.dart';

import '../models/saved_photo.dart';
import '../services/location_service.dart';
import '../services/photo_processor_service.dart';
import '../services/photo_storage_service.dart';
import 'camera_screen.dart';
import 'collection_screen.dart';
import 'gallery_screen.dart';

/// Main application shell switching between live Camera, EXIF GPS Gallery, and Collection.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.locationService = const LocationService(),
    this.processorService = const PhotoProcessorService(),
    this.storageService = const PhotoStorageService(),
  });

  final LocationService locationService;
  final PhotoProcessorService processorService;
  final PhotoStorageService storageService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  List<SavedPhoto> _photos = const [];
  bool _isLoadingGallery = true;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    setState(() => _isLoadingGallery = true);
    final loaded = await widget.storageService.loadSavedPhotos();
    if (!mounted) return;
    setState(() {
      _photos = loaded;
      _isLoadingGallery = false;
    });
  }

  void _handlePhotoSaved(SavedPhoto saved) {
    setState(() {
      _photos = [saved, ..._photos];
    });
  }

  Future<void> _handleDeletePhoto(SavedPhoto photo) async {
    await widget.storageService.deletePhoto(photo);
    if (!mounted) return;
    setState(() {
      _photos = _photos.where((item) => item.id != photo.id).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          CameraScreen(
            locationService: widget.locationService,
            processorService: widget.processorService,
            storageService: widget.storageService,
            latestPhoto: _photos.isNotEmpty ? _photos.first : null,
            onPhotoSaved: _handlePhotoSaved,
            onOpenGallery: () => setState(() => _selectedIndex = 1),
          ),
          GalleryScreen(
            photos: _photos,
            isLoading: _isLoadingGallery,
            storageService: widget.storageService,
            onRefresh: _loadPhotos,
            onDeletePhoto: _handleDeletePhoto,
            onGoToCamera: () => setState(() => _selectedIndex = 0),
          ),
          CollectionScreen(
            onGoToCamera: () => setState(() => _selectedIndex = 0),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
          if (index == 1) {
            _loadPhotos();
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.camera_alt_outlined),
            selectedIcon: Icon(Icons.camera_alt),
            label: 'Cámara',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _photos.isNotEmpty,
              label: Text('${_photos.length}'),
              child: const Icon(Icons.photo_library_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: _photos.isNotEmpty,
              label: Text('${_photos.length}'),
              child: const Icon(Icons.photo_library),
            ),
            label: 'Galería',
          ),
          const NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            selectedIcon: Icon(Icons.emoji_events),
            label: 'Colección',
          ),
        ],
      ),
    );
  }
}