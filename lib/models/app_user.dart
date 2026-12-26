class AppUser {
  const AppUser({
    required this.name,
    required this.phone,
    required this.role,
    this.vehicle,
  });

  final String name;
  final String phone;
  final String role;
  final String? vehicle;

  bool get isCustomer => role == 'customer';
  bool get isMechanic => role == 'mechanic';
}
