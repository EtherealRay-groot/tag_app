import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ble/ble_transport.dart';
import '../ble/device_connection.dart';
import '../ble/universal_ble_transport.dart';
import '../core/protocol/ble_ids.dart';
import '../core/protocol/device_type.dart';
import '../core/protocol/labels.dart';
import '../core/protocol/param_codec.dart';
import '../core/protocol/scan_prefilter.dart';
import '../core/protocol/sensor_data.dart';
import '../core/protocol/timings.dart';
import '../debug/ble_log.dart';
import '../l10n/s.dart';
import 'app_state.dart';

/// 传输层实现。测试里用 `overrideWithValue(FakeBleTransport())` 替换。
final bleTransportProvider = Provider<BleTransport>((ref) {
  return UniversalBleTransport();
});

final appControllerProvider = NotifierProvider<AppController, AppState>(
  AppController.new,
);

/// 全局协调器：扫描、连接重试、密码、参数回读、写保护、解除报警。
///
/// 所有异步回调都绑定自己的 deviceId（通过 [DeviceConnection] 实例），
/// 因此多设备同时连接时不会互相覆盖状态。
class AppController extends Notifier<AppState> {
  late BleTransport _transport;
  StreamSubscription<BleScanResult>? _scanSub;

  /// 扫描缓冲：所有解析为 BP2001 的设备，按 deviceId 索引（插入序 = 发现顺序）。
  final Map<String, DeviceState> _buffer = {};

  final Map<String, DeviceConnection> _connections = {};
  final Map<String, int> _retryCount = {};
  final Map<String, int> _attempt = {};
  final Map<String, List<int>> _pendingReads = {};
  final Set<String> _paramWritePending = {};
  final Map<String, int> _pendingAccelThreshold = {};
  final Map<String, Timer> _accelThresholdTimers = {};
  final Map<String, Timer> _connectTimeouts = {};
  final Map<String, Timer> _paramsLoadedTimers = {};

  /// 本次连接尝试是否已经给出结论，防止「外层超时」与「onReady(false)」双重触发重试。
  final Set<String> _connectSettled = {};

  Timer? _scanTimeout;
  Timer? _throttle;
  Timer? _passwordTimer;
  Timer? _rescanTimer;

  /// 每次开始/停止扫描递增；异步开始的回执只允许更新自己那一轮的状态。
  int _scanEpoch = 0;

  int _lastFlush = 0;
  bool _disposed = false;

  /// 参数写入保护窗口内的参数码。
  static const Set<int> _guardedCodes = {0x03, 0x04, 0x05};

  /// 已读到的身份参数码（0x00/0x01/0x02），凑齐三项即登记精确 iBeacon 绑定。
  final Map<String, Set<int>> _identityReadCodes = {};

  @override
  AppState build() {
    _transport = ref.watch(bleTransportProvider);
    ref.onDispose(_dispose);
    _scanSub = _transport.scans.listen(
      _onScanResult,
      onError: (Object e) {
        state = state.copyWith(errorMessage: 'Scan failed: $e');
      },
    );
    unawaited(Future.microtask(_probeCapabilities));
    return const AppState();
  }

  void _dispose() {
    _disposed = true;
    _scanSub?.cancel();
    _scanTimeout?.cancel();
    _throttle?.cancel();
    _passwordTimer?.cancel();
    _rescanTimer?.cancel();
    for (final t in _connectTimeouts.values) {
      t.cancel();
    }
    for (final t in _paramsLoadedTimers.values) {
      t.cancel();
    }
    for (final t in _accelThresholdTimers.values) {
      t.cancel();
    }
    _pendingAccelThreshold.clear();
    _accelThresholdTimers.clear();
    for (final c in _connections.values) {
      unawaited(c.close());
    }
    _connections.clear();
  }

  // ------------------------------------------------------------ 能力探测

  Future<void> _probeCapabilities() async {
    try {
      final supported = await _transport.isBleSupported();
      if (_disposed) return;
      final enabled = await _transport.isBluetoothAvailable();
      if (_disposed) return;
      final granted = await _transport.requestPermissions();
      if (_disposed) return;
      state = state.copyWith(
        bleSupported: supported,
        bluetoothEnabled: enabled,
        permissionGranted: granted,
      );
    } catch (_) {
      // 探测失败保持默认值，用户点扫描时会再报错。
    }
  }

  /// 「Enable」按钮：请求开启蓝牙后刷新一次状态。
  Future<void> enableBluetooth() async {
    try {
      await _transport.enableBluetooth();
    } catch (_) {}
    final enabled = await _transport.isBluetoothAvailable();
    if (_disposed) return;
    state = state.copyWith(bluetoothEnabled: enabled);
    if (enabled) await startScan();
  }

  Future<void> requestPermissions() async {
    final granted = await _transport.requestPermissions();
    if (_disposed) return;
    state = state.copyWith(permissionGranted: granted);
    if (granted) await startScan();
  }

  // ------------------------------------------------------------------ 扫描

