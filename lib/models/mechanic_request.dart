import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:highway_help/models/job_request.dart';

class MechanicRequest {
  const MechanicRequest({
    required this.id,
    required this.problem,
    required this.vehicleType,
    required this.locationLabel,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
  });

  final String id;
  final String problem;
  final VehicleType vehicleType;
  final String locationLabel;
  final double latitude;
  final double longitude;
  final DateTime createdAt;

  factory MechanicRequest.fromFirestore(String id, Map<String, dynamic> data) {
    final location = data['location'];
    final vehicleName = data['vehicleType'];
    final vehicleType = VehicleType.values.where(
      (value) => value.name == vehicleName,
    );
    final createdAt = data['createdAt'];
    if (location is! GeoPoint ||
        vehicleType.isEmpty ||
        createdAt is! Timestamp ||
        data['status'] != 'requested' ||
        data['projectionVersion'] != 2) {
      throw const FormatException('Available request has invalid data.');
    }

    return MechanicRequest(
      id: id,
      problem: data['problem'] as String,
      vehicleType: vehicleType.first,
      locationLabel: approximateLocationLabel(location),
      latitude: location.latitude,
      longitude: location.longitude,
      createdAt: createdAt.toDate(),
    );
  }

  static GeoPoint coarseLocation(double latitude, double longitude) => GeoPoint(
    _coarseCoordinate(latitude, -90, 90),
    _coarseCoordinate(longitude, -180, 180),
  );

  static String approximateLocationLabel(GeoPoint location) =>
      'Approximate area: ${location.latitude.toStringAsFixed(2)}, '
      '${location.longitude.toStringAsFixed(2)}';

  static double _coarseCoordinate(
    double exact,
    double minimum,
    double maximum,
  ) {
    final rounded = (exact * 100).roundToDouble() / 100;
    if ((rounded - exact).abs() >= 0.001) return rounded;
    final adjacent = exact >= rounded ? rounded - 0.01 : rounded + 0.01;
    if (adjacent >= minimum && adjacent <= maximum) return adjacent;
    return exact >= rounded ? rounded + 0.01 : rounded - 0.01;
  }
}
