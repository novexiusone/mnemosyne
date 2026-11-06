Map<String, Object?> _map(Object? value) =>
    (value! as Map).cast<String, Object?>();
String _string(Object? value) => value! as String;
int _int(Object? value) => (value! as num).toInt();
bool _bool(Object? value) => value! as bool;

final class SyncChangeInput {
  const SyncChangeInput({
    required this.entityId,
    required this.entityType,
    required this.baseVersion,
    required this.ciphertext,
    required this.nonce,
    this.algorithm = 'XChaCha20-Poly1305',
    this.keyVersion = 1,
    this.schemaVersion = 1,
    required this.deleted,
  });

  final String entityId;
  final String entityType;
  final int baseVersion;
  final String algorithm;
  final String ciphertext;
  final String nonce;
  final int keyVersion;
  final int schemaVersion;
  final bool deleted;

  Map<String, Object?> toJson() => {
    'entityId': entityId,
    'entityType': entityType,
    'baseVersion': baseVersion,
    'algorithm': algorithm,
    'ciphertext': ciphertext,
    'nonce': nonce,
    'keyVersion': keyVersion,
    'schemaVersion': schemaVersion,
    'deleted': deleted,
  };
}

final class SyncChange {
  const SyncChange({
    required this.entityId,
    required this.entityType,
    required this.version,
    required this.sequence,
    required this.algorithm,
    required this.ciphertext,
    required this.nonce,
    required this.keyVersion,
    required this.schemaVersion,
    required this.deleted,
    required this.updatedAt,
  });

  final String entityId;
  final String entityType;
  final int version;
  final int sequence;
  final String algorithm;
  final String ciphertext;
  final String nonce;
  final int keyVersion;
  final int schemaVersion;
  final bool deleted;
  final int updatedAt;

  Map<String, Object?> toJson() => {
    'entityId': entityId,
    'entityType': entityType,
    'version': version,
    'sequence': sequence,
    'algorithm': algorithm,
    'ciphertext': ciphertext,
    'nonce': nonce,
    'keyVersion': keyVersion,
    'schemaVersion': schemaVersion,
    'deleted': deleted,
    'updatedAt': updatedAt,
  };

  factory SyncChange.fromJson(Object? json) {
    final map = _map(json);
    return SyncChange(
      entityId: _string(map['entityId']),
      entityType: _string(map['entityType']),
      version: _int(map['version']),
      sequence: _int(map['sequence']),
      algorithm: _string(map['algorithm']),
      ciphertext: _string(map['ciphertext']),
      nonce: _string(map['nonce']),
      keyVersion: _int(map['keyVersion']),
      schemaVersion: _int(map['schemaVersion']),
      deleted: _bool(map['deleted']),
      updatedAt: _int(map['updatedAt']),
    );
  }
}

enum PushStatus { applied, conflict }

final class PushResult {
  const PushResult({
    required this.entityId,
    required this.entityType,
    required this.status,
    this.change,
    this.current,
  });

  final String entityId;
  final String entityType;
  final PushStatus status;
  final SyncChange? change;
  final SyncChange? current;

  factory PushResult.fromJson(Object? json) {
    final map = _map(json);
    return PushResult(
      entityId: _string(map['entityId']),
      entityType: _string(map['entityType']),
      status: _string(map['status']) == 'applied'
          ? PushStatus.applied
          : PushStatus.conflict,
      change: map['change'] == null ? null : SyncChange.fromJson(map['change']),
      current: map['current'] == null
          ? null
          : SyncChange.fromJson(map['current']),
    );
  }
}

final class PushResponse {
  const PushResponse(this.results);
  final List<PushResult> results;

  factory PushResponse.fromJson(Object? json) => PushResponse(
    (_map(json)['results']! as List)
        .map(PushResult.fromJson)
        .toList(growable: false),
  );
}

final class PullResponse {
  const PullResponse({
    required this.changes,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<SyncChange> changes;
  final String nextCursor;
  final bool hasMore;

  factory PullResponse.fromJson(Object? json) {
    final map = _map(json);
    return PullResponse(
      changes: (map['changes']! as List)
          .map(SyncChange.fromJson)
          .toList(growable: false),
      nextCursor: _string(map['nextCursor']),
      hasMore: _bool(map['hasMore']),
    );
  }
}

final class SyncLimits {
  const SyncLimits({
    required this.maxBatchSize,
    required this.maxCiphertextBytes,
    required this.defaultPullLimit,
    required this.maxPullLimit,
  });

  final int maxBatchSize;
  final int maxCiphertextBytes;
  final int defaultPullLimit;
  final int maxPullLimit;

  factory SyncLimits.fromJson(Object? json) {
    final map = _map(json);
    return SyncLimits(
      maxBatchSize: _int(map['maxBatchSize']),
      maxCiphertextBytes: _int(map['maxCiphertextBytes']),
      defaultPullLimit: _int(map['defaultPullLimit']),
      maxPullLimit: _int(map['maxPullLimit']),
    );
  }
}

final class SyncStatus {
  const SyncStatus({required this.latestSequence, required this.limits});
  final int latestSequence;
  final SyncLimits limits;

  factory SyncStatus.fromJson(Object? json) {
    final map = _map(json);
    return SyncStatus(
      latestSequence: _int(map['latestSequence']),
      limits: SyncLimits.fromJson(map['limits']),
    );
  }
}

final class SyncConflict {
  const SyncConflict({
    required this.entityType,
    required this.entityId,
    required this.localPayload,
    required this.remotePayload,
    required this.remote,
  });

  final String entityType;
  final String entityId;
  final Map<String, Object?> localPayload;
  final Map<String, Object?> remotePayload;
  final SyncChange remote;
}

final class SyncSummary {
  const SyncSummary({this.pushed = 0, this.pulled = 0, this.conflicts = 0});

  final int pushed;
  final int pulled;
  final int conflicts;
}
