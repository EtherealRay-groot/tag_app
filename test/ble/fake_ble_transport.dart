import 'dart:async';
import 'dart:typed_data';

import 'package:tag_app/ble/ble_transport.dart';
import 'package:tag_app/core/protocol/ble_ids.dart';

/// 可脚本化的传输层替身：手动喂扫描结果与通知，记录所有写入。
class FakeBleTransport implements BleTransport {
  final StreamController<BleScanResult> _scans =
      StreamController<BleScanResult>.broadcast();
  final Map<String, StreamController<bool>> _connectionControllers = {};
  final Map<String, StreamController<Uint8List>> _valueControllers = {};

  /// 每次 write 的 `deviceId|characteristic|hex`。
  final List<String> writeLog = [];

  /// 每次 read 的 `deviceId|characteristic`。
  final List<String> readLog = [];

  /// 按特征返回的读值；未配置的特征默认返回 "1.0"（用于 FFC8 版本号）。
  final Map<String, Uint8List> readValues = {
    charFfa9AccelThreshold.toLowerCase(): Uint8List.fromList([0x1E]),
  };

  /// 这些特征的 read 会抛异常（小写 UUID）。
  final Set<String> failingReads = {};

  /// 这些特征的 write 会抛异常（小写 UUID）。
  final Set<String> failingWrites = {};

  /// 连接请求记录：`deviceId|autoConnect`。
  final List<String> connectLog = [];

  /// 服务表，默认是完整 BP2001 设备。
  List<BleServiceInfo> services = fullDeviceServices();

  /// 让下一次 connect 抛异常（模拟连不上）。
  bool failConnect = false;

  /// 让 discoverServices 抛异常。
  bool failDiscover = false;

  bool bluetoothAvailable = true;
  bool bleSupported = true;
  bool permissionsGranted = true;

  /// 非空时 startScan 会等它完成，用来模拟平台回执迟到。
  Completer<void>? scanStartCompleter;

  /// 非空时 startScan 直接抛该异常。
  Object? scanStartError;

  int startScanCalls = 0;
  int stopScanCalls = 0;

  /// recordIBeaconTriple 登记计数与最近一次参数。
  int recordTripleCalls = 0;
  ({String mac, String uuidHex, int major, int minor})? lastRecordedTriple;

  @override
  void recordIBeaconTriple({
    required String mac,
    required String uuidHex,
    required int major,
    required int minor,
  }) {
    recordTripleCalls++;
    lastRecordedTriple = (
      mac: mac,
      uuidHex: uuidHex,
      major: major,
      minor: minor,
    );
  }

  /// 模拟 iOS：已建立绑定后 patchIBeacon 返回重建后的广播；为空表示不重建。
  Uint8List? patchedAd;
  int patchIBeaconCalls = 0;

  @override
  List<int>? patchIBeacon(List<int> rawAd, String mac) {
    patchIBeaconCalls++;
    final patched = patchedAd;
    return patched == null ? null : Uint8List.fromList(patched);
  }

  int _timestamp = 1700000000000;

  @override
  Stream<BleScanResult> get scans => _scans.stream;

  @override
  Future<void> startScan() async {
    startScanCalls++;
    final error = scanStartError;
    if (error != null) throw error;
    final gate = scanStartCompleter;
    if (gate != null) await gate.future;
  }

  @override
  Future<void> stopScan() async {
    stopScanCalls++;
  }

  @override
  Stream<bool> connectionState(String deviceId) => _connection(deviceId).stream;

  @override
  Future<void> connect(String deviceId, {bool autoConnect = false}) async {
    connectLog.add('$deviceId|$autoConnect');
    if (failConnect) throw StateError('connect failed');
    _connection(deviceId).add(true);
  }

  @override
  Future<void> disconnect(String deviceId) async {
    _connection(deviceId).add(false);
  }

  @override
  Future<List<BleServiceInfo>> discoverServices(String deviceId) async {
    if (failDiscover) throw StateError('discover failed');
    return services;
  }

  @override
  Future<Uint8List> read(
    String deviceId,
    String service,
    String characteristic,
  ) async {
    readLog.add('$deviceId|$characteristic');
    final key = characteristic.toLowerCase();
    if (failingReads.contains(key)) throw StateError('read failed');
    final value = readValues[key];
    if (value != null) return Uint8List.fromList(value);
    return Uint8List.fromList([0x31, 0x2E, 0x30]); // "1.0"
  }

