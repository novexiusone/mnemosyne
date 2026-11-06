import 'dart:convert';

import '../auth/secure_store.dart';

/// The AI card generator settings shared by the user's devices: endpoint,
/// model, own instructions and API key.
final class AiConfig {
  const AiConfig({
    required this.baseUrl,
    required this.model,
    required this.prompt,
    required this.apiKey,
    required this.updatedAt,
  });

  factory AiConfig.fromJson(Map<String, Object?> json) => AiConfig(
    baseUrl: json['baseUrl'] as String? ?? '',
    model: json['model'] as String? ?? '',
    prompt: json['prompt'] as String? ?? '',
    apiKey: json['apiKey'] as String?,
    updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
  );

  final String baseUrl;
  final String model;
  final String prompt;
  final String? apiKey;
  final int updatedAt;

  Map<String, Object?> toJson() => {
    'baseUrl': baseUrl,
    'model': model,
    'prompt': prompt,
    'apiKey': apiKey,
    'updatedAt': updatedAt,
  };
}

/// Keeps the synced AI configuration in secure storage. It contains the API
/// key, so it never enters SQLite or the sync outbox.
final class AiConfigStore {
  AiConfigStore(this._secureStore);

  static const entityType = 'ai_config';
  static const _storageKey = 'ai-config-v1';
  final SecureStore _secureStore;

  Future<AiConfig?> read() async {
    final stored = await _readStored();
    return stored == null
        ? null
        : AiConfig.fromJson((stored['config']! as Map).cast());
  }

  /// Stores [config] unless a newer server version is already stored.
  Future<void> save(AiConfig config, int version) async {
    final stored = await _readStored();
    if (stored != null && (stored['version']! as num).toInt() >= version) {
      return;
    }
    await _secureStore.write(
      _storageKey,
      jsonEncode({'version': version, 'config': config.toJson()}),
    );
  }

  Future<void> clear() => _secureStore.delete(_storageKey);

  Future<Map<String, Object?>?> _readStored() async {
    final value = await _secureStore.read(_storageKey);
    return value == null ? null : (jsonDecode(value) as Map).cast();
  }
}
