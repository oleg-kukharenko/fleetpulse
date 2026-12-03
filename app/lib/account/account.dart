import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../gen/config.dart';

/// The driver signed in on this phone: the server's driver id goes into every
/// batch, so events and trips count for this driver.
class DriverAccount {
  const DriverAccount({required this.id, required this.phone, required this.name, this.hasPhoto = false});

  factory DriverAccount.fromJson(Map<String, dynamic> j) => DriverAccount(
    id: j['id'] as String,
    phone: j['phone'] as String? ?? '',
    name: j['name'] as String,
    hasPhoto: j['has_photo'] as bool? ?? false,
  );

  final String id;
  final String phone;
  final String name;
  final bool hasPhoto;

  Map<String, dynamic> toJson() => {'id': id, 'phone': phone, 'name': name, 'has_photo': hasPhoto};

  DriverAccount withPhoto() => DriverAccount(id: id, phone: phone, name: name, hasPhoto: true);

  /// Up to two initials for the avatar without a photo.
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    return (parts.length > 1 ? first + parts.last[0] : first).toUpperCase();
  }
}

/// Sign-in and photo upload on the API (gateway token, as the batches).
class AccountService {
  AccountService(this.client);
  final http.Client client;

  /// A known phone keeps its driver and takes the new name.
  Future<DriverAccount> register(String baseUrl, String token, String phone, String name) async {
    final r = await client
        .post(
          Uri.parse(baseUrl + gateway.api.driverRegisterPath),
          headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
          body: jsonEncode({'phone': phone, 'name': name}),
        )
        .timeout(Duration(milliseconds: gateway.uploader.requestTimeoutMs));
    if (r.statusCode != 200) throw http.ClientException('sign-in: HTTP ${r.statusCode} ${r.body}');
    return DriverAccount.fromJson(jsonDecode(r.body) as Map<String, dynamic>);
  }

  Future<void> uploadPhoto(String baseUrl, String token, String id, Uint8List image) async {
    final r = await client
        .put(Uri.parse(photoUrl(baseUrl, id)), headers: {'Authorization': 'Bearer $token'}, body: image)
        .timeout(Duration(milliseconds: gateway.uploader.requestTimeoutMs));
    if (r.statusCode != 204) throw http.ClientException('photo: HTTP ${r.statusCode}');
  }

  static String photoUrl(String baseUrl, String id) => baseUrl + gateway.api.driverPhotoPath.replaceAll('{id}', id);
}
