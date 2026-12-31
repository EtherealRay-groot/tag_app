import 'dart:typed_data';

import '../core/protocol/sensor_data.dart';

/// 单设备的连接状态。
enum ConnStatus { disconnected, connecting, connected }

/// 详情页展示/编辑的参数集合。
///
/// 字段对应原 `BleScannerUiState` 里的 `detail*` 一组值，但挂在设备上而不是全局，
/// 避免多设备时后连上的设备覆盖前一页的值。
class DeviceDetail {
  /// 广播里解析出的 MAC（无冒号），仅用于展示；**不要**拿它去查连接池。
  final String mac;

  /// 设备名称。
  final String name;

  /// iBeacon UUID，32 位大写 HEX。
  final String uuid;

  final int major;
  final int minor;

  /// UUID/Major/Minor 是否已经由广播、回读或用户编辑确认过。
  final bool identityConfirmed;

  /// 发射功率的协议编码（1~8），不是 dBm。
  final int txPowerCode;

  /// 广播间隔编码（1~16）。
  final int intervalCode;

  /// 参考功率 dBm（-100~-30）。
  final int measurePower;

  /// 设备是否暴露 FFA9（决定详情页是否显示灵敏度设置行）。
  final bool supportsAccelThreshold;

  /// 当前加速度传感器灵敏度阈值（1~255，值越大越不灵敏）；未读到为 null。
  final int? accelThreshold;

  /// 用户最近一次输入的明文密码，用于详情页 Password 行回显。
  final String password;

  const DeviceDetail({
    this.mac = '',
    this.name = '',
    this.uuid = '',
    this.major = 0,
    this.minor = 0,
    this.identityConfirmed = false,
    this.txPowerCode = 2,
    this.intervalCode = 0,
    this.measurePower = 0,
    this.supportsAccelThreshold = false,
    this.accelThreshold,
    this.password = '',
  });

  DeviceDetail copyWith({
    String? mac,
    String? name,
    String? uuid,
    int? major,
    int? minor,
    bool? identityConfirmed,
    int? txPowerCode,
    int? intervalCode,
    int? measurePower,
    bool? supportsAccelThreshold,
    int? accelThreshold,
    bool clearAccelThreshold = false,
    String? password,
  }) {
    return DeviceDetail(
      mac: mac ?? this.mac,
      name: name ?? this.name,
      uuid: uuid ?? this.uuid,
      major: major ?? this.major,
      minor: minor ?? this.minor,
      identityConfirmed: identityConfirmed ?? this.identityConfirmed,
      txPowerCode: txPowerCode ?? this.txPowerCode,
      intervalCode: intervalCode ?? this.intervalCode,
      measurePower: measurePower ?? this.measurePower,
      supportsAccelThreshold:
          supportsAccelThreshold ?? this.supportsAccelThreshold,
      accelThreshold:
          clearAccelThreshold ? null : (accelThreshold ?? this.accelThreshold),
      password: password ?? this.password,
    );
  }
}

/// 一个扫描到的设备的完整视图状态。
class DeviceState {
  final String id;
  final String name;
  final int rssi;

  /// 与上一包广播的间隔毫秒；首包为 0。
  final int scanIntervalMs;

  /// 本包到达时刻（毫秒）。
  final int timestamp;

  /// 重建后的原始广播字节。
  final Uint8List rawAd;

  /// 原始 AD 结构，供「AD Structures」展开面板使用。
  final List<AdStructure> adStructures;

  /// 广播遥测；不含合法 0x16 时为 null（这类设备不会被加入列表）。
  final SensorData? sensorData;

  /// 广播 AD 0x16 字节 6-11 解析出的设备 MAC（12 位大写 HEX，无冒号）。
  ///
  /// - Android：平台 `id` 本身就是 MAC，两者一致；
  /// - iOS：`id` 是 CBPeripheral UUID，**只有这里能拿到真实 MAC**。
  ///
  /// 仅用于展示与筛选，连接仍然只用 [id]。
  final String mac;

  final ConnStatus conn;
  final bool authenticated;
  final DeviceDetail detail;

  /// 详情页参数是否已回读完毕（控制顶部进度条）。
  final bool paramsLoaded;

  /// iBeacon 三元组是否已经 GATT 精确绑定（连接读回后置位，永不清除）。
  ///
  /// iOS 上扫描期 Major/Minor 是 CLBeacon 按 RSSI 猜的，不可信；
  /// 置位后广播值才等于设备真实参数，列表才能放心显示。
  final bool exactBeaconBound;

  final String firmware;

  const DeviceState({
    required this.id,
    required this.name,
    required this.rssi,
    required this.scanIntervalMs,
    required this.timestamp,
    required this.rawAd,
    required this.adStructures,
    this.sensorData,
    this.mac = '',
    this.conn = ConnStatus.disconnected,
    this.authenticated = false,
    this.detail = const DeviceDetail(),
    this.paramsLoaded = false,
    this.exactBeaconBound = false,
    this.firmware = '',
  });

  /// 列表/详情页展示用的地址：优先广播里的 MAC，拿不到才退回平台 [id]。
  ///
  /// iOS 的 [id] 是 UUID，直接显示会很难看；Android 两者一致，行为不变。
  String get displayAddress => mac.isNotEmpty ? mac : id;

  /// 当前展开的设备是否已经「失联」：超过 [lostAfterMs] 没收到新广播。
  ///
  /// 展开的设备会被钉在列表里（即使移出范围），但它的 RSSI/电量都是最后一包的
  /// 陈旧值，界面要能提示用户「该设备已不在范围内」。
  ///
  /// 阈值取 10 分钟：BP2001 广播间隔本身可能是 1000ms，且停止扫描后不再有新包，
  /// 过小的阈值会误报；10 分钟足够区分「暂时没刷新」与「真的拿走了」。
  bool isStale({int? nowMs, int lostAfterMs = 10 * 60 * 1000}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return timestamp > 0 && now - timestamp > lostAfterMs;
  }

