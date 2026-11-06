final class User {
  const User({
    required this.id,
    required this.email,
    required this.emailVerified,
  });

  final String id;
  final String email;
  final bool emailVerified;

  Map<String, Object?> toJson() => {
    'id': id,
    'email': email,
    'emailVerified': emailVerified,
  };

  factory User.fromJson(Object? json) {
    final map = (json! as Map).cast<String, Object?>();
    return User(
      id: map['id']! as String,
      email: map['email']! as String,
      emailVerified: map['emailVerified']! as bool,
    );
  }
}

final class Device {
  const Device({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.lastUsedAt,
    required this.isCurrent,
  });

  final String id;
  final String name;
  final int createdAt;
  final int lastUsedAt;
  final bool isCurrent;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt,
    'lastUsedAt': lastUsedAt,
    'isCurrent': isCurrent,
  };

  factory Device.fromJson(Object? json) {
    final map = (json! as Map).cast<String, Object?>();
    return Device(
      id: map['id']! as String,
      name: map['name']! as String,
      createdAt: (map['createdAt']! as num).toInt(),
      lastUsedAt: (map['lastUsedAt']! as num).toInt(),
      isCurrent: map['isCurrent']! as bool,
    );
  }
}

final class Session {
  const Session({
    required this.user,
    required this.device,
    required this.accessToken,
    required this.accessTokenExpiresAt,
    required this.refreshToken,
  });

  final User user;
  final Device device;
  final String accessToken;
  final int accessTokenExpiresAt;
  final String refreshToken;

  Map<String, Object?> toJson() => {
    'user': user.toJson(),
    'device': device.toJson(),
    'accessToken': accessToken,
    'accessTokenExpiresAt': accessTokenExpiresAt,
    'refreshToken': refreshToken,
  };

  factory Session.fromJson(Object? json) {
    final map = (json! as Map).cast<String, Object?>();
    return Session(
      user: User.fromJson(map['user']),
      device: Device.fromJson(map['device']),
      accessToken: map['accessToken']! as String,
      accessTokenExpiresAt: (map['accessTokenExpiresAt']! as num).toInt(),
      refreshToken: map['refreshToken']! as String,
    );
  }
}

final class RegistrationResult {
  const RegistrationResult({this.session, this.message});

  final Session? session;
  final String? message;

  bool get requiresEmailVerification => session == null;
}
