import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show kDebugMode, listEquals, visibleForTesting;
import 'package:universal_ble/universal_ble.dart' as ub;

import '../core/protocol/sensor_data.dart'
    show bytesToHex, parseAdStructures, parseSensorData;
import '../core/protocol/timings.dart';
import '../debug/ble_log.dart';
import 'ble_transport.dart';
import 'ibeacon_channel.dart';

/// `universal_ble` 的唯一实现。
///
/// 这个类承担两件平台差异：
/// 1. universal_ble 把广播拆成了 `serviceData` / `manufacturerDataList` 的解析结果，
///    而协议层只吃原始 AD 字节 —— 这里负责重建。
/// 2. UUID 大小写与 16/128 位形式不一致 —— 比较一律小写。
class UniversalBleTransport implements BleTransport {
  UniversalBleTransport({IBeaconChannel? iBeacon})
      : _iBeacon = iBeacon ?? IBeaconChannel() {
    _scans = ub.UniversalBle.scanStream.map(_toScanResult).asBroadcastStream();
  }

  /// iOS 专用：CoreBluetooth 拿不到以 0x004C 开头的 iBeacon 厂商数据，
  /// 需由 CoreLocation 补齐 UUID/Major/Minor。其它平台是空实现。
  final IBeaconChannel _iBeacon;

  late final Stream<BleScanResult> _scans;

  @override
  Stream<BleScanResult> get scans => _scans;

  @override
  Future<void> startScan() async {
    // iOS 上同时开启 CoreLocation 测距，用于补全被剥离的 iBeacon 段。
    if (IBeaconChannel.isSupported) {
      unawaited(_iBeacon.start());
    }
    // skipDuplicates = false：每次广播都要回调，靠 MAC 覆盖去重。
    // 等价原版的 setUseHardwareFilteringIfSupported(false)。
    await ub.UniversalBle.startScan(skipDuplicates: false);
  }

  @override
  Future<void> stopScan() async {
    if (IBeaconChannel.isSupported) {
      unawaited(_iBeacon.stop());
    }
    await ub.UniversalBle.stopScan();
  }

  /// 仅供 iOS：用户选中设备时，把它与当前 CLBeacon 绑定，
  /// 这样后续广播能补出 UUID/Major/Minor。返回是否绑定成功。
  bool bindIBeaconSelected({required String mac, required int rssi}) =>
      _iBeacon.bindSelected(mac: mac, rssi: rssi);

  /// 是否已为该 MAC 建立 CLBeacon 绑定。
  bool hasIBeaconBinding(String mac) => _iBeacon.hasBinding(mac);

  /// 已绑定后，用 CLBeacon 数据补全一次广播（供选中时立即刷新）。
  /// 非 iOS 或未绑定时返回 null。
  List<int>? patchIBeacon(List<int> rawAd, String mac) {
    if (!IBeaconChannel.isSupported) return null;
    if (!_iBeacon.hasBinding(mac)) return null;
    final patched = _iBeacon.mergeInto(rawAd, mac: mac);
    return listEquals(patched, rawAd) ? null : patched;
  }

  @override
  Stream<bool> connectionState(String deviceId) =>
      ub.UniversalBle.connectionStream(deviceId);

  @override
  Future<void> connect(String deviceId, {bool autoConnect = false}) =>
      // 15s 内层超时，与原版 BluetoothLeConnectionManager 一致；
      // 不给超时的话 autoConnect 分支可能挂到插件的默认 60s。
      ub.UniversalBle.connect(
        deviceId,
        autoConnect: autoConnect,
        timeout: connectInnerTimeout,
      );

  @override
  Future<void> disconnect(String deviceId) => ub.UniversalBle.disconnect(deviceId);

  @override
  Future<List<BleServiceInfo>> discoverServices(String deviceId) async {
    final services = await ub.UniversalBle.discoverServices(deviceId);
    return services
        .map((s) => BleServiceInfo(
              uuid: s.uuid.toLowerCase(),
              characteristics:
                  s.characteristics.map((c) => c.uuid.toLowerCase()).toList(),
            ))
        .toList();
  }

