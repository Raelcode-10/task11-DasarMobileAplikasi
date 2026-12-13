class UserProfile {
  final int? id;
  final String firebaseUid;
  final String name;
  final String email;
  final String nim;
  final String prodi;
  final String? photoUrl;

  UserProfile({
    this.id,
    required this.firebaseUid,
    required this.name,
    required this.email,
    this.nim = '',
    this.prodi = '',
    this.photoUrl,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'],
      firebaseUid: json['firebase_uid'] ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      nim: json['nim'] ?? '',
      prodi: json['prodi'] ?? '',
      photoUrl: json['photo_url'],
    );
  }
}