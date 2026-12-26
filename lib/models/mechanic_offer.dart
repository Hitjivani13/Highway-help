class MechanicOffer {
  const MechanicOffer({
    required this.requestId,
    required this.mechanicName,
    required this.visitCharge,
    required this.repairCharge,
    required this.arrivalMinutes,
    this.mechanicId = '',
  });

  final String requestId;
  final String mechanicId;
  final String mechanicName;
  final int visitCharge;
  final int repairCharge;
  final int arrivalMinutes;

  int get estimatedTotal => visitCharge + repairCharge;

  factory MechanicOffer.fromFirestore(
    String requestId,
    String mechanicId,
    Map<String, dynamic> data,
  ) {
    return MechanicOffer(
      requestId: requestId,
      mechanicId: mechanicId,
      mechanicName: data['mechanicName'] as String,
      visitCharge: data['visitCharge'] as int,
      repairCharge: data['repairCharge'] as int,
      arrivalMinutes: data['arrivalMinutes'] as int,
    );
  }
}