  @override
  Future<Uint8List> read(
    String deviceId,
    String service,
    String characteristic,
  ) =>
      ub.UniversalBle.read(deviceId, service, characteristic);

  @override
  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    List<int> value,
  ) =>
      ub.UniversalBle.write(deviceId, service, characteristic,
          Uint8List.fromList(value));

  @override
  Future<void> subscribe(
    String deviceId,
    String service,
    String characteristic,
  ) =>
      ub.UniversalBle.subscribeNotifications(deviceId, service, characteristic);

  @override
  Stream<Uint8List> values(
    String deviceId,
    String service,
    String characteristic,
  ) =>
      ub.UniversalBle.characteristicValueStream(deviceId, characteristic,
          serviceId: service);

  @override
  Future<int> requestMtu(String deviceId, int mtu) =>
      ub.UniversalBle.requestMtu(deviceId, mtu);

  @override
  Future<bool> isBluetoothAvailable() async {
    final state = await ub.UniversalBle.getBluetoothAvailabilityState();
    return state == ub.AvailabilityState.poweredOn;
  }

  @override
  Future<bool> isBleSupported() async {
    final state = await ub.UniversalBle.getBluetoothAvailabilityState();
    return state != ub.AvailabilityState.unsupported;
  }

  @override
  Future<bool> requestPermissions() async {
    try {
      // withAndroidFineLocation: true —— 与旧版一致，Android 12+ 也一并申请精确定位，
      // 部分国产机型缺这条会拿不到 Scan Response。
      await ub.UniversalBle.requestPermissions(withAndroidFineLocation: true);
    } catch (_) {
      return false;
    }
    return ub.UniversalBle.hasPermissions(withAndroidFineLocation: true);
  }

  @override
  Future<bool> enableBluetooth() => ub.UniversalBle.enableBluetooth();

  // ---------------------------------------------------------------- 内部实现

  BleScanResult _toScanResult(ub.BleDevice device) {
    var raw = _buildRawAd(device);
    // iOS：用 CoreLocation 的 CLBeacon 补回被 CoreBluetooth 剥离的 iBeacon 段。
    // 需要 MAC 做关联，因此先按 0x16 解析出 MAC（拿不到就跳过）。
    if (IBeaconChannel.isSupported) {
      final sensor = parseSensorData(parseAdStructures(raw));
      final mac = sensor?.macAddress ?? '';
      if (mac.isNotEmpty) {
        raw = Uint8List.fromList(_iBeacon.mergeInto(raw, mac: mac));
      }
    }
    // 诊断：iOS 上「0xFF 厂商数据缺失」时，靠这条日志判断是插件没给、
    // 还是我们重建时丢了。只在 debug 构建里输出，不影响 release。
    if (kDebugMode && device.manufacturerDataList.isEmpty) {
      bleLog('no 0xFF from plugin: id=${device.deviceId} '
          'name=${device.name} serviceData=${device.serviceData.keys.toList()} '
          'services=${device.services} raw=${bytesToHex(raw)}');
    }
    return BleScanResult(
      deviceId: device.deviceId,
      name: device.name,
      rssi: _normalizeRssi(device.rssi),
      timestamp: device.timestamp ?? DateTime.now().millisecondsSinceEpoch,
      rawAd: raw,
    );
  }

  /// 无效 RSSI 的哨兵值。
  ///
  /// 取 -127 dBm：比任何真实信号都弱，必然低于列表的 RSSI 阈值
  /// （最松的阈值也是 -40 dBm），因此这类设备不会进入列表。
  static const int invalidRssi = -127;

  /// 归一化 RSSI。
  ///
  /// iOS 的 CoreBluetooth 约定 **RSSI = 127 表示该值不可用**
  /// （Apple 文档："A value of 127 is reserved and indicates the RSSI was not
  /// available."）。universal_ble 原样透传、不做处理，于是这类设备会以
  /// 「127 dBm」出现在列表里——正值既不可能是真实信号，也会绕过 RSSI 阈值。
  ///
  /// Android 偶尔也会给出 0 或其它非负值，一并按无效处理（真实 2.4G 信号
  /// 不可能为正 dBm）。
  static int _normalizeRssi(int? raw) {
    if (raw == null || raw >= 0) return invalidRssi;
    return raw;
  }

  /// 把 universal_ble 的解析结果还原成 AD 结构字节序列。
  ///
  /// 协议层（`core/protocol`）只认原始 AD 字节，这样断言的单测向量与真机行为一致。
  ///
  /// **顺序与 nRF Connect 对齐**：`0x01(Flags)` → `0xFF(iBeacon)` →
  /// `0x16(Service Data)` → `0x09(Name)`。之前是 `16 → FF → 09`，导致
  /// 「原始数据」那串 HEX 与 nRF 对不上，排查时容易误以为是解析错误。
  ///
  /// **能力限制**：universal_ble 只向上层暴露 `serviceData` /
  /// `manufacturerDataList` / `name` / `connectable`，**不暴露原始 scanRecord**。
  /// 因此：
  /// - `0x01` Flags 只能由 `connectable` 反推（nRF 实测该段恒为 `02 01 06`），
  ///   `connectable` 为 null/false 时不编造，宁缺勿错；
  /// - Tx Power（`0x0A`）本机设备不广播，也不还原。
  Uint8List _buildRawAd(ub.BleDevice device) {
    final out = <int>[];

    void addAd(int type, List<int> value) {
      if (value.length > 252) return;
      out
        ..add(value.length + 1)
        ..add(type)
        ..addAll(value);
    }

    // 1) Flags（AD 0x01）：设备可连接 + 不支持 BR/EDR → `06`。
    //    nRF Connect 抓到的 BP2001 广播恒为 `02 01 06`；
    //    connectable 为 null（老系统/部分平台）时无法确定，直接省略。
    if (device.connectable == true) {
      addAd(0x01, [0x06]);
    }

    // 2) Manufacturer Data（AD 0xFF）：company id 是小端，还原成原始两字节。
    for (final m in device.manufacturerDataList) {
      addAd(0xFF, [m.companyId & 0xFF, (m.companyId >> 8) & 0xFF, ...m.payload]);
    }

    // 3) Service Data（AD 0x16）：universal_ble 的 value 不含 UUID 两字节，补回去。
    for (final entry in device.serviceData.entries) {
      final uuidBytes = _uuid16LeBytes(entry.key);
      if (uuidBytes == null) continue;
      addAd(0x16, [...uuidBytes, ...entry.value]);
    }

    // 4) 本地名（AD 0x09）：系统未解析出名称时，协议层还能从原始字节兜底。
    final name = device.name;
    if (name != null && name.isNotEmpty) {
      addAd(0x09, utf8.encode(name));
    }

    return Uint8List.fromList(out);
  }

  /// 仅供测试：暴露 AD 重建逻辑，用于断言「与 nRF Connect 一致」。
  @visibleForTesting
  Uint8List debugBuildRawAd(ub.BleDevice device) => _buildRawAd(device);

  /// 128 位 UUID → 16 位的小端两字节（例如 `...4b4c...` → `4C 4B`）。
  ///
  /// 只处理蓝牙基址下 16 位的短 UUID；其余返回 null（当前设备不会出现）。
  static List<int>? _uuid16LeBytes(String uuid) {
    final u = uuid.toLowerCase();
    const suffix = '-0000-1000-8000-00805f9b34fb';
    if (u.length != 36 || !u.startsWith('0000') || !u.endsWith(suffix)) {
      return null;
    }
    final v = int.tryParse(u.substring(4, 8), radix: 16);
    if (v == null) return null;
    return [v & 0xFF, (v >> 8) & 0xFF];
  }
}
