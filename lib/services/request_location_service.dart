import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

enum LocationFailureReason {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unavailable,
}

class RequestLocationException implements Exception {
  const RequestLocationException(this.reason, this.message);

  final LocationFailureReason reason;
  final String message;
}

class RequestLocation {
  const RequestLocation({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  String get label =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
}

abstract interface class RequestLocationProvider {
  Future<RequestLocation> getCurrentLocation();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

class GeolocatorRequestLocationProvider implements RequestLocationProvider {
  @override
  Future<RequestLocation> getCurrentLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const RequestLocationException(
          LocationFailureReason.serviceDisabled,
          'Turn on GPS/location to share your breakdown location.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw const RequestLocationException(
          LocationFailureReason.permissionDenied,
          'Location permission was denied. Allow it to request roadside help.',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        throw const RequestLocationException(
          LocationFailureReason.permissionDeniedForever,
          'Location permission is blocked. Allow it in app settings to continue.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return RequestLocation(
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } on RequestLocationException {
      rethrow;
    } on LocationServiceDisabledException {
      throw const RequestLocationException(
        LocationFailureReason.serviceDisabled,
        'Turn on GPS/location to share your breakdown location.',
      );
    } on PermissionDeniedException {
      throw const RequestLocationException(
        LocationFailureReason.permissionDenied,
        'Location permission was not granted.',
      );
    } on TimeoutException {
      throw const RequestLocationException(
        LocationFailureReason.timeout,
        'Could not get your location in time. Move to a clearer area and retry.',
      );
    } on PlatformException {
      throw const RequestLocationException(
        LocationFailureReason.unavailable,
        'Location is unavailable right now. Check GPS and retry.',
      );
    }
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
