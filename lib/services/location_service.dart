// CivilHand Location Service & Verification Helper
// Enforces mandatory device GPS availability on startup for customers and laborers

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

enum LocationFetchStatus {
  success,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  approximateOnly,
  unavailable,
}

class LocationFetchResult {
  final LocationFetchStatus status;
  final Position? position;

  const LocationFetchResult({
    required this.status,
    this.position,
  });

  bool get isSuccess =>
      status == LocationFetchStatus.success && position != null;
}

class LocationService {
  /// Checks if device GPS / location services are active
  static Future<bool> isLocationServiceEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return kIsWeb;
    }
  }

  /// Checks location permission status
  static Future<LocationPermission> checkPermission() async {
    try {
      return await Geolocator.checkPermission();
    } catch (_) {
      return kIsWeb ? LocationPermission.always : LocationPermission.denied;
    }
  }

  /// Requests permission from user
  static Future<LocationPermission> requestPermission() async {
    try {
      return await Geolocator.requestPermission();
    } catch (_) {
      return kIsWeb ? LocationPermission.always : LocationPermission.denied;
    }
  }

  /// Opens the device system location settings page
  static Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  /// Opens app-level permission settings
  static Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  /// Requests location permission, checks GPS + precise accuracy, and fetches current GPS coordinates.
  static Future<LocationFetchResult> requestPreciseCurrentPosition({
    bool allowApproximate = false,
  }) async {
    try {
      LocationPermission permission = await checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        permission = await requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationFetchResult(
          status: LocationFetchStatus.permissionDeniedForever,
        );
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        return const LocationFetchResult(
          status: LocationFetchStatus.permissionDenied,
        );
      }

      final isEnabled = await isLocationServiceEnabled();
      if (!isEnabled) {
        return const LocationFetchResult(
          status: LocationFetchStatus.serviceDisabled,
        );
      }

      if (!kIsWeb && !allowApproximate) {
        try {
          var accuracy = await Geolocator.getLocationAccuracy();
          if (accuracy == LocationAccuracyStatus.reduced) {
            await requestPermission();
            accuracy = await Geolocator.getLocationAccuracy();
            if (accuracy == LocationAccuracyStatus.reduced) {
              return const LocationFetchResult(
                status: LocationFetchStatus.approximateOnly,
              );
            }
          }
        } catch (_) {
          // Some older platforms/emulators do not report getLocationAccuracy
        }
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            timeLimit: Duration(seconds: 15),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }

      if (pos == null) {
        return const LocationFetchResult(
          status: LocationFetchStatus.unavailable,
        );
      }

      return LocationFetchResult(
        status: LocationFetchStatus.success,
        position: pos,
      );
    } catch (_) {
      return const LocationFetchResult(
        status: LocationFetchStatus.unavailable,
      );
    }
  }

  /// Returns current position if available
  static Future<Position?> getCurrentPosition() async {
    final res = await requestPreciseCurrentPosition(allowApproximate: true);
    return res.position;
  }

  /// Reverse geocodes coordinates into a human-readable address when network is available.
  static Future<String?> getAddressFromCoordinates(
    double latitude,
    double longitude,
  ) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$latitude&lon=$longitude',
      );
      final res = await http
          .get(uri, headers: {'User-Agent': 'CivilConnect/1.0'})
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final display = (json['display_name'] ?? '').toString().trim();
        if (display.isNotEmpty) return display;
      }
    } catch (_) {}
    return null;
  }
}
