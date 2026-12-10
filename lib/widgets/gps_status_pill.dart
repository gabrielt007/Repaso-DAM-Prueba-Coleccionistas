import 'package:material_ui/material_ui.dart';

import '../models/gps_metadata.dart';
import '../services/location_service.dart';

/// Compact HUD pill showing live GPS lock status and coordinates.
class GpsStatusPill extends StatelessWidget {
  const GpsStatusPill({
    super.key,
    required this.gps,
    required this.isLoading,
    required this.status,
    required this.onTap,
  });

  final GpsMetadata? gps;
  final bool isLoading;
  final LocationAccessStatus? status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color indicatorColor;
    final String label;

    if (gps != null) {
      indicatorColor = const Color(0xFF34D399);
      final acc = gps!.accuracy != null
          ? ' (±${gps!.accuracy!.round()}m)'
          : '';
      label =
          '${gps!.latitude.toStringAsFixed(4)}, ${gps!.longitude.toStringAsFixed(4)}$acc';
    } else if (isLoading) {
      indicatorColor = const Color(0xFFFBBF24);
      label = 'Buscando GPS...';
    } else if (status == LocationAccessStatus.serviceDisabled) {
      indicatorColor = const Color(0xFFF87171);
      label = 'GPS apagado • Activar';
    } else if (status == LocationAccessStatus.denied ||
        status == LocationAccessStatus.deniedForever) {
      indicatorColor = const Color(0xFFF87171);
      label = 'Permiso GPS • Activar';
    } else {
      indicatorColor = const Color(0xFFFBBF24);
      label = 'Sin señal GPS • Reintentar';
    }

    return Material(
      color: Colors.black.withValues(alpha: 0.62),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: indicatorColor.withValues(alpha: 0.55),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLoading && gps == null)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: indicatorColor,
                  ),
                )
              else
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: indicatorColor,
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
