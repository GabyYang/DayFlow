import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class PrivacyLockConfig {
  final bool enabled;
  final String scope; // 'diary' | 'app'
  final bool biometricEnabled;
  final int autoLockSeconds; // 0=立即, 60=1分钟, 300=5分钟
  final bool backgroundShield;
  final bool hasPin;

  const PrivacyLockConfig({
    this.enabled = false,
    this.scope = 'diary',
    this.biometricEnabled = true,
    this.autoLockSeconds = 60,
    this.backgroundShield = true,
    this.hasPin = false,
  });

  PrivacyLockConfig copyWith({
    bool? enabled,
    String? scope,
    bool? biometricEnabled,
    int? autoLockSeconds,
    bool? backgroundShield,
    bool? hasPin,
  }) {
    return PrivacyLockConfig(
      enabled: enabled ?? this.enabled,
      scope: scope ?? this.scope,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      backgroundShield: backgroundShield ?? this.backgroundShield,
      hasPin: hasPin ?? this.hasPin,
    );
  }
}

/// 隐私锁安全存储与生物识别服务（PIN 码采用随机盐 + SHA-256 哈希存储，绝不存明文）
class PrivacyLockService {
  static const _storage = FlutterSecureStorage();
  final LocalAuthentication _localAuth = LocalAuthentication();

  static const _kEnabled = 'dayflow_lock_enabled';
  static const _kScope = 'dayflow_lock_scope';
  static const _kBiometric = 'dayflow_lock_biometric';
  static const _kAutoLockSec = 'dayflow_lock_autolock_sec';
  static const _kShield = 'dayflow_lock_shield';
  static const _kPinSalt = 'dayflow_lock_pin_salt';
  static const _kPinHash = 'dayflow_lock_pin_hash';

  static String hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt::$pin::dayflow');
    return sha256.convert(bytes).toString();
  }

  static String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  Future<PrivacyLockConfig> loadConfig() async {
    try {
      final enabled = (await _storage.read(key: _kEnabled)) == 'true';
      final scope = (await _storage.read(key: _kScope)) ?? 'diary';
      final bio = (await _storage.read(key: _kBiometric)) != 'false';
      final autoSec = int.tryParse((await _storage.read(key: _kAutoLockSec)) ?? '60') ?? 60;
      final shield = (await _storage.read(key: _kShield)) != 'false';
      final hasPin = (await _storage.read(key: _kPinHash)) != null;
      return PrivacyLockConfig(
        enabled: enabled && hasPin,
        scope: scope,
        biometricEnabled: bio,
        autoLockSeconds: autoSec,
        backgroundShield: shield,
        hasPin: hasPin,
      );
    } catch (_) {
      return const PrivacyLockConfig();
    }
  }

  Future<void> saveConfig(PrivacyLockConfig config) async {
    await _storage.write(key: _kEnabled, value: config.enabled.toString());
    await _storage.write(key: _kScope, value: config.scope);
    await _storage.write(key: _kBiometric, value: config.biometricEnabled.toString());
    await _storage.write(key: _kAutoLockSec, value: config.autoLockSeconds.toString());
    await _storage.write(key: _kShield, value: config.backgroundShield.toString());
  }

  Future<void> setPin(String pin) async {
    final salt = _generateSalt();
    final hash = hashPin(pin, salt);
    await _storage.write(key: _kPinSalt, value: salt);
    await _storage.write(key: _kPinHash, value: hash);
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _storage.read(key: _kPinSalt);
    final storedHash = await _storage.read(key: _kPinHash);
    if (salt == null || storedHash == null) return false;
    return hashPin(pin, salt) == storedHash;
  }

  Future<bool> isBiometricAvailable() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported && canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics({String reason = '验证指纹或面容以解锁 DayFlow'}) async {
    try {
      final available = await isBiometricAvailable();
      if (!available) return false;
      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