  @override
  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    List<int> value,
  ) async {
    if (failingWrites.contains(characteristic.toLowerCase())) {
      throw StateError('write failed');
    }
    final hex = value
        .map((b) => (b & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0'))
        .join();
    writeLog.add('$deviceId|$characteristic|$hex');
  }

  @override
  Future<void> subscribe(
    String deviceId,
    String service,
    String characteristic,
  ) async {}

  @override
  Stream<Uint8List> values(
    String deviceId,
    String service,
    String characteristic,
  ) {
    return _value('$deviceId|$characteristic').stream;
  }

  @override
  Future<int> requestMtu(String deviceId, int mtu) async => mtu;

  @override
  Future<bool> isBluetoothAvailable() async => bluetoothAvailable;

  @override
  Future<bool> isBleSupported() async => bleSupported;

  @override
  Future<bool> requestPermissions() async => permissionsGranted;

  @override
  Future<bool> enableBluetooth() async {
    bluetoothAvailable = true;
    return true;
  }

  // ------------------------------------------------------------- 测试驱动

  StreamController<bool> _connection(String deviceId) => _connectionControllers
      .putIfAbsent(deviceId, () => StreamController<bool>.broadcast());

  StreamController<Uint8List> _value(String key) => _valueControllers
      .putIfAbsent(key, () => StreamController<Uint8List>.broadcast());

  /// 喂一个扫描结果。
  void emitScan({
    String deviceId = 'F0:C8:90:02:10:9B',
    String? name = 'K02109b',
    int rssi = -55,
    Uint8List? rawAd,
    int? intervalMs,
  }) {
    _timestamp += intervalMs ?? 100;
    _scans.add(
      BleScanResult(
        deviceId: deviceId,
        name: name,
        rssi: rssi,
        timestamp: _timestamp,
        rawAd: rawAd ?? bp2001Ad(),
      ),
    );
  }

  /// 喂一条 FFC4 文本 ACK。
  void emitAck(String deviceId, String ascii) {
    emitCharacteristic(deviceId, charFfc4Ack, ascii.codeUnits);
  }

  /// 喂一条 FFC8 参数值。
  void emitParamValue(String deviceId, List<int> bytes) {
    emitCharacteristic(deviceId, charFfc8ParamValue, bytes);
  }

  void emitCharacteristic(
    String deviceId,
    String characteristic,
    List<int> data,
  ) {
    _value('$deviceId|$characteristic').add(Uint8List.fromList(data));
  }

  /// 模拟设备掉线。
  void emitDisconnect(String deviceId) {
    _connection(deviceId).add(false);
  }

  Future<void> dispose() async {
    await _scans.close();
    for (final c in _connectionControllers.values) {
      await c.close();
    }
    for (final c in _valueControllers.values) {
      await c.close();
    }
  }
}

/// 完整 BP2001 服务表（FFC0 / FFA0 / FFD0 / DIS）。
///
/// [includeAccelThreshold] 为 false 时省略 0xFFA9（模拟旧固件/无阈值特征）。
List<BleServiceInfo> fullDeviceServices({bool includeAccelThreshold = true}) =>
    [
      BleServiceInfo(
        uuid: serviceFfc0.toLowerCase(),
        characteristics: [
          charFfc1Mode,
          charFfc2Name,
          charFfc3Password,
          charFfc4Ack,
          charFfc7ReadParam,
          charFfc8ParamValue,
          charF0caUnlock,
        ].map((e) => e.toLowerCase()).toList(),
      ),
      BleServiceInfo(
        uuid: serviceFfa0.toLowerCase(),
        characteristics: [
          charFfa1Uuid,
          charFfa2Major,
          charFfa3Minor,
          charFfa6Interval,
          charFfa7TxPower,
          charFfa8MeasurePower,
          if (includeAccelThreshold) charFfa9AccelThreshold,
        ].map((e) => e.toLowerCase()).toList(),
      ),
      BleServiceInfo(
        uuid: serviceFfd0.toLowerCase(),
        characteristics: [
          charFfd1Command,
          charFfd2CommandResponse,
        ].map((e) => e.toLowerCase()).toList(),
      ),
      const BleServiceInfo(
        uuid: '0000180a-0000-1000-8000-00805f9b34fb',
        characteristics: ['00002a26-0000-1000-8000-00805f9b34fb'],
      ),
    ];

/// 一份合法的 BP2001 广播：iBeacon 段 + 服务数据段 + 名称段。
Uint8List bp2001Ad({
  int battery = 0x0BBA,
  int intervalCode = 8,
  int txPower = 0,
  int status = 0x79,
  int major = 0x2A40,
  int minor = 1,
  int beaconStatusByte = 0x20,
}) {
  return Uint8List.fromList([
    0x02, 0x01, 0x06, //
    0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15, //
    0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1, //
    0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25, //
    (major >> 8) & 0xFF, major & 0xFF, //
    (minor >> 8) & 0xFF, minor & 0xFF, //
    status, //
    0x02, 0x0A, 0x00, //
    0x11, 0x16, 0x4C, 0x4B, //
    (battery >> 8) & 0xFF, battery & 0xFF, //
    intervalCode, txPower, //
    0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B, //
    // value[12] 状态字节：Bit[7:5]=001 资产标签 + 保留/运动 + 温湿度占位。
    beaconStatusByte, 0x00, 0x1C, 0x5D, 0x26, //
    0x08, 0x09, 0x4B, 0x30, 0x32, 0x31, 0x30, 0x39, 0x62,
  ]);
}

/// 十六进制串（可含空白）→ 字节。
Uint8List hexBytes(String hex) {
  final clean = hex.replaceAll(RegExp(r'\s+'), '');
  return Uint8List.fromList([
    for (var i = 0; i < clean.length; i += 2)
      int.parse(clean.substring(i, i + 2), radix: 16),
  ]);
}
