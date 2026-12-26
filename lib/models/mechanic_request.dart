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
        createdAt is! Timestamp) {
      throw const FormatException('Available request has invalid data.');
    }

    return MechanicRequest(
      id: id,
      problem: data['problem'] as String,
      vehicleType: vehicleType.first,
      locationLabel: data['locationLabel'] as String,
      latitude: location.latitude,
      longitude: location.longitude,
      createdAt: createdAt.toDate(),
    );
  }
}
