import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../models/gps_metadata.dart';

enum LocationAccessStatus {
  granted,
  serviceDisabled,
  denied,
  deniedForever,
}

class LocationResult {
  const LocationResult({
    required this.status,
    this.gps,
    this.errorMessage,
  });

  final LocationAccessStatus status;
  final GpsMetadata? gps;
  final String? errorMessage;

  bool get hasLocation => gps != null;
}

/// Manages GPS permissions, real-time location tracking, and on-demand high-accuracy fixes.
class LocationService {
  const LocationService();

  Future<LocationAccessStatus> ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationAccessStatus.serviceDisabled;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      return LocationAccessStatus.denied;
    }
    if (permission == LocationPermission.deniedForever) {
      return LocationAccessStatus.deniedForever;
    }

    return LocationAccessStatus.granted;
  }

  Future<LocationResult> getCurrentLocation() async {
    final status = await ensurePermission();
    if (status != LocationAccessStatus.granted) {
      return LocationResult(
        status: status,
        errorMessage: _statusMessage(status),
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return LocationResult(
        status: LocationAccessStatus.granted,
        gps: _toMetadata(position),
      );
    } catch (error) {
      // Fallback to last known position when indoors or waiting for satellite lock
      // (not supported on Flutter Web).
      if (!kIsWeb) {
        try {
          final lastKnown = await Geolocator.getLastKnownPosition();
          if (lastKnown != null) {
            return LocationResult(
              status: LocationAccessStatus.granted,
              gps: _toMetadata(lastKnown),
            );
          }
        } catch (_) {}
      }

      return LocationResult(
        status: LocationAccessStatus.granted,
        errorMessage: 'No se pudo obtener la señal GPS ($error).',
      );
    }
  }

  Stream<GpsMetadata> positionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 2,
      ),
    ).map(_toMetadata);
  }

  Future<bool> openLocationSettings() async {
    if (kIsWeb) return false;
    return Geolocator.openLocationSettings();
  }

  Future<bool> openAppSettings() async {
    if (kIsWeb) return false;
    return Geolocator.openAppSettings();
  }

  GpsMetadata _toMetadata(Position position) {
    return GpsMetadata(
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      accuracy: position.accuracy,
      timestampUtc: position.timestamp.toUtc(),
    );
  }

  String _statusMessage(LocationAccessStatus status) {
    switch (status) {
      case LocationAccessStatus.granted:
        return '';
      case LocationAccessStatus.serviceDisabled:
        return 'El GPS del dispositivo está desactivado.';
      case LocationAccessStatus.denied:
        return 'Permiso de ubicación denegado.';
      case LocationAccessStatus.deniedForever:
        return 'Permiso de ubicación bloqueado. Actívalo en Ajustes.';
    }
  }
}