  DeviceState copyWith({
    String? name,
    int? rssi,
    int? scanIntervalMs,
    int? timestamp,
    Uint8List? rawAd,
    List<AdStructure>? adStructures,
    SensorData? sensorData,
    String? mac,
    ConnStatus? conn,
    bool? authenticated,
    DeviceDetail? detail,
    bool? paramsLoaded,
    bool? exactBeaconBound,
    String? firmware,
  }) {
    return DeviceState(
      id: id,
      name: name ?? this.name,
      rssi: rssi ?? this.rssi,
      scanIntervalMs: scanIntervalMs ?? this.scanIntervalMs,
      timestamp: timestamp ?? this.timestamp,
      rawAd: rawAd ?? this.rawAd,
      adStructures: adStructures ?? this.adStructures,
      sensorData: sensorData ?? this.sensorData,
      mac: mac ?? this.mac,
      conn: conn ?? this.conn,
      authenticated: authenticated ?? this.authenticated,
      detail: detail ?? this.detail,
      paramsLoaded: paramsLoaded ?? this.paramsLoaded,
      exactBeaconBound: exactBeaconBound ?? this.exactBeaconBound,
      firmware: firmware ?? this.firmware,
    );
  }
}

/// 全局状态。
class AppState {
  final bool isScanning;

  /// 蓝牙未开启。
  final bool bluetoothEnabled;

  /// 硬件不支持 BLE。
  final bool bleSupported;

  /// 运行时权限是否已授予。
  final bool permissionGranted;

  /// 扫描页顶部红字。
  final String? errorMessage;

  /// 扫描缓冲：所有通过 RSSI 阈值的设备，按 deviceId 索引。
  final Map<String, DeviceState> devices;

  /// 首次发现顺序（偏差 D2：原版是 HashMap 迭代顺序）。
  final List<String> order;

  /// 当前展开遥测面板的设备（同时只能展开一个）。
  final String? expandedDeviceId;

  /// 弹窗/详情页当前操作的设备。
  final String? activeDeviceId;

  final bool showPasswordDialog;
  final String? passwordError;

  final bool showQrScanner;

  final String filterText;
  final String majorFilter;
  final String minorFilter;
  final int rssiFilter;

  /// 详情页顶部的操作结果文案。
  final String? editResult;

  /// 是否在详情页。
  final bool showDetailPage;

  const AppState({
    this.isScanning = false,
    this.bluetoothEnabled = false,
    this.bleSupported = true,
    this.permissionGranted = false,
    this.errorMessage,
    this.devices = const {},
    this.order = const [],
    this.expandedDeviceId,
    this.activeDeviceId,
    this.showPasswordDialog = false,
    this.passwordError,
    this.showQrScanner = false,
    this.filterText = '',
    this.majorFilter = '',
    this.minorFilter = '',
    this.rssiFilter = 60,
    this.editResult,
    this.showDetailPage = false,
  });

  DeviceState? get activeDevice =>
      activeDeviceId == null ? null : devices[activeDeviceId];

  /// 已连接设备，保持发现顺序。
  List<DeviceState> get connectedDevices => order
      .map((id) => devices[id])
      .whereType<DeviceState>()
      .where((d) => d.conn == ConnStatus.connected)
      .toList();

  /// 未连接设备，保持发现顺序。
  List<DeviceState> get scannedDevices => order
      .map((id) => devices[id])
      .whereType<DeviceState>()
      .where((d) => d.conn != ConnStatus.connected)
      .toList();

  AppState copyWith({
    bool? isScanning,
    bool? bluetoothEnabled,
    bool? bleSupported,
    bool? permissionGranted,
    String? errorMessage,
    bool clearError = false,
    Map<String, DeviceState>? devices,
    List<String>? order,
    String? expandedDeviceId,
    bool clearExpanded = false,
    String? activeDeviceId,
    bool clearActive = false,
    bool? showPasswordDialog,
    String? passwordError,
    bool clearPasswordError = false,
    bool? showQrScanner,
    String? filterText,
    String? majorFilter,
    String? minorFilter,
    int? rssiFilter,
    String? editResult,
    bool clearEditResult = false,
    bool? showDetailPage,
  }) {
    return AppState(
      isScanning: isScanning ?? this.isScanning,
      bluetoothEnabled: bluetoothEnabled ?? this.bluetoothEnabled,
      bleSupported: bleSupported ?? this.bleSupported,
      permissionGranted: permissionGranted ?? this.permissionGranted,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      devices: devices ?? this.devices,
      order: order ?? this.order,
      expandedDeviceId:
          clearExpanded ? null : (expandedDeviceId ?? this.expandedDeviceId),
      activeDeviceId: clearActive ? null : (activeDeviceId ?? this.activeDeviceId),
      showPasswordDialog: showPasswordDialog ?? this.showPasswordDialog,
      passwordError:
          clearPasswordError ? null : (passwordError ?? this.passwordError),
      showQrScanner: showQrScanner ?? this.showQrScanner,
      filterText: filterText ?? this.filterText,
      majorFilter: majorFilter ?? this.majorFilter,
      minorFilter: minorFilter ?? this.minorFilter,
      rssiFilter: rssiFilter ?? this.rssiFilter,
      editResult: clearEditResult ? null : (editResult ?? this.editResult),
      showDetailPage: showDetailPage ?? this.showDetailPage,
    );
  }
}
