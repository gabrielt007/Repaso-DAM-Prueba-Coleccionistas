import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/lugar_quito.dart';
import '../models/visita_registrada.dart';
import '../providers/collection_provider.dart';
import '../providers/places_catalog_provider.dart';
import '../services/places_catalog_repository.dart';

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key, required this.onGoToCamera});

  final VoidCallback onGoToCamera;

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  String _selectedZone = 'Todas';
  bool _onlyUncollected = false;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<PlacesCatalogProvider>();
    final collection = context.watch<CollectionProvider>();
    final scheme = Theme.of(context).colorScheme;

    final zones = <String>{
      'Todas',
      ...catalog.activePlaces.map((p) => p.zona),
      ...collection.progressByZone.keys,
    }.toList();

    final filteredPlaces = catalog.activePlaces.where((place) {
      if (_selectedZone != 'Todas' && place.zona != _selectedZone) {
        return false;
      }
      if (_onlyUncollected &&
          collection.collectedPlaceIds.contains(place.id)) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Colección Quito'),
        actions: [
          IconButton(
            tooltip: 'Refrescar catálogo',
            onPressed: catalog.isRefreshing
                ? null
                : () => context.read<PlacesCatalogProvider>().refresh(),
            icon: catalog.isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            context.read<PlacesCatalogProvider>().refresh(),
            context.read<CollectionProvider>().load(),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _CatalogMetaBar(
              origin: catalog.origin,
              updatedAt: catalog.updatedAt,
              isLoading: catalog.isLoading,
              isRefreshing: catalog.isRefreshing,
            ),
            if (catalog.error != null) ...[
              const SizedBox(height: 10),
              _MessageBanner(
                icon: Icons.warning_amber_rounded,
                color: scheme.tertiaryContainer,
                onColor: scheme.onTertiaryContainer,
                text: catalog.error!.message,
              ),
            ],
            if (collection.error != null) ...[
              const SizedBox(height: 10),
              _MessageBanner(
                icon: Icons.error_outline,
                color: scheme.errorContainer,
                onColor: scheme.onErrorContainer,
                text: collection.error!.message,
              ),
            ],
            const SizedBox(height: 14),
            _OverallProgressCard(
              progress: collection.overallProgress,
              totalVisits: collection.visits.length,
              onGoToCamera: widget.onGoToCamera,
            ),
            if (collection.progressByZone.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Progreso por zona',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ...collection.progressByZone.entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ZoneProgressTile(
                    zone: entry.key,
                    progress: entry.value,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Catálogo (${filteredPlaces.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilterChip(
                  label: const Text('Pendientes'),
                  selected: _onlyUncollected,
                  onSelected: (value) =>
                      setState(() => _onlyUncollected = value),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: zones.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final zone = zones[index];
                  final selected = zone == _selectedZone;
                  return ChoiceChip(
                    label: Text(zone),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedZone = zone),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            if (catalog.isLoading && catalog.activePlaces.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (filteredPlaces.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No hay lugares que coincidan con el filtro actual.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              ...filteredPlaces.map((place) {
                final isCollected = collection.collectedPlaceIds.contains(
                  place.id,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PlaceTile(
                    place: place,
                    isCollected: isCollected,
                  ),
                );
              }),
            const SizedBox(height: 18),
            Text(
              'Historial de recuerdos (${collection.visits.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (collection.isLoading && collection.visits.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (collection.visits.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Aún no has registrado visitas. Toma una foto con GPS o elige un lugar desde la cámara.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              ...collection.visits.map(
                (visit) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _VisitHistoryTile(
                    visit: visit,
                    placeName: collection.placeName(visit.lugarId),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CatalogMetaBar extends StatelessWidget {
  const _CatalogMetaBar({
    required this.origin,
    required this.updatedAt,
    required this.isLoading,
    required this.isRefreshing,
  });

  final CatalogOrigin? origin;
  final DateTime? updatedAt;
  final bool isLoading;
  final bool isRefreshing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final originLabel = switch (origin) {
      CatalogOrigin.asset => 'Catálogo inicial',
      CatalogOrigin.cache => 'Caché local',
      CatalogOrigin.remote => 'Actualizado (OSM)',
      null => 'Sin origen',
    };
    final dateText = updatedAt != null
        ? ' • ${DateFormat('dd/MM HH:mm').format(updatedAt!.toLocal())}'
        : '';
    final statusText = isRefreshing
        ? 'Sincronizando con Overpass...'
        : (isLoading ? 'Cargando catálogo...' : '$originLabel$dateText');

    return Row(
      children: [
        Icon(Icons.cloud_done_outlined, size: 16, color: scheme.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            statusText,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner({
    required this.icon,
    required this.color,
    required this.onColor,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final Color onColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: onColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: onColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverallProgressCard extends StatelessWidget {
  const _OverallProgressCard({
    required this.progress,
    required this.totalVisits,
    required this.onGoToCamera,
  });

  final CollectionProgress progress;
  final int totalVisits;
  final VoidCallback onGoToCamera;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = (progress.fraction * 100).round();

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Progreso general',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${progress.collected} de ${progress.total} lugares activos ($percent%) • $totalVisits visitas',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: onGoToCamera,
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('Explorar'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress.fraction.clamp(0.0, 1.0),
                minHeight: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoneProgressTile extends StatelessWidget {
  const _ZoneProgressTile({required this.zone, required this.progress});

  final String zone;
  final CollectionProgress progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    zone,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${progress.collected}/${progress.total}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress.fraction.clamp(0.0, 1.0),
                minHeight: 6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({required this.place, required this.isCollected});

  final LugarQuito place;
  final bool isCollected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Icon(
          isCollected ? Icons.verified : Icons.place_outlined,
          color: isCollected ? const Color(0xFF34D399) : scheme.onSurfaceVariant,
        ),
        title: Text(
          place.nombre,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${place.zona} • ${place.categoria} • radio ${place.radioMetros.round()} m',
        ),
        trailing: Text(
          isCollected ? 'Coleccionado' : 'Pendiente',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isCollected
                ? const Color(0xFF34D399)
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _VisitHistoryTile extends StatelessWidget {
  const _VisitHistoryTile({required this.visit, required this.placeName});

  final VisitaRegistrada visit;
  final String placeName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final (statusLabel, statusColor, statusIcon) = switch (visit.estado) {
      EstadoVerificacionVisita.coleccionado => (
        'Coleccionado',
        const Color(0xFF34D399),
        Icons.check_circle_outline,
      ),
      EstadoVerificacionVisita.fueraDeRango => (
        'Fuera de rango',
        const Color(0xFFFBBF24),
        Icons.near_me_disabled_outlined,
      ),
      EstadoVerificacionVisita.pendienteGps => (
        'Pendiente GPS',
        scheme.onSurfaceVariant,
        Icons.location_off_outlined,
      ),
      EstadoVerificacionVisita.pendientePrecision => (
        'Precisión baja',
        const Color(0xFFFBBF24),
        Icons.gps_not_fixed,
      ),
      EstadoVerificacionVisita.pendienteAntiguedad => (
        'GPS antiguo',
        const Color(0xFFFBBF24),
        Icons.schedule_outlined,
      ),
    };

    final distanceText = visit.distanciaMetros != null
        ? ' • ~${visit.distanciaMetros!.round()} m'
        : '';

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Icon(statusIcon, color: statusColor),
        title: Text(
          placeName,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text('${dateFmt.format(visit.fecha.toLocal())}$distanceText'),
        trailing: Text(
          statusLabel,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: statusColor,
          ),
        ),
      ),
    );
  }
}