  Future<void> startScan({bool restart = false}) async {
    if (state.isScanning) {
      if (!restart) return;
      await stopScan();
    }

    if (restart) {
      // 下拉刷新才清掉断开设备；普通重启保留本轮已入列的设备。
      final keep = state.devices.values
          .where((d) => d.conn != ConnStatus.disconnected)
          .map((d) => d.id)
          .toSet();
      _buffer.removeWhere((id, _) => !keep.contains(id));
      state = state.copyWith(
        devices: {
          for (final id in keep)
            if (state.devices[id] != null) id: state.devices[id]!,
        },
        order: state.order.where(keep.contains).toList(),
        clearError: true,
      );
    } else {
      state = state.copyWith(clearError: true);
    }

    if (!state.bleSupported) return;

    final requestId = ++_scanEpoch;
    // 先亮出停止按钮，不等平台回执。Android 大量广播回调占住主线程时，
    // startScan 的回执可能迟到二十多秒；若等回执才把 isScanning 置真，
    // 用户会以为没有开始、继续点刷新，从而发出重叠的启动/停止请求。
    state = state.copyWith(
      isScanning: true,
      bluetoothEnabled: true,
      clearError: true,
    );
    _scanTimeout?.cancel();
    _scanTimeout = Timer(scanPeriod, stopScan);

    try {
      await _transport.startScan();
    } on BluetoothDisabledException {
      if (_disposed || requestId != _scanEpoch) return;
      if (state.isScanning) {
        _scanTimeout?.cancel();
        _scanTimeout = null;
        state = state.copyWith(
          isScanning: false,
          bluetoothEnabled: false,
          // 原版这条文案不走 AppStrings，恒为英文。
          errorMessage: 'Bluetooth is not enabled.',
        );
      }
    } catch (e) {
      if (_disposed || requestId != _scanEpoch) return;
      if (state.isScanning) {
        _scanTimeout?.cancel();
        _scanTimeout = null;
        state = state.copyWith(
          isScanning: false,
          errorMessage: 'Scan failed: $e',
        );
      }
    }
  }

  Future<void> refreshScannedDevices() => startScan(restart: true);

  /// iOS 回前台恢复扫描。
  ///
  /// iOS 退后台后 CoreBluetooth 停止投递广播；回前台时底层扫描可能已停，
  /// 而 isScanning 仍为 true（停止按钮还在），列表从此永远收不到包。
  /// 这里在不改状态、不清列表、不动 5 分钟计时的前提下重启底层扫描
  /// （startScan 内部会一并重启 CoreLocation 测距）。
  Future<void> resumeScan() async {
    if (_disposed || !state.isScanning || !state.bleSupported) return;
    bleLog('controller.resumeScan: restarting native scan after resume');
    try {
      await _transport.stopScan();
      await _transport.startScan();
    } catch (e) {
      bleLog('controller.resumeScan caught $e');
    }
  }

  Future<void> stopScan() async {
    if (!state.isScanning) return;
    _scanEpoch++;
    _scanTimeout?.cancel();
    _scanTimeout = null;
    state = state.copyWith(isScanning: false);
    try {
      await _transport.stopScan();
    } catch (e) {
      bleLog('controller.stopScan caught $e');
      // 原版停止失败只打日志，不改状态。
    }
  }

  void _onScanResult(BleScanResult result) {
    // 停止后平台可能还排着一批已发出的广播回调（大量广播下主线程回包会迟到）。
    // 用户点了停止就应立即冻结列表；迟到的旧轮回调不能继续写入。
    if (!state.isScanning) return;
    // RSSI 无效（iOS 保留值 127 / 非负值）的设备直接丢弃。
    // 平台上这类包没有可信信号强度，显示出来只会被误当成「很远的设备」。
    if (result.rssi >= 0) return;
    // 扫描热路径先做轻量协议特征预筛：周围大量无关 BLE 广播不进入完整
    // AD 解析，避免每条回调都在 UI isolate 上分配一堆结构对象。
    if (!mayContainBp2001Advertisement(result.rawAd)) return;
    // 不能按字节值裁尾部 0x00：这里的 rawAd 由 universal_ble 重建，没有
    // scanRecord 的尾部填充；MAC 末字节等有效载荷可能正好是 0x00。
    // AD TLV 遇到 length=0 本身就会停止，真实填充也不影响解析。
    final structures = parseAdStructures(result.rawAd);
    // 唯一准入判据：AD 0x16 且 4C 4B。没有 Scan Response 就不显示。
    if (!hasBp2001ServiceData(structures)) return;

    final sensor = parseSensorData(structures);

    // 设备类型过滤：广播协议 BP1004v1.02 的 0x16 服务数据 value[12]
    // Bit[7:5] 标识信标类型，001（资产标签）才是本 App 的目标设备；
    // 000 标准信标、010 人员工卡、以及没有状态字节的老固件 12 字节包
    // 一律不准入，避免周围无关 BLE 信标混进列表。
    if (sensor?.deviceType != DeviceType.assetTag) return;
    final rawName = result.name;
    final name = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : (deviceNameFromAd(structures) ?? 'Unknown');

    final prev = _buffer[result.deviceId] ?? state.devices[result.deviceId];
    // iOS CoreBluetooth 繁忙时会批量投递发现回调，universal_ble 的 native
    // 时间戳是回调执行时刻（UniversalBlePlugin.swift didDiscover 里 Date()），
    // 同一设备的两次回调可能只差 1ms。设备真实广播周期是 intervalCode×100ms，
    // 明显小于周期一半的差值是投递伪影：保留上一次可信间隔（粘滞），不显示。
    var interval = prev == null ? 0 : result.timestamp - prev.timestamp;
    final expectedPeriodMs = intervalCodeToMs(sensor?.intervalCode ?? 0);
    if (expectedPeriodMs > 0 && interval < expectedPeriodMs ~/ 2) {
      interval = prev?.scanIntervalMs ?? 0;
    }
    final initialDetail = prev?.detail ?? const DeviceDetail();
    final broadcastUuid = sensor?.uuidHex ?? '';
    final broadcastMajor = sensor?.major ?? 0;
    final broadcastMinor = sensor?.minor ?? 0;
    final hasBroadcastIdentity =
        broadcastUuid.isNotEmpty || broadcastMajor != 0 || broadcastMinor != 0;
    final detail = initialDetail.identityConfirmed
        ? initialDetail
        : initialDetail.copyWith(
            uuid: broadcastUuid,
            major: broadcastMajor,
            minor: broadcastMinor,
            identityConfirmed: hasBroadcastIdentity,
          );

    _buffer[result.deviceId] = DeviceState(
      id: result.deviceId,
      name: name,
      rssi: result.rssi,
      scanIntervalMs: interval > 0 ? interval : 0,
      timestamp: result.timestamp,
      rawAd: result.rawAd,
      adStructures: structures,
      sensorData: sensor,
      // iOS 拿不到平台 MAC（deviceId 是 UUID），真实地址只能来自广播 AD 0x16。
      // 某包缺这一字段时保留上一包解析出的值，避免列表地址来回跳。
      mac: (sensor != null && sensor.macAddress.isNotEmpty)
          ? sensor.macAddress
          : (prev?.mac ?? ''),
      conn: prev?.conn ?? ConnStatus.disconnected,
      authenticated: prev?.authenticated ?? false,
      detail: detail,
      paramsLoaded: prev?.paramsLoaded ?? false,
      exactBeaconBound: prev?.exactBeaconBound ?? false,
      firmware: prev?.firmware ?? '',
    );
    _scheduleFlush();
  }

