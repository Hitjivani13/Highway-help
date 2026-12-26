import 'package:cloud_firestore/cloud_firestore.dart';

enum JobStatus {
  requested,
  offered,
  accepted,
  arrived,
  working,
  completed,
  paid,
  cancelled,
}

enum VehicleType {
  bike('Bike'),
  car('Car'),
  truck('Truck');

  const VehicleType(this.label);

  final String label;
}

class JobRequest {
  const JobRequest({
    required this.id,
    required this.problem,
    required this.vehicleType,
    required this.locationLabel,
    required this.latitude,
    required this.longitude,
    required this.status,
    this.note,
    this.photoPath,
    this.createdAt,
    this.acceptedMechanicId,
    this.startCode,
  });

  final String id;
  final String problem;
  final VehicleType vehicleType;
  final String locationLabel;
  final double latitude;
  final double longitude;
  final JobStatus status;
  final String? note;
  final String? photoPath;
  final DateTime? createdAt;
  final String? acceptedMechanicId;
  final String? startCode;

  JobRequest withStartCode(String? code) => JobRequest(
    id: id,
    problem: problem,
    vehicleType: vehicleType,
    locationLabel: locationLabel,
    latitude: latitude,
    longitude: longitude,
    status: status,
    note: note,
    photoPath: photoPath,
    createdAt: createdAt,
    acceptedMechanicId: acceptedMechanicId,
    startCode: code,
  );

  factory JobRequest.fromFirestore(String id, Map<String, dynamic> data) {
    final location = data['location'];
    if (location is! GeoPoint) {
      throw const FormatException('Request has an invalid location.');
    }

    final statusName = data['status'];
    final vehicleName = data['vehicleType'];
    final status = JobStatus.values.where((value) => value.name == statusName);
    final vehicleType = VehicleType.values.where(
      (value) => value.name == vehicleName,
    );
    if (status.isEmpty || vehicleType.isEmpty) {
      throw const FormatException('Request has an invalid status or vehicle.');
    }

    return JobRequest(
      id: id,
      problem: data['problem'] as String,
      vehicleType: vehicleType.first,
      locationLabel: data['locationLabel'] as String,
      latitude: location.latitude,
      longitude: location.longitude,
      status: status.first,
      note: data['note'] as String?,
      photoPath: data['photoPath'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      acceptedMechanicId: data['acceptedMechanicId'] as String?,
    );
  }

  String get statusLabel {
    switch (status) {
      case JobStatus.requested:
        return 'Requested';
      case JobStatus.offered:
        return 'Offers received';
      case JobStatus.accepted:
        return 'Mechanic accepted';
      case JobStatus.arrived:
        return 'Mechanic arrived';
      case JobStatus.working:
        return 'Work in progress';
      case JobStatus.completed:
        return 'Completed';
      case JobStatus.paid:
        return 'Paid';
      case JobStatus.cancelled:
        return 'Cancelled';
    }
  }
}
