/// iOS 专用：通过 CoreLocation 读取 iBeacon 的 UUID / Major / Minor。
///
/// 为什么需要它：BP2001 的 iBeacon 段用 Apple 的 Company ID `0x004C`，
/// **CoreBluetooth 会剥离以 Apple ID 开头的厂商数据**，所以 iOS 上
/// 广播里根本拿不到 0xFF 段；CoreLocation 则能直接给出解析好的 CLBeacon。
///
/// 非 iOS 平台返回 null，调用方应直接跳过（Android 不需要这条路）。
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../core/ibeacon/beacon_registry.dart';
import '../core/protocol/sensor_data.dart' show parseAdStructures;
import '../debug/ble_log.dart';

/// 一条 CLBeacon 结果。
class IBeaconReading {
  final String uuidHex;
  final int major;
  final int minor;
  final int rssi;

  const IBeaconReading({
    required this.uuidHex,
    required this.major,
    required this.minor,
    required this.rssi,
  });
}

/// CoreLocation 通道封装。
class IBeaconChannel {
  static const _channel = MethodChannel('tag_app/ibeacon');

  /// 实测所有 BP2001 都广播这个 Proximity UUID（可通过 FFA1 修改）。
  static const defaultUuid = 'FDA50693A4E24FB1AFCFC6EB07647825';

  /// 当前支持的平台（iOS）。
  static bool get isSupported => !kIsWeb && Platform.isIOS;

  final BeaconRegistry registry;

  IBeaconChannel({BeaconRegistry? registry})
      : registry = registry ?? BeaconRegistry();

  final Map<String, IBeaconReading> _latest = {};
  bool _handlerInstalled = false;

  static String _key(String uuid, int major, int minor) =>
      '${uuid.toUpperCase()}|$major|$minor';

  /// 开始监听 iBeacon。非 iOS 直接返回。
  Future<void> start({String uuid = defaultUuid}) async {
    if (!isSupported) return;
    try {
      if (!_handlerInstalled) {
        _channel.setMethodCallHandler(_onCall);
        _handlerInstalled = true;
      }
      await _channel.invokeMethod<void>('start', {'uuid': uuid});
      bleLog('ibeacon: ranging started for $uuid');
    } catch (e) {
      bleLog('ibeacon: start failed: $e');
    }
  }

  Future<void> _onCall(MethodCall call) async {
    if (call.method != 'onBeacon') return;
    final list = (call.arguments as List?) ?? const [];
    for (final item in list) {
      final m = item as Map?;
      if (m == null) continue;
      final uuid = (m['uuid'] as String?)?.toUpperCase() ?? '';
      final major = (m['major'] as num?)?.toInt() ?? -1;
      final minor = (m['minor'] as num?)?.toInt() ?? -1;
      if (uuid.isEmpty || major < 0 || minor < 0) continue;
      final reading = IBeaconReading(
        uuidHex: uuid,
        major: major,
        minor: minor,
        rssi: (m['rssi'] as num?)?.toInt() ?? 0,
      );
      _latest[_key(uuid, major, minor)] = reading;
    }
  }

  /// 用 CLBeacon 数据补全广播。
  ///
  /// CLBeacon 只给三元组、不给 MAC；而 MAC 在 0x16 段里（iOS 可以拿到）。
  /// 两条路取三元组：
  /// 1. 本包自带 0xFF → 直接解析并记录（后续包丢了也能复用）；
  /// 2. 本包没有 0xFF → 先按 MAC 反查历史记录，再退回 CLBeacon 缓存。
  List<int> mergeInto(List<int> rawAd, {required String mac}) {
    if (!isSupported) return rawAd;

    final existing = _findMfrTriple(rawAd);
    if (existing != null) {
      registry.record(
        uuidHex: existing.uuidHex,
        major: existing.major,
        minor: existing.minor,
        mac: mac,
      );
      return rawAd; // 本来就有 0xFF，不覆盖
    }

    // 本包缺 0xFF：先看这台设备之前记录过什么三元组
    final known = registry.lookupByMac(mac);
    if (known != null && _latest.containsKey(_key(known.uuidHex, known.major, known.minor))) {
      return injectBeaconAd(
        rawAd,
        uuidHex: known.uuidHex,
        major: known.major,
        minor: known.minor,
      );
    }

    // 还没有任何映射：尝试用 CLBeacon 的 RSSI 无关兜底——找不到就原样返回，
    // 等下一包（记录建立后即可补齐）。
    return rawAd;
  }

  /// 从广播里找 0xFF 的 (uuid, major, minor)。
  ({String uuidHex, int major, int minor})? _findMfrTriple(List<int> rawAd) {
    for (final s in parseAdStructures(rawAd)) {
      if (s.type != 0xFF) continue;
      final v = s.value;
      if (v.length < 24) continue;
      final uuid = v
          .sublist(4, 20)
          .map((b) => (b & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0'))
          .join();
      final major = (v[20] & 0xFF) << 8 | (v[21] & 0xFF);
      final minor = (v[22] & 0xFF) << 8 | (v[23] & 0xFF);
      return (uuidHex: uuid, major: major, minor: minor);
    }
    return null;
  }

  Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
    _latest.clear();
  }
}
