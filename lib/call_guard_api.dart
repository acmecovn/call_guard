import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'rule_engine.dart';

/// Kênh nối sang phần native Android (MainActivity.kt).
const MethodChannel callGuardChannel = MethodChannel(
  'com.example.call_guard/native',
);

class BlockedCall {
  const BlockedCall({
    required this.number,
    required this.normalized,
    required this.time,
    this.rulePrefix,
    this.ruleLabel,
  });

  factory BlockedCall.fromMap(Map<Object?, Object?> map) {
    final millis = (map['time'] as num?)?.toInt() ?? 0;
    return BlockedCall(
      number: map['number'] as String? ?? '',
      normalized: map['normalized'] as String? ?? '',
      time: DateTime.fromMillisecondsSinceEpoch(millis),
      rulePrefix: map['rulePrefix'] as String?,
      ruleLabel: map['ruleLabel'] as String?,
    );
  }

  /// Số gốc do hệ thống gửi sang.
  final String number;

  /// Số sau khi bỏ khoảng trắng và quy đổi +84.
  final String normalized;
  final DateTime time;

  /// Tiền tố của quy tắc đã chặn (nếu có).
  final String? rulePrefix;

  /// Nhãn của quy tắc đã chặn (nếu có).
  final String? ruleLabel;

  String get ruleDisplay {
    if (ruleLabel != null && ruleLabel!.isNotEmpty) return ruleLabel!;
    if (rulePrefix != null && rulePrefix!.isNotEmpty) return rulePrefix!;
    return '-';
  }
}

class GuardStatus {
  const GuardStatus({
    required this.sdk,
    required this.supported,
    required this.roleAvailable,
    required this.roleHeld,
    required this.callLogGranted,
    required this.rules,
    required this.log,
  });

  factory GuardStatus.unsupported() {
    return const GuardStatus(
      sdk: 0,
      supported: false,
      roleAvailable: false,
      roleHeld: false,
      callLogGranted: false,
      rules: <BlockRule>[],
      log: <BlockedCall>[],
    );
  }

  factory GuardStatus.fromMap(Map<Object?, Object?> map) {
    final sdk = (map['sdk'] as num?)?.toInt() ?? 0;
    final rawLog = map['log'];
    final log = <BlockedCall>[];
    if (rawLog is List) {
      for (final item in rawLog) {
        if (item is Map) log.add(BlockedCall.fromMap(item));
      }
    }
    final rawRules = map['rules'];
    final rules = <BlockRule>[];
    if (rawRules is List) {
      for (final item in rawRules) {
        if (item is Map) rules.add(BlockRule.fromMap(item));
      }
    }
    return GuardStatus(
      sdk: sdk,
      supported: sdk >= 24,
      roleAvailable: map['roleAvailable'] as bool? ?? false,
      roleHeld: map['roleHeld'] as bool? ?? false,
      callLogGranted: map['callLogGranted'] as bool? ?? false,
      rules: rules,
      log: log,
    );
  }

  final int sdk;
  final bool supported;
  final bool roleAvailable;
  final bool roleHeld;
  final bool callLogGranted;

  /// Danh sách quy tắc chặn (đã sắp xếp ưu tiên).
  final List<BlockRule> rules;

  final List<BlockedCall> log;

  bool get active =>
      supported && roleHeld && rules.any((r) => r.enabled);
}

class CallGuardApi {
  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<GuardStatus> load() async {
    if (!isAndroid) return GuardStatus.unsupported();
    final raw = await callGuardChannel.invokeMethod<Map<Object?, Object?>>(
      'load',
    );
    return GuardStatus.fromMap(raw ?? const <Object?, Object?>{});
  }

  Future<bool> requestScreeningRole() async {
    if (!isAndroid) return false;
    final result = await callGuardChannel.invokeMethod<bool>(
      'requestScreeningRole',
    );
    return result ?? false;
  }

  Future<bool> requestCallLogPermission() async {
    if (!isAndroid) return false;
    final result = await callGuardChannel.invokeMethod<bool>(
      'requestCallLogPermission',
    );
    return result ?? false;
  }

  /// Lưu toàn bộ danh sách quy tắc (thay thế cũ).
  Future<void> saveRules(List<BlockRule> rules) async {
    if (!isAndroid) return;
    await callGuardChannel.invokeMethod<void>(
      'saveRules',
      rules.map((r) => r.toMap()).toList(),
    );
  }

  Future<void> clearLog() async {
    if (!isAndroid) return;
    await callGuardChannel.invokeMethod<void>('clearLog');
  }

  Future<void> openAppSettings() async {
    if (!isAndroid) return;
    await callGuardChannel.invokeMethod<void>('openAppSettings');
  }
}
