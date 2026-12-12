import 'dart:io';

class CameraModel {
  static const int defaultPort = 554;
  static const String defaultStreamPath = 'stream1';

  /// Normalizes user-entered host strings by stripping accidental scheme
  /// prefixes (e.g. `rtsp://`) and trailing path slashes.
  static String sanitizeHostInput(String input) {
    var value = input.trim();
    final schemeMatch = RegExp(
      r'^[a-zA-Z][a-zA-Z0-9+.-]*://',
    ).firstMatch(value);
    if (schemeMatch != null) {
      value = value.substring(schemeMatch.end);
    }
    final slashIndex = value.indexOf('/');
    if (slashIndex != -1) {
      value = value.substring(0, slashIndex);
    }
    return value.trim();
  }

  final String id;
  final String name;
  final String ipAddress;
  final int port;
  final String streamPath;
  final String username;
  final String password;

  const CameraModel({
    required this.id,
    required this.name,
    required this.ipAddress,
    this.port = defaultPort,
    this.streamPath = defaultStreamPath,
    required this.username,
    required this.password,
  });

  CameraModel copyWith({
    String? id,
    String? name,
    String? ipAddress,
    int? port,
    String? streamPath,
    String? username,
    String? password,
  }) {
    return CameraModel(
      id: id ?? this.id,
      name: name ?? this.name,
      ipAddress: ipAddress ?? this.ipAddress,
      port: port ?? this.port,
      streamPath: streamPath ?? this.streamPath,
      username: username ?? this.username,
      password: password ?? this.password,
    );
  }

  /// Parses [ipAddress] into a normalized host (bracketed if IPv6) and port.
  ({String host, int port}) get _resolvedEndpoint {
    final raw = ipAddress.trim();

    // Bracketed IPv6, optionally with :port -> [::1] or [::1]:8554
    if (raw.startsWith('[')) {
      final closeIdx = raw.indexOf(']');
      if (closeIdx != -1) {
        final hostPart = raw.substring(0, closeIdx + 1);
        final remainder = raw.substring(closeIdx + 1);
        if (remainder.startsWith(':')) {
          final parsedPort = int.tryParse(remainder.substring(1));
          if (parsedPort != null && parsedPort > 0 && parsedPort <= 65535) {
            return (host: hostPart, port: parsedPort);
          }
        }
        return (host: hostPart, port: port);
      }
    }

    // Bare IPv6 address (contains multiple colons or parses as IPv6)
    final parsedIp = InternetAddress.tryParse(raw);
    if (parsedIp != null && parsedIp.type == InternetAddressType.IPv6) {
      return (host: '[$raw]', port: port);
    }

    // IPv4 or hostname with optional :port (exactly one colon)
    final firstColon = raw.indexOf(':');
    if (firstColon != -1 && firstColon == raw.lastIndexOf(':')) {
      final parsedPort = int.tryParse(raw.substring(firstColon + 1));
      if (parsedPort != null && parsedPort > 0 && parsedPort <= 65535) {
        return (host: raw.substring(0, firstColon), port: parsedPort);
      }
    }

    return (host: raw, port: port);
  }

  String get normalizedStreamPath {
    final trimmed = streamPath.trim();
    if (trimmed.isEmpty) return defaultStreamPath;
    return trimmed.startsWith('/') ? trimmed.substring(1) : trimmed;
  }

  String get displayEndpoint {
    final endpoint = _resolvedEndpoint;
    return '${endpoint.host}:${endpoint.port}/$normalizedStreamPath';
  }

  String get rtspUrl {
    final credentials = username.isEmpty && password.isEmpty
        ? ''
        : '${Uri.encodeComponent(username)}:${Uri.encodeComponent(password)}@';
    final endpoint = _resolvedEndpoint;
    return 'rtsp://$credentials${endpoint.host}:${endpoint.port}/$normalizedStreamPath';
  }

  factory CameraModel.fromJson(Map<String, dynamic> json) {
    final rawPort = json['port'];
    final parsedPort = rawPort is int
        ? rawPort
        : int.tryParse(rawPort?.toString() ?? '') ?? defaultPort;
    final rawStreamPath = json['streamPath'] as String? ?? defaultStreamPath;

    return CameraModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      ipAddress: json['ipAddress'] as String? ?? '',
      port: parsedPort > 0 && parsedPort <= 65535 ? parsedPort : defaultPort,
      streamPath: rawStreamPath.isEmpty ? defaultStreamPath : rawStreamPath,
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'ipAddress': ipAddress,
      'port': port,
      'streamPath': normalizedStreamPath,
    };
  }
}
