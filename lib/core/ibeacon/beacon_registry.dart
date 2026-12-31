/// iOS 上 CoreBluetooth 会剥离以 `0x004C`（Apple）开头的厂商数据，
/// 而 BP2001 的 iBeacon 段正是这个 Company ID，因此拿不到
/// UUID / Major / Minor。正确做法是用 CoreLocation 的 CLBeacon 读取。
///
/// 本文件只包含**纯 Dart 的合并逻辑**（不 import Flutter），
/// 原生通道只负责把 CLBeacon 三元组塞进 [BeaconRegistry]，
/// 扫描回调里再用 [injectBeaconAd] 把它补回广播字节。
library;

import '../protocol/sensor_data.dart';

/// `(UUID, Major, Minor) -> MAC` 映射。
///
/// CLBeacon 只给三元组，不给 MAC；而 MAC 在 0x16 段里（iOS 能拿到）。
/// 扫描时顺手记下「哪台设备的 0x16 里是哪个三元组」，
/// 收到 CLBeacon 后就能反查出对应设备。
class BeaconRegistry {
  final Map<String, String> _byTriple = <String, String>{};
  final Map<String, String> _tripleByMac = <String, String>{};
  final Map<String, bool> _exactByMac = <String, bool>{};

  static String _key(String uuidHex, int major, int minor) =>
      '${uuidHex.toUpperCase()}|$major|$minor';

  /// 记录一台设备的 iBeacon 三元组（来自 0x16 或 0xFF 能解析到的广播）。
  ///
  /// [exact] 标记来源：true = 连接后 GATT 读回的设备自报真值（可信）；
  /// false = 扫描期按 RSSI 猜测的绑定（iOS 上可能猜错，不可信）。
  void record({
    required String uuidHex,
    required int major,
    required int minor,
    required String mac,
    bool exact = false,
  }) {
    if (uuidHex.isEmpty || mac.isEmpty) return;
    final key = _key(uuidHex, major, minor);
    // 同一台设备改了 Major/Minor 后，旧映射要失效，否则会指向陈旧数据。
    final old = _tripleByMac[mac];
    if (old != null && old != key) {
      _byTriple.remove(old);
    }
    _byTriple[key] = mac;
    _tripleByMac[mac] = key;
    _exactByMac[mac] = exact;
  }

  /// 用 CLBeacon 的三元组反查设备 MAC；查不到返回 null。
  String? lookup({
    required String uuidHex,
    required int major,
    required int minor,
  }) =>
      _byTriple[_key(uuidHex, major, minor)];

  /// 反方向：已知 MAC，查它上次记录的三元组。
  ///
  /// 用于「本包丢了 0xFF」的情况：设备之前广播过完整三元组，
  /// 这里按 MAC 找回来即可。
  ({String uuidHex, int major, int minor})? lookupByMac(String mac) {
    final key = _tripleByMac[mac];
    if (key == null) return null;
    final parts = key.split('|');
    if (parts.length != 3) return null;
    final major = int.tryParse(parts[1]);
    final minor = int.tryParse(parts[2]);
    if (major == null || minor == null) return null;
    return (uuidHex: parts[0], major: major, minor: minor);
  }

  /// 该 MAC 当前的绑定是否来自 GATT 精确读回（true）还是 RSSI 猜测（false）。
  ///
  /// UI 用它决定 iOS 扫描列表能不能把 Major/Minor 显示出来：
  /// 只有精确绑定后的值才与设备真实参数一致。
  bool isExact(String mac) => _exactByMac[mac] ?? false;

  void clear() {
    _byTriple.clear();
    _tripleByMac.clear();
    _exactByMac.clear();
  }
}

/// 把 CLBeacon 的 iBeacon 段补进广播字节（仅在原数据缺 0xFF 时）。
///
/// iOS 拿不到 0xFF 时，用 CoreLocation 给的三元组重新拼一个标准 iBeacon 段：
/// `1A FF 4C 00 02 15 <16B UUID> <2B Major> <2B Minor>`。
/// 已有 0xFF 时原样返回（宁可保留真实数据，也不覆盖）。
///
/// 注意：拼出的段**不含**第 25 字节的复合状态位（运动/拆卸），
/// 因为 CoreLocation 不提供该字段；这里补 0，界面会显示「静止 / 未拆卸」。
List<int> injectBeaconAd(
  List<int> rawAd, {
  required String uuidHex,
  required int major,
  required int minor,
}) {
  // 已经有 0xFF 段：不覆盖
  for (final s in parseAdStructures(rawAd)) {
    if (s.type == 0xFF) return rawAd;
  }
  final uuid = _parseUuidBytes(uuidHex);
  if (uuid == null) return rawAd;

  final ad = <int>[
    0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15,
    ...uuid,
    (major >> 8) & 0xFF, major & 0xFF,
    (minor >> 8) & 0xFF, minor & 0xFF,
    0x00, // 状态位未知
  ];
  // AD 段按 iBeacon → Service Data → Name 排，与原广播顺序一致
  final out = <int>[...ad];
  for (final s in parseAdStructures(rawAd)) {
    if (s.type == 0xFF) continue;
    out
      ..add(s.value.length + 1)
      ..add(s.type)
      ..addAll(s.value);
  }
  return out;
}

/// 32 位十六进制 UUID 字符串 → 16 字节；不合法返回 null。
List<int>? _parseUuidBytes(String uuidHex) {
  final hex = uuidHex.replaceAll('-', '').trim();
  if (hex.length != 32) return null;
  try {
    return [
      for (var i = 0; i < 32; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ];
  } on FormatException {
    return null;
  }
}