  /// 前沿节流：最多每 [listThrottle] 刷新一次列表，保证最后一包不会丢。
  void _scheduleFlush() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final elapsed = now - _lastFlush;
    if (elapsed >= listThrottle.inMilliseconds) {
      _flush();
      return;
    }
    _throttle ??= Timer(
      Duration(milliseconds: listThrottle.inMilliseconds - elapsed),
      () {
        _throttle = null;
        _flush();
      },
    );
  }

  void _flush() {
    if (_disposed) return;
    _lastFlush = DateTime.now().millisecondsSinceEpoch;
    final threshold = -(state.rssiFilter + 40);
    // 已经进入列表的设备要保持可见：后续 RSSI 波动只更新数据，不改变
    // 入列资格；门槛调整（setRssiFilter）或下拉刷新清空时，才会重新按
    // 门槛筛选。
    final pinned = state.expandedDeviceId;
    final previous = state.devices;
    final devices = <String, DeviceState>{};
    final order = <String>[];
    final seen = <String>{};
    for (final id in state.order) {
      final old = previous[id];
      if (old != null && seen.add(id)) {
        devices[id] = old;
        order.add(id);
      }
    }
    for (final entry in _buffer.entries) {
      final d = entry.value;
      // 已连接/连接中的设备始终保留，避免信号波动时从列表消失。
      if (d.conn == ConnStatus.disconnected &&
          d.rssi < threshold &&
          entry.key != pinned &&
          !previous.containsKey(entry.key)) {
        continue;
      }
      devices[entry.key] = d;
      if (seen.add(entry.key)) order.add(entry.key);
    }
    state = state.copyWith(devices: devices, order: order);
  }

  // ------------------------------------------------------------- 展开/筛选

  void toggleExpanded(String id) {
    final collapsing = state.expandedDeviceId == id;
    state = state.copyWith(
      expandedDeviceId: collapsing ? null : id,
      clearExpanded: collapsing,
    );
    // 展开（选中）一台设备时，iOS 上把它与当前 CLBeacon 绑定：
    // CLBeacon 只给 UUID/Major/Minor、不给 MAC，无法自动关联，
    // 只能借「用户此刻选中的就是这台」来确定对应关系。
    if (!collapsing) {
      final dev = state.devices[id];
      final transport = _transport;
      if (dev != null &&
          dev.mac.isNotEmpty &&
          !(transport is UniversalBleTransport &&
              transport.hasIBeaconBinding(dev.mac)) &&
          transport is UniversalBleTransport) {
        final bound = transport.bindIBeaconSelected(
          mac: dev.mac,
          rssi: dev.rssi,
        );
        if (bound) {
          // 绑定成功后立刻用当前包重算一次，用户不用等下一包广播。
          final rebuilt = transport.patchIBeacon(dev.rawAd, dev.mac);
          if (rebuilt != null) {
            final structures = parseAdStructures(rebuilt);
            final sensor = parseSensorData(structures);
            _buffer[id] = dev.copyWith(
              rawAd: Uint8List.fromList(rebuilt),
              adStructures: structures,
              sensorData: sensor ?? dev.sensorData,
              detail: sensor == null
                  ? dev.detail
                  : dev.detail.copyWith(
                      uuid: sensor.uuidHex.isNotEmpty
                          ? sensor.uuidHex
                          : dev.detail.uuid,
                      major: sensor.major,
                      minor: sensor.minor,
                      identityConfirmed: true,
                    ),
            );
            state = state.copyWith(
              devices: {...state.devices, id: _buffer[id]!},
            );
          }
          bleLog('ibeacon: bound selected device ${dev.mac}');
        }
      }
    }
    // 展开/收起会改变「钉住」的设备，立即重算一次列表：
    // 收起后该设备若已掉出范围，要马上消失，而不是等下一包广播。
    _lastFlush = 0;
    _flush();
  }

  void setFilterText(String value) => state = state.copyWith(filterText: value);

  void setMajorFilter(String value) =>
      state = state.copyWith(majorFilter: value);

  void setMinorFilter(String value) =>
      state = state.copyWith(minorFilter: value);

  void setRssiFilter(int value) {
    state = state.copyWith(rssiFilter: value);
    // 门槛一变就立即生效：先 _flush 把缓存里现在够格的设备合并进来，
    // 再重筛把低于新门槛的断连设备（含之前已入列的）马上移出，
    // 不等下拉刷新（用户要求过滤设置直接对现在扫到的设备生效）。
    _lastFlush = 0;
    _flush();
    _applyRssiThreshold();
  }

  /// 按当前门槛重筛 [state.devices]：只移除断连且低于门槛的设备，
  /// 已连接/连接中与展开（钉住）的设备保留，与 [_flush] 的保留规则一致。
  void _applyRssiThreshold() {
    final threshold = -(state.rssiFilter + 40);
    final pinned = state.expandedDeviceId;
    final devices = <String, DeviceState>{};
    final order = <String>[];
    for (final id in state.order) {
      final d = state.devices[id];
      if (d == null) continue;
      if (id != pinned &&
          d.conn == ConnStatus.disconnected &&
          d.rssi < threshold) {
        continue;
      }
      devices[id] = d;
      order.add(id);
    }
    state = state.copyWith(devices: devices, order: order);
  }

  // ------------------------------------------------------------------ 连接

  Future<void> connect(String id) async {
    final dev = state.devices[id];
    if (dev == null || dev.conn != ConnStatus.disconnected) return;
    _retryCount.remove(id);
    // 注意：**不要**在连接前停扫描。
    // 实测（vivo V2072A / Android 13）停扫描后立刻 connectGatt 会稳定拿到
    // GATT status 133；原版之所以能一次连上，就是因为它一直保持扫描。
    await _tryConnect(id, 1);
  }

  Future<void> _tryConnect(String id, int attempt) async {
    if (_disposed) return;

    final old = _connections.remove(id);
    if (old != null) await old.close();
    _connectTimeouts.remove(id)?.cancel();
    _pendingAccelThreshold.remove(id);
    _accelThresholdTimers.remove(id)?.cancel();
    _attempt[id] = attempt;
    _connectSettled.remove(id);

    final conn = DeviceConnection(deviceId: id, transport: _transport);
    _wire(conn, id);
    _connections[id] = conn;

    _updateDevice(
      id,
      (d) => d.copyWith(conn: ConnStatus.connecting),
      createIfMissing: true,
    );
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }

    // 外层 30s 兜底：仍在连接中则强制 close，借失败回调进入重试。
    _connectTimeouts[id] = Timer(connectOuterTimeout, () {
      final dev = state.devices[id];
      if (dev?.conn == ConnStatus.connecting) {
        unawaited(_connections[id]?.close());
        _handleReady(id, false);
      }
    });

    // 第 2、4 次走后台连接，第 1、3 次直连（与原版 attempt%2==0 一致）。
    await conn.connect(autoConnect: attempt.isEven);
  }

  void _wire(DeviceConnection conn, String id) {
    conn.onReady = (ok) {
      if (_connections[id] != conn) return;
      _handleReady(id, ok);
    };
    conn.onDisconnected = () {
      if (_connections[id] != conn) return;
      _handleUnexpectedDisconnect(id);
    };
    conn.onError = (error) {
      if (_connections[id] != conn) return;
      state = state.copyWith(errorMessage: _describeBleError(error));
    };
    conn.onPassword = (ok, error) {
      if (_connections[id] != conn) return;
      _handlePasswordResult(id, ok, error);
    };
    conn.onPasswordChanged = (ok, error) {
      if (_connections[id] != conn) return;
      state = state.copyWith(
        editResult: ok
            ? '✅ ${S('密码修改成功', 'Password changed')}'
            : '❌ ${error ?? S('修改失败', 'Failed')}',
      );
    };
    conn.onParam = (ok, error) {
      if (_connections[id] != conn) return;
      state = state.copyWith(
        editResult: ok
            ? '✅ ${S('修改成功', 'Modified successfully')}'
            : '❌ ${error ?? S('修改失败', 'Modification failed')}',
      );
    };
    conn.onUnlock = (ok, error) {
      if (_connections[id] != conn) return;
      state = state.copyWith(
        editResult: ok
            ? '✅ ${S('报警已解除', 'Alarm cleared')}'
            : '❌ ${error ?? S('解除失败', 'Unlock failed')}',
      );
    };
    conn.onAccelThreshold = (ok, error) {
      if (_connections[id] != conn) return;
      _handleAccelThresholdResult(id, ok, error);
    };
    conn.onParamRead = (reading) {
      if (_connections[id] != conn) return;
      _applyParamReading(id, reading);
    };
  }

  void _handleReady(String id, bool ok) {
    _connectTimeouts.remove(id)?.cancel();
    // 一次尝试只结算一次（外层 30s 超时与内层 15s 失败可能同时到达）。
    if (!_connectSettled.add(id)) return;

    if (ok) {
      _retryCount.remove(id);
      _updateDevice(id, (d) => d.copyWith(conn: ConnStatus.connected));
      state = state.copyWith(
        activeDeviceId: id,
        showPasswordDialog: true,
        clearPasswordError: true,
        clearError: true,
      );
      // 连接成功后补读固件版本（不展示，仅诊断用）。
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        unawaited(_readFirmware(id));
        // 同时直读 iBeacon 三元组（新固件把 FFA1/2/3 放开为可读）。
        unawaited(_readIdentity(id));
      });
      return;
    }

    final retries = _retryCount[id] ?? 0;
    final attempt = _attempt[id] ?? 1;

    if (retries < maxConnectionRetries) {
      _retryCount[id] = retries + 1;
      final next = attempt + 1;
      final delay = next == 2 ? retryDelayFirst : retryDelayRest;
      if (state.activeDeviceId == id && state.showPasswordDialog) {
        state = state.copyWith(
          showPasswordDialog: false,
          clearPasswordError: true,
        );
      }
      Timer(delay, () {
        if (!_disposed) unawaited(_tryConnect(id, next));
      });
      return;
    }

    // 重试耗尽。
    _retryCount.remove(id);
    unawaited(_connections.remove(id)?.close());
    _updateDevice(
      id,
      (d) => d.copyWith(conn: ConnStatus.disconnected, authenticated: false),
    );
    final message = S('连接失败，请重试', 'Connection failed, try again');
    state = state.copyWith(
      showPasswordDialog: false,
      clearPasswordError: true,
      errorMessage: message,
    );
  }

  void _handleUnexpectedDisconnect(String id) {
    _pendingReads.remove(id);
    _paramWritePending.remove(id);
    _pendingAccelThreshold.remove(id);
    _accelThresholdTimers.remove(id)?.cancel();
    _updateDevice(
      id,
      (d) => d.copyWith(conn: ConnStatus.disconnected, authenticated: false),
    );
    state = state.copyWith(
      showPasswordDialog: false,
      clearPasswordError: true,
      showDetailPage: state.activeDeviceId == id ? false : state.showDetailPage,
      clearEditResult: state.activeDeviceId == id,
    );
  }

  Future<void> _readFirmware(String id) async {
    final fw = await _connections[id]?.readFirmware();
    if (_disposed || fw == null || fw.isEmpty) return;
    _updateDevice(id, (d) => d.copyWith(firmware: fw));
  }

  /// 主动断开：关闭会话、清弹窗，并按原版节流重建扫描。
  Future<void> disconnect(String id) async {
    await _connections.remove(id)?.close();
    _retryCount.remove(id);
    _connectTimeouts.remove(id)?.cancel();
    _pendingReads.remove(id);
    _paramWritePending.remove(id);
    _pendingAccelThreshold.remove(id);
    _accelThresholdTimers.remove(id)?.cancel();
    _paramsLoadedTimers.remove(id)?.cancel();

    _updateDevice(
      id,
      (d) => d.copyWith(conn: ConnStatus.disconnected, authenticated: false),
    );

    if (state.activeDeviceId == id) {
      state = state.copyWith(
        showPasswordDialog: false,
        clearPasswordError: true,
        showDetailPage: false,
        clearEditResult: true,
      );
    }

    _rescanTimer?.cancel();
    _rescanTimer = Timer(rescanStopDelay, () async {
      await stopScan();
      _rescanTimer = Timer(rescanStartDelay, () {
        if (!_disposed) unawaited(startScan());
      });
    });
  }

  // ------------------------------------------------------------------ 密码

  Future<void> verifyPassword(String password) async {
    if (password.length < passwordMinLength) {
      state = state.copyWith(
        passwordError: S('密码至少4位', 'Password must be at least 4 characters'),
      );
      return;
    }

    final id = state.activeDeviceId;
    if (id == null) return;

    final dev = state.devices[id];
    if (dev?.conn == ConnStatus.connecting) {
      state = state.copyWith(
        passwordError: S('设备重连中，请稍候…', 'Device reconnecting, please wait...'),
      );
      return;
    }
    if (dev?.conn != ConnStatus.connected) {
      state = state.copyWith(
        passwordError: S(
          '设备已断开，请重新连接',
          'Device disconnected, please reconnect',
        ),
      );
      return;
    }

    _updateDevice(
      id,
      (d) => d.copyWith(detail: d.detail.copyWith(password: password)),
    );
    state = state.copyWith(clearPasswordError: true);

    await _connections[id]?.verifyPassword(password);

    _passwordTimer?.cancel();
    _passwordTimer = Timer(passwordTimeout, () {
      if (_disposed) return;
      if (state.showPasswordDialog && state.passwordError == null) {
        state = state.copyWith(
          passwordError: S('设备无响应，请重试', 'No response, try again'),
        );
      }
    });
  }

  void _handlePasswordResult(String id, bool ok, String? error) {
    _passwordTimer?.cancel();
    if (ok) {
      _updateDevice(id, (d) => d.copyWith(authenticated: true));
      state = state.copyWith(
        showPasswordDialog: false,
        clearPasswordError: true,
      );
      Future<void>.delayed(toDetailDelay, () {
        if (!_disposed) navigateToDetail(id);
      });
      return;
    }
    state = state.copyWith(
      passwordError: error ?? S('密码错误，请重试', 'Wrong password, try again'),
    );
  }

  /// 取消密码框：未认证的设备直接断开（原版行为）。
  Future<void> dismissPasswordDialog() async {
    _passwordTimer?.cancel();
    final id = state.activeDeviceId;
    state = state.copyWith(showPasswordDialog: false, clearPasswordError: true);
    if (id == null) return;
    final dev = state.devices[id];
    if (dev != null && !dev.authenticated) {
      await disconnect(id);
    }
  }

  /// 手动重新弹出密码框（详情页「Password」行改密码时不需要它）。
  void showPasswordDialog() {
    state = state.copyWith(showPasswordDialog: true, clearPasswordError: true);
  }

  // -------------------------------------------------------------- 详情页

  void navigateToDetail(String id) {
    final dev = state.devices[id];
    if (dev == null) return;
    final s = dev.sensorData;
    final conn = _connections[id];
    final supportsAccelThreshold = conn?.hasAccelThresholdSupport ?? false;

    // GATT 精确绑定（exactBeaconBound）之后，回读的 UUID/Major/Minor 才是真相；
    // 广播合并出来的值可能还是点击时按 RSSI 猜测的旧三元组，不能压过它。
    final exactBound = dev.exactBeaconBound;
    final detail = dev.detail.copyWith(
      // 广播里解析出的 MAC 优先；iOS 的 id 是 UUID，不能当 MAC 显示。
      mac: dev.displayAddress,
      name: dev.name,
      uuid: exactBound
          ? dev.detail.uuid
          : (s != null && s.uuidHex.isNotEmpty ? s.uuidHex : dev.detail.uuid),
      major: exactBound
          ? dev.detail.major
          : (s != null && s.major != 0 ? s.major : dev.detail.major),
      minor: exactBound
          ? dev.detail.minor
          : (s != null && s.minor != 0 ? s.minor : dev.detail.minor),
      identityConfirmed:
          dev.detail.identityConfirmed ||
          (s != null && (s.uuidHex.isNotEmpty || s.major != 0 || s.minor != 0)),
      txPowerCode: s == null ? 2 : txPowerDbmToCode(s.txPowerLevel),
      intervalCode: s?.intervalCode ?? 0,
      supportsAccelThreshold: supportsAccelThreshold,
      clearAccelThreshold: true,
    );

    state = state.copyWith(
      devices: {
        ...state.devices,
        id: dev.copyWith(detail: detail, paramsLoaded: false),
      },
      activeDeviceId: id,
      showDetailPage: true,
      clearEditResult: true,
    );

    Future<void>.delayed(detailReReadDelay, () {
      unawaited(_readFirmware(id));
    });
    _startParamLoad(id);
    if (supportsAccelThreshold && conn != null) {
      unawaited(_readAccelThreshold(id, conn));
    }
  }

  Future<void> navigateBack() async {
    final id = state.activeDeviceId;
    if (id != null) {
      await disconnect(id);
    }
    state = state.copyWith(showDetailPage: false, clearEditResult: true);
  }

  /// 进详情页时读一次 FFA9；失败/不支持时保持 null，界面显示 "--"。
  Future<void> _readAccelThreshold(String id, DeviceConnection conn) async {
    final value = await conn.readAccelThreshold();
    if (_disposed || _connections[id] != conn) return;
    final dev = state.devices[id];
    if (dev == null || dev.conn != ConnStatus.connected || value == null) {
      return;
    }
    _updateDevice(
      id,
      (d) => d.copyWith(
        detail: d.detail.copyWith(
          supportsAccelThreshold: true,
          accelThreshold: value,
        ),
      ),
    );
  }

  /// 连接就绪后直读 FFA1/FFA2/FFA3（新固件把三个特征放开为可读）。
  ///
  /// 读到的三元组是设备自报的真值：
  /// 1. 先登记精确 iBeacon 绑定（iOS 列表随后才会显示 Major/Minor）；
  /// 2. 直接补全当前设备详情与 `exactBeaconBound`；
  /// 3. 用精确绑定重建一次当前广播，让设备栏立刻显示真实值。
  /// 旧固件这三个特征只写不可读，`readIdentity()` 返回 null，行为保持原样（"--"）。
  Future<void> _readIdentity(String id) async {
    final conn = _connections[id];
    if (conn == null || !conn.hasIdentityReadSupport) return;
    final identity = await conn.readIdentity();
    if (_disposed || _connections[id] != conn || identity == null) return;
    final dev = state.devices[id];
    if (dev == null || dev.conn != ConnStatus.connected) return;

    final mac = dev.displayAddress;
    _transport.recordIBeaconTriple(
      mac: mac,
      uuidHex: identity.uuidHex,
      major: identity.major,
      minor: identity.minor,
    );

    var next = dev.copyWith(
      detail: dev.detail.copyWith(
        uuid: identity.uuidHex,
        major: identity.major,
        minor: identity.minor,
        identityConfirmed: true,
      ),
      exactBeaconBound: true,
    );

    // iOS 广播里没有 0xFF：用刚登记的精确绑定重建广播，列表才会显示真实三元组。
    final rebuilt = _transport.patchIBeacon(dev.rawAd, mac);
    if (rebuilt != null) {
      final structures = parseAdStructures(rebuilt);
      final sensor = parseSensorData(structures);
      if (sensor != null) {
        next = next.copyWith(
          rawAd: Uint8List.fromList(rebuilt),
          adStructures: structures,
          sensorData: sensor,
        );
      }
    }
    _updateDevice(id, (_) => next);
    bleLog(
      'identity read from GATT $mac -> ${identity.uuidHex} '
      '${identity.major}/${identity.minor}',
    );
  }

  /// 写加速度传感器灵敏度阈值；以 C7 回执为准更新/提示，3s 无回执超时。
  Future<void> writeAccelThreshold(int value) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    if (!conn.hasAccelThresholdSupport ||
        !(state.devices[id]?.detail.supportsAccelThreshold ?? false)) {
      state = state.copyWith(
        editResult:
            '❌ ${S('设备不支持灵敏度设置', 'Sensitivity is not supported by this device')}',
      );
      return;
    }
    if (value < accelThresholdMin || value > accelThresholdMax) {
      state = state.copyWith(
        editResult: S('灵敏度阈值必须为 1~255', 'Sensitivity must be 1~255'),
      );
      return;
    }
    if (_pendingAccelThreshold.containsKey(id)) {
      state = state.copyWith(
        editResult: S('正在写入灵敏度，请稍候...', 'Writing sensitivity, please wait...'),
      );
      return;
    }

    _pendingAccelThreshold[id] = value;
    state = state.copyWith(
      editResult: S('正在写入传感器灵敏度...', 'Writing sensor sensitivity...'),
    );
    _accelThresholdTimers[id]?.cancel();
    _accelThresholdTimers[id] = Timer(accelThresholdAckTimeout, () {
      if (_disposed || _pendingAccelThreshold.remove(id) == null) return;
      _accelThresholdTimers.remove(id);
      if (state.activeDeviceId != id) return;
      state = state.copyWith(
        editResult: '❌ ${S('设备无响应，请重试', 'No response, try again')}',
      );
    });
    await conn.writeAccelThreshold(value);
  }

  void _handleAccelThresholdResult(String id, bool ok, String? error) {
    final value = _pendingAccelThreshold.remove(id);
    if (value == null) return;
    _accelThresholdTimers.remove(id)?.cancel();
    if (ok) {
      _updateDevice(
        id,
        (d) => d.copyWith(
          detail: d.detail.copyWith(
            supportsAccelThreshold: true,
            accelThreshold: value,
          ),
        ),
      );
      if (state.activeDeviceId == id) {
        state = state.copyWith(
          editResult:
              '✅ ${S('传感器灵敏度已修改为 $value', 'Sensor sensitivity set to $value')}',
        );
      }
      return;
    }
    if (state.activeDeviceId == id) {
      state = state.copyWith(
        editResult: '❌ ${error ?? S('修改失败', 'Modification failed')}',
      );
    }
  }

  // -------------------------------------------------------------- 参数回读

  void _startParamLoad(String id) {
    final conn = _connections[id];
    if (conn == null) return;

    if (!conn.hasReadParamSupport) {
      // 特征还没暴露（有些固件延迟），先按已加载处理，1s 后再试一次。
      _setParamsLoaded(id);
      Future<void>.delayed(paramRetryDelay, () {
        if (_disposed) return;
        final c = _connections[id];
        if (c != null &&
            c.hasReadParamSupport &&
            state.showDetailPage &&
            state.activeDeviceId == id) {
          _readAllParams(id);
        }
      });
      return;
    }

    _readAllParams(id);
    _paramsLoadedTimers[id]?.cancel();
    _paramsLoadedTimers[id] = Timer(paramsLoadedFallback, () {
      _setParamsLoaded(id);
    });
  }

  void _readAllParams(String id) {
    _pendingReads[id] = [0x00, 0x01, 0x02, 0x03, 0x04, 0x05];
    Future<void>.delayed(paramFirstDelay, () {
      if (!_disposed) _readNextParam(id);
    });
  }

  void _readNextParam(String id) {
    final queue = _pendingReads[id];
    if (queue == null) return;
    if (queue.isEmpty) {
      _pendingReads.remove(id);
      _setParamsLoaded(id);
      return;
    }
    final code = queue.removeAt(0);
    unawaited(_connections[id]?.readParam(code));
  }

  void _setParamsLoaded(String id) {
    _paramsLoadedTimers.remove(id)?.cancel();
    final dev = state.devices[id];
    if (dev == null || dev.paramsLoaded) return;
    _updateDevice(id, (d) => d.copyWith(paramsLoaded: true));
  }

  void _applyParamReading(String id, ParamReading reading) {
    final dev = state.devices[id];
    if (dev == null) return;

    final guarded =
        _guardedCodes.contains(reading.code) && _paramWritePending.contains(id);
    if (!guarded) {
      var detail = dev.detail;
      switch (reading.code) {
        case 0x00:
          detail = detail.copyWith(
            uuid: reading.uuidHex ?? detail.uuid,
            identityConfirmed: true,
          );
          break;
        case 0x01:
          detail = detail.copyWith(
            major: reading.major ?? detail.major,
            identityConfirmed: true,
          );
          break;
        case 0x02:
          detail = detail.copyWith(
            minor: reading.minor ?? detail.minor,
            identityConfirmed: true,
          );
          break;
        case 0x03:
          detail = detail.copyWith(
            measurePower: reading.measurePower ?? detail.measurePower,
          );
          break;
        case 0x04:
          detail = detail.copyWith(
            txPowerCode: reading.txPowerCode ?? detail.txPowerCode,
          );
          break;
        case 0x05:
          detail = detail.copyWith(
            intervalCode: reading.interval ?? detail.intervalCode,
          );
          break;
      }
      _updateDevice(id, (d) => d.copyWith(detail: detail));
    }

    // 0x00/0x01/0x02 是 iBeacon 三元组真相：凑齐后登记精确绑定。
    // （iOS 上 CLBeacon 只给 UUID/Major/Minor 不给 MAC，扫描期只能靠
    // RSSI 猜；连接读回的参数即真相，登记后成精确映射。）
    if (reading.code == 0x00 || reading.code == 0x01 || reading.code == 0x02) {
      final codes = _identityReadCodes.putIfAbsent(id, () => <int>{})
        ..add(reading.code);
      if (codes.containsAll(const {0x00, 0x01, 0x02})) {
        _identityReadCodes.remove(id);
        final d = state.devices[id]!;
        if (d.detail.uuid.isNotEmpty) {
          // 键用广播 0x16 里的真实 MAC（displayAddress：mac 为空时退回 id）。
          // 与 bindSelected/patchIBeacon、扫描合并 lookupByMac 用同一套键；
          // 若用外设 UUID，登记完永远查不到（iOS 上两者不同）。
          _transport.recordIBeaconTriple(
            mac: d.displayAddress,
            uuidHex: d.detail.uuid,
            major: d.detail.major,
            minor: d.detail.minor,
          );
          // GATT 读回即真相：置位后 iOS 列表才敢显示 Major/Minor。
          _updateDevice(id, (d) => d.copyWith(exactBeaconBound: true));
        }
      }
    }

    // 每条响应后 250ms 再读下一条。
    Future<void>.delayed(paramStepDelay, () {
      if (!_disposed) _readNextParam(id);
    });
  }

  /// 参数写入前的保护：加写标记、停掉正在跑的回读队列，500ms 后解除并整轮回读。
  void _guardWrite(String id) {
    _paramWritePending.add(id);
    _pendingReads.remove(id);
    Future<void>.delayed(paramWriteGuard, () {
      if (_disposed) return;
      _paramWritePending.remove(id);
      _readAllParams(id);
    });
  }

  // -------------------------------------------------------------- 参数写入

  Future<void> writeName(String name) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    _updateDevice(id, (d) => d.copyWith(detail: d.detail.copyWith(name: name)));
    state = state.copyWith(
      editResult: S('正在写入设备名称...', 'Writing device name...'),
    );
    await conn.writeName(name);
  }

  Future<void> writeUuid(String uuid) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    _updateDevice(
      id,
      (d) => d.copyWith(
        detail: d.detail.copyWith(
          uuid: uuid.replaceAll('-', '').toUpperCase(),
          identityConfirmed: true,
        ),
      ),
    );
    state = state.copyWith(editResult: S('正在写入 UUID...', 'Writing UUID...'));
    await conn.writeUuid(uuid);
  }

  Future<void> writeMajor(int major) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    if (major < 0 || major > 65535) {
      state = state.copyWith(
        editResult: S('Major 必须为 0~65535', 'Major must be 0~65535'),
      );
      return;
    }
    _updateDevice(
      id,
      (d) => d.copyWith(
        detail: d.detail.copyWith(major: major, identityConfirmed: true),
      ),
    );
    state = state.copyWith(editResult: S('正在写入 Major...', 'Writing Major...'));
    await conn.writeMajor(major);
  }

  Future<void> writeMinor(int minor) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    if (minor < 0 || minor > 65535) {
      state = state.copyWith(
        editResult: S('Minor 必须为 0~65535', 'Minor must be 0~65535'),
      );
      return;
    }
    _updateDevice(
      id,
      (d) => d.copyWith(
        detail: d.detail.copyWith(minor: minor, identityConfirmed: true),
      ),
    );
    state = state.copyWith(editResult: S('正在写入 Minor...', 'Writing Minor...'));
    await conn.writeMinor(minor);
  }

  Future<void> writeInterval(int code) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    if (code < intervalCodeMin || code > intervalCodeMax) {
      state = state.copyWith(
        editResult: S('Interval 编码 1-16', 'Interval code 1-16'),
      );
      return;
    }
    _guardWrite(id);
    _updateDevice(
      id,
      (d) => d.copyWith(detail: d.detail.copyWith(intervalCode: code)),
    );
    state = state.copyWith(editResult: S('正在写入广播间隔...', 'Writing Interval...'));
    await conn.writeInterval(code);
  }

  Future<void> writeTxPower(int code) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    _guardWrite(id);
    _updateDevice(
      id,
      (d) => d.copyWith(detail: d.detail.copyWith(txPowerCode: code)),
    );
    state = state.copyWith(editResult: S('正在写入发射功率...', 'Writing Tx Power...'));
    await conn.writeTxPower(code);
  }

  Future<void> writeMeasurePower(int dbm) async {
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    _guardWrite(id);
    _updateDevice(
      id,
      (d) => d.copyWith(detail: d.detail.copyWith(measurePower: dbm)),
    );
    state = state.copyWith(
      editResult: S('正在写入参考功率...', 'Writing measure power...'),
    );
    await conn.writeMeasurePower(dbm);
  }

  Future<void> changePassword(String password) async {
    if (password.length < passwordMinLength) {
      state = state.copyWith(
        editResult: S('密码至少4位', 'Password must be at least 4 characters'),
      );
      return;
    }
    final id = state.activeDeviceId;
    final conn = id == null ? null : _connections[id];
    if (id == null || conn == null) return;
    _updateDevice(
      id,
      (d) => d.copyWith(detail: d.detail.copyWith(password: password)),
    );
    await conn.changePassword(password);
  }

  Future<void> unlockAlarm() async {
    final id = state.activeDeviceId;
    if (id == null) return;
    final conn = _connections[id];
    if (conn == null) {
      state = state.copyWith(editResult: S('设备未连接', 'Device not connected'));
      return;
    }
    state = state.copyWith(editResult: S('正在解除报警...', 'Clearing alarm...'));
    await conn.unlockAlarm();
  }

  // ------------------------------------------------------------- 二维码

  void openQrScanner() => state = state.copyWith(showQrScanner: true);

  void closeQrScanner() => state = state.copyWith(showQrScanner: false);

  /// 扫到有效 MAC：回填筛选框、关叠加层，未扫描则自动开扫。
  void onQrScanned(String mac) {
    state = state.copyWith(filterText: mac, showQrScanner: false);
    if (!state.isScanning) {
      unawaited(startScan());
    }
  }

  // ------------------------------------------------------------------ 工具

  void _updateDevice(
    String id,
    DeviceState Function(DeviceState) update, {
    bool createIfMissing = false,
  }) {
    final current = state.devices[id] ?? _buffer[id];
    if (current == null) {
      if (!createIfMissing) return;
      return;
    }
    final next = update(current);
    _buffer[id] = next;
    if (state.devices.containsKey(id)) {
      state = state.copyWith(devices: {...state.devices, id: next});
    }
  }

  /// 把平台异常压成一条短文案，避免把 `UniversalBleException: Code: ...` 直接糊到界面上。
  String _describeBleError(String error) {
    if (error.contains('discover')) {
      return S('服务发现失败', 'Service discovery failed');
    }
    final status = RegExp(r'[Ee]rror (\d+)').firstMatch(error)?.group(1);
    if (status != null) {
      return S('连接失败(status=$status)', 'Connection failed (status=$status)');
    }
    return S('连接失败', 'Connection failed');
  }

  /// 测试用：直接读缓冲，避免节流影响断言。
  Map<String, DeviceState> get debugBuffer => Map.unmodifiable(_buffer);
}

/// 供 UI 读取的 12 位 HEX 原始字节串。
String rawAdHex(Uint8List bytes) => bytesToHex(bytes);
