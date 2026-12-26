class MechanicApplication {
  const MechanicApplication({
    required this.name,
    required this.phone,
    required this.services,
    required this.approved,
  });

  final String name;
  final String phone;
  final String services;
  final bool approved;

  MechanicApplication copyWith({bool? approved}) {
    return MechanicApplication(
      name: name,
      phone: phone,
      services: services,
      approved: approved ?? this.approved,
    );
  }
}

class ComplaintRecord {
  const ComplaintRecord({
    required this.id,
    required this.description,
    required this.resolved,
  });

  final String id;
  final String description;
  final bool resolved;

  ComplaintRecord copyWith({bool? resolved}) {
    return ComplaintRecord(
      id: id,
      description: description,
      resolved: resolved ?? this.resolved,
    );
  }
}
