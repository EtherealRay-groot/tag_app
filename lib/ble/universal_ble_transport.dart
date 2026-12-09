import 'dart:convert';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart' as ub;

import '../core/protocol/timings.dart';
import 'ble_transport.dart';

/// `universal_ble` 的唯一实现。
///
/// 这个类承担两件平台差异：
/// 1. universal_ble 把广播拆成了 `serviceData` / `manufacturerDataList` 的解析结果，
///    而协议层只吃原始 AD 字节 —— 这里负责重建。
/// 2. UUID 大小写与 16/128 位形式不一致 —— 比较一律小写。
class UniversalBleTransport implements BleTransport {
  UniversalBleTransport() {
    _scans = ub.UniversalBle.scanStream.map(_toScanResult).asBroadcastStream();
  }

  late final Stream<BleScanResult> _scans;

  @override
  Stream<BleScanResult> get scans => _scans;

  @override
  Future<void> startScan() =>
      // skipDuplicates = false：每次广播都要回调，靠 MAC 覆盖去重。
      // 等价原版的 setUseHardwareFilteringIfSupported(false)。
      ub.UniversalBle.startScan(skipDuplicates: false);

  @override
  Future<void> stopScan() => ub.UniversalBle.stopScan();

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
    return BleScanResult(
      deviceId: device.deviceId,
      name: device.name,
      rssi: device.rssi ?? 0,
      timestamp: device.timestamp ?? DateTime.now().millisecondsSinceEpoch,
      rawAd: _buildRawAd(device),
    );
  }

  /// 把 universal_ble 的解析结果还原成 AD 结构字节序列。
  ///
  /// 协议层（`core/protocol`）只认原始 AD 字节，这样断言的单测向量与真机行为一致。
  ///
  /// **注意**：universal_ble 只向上层暴露 `serviceData` / `manufacturerDataList` /
  /// `name` 三类解析结果，**不暴露原始 scanRecord**，也没有 Flags（0x01）与
  /// Tx Power（0x0A）字段。因此这里只能还原它给得了的段：
  /// - `0x16` Service Data：补回 16 位 UUID 的两字节；
  /// - `0xFF` Manufacturer Data：补回 company id；
  /// - `0x09` Complete Local Name：名称的 UTF-8 字节。
  ///
  /// 原版 Android 的「原始数据」直接打印 `ScanResult.scanRecord.bytes`，
  /// 因此会多出 `01`/`0A` 两段。这里是**平台能力限制**，不是解析 bug；
  /// 详见 `docs/refactor/01-protocol.md`。
  Uint8List _buildRawAd(ub.BleDevice device) {
    final out = <int>[];

    void addAd(int type, List<int> value) {
      if (value.length > 252) return;
      out
        ..add(value.length + 1)
        ..add(type)
        ..addAll(value);
    }

    // Service Data（AD 0x16）：universal_ble 的 value 不含 UUID 两字节，补回去。
    for (final entry in device.serviceData.entries) {
      final uuidBytes = _uuid16LeBytes(entry.key);
      if (uuidBytes == null) continue;
      addAd(0x16, [...uuidBytes, ...entry.value]);
    }

    // Manufacturer Data（AD 0xFF）：company id 是小端，还原成原始两字节。
    for (final m in device.manufacturerDataList) {
      addAd(0xFF, [m.companyId & 0xFF, (m.companyId >> 8) & 0xFF, ...m.payload]);
    }

    // 本地名（AD 0x09）：系统未解析出名称时，协议层还能从原始字节兜底。
    final name = device.name;
    if (name != null && name.isNotEmpty) {
      addAd(0x09, utf8.encode(name));
    }

    return Uint8List.fromList(out);
  }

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
