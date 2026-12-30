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

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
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
      final key = _key(uuid, major, minor);
      if (!_latest.containsKey(key)) {
        bleLog('ibeacon: CL $key rssi=${reading.rssi}');
      }
      _latest[key] = reading;
    }
  }

  /// 仅供测试注入一条 CLBeacon 结果。
  @visibleForTesting
  void pushReading(IBeaconReading reading) =>
      _latest[_key(reading.uuidHex, reading.major, reading.minor)] = reading;

  /// 用 CLBeacon 数据补全广播（仅 iOS）。
  ///
  /// 难点：CLBeacon 只给 (UUID, major, minor)，**不给 MAC**；
  /// 而 iOS 上广播里永远没有 0xFF（被 CoreBluetooth 剥离），
  /// 所以无法通过「从 0xFF 反查」建立映射——这条路在 iOS 上走不通。
  ///
  /// 采用**显式绑定**：用户在列表里选中设备时调用 [bindSelected]，
  /// 把当时收到的 CLBeacon 绑定到该 MAC。之后这台设备每次广播都能补全。
  /// 未绑定的设备不补（宁可不显示，也不串号）。
  List<int> mergeInto(List<int> rawAd, {required String mac}) {
    if (!isSupported) return rawAd;

    // 广播自带 0xFF（非 iOS 平台）：直接用真实数据，不覆盖。
    final existing = _findMfrTriple(rawAd);
    if (existing != null) return rawAd;

    final bound = registry.lookupByMac(mac);
    if (bound == null) return rawAd;

    return injectBeaconAd(
      rawAd,
      uuidHex: bound.uuidHex,
      major: bound.major,
      minor: bound.minor,
    );
  }

  /// 把「当前收到的 CLBeacon」绑定到指定设备 MAC。
  ///
  /// 在用户选中/展开设备时调用。**多候选歧义处理**：同一 Proximity UUID
  /// 是很多厂商信标的出厂值，CoreLocation 只按 UUID 过滤、不给 MAC；
  /// 候选不唯一时按 RSSI 接近度选，且要求最优候选显著领先（≥10dB），
  /// 否则拒绝绑定——宁可显示空三元组，也不能把别人的信标绑给这台设备。
  /// （连接后 GATT 读回的参数会走 [BeaconRegistry.record] 精确绑定，
  /// 不受此限制。）
  bool bindSelected({required String mac, required int rssi}) {
    if (_latest.isEmpty) return false;
    if (registry.lookupByMac(mac) != null) return true;

    final candidates =
        _latest.values
            .where((r) {
              final owner = registry.lookup(
                uuidHex: r.uuidHex,
                major: r.major,
                minor: r.minor,
              );
              return owner == null || owner == mac;
            })
            .map((r) => (reading: r, diff: (r.rssi - rssi).abs()))
            .toList()
          ..sort((a, b) => a.diff.compareTo(b.diff));
    if (candidates.isEmpty) return false;

    if (candidates.length > 1) {
      final margin = candidates[1].diff - candidates[0].diff;
      if (margin < 10) {
        bleLog(
          'ibeacon: ambiguous candidates for $mac: '
          '${candidates.map((c) => '${c.reading.major}/${c.reading.minor}'
              '@${c.reading.rssi}(d${c.diff})').join(', ')}',
        );
        return false;
      }
    }

    final best = candidates.first.reading;
    registry.record(
      uuidHex: best.uuidHex,
      major: best.major,
      minor: best.minor,
      mac: mac,
    );
    bleLog('ibeacon: bound $mac -> ${best.uuidHex} ${best.major}/${best.minor}');
    return true;
  }

  /// 是否已经为某设备建立了 CLBeacon 绑定。
  bool hasBinding(String mac) => registry.lookupByMac(mac) != null;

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
