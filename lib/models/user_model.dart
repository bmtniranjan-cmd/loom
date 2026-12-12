class UserModel {
  final String id;
  final String fullName;
  final String phone;
  final String email;
  final String role;
  final String status; // 'pending', 'approved', 'rejected'
  final String address;
  final String city;

  UserModel({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.role,
    required this.status,
    required this.address,
    required this.city,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'full_name': fullName,
      'phone': phone,
      'email': email,
      'role': role,
      'status': status,
      'address': address,
      'city': city,
    };
  }

  Map<String, dynamic> toUpdateJson({bool includeEmail = true}) {
    return {
      'full_name': fullName,
      'phone': phone,
      if (includeEmail) 'email': email,
      'role': role,
      'status': status,
      'address': address,
      'city': city,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id']?.toString() ?? '',
      fullName: map['full_name'] ?? '',
      phone: map['phone'] ?? '',
      email: map['email'] ?? '',
      role: map['role'] ?? 'customer',
      status: map['status'] ?? 'pending',
      address: map['address'] ?? '',
      city: map['city'] ?? '',
    );
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel.fromMap(json);
  }

  UserModel copyWith({
    String? id,
    String? fullName,
    String? phone,
    String? email,
    String? role,
    String? status,
    String? address,
    String? city,
  }) {
    return UserModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      role: role ?? this.role,
      status: status ?? this.status,
      address: address ?? this.address,
      city: city ?? this.city,
    );
  }
}
