import 'dart:convert';
import 'dart:typed_data';

class ClientCertificate {
  const ClientCertificate({
    required this.id,
    required this.name,
    required this.data,
    this.password = '',
  });

  final String id;
  final String name;
  final Uint8List data;
  final String password;

  ClientCertificate copyWith({String? name}) => ClientCertificate(
    id: id,
    name: name ?? this.name,
    data: data,
    password: password,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'data': base64Encode(data),
    'password': password,
  };

  factory ClientCertificate.fromJson(Map<String, dynamic> json) =>
      ClientCertificate(
        id: json['id'] as String,
        name: json['name'] as String,
        data: base64Decode(json['data'] as String),
        password: json['password'] as String? ?? '',
      );
}
