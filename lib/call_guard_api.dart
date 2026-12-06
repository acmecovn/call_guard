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
  });

  factory BlockedCall.fromMap(Map<Object?, Object?> map) {
    final millis = (map['time'] as num?)?.toInt() ?? 0;
    return BlockedCall(
      number: map['number'] as String? ?? '',
      normalized: map['normalized'] as String? ?? '',
      time: DateTime.fromMillisecondsSinceEpoch(millis),
    );
  }

  /// Số gốc do hệ thống gửi sang.
  final String number;

  /// Số sau khi bỏ khoảng trắng và quy đổi +84.
  final String normalized;
  final DateTime time;
}

class GuardStatus {
  const GuardStatus({
    required this.sdk,
    required this.supported,
    required this.roleAvailable,
    required this.roleHeld,
    required this.callLogGranted,
    required this.rule,
    required this.log,
  });

  factory GuardStatus.unsupported() {
    return const GuardStatus(
      sdk: 0,
      supported: false,
      roleAvailable: false,
      roleHeld: false,
      callLogGranted: false,
      rule: BlockRule(),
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
    final rawRule = map['rule'];
    return GuardStatus(
      sdk: sdk,
      supported: sdk >= 24,
      roleAvailable: map['roleAvailable'] as bool? ?? false,
      roleHeld: map['roleHeld'] as bool? ?? false,
      callLogGranted: map['callLogGranted'] as bool? ?? false,
      rule: rawRule is Map ? BlockRule.fromMap(rawRule) : const BlockRule(),
      log: log,
    );
  }

  final int sdk;
  final bool supported;
  final bool roleAvailable;
  final bool roleHeld;
  final bool callLogGranted;
  final BlockRule rule;
  final List<BlockedCall> log;

  bool get active => supported && roleHeld && rule.enabled;
}

/// Lớp gọi native, tự trả về trạng thái "không hỗ trợ" trên nền tảng khác.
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

  Future<void> saveRule(BlockRule rule) async {
    if (!isAndroid) return;
    await callGuardChannel.invokeMethod<void>('saveRule', rule.toMap());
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
