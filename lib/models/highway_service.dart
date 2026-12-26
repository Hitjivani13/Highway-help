enum HighwayServiceType { petrol, charging }

class HighwayService {
  const HighwayService({
    required this.name,
    required this.type,
    required this.location,
    required this.distanceKm,
    required this.openStatus,
  });

  final String name;
  final HighwayServiceType type;
  final String location;
  final double distanceKm;
  final String openStatus;
}
