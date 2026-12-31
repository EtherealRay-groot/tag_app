import 'dart:typed_data';

/// 系统蓝牙未开启。控制器据此恢复未扫描状态并显示开启提示。
class BluetoothDisabledException implements Exception {
  final String? message;

  const BluetoothDisabledException([this.message]);

  @override
  String toString() => message ?? 'Bluetooth is not enabled.';
}

/// BLE 运行时权限未授予。
class BluetoothPermissionDeniedException implements Exception {
  const BluetoothPermissionDeniedException();

  @override
  String toString() => 'Bluetooth permission denied.';
}

/// 一次扫描回调的结果，已经是业务可直接消费的形态。
class BleScanResult {
  /// 平台给的不透明设备标识：Android 是 MAC，iOS 是 CBPeripheral UUID。
  final String deviceId;

  /// 系统解析出的名称（可能为 null，调用方再走 AD 兜底）。
  final String? name;

  /// 本次广播的 RSSI，dBm。
  final int rssi;

  /// 本包到达时刻（毫秒时间戳）。
  final int timestamp;

  /// 重建后的原始广播字节（含 AD 结构），供 `core/protocol` 解析。
  final Uint8List rawAd;

  /// 是否含 BP2001 的 Service Data（由上层用原始字节判定，这里只透传）。
  const BleScanResult({
    required this.deviceId,
    required this.name,
    required this.rssi,
    required this.timestamp,
    required this.rawAd,
  });
}

/// 服务发现结果的轻量投影，只保留「有哪些特征」。
class BleServiceInfo {
  final String uuid;
  final List<String> characteristics;

  const BleServiceInfo({required this.uuid, required this.characteristics});

  bool hasCharacteristic(String uuid) {
    final target = uuid.toLowerCase();
    return characteristics.any((c) => c.toLowerCase() == target);
  }
}

/// 唯一平台边界。
///
/// 业务层只认这个接口；`universal_ble` 的任何平台差异都必须收敛在实现里，
/// 上层（`ble/device_connection.dart` 以上）不允许 import universal_ble。
abstract class BleTransport {
  /// 扫描结果流。必须在 [startScan] 之前订阅，否则会丢首批回调。
  Stream<BleScanResult> get scans;

  Future<void> startScan();

  Future<void> stopScan();

  /// 连接状态流，`true` = 已连接。
  Stream<bool> connectionState(String deviceId);

  Future<void> connect(String deviceId, {bool autoConnect = false});

  Future<void> disconnect(String deviceId);

  Future<List<BleServiceInfo>> discoverServices(String deviceId);

  Future<Uint8List> read(
    String deviceId,
    String service,
    String characteristic,
  );

  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    List<int> value,
  );

  /// 订阅通知；失败（例如该特征不支持通知）时抛异常，由调用方决定是否忽略。
  Future<void> subscribe(
    String deviceId,
    String service,
    String characteristic,
  );

  /// 某个特征的通知数据流。
  Stream<Uint8List> values(
    String deviceId,
    String service,
    String characteristic,
  );

  Future<int> requestMtu(String deviceId, int mtu);

  /// 蓝牙是否可用（已开启）。
  Future<bool> isBluetoothAvailable();

  /// 蓝牙硬件是否支持 BLE。
  Future<bool> isBleSupported();

  /// 申请 BLE 所需运行时权限；返回是否全部授予。
  Future<bool> requestPermissions();

  /// 请求系统打开蓝牙（Android 会弹系统对话框）。
  Future<bool> enableBluetooth();

  /// 用连接后 GATT 读回的参数登记该设备的 iBeacon 三元组（精确绑定）。
  ///
  /// iOS 上 CLBeacon 只给 (UUID, Major, Minor) 不给 MAC，扫描期只能靠
  /// RSSI 猜；而连接读回的参数是设备亲口报的真相，登记后即成精确映射。
  /// 不支持的平台是 no-op（默认实现）。
  void recordIBeaconTriple({
    required String mac,
    required String uuidHex,
    required int major,
    required int minor,
  }) {}

  /// 若当前设备已有 iBeacon 绑定，用绑定值重建广播并返回新字节；否则返回 null。
  ///
  /// 仅 iOS 需要（CoreBluetooth 剥离 0xFF 厂商数据）；默认不处理。
  List<int>? patchIBeacon(List<int> rawAd, String mac) => null;
}
