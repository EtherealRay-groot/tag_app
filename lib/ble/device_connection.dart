import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../core/protocol/ack.dart';
import '../core/protocol/ble_ids.dart';
import '../core/protocol/param_codec.dart';
import '../core/protocol/sensor_data.dart' show bytesToHex;
import '../core/protocol/timings.dart';
import '../debug/ble_log.dart';
import 'ble_transport.dart';

/// 一条写操作的结果回调：`ok=false` 时 [error] 是可直接展示的中文/英文文案。
typedef ResultCallback = void Function(bool ok, String? error);

/// 单个设备的 GATT 会话。
///
/// 对应原 `BluetoothLeConnectionManager`：持有服务表、负责连接时序、
/// 通知订阅、命令写入与三条 ACK 通道的分流。
///
/// 一个实例只服务一个 [deviceId]，所有回调天然绑定该设备，
/// 从结构上避免原版「全局弹窗地址」在多设备场景下的串台。
class DeviceConnection {
  DeviceConnection({required this.deviceId, required this.transport});

  final String deviceId;
  final BleTransport transport;

  /// 密码验证 / 修改密码的结果。
  ResultCallback? onPassword;

  /// 修改密码的结果（与验证分开，对应原版 pendingChangePwd 分流）。
  ResultCallback? onPasswordChanged;

  /// 参数写入（名称/UUID/Major/Minor/间隔/功率/模式）的结果。
  ResultCallback? onParam;

  /// 解除报警的结果。
  ResultCallback? onUnlock;

  /// 加速度传感器灵敏度阈值写入（FFA9）的结果。
  ResultCallback? onAccelThreshold;

  /// 参数回读结果（FFC8）。
  void Function(ParamReading reading)? onParamRead;

  /// 连接就绪（三个通知订阅完成）。
  void Function(bool ok)? onReady;

  /// GATT 层错误（断开、服务发现失败）。
  void Function(String error)? onError;

  /// 被动断开（非本端主动 close）。
  void Function()? onDisconnected;

  List<BleServiceInfo> _services = const [];
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _connectTimer;

  bool _ready = false;
  bool _closed = false;
  bool _pendingChangePwd = false;

  bool get isReady => _ready;

  /// FFC7/FFC8 都存在才认为设备支持参数回读。
  bool get hasReadParamSupport =>
      _has(charFfc7ReadParam) && _has(charFfc8ParamValue);

  /// 至少暴露 FFA9 才认为设备支持加速度传感器灵敏度设置。
  bool get hasAccelThresholdSupport => _has(charFfa9AccelThreshold);

  /// FFA1/FFA2/FFA3 都存在才认为设备支持三元组直读（新固件放开为可读）。
  bool get hasIdentityReadSupport =>
      _has(charFfa1Uuid) && _has(charFfa2Major) && _has(charFfa3Minor);

  // ------------------------------------------------------------------ 连接

  /// 连接并完成就绪时序：discover → 300ms → MTU → 300ms → 订阅 → onReady。
  ///
  /// 整体 15s 超时；任何一步失败都回调 `onReady(false)`，由上层决定是否重试。
  Future<void> connect({bool autoConnect = false}) async {
    _closed = false;
    var settled = false;

    void settle(bool ok) {
      if (settled) return;
      settled = true;
      _connectTimer?.cancel();
      _connectTimer = null;
      if (!ok) _ready = false;
      onReady?.call(ok);
    }

    _connectTimer = Timer(connectInnerTimeout, () => settle(false));

    _subscriptions.add(
      transport.connectionState(deviceId).listen((connected) {
        if (connected) return;
        // 只有在已经就绪后掉线才算「被动断开」；连接阶段的掉线交给 onReady(false)。
        if (_ready && !_closed) {
          _ready = false;
          onDisconnected?.call();
        }
      }, onError: (Object _) {}),
    );

    try {
      bleLog('connect start autoConnect=$autoConnect');
      await transport.connect(deviceId, autoConnect: autoConnect);
      if (_closed) return;
      bleLog('gatt connected, discovering services');
      _services = await transport.discoverServices(deviceId);
      bleLog(
        'services: ${_services.map((s) => '${s.uuid}(${s.characteristics.length})').join(', ')}',
      );
      if (_closed) return;

      await Future<void>.delayed(mtuDelay);
      if (_closed) return;
      try {
        final mtu = await transport.requestMtu(deviceId, requestedMtu);
        bleLog('mtu negotiated: $mtu');
      } catch (e) {
        // 原版：MTU 协商失败也继续订阅。
        bleLog('mtu failed (ignored): $e');
      }

      await Future<void>.delayed(subscribeDelay);
      if (_closed) return;

      _subscribeNotifications();
      _ready = true;
      settle(true);
      bleLog('ready: subscriptions done');
      // 诊断：参数回读依赖 FFC7/FFC8，部分平台/固件不暴露这两个特征。
      // 打出来便于区分「设备不支持」与「iOS 上发现失败」。
      bleLog(
        'hasReadParamSupport=$hasReadParamSupport '
        '(FFC7=${_has(charFfc7ReadParam)}, FFC8=${_has(charFfc8ParamValue)})',
      );
    } catch (error) {
      if (_closed) return;
      bleLog('connect failed: $error');
      onError?.call('连接失败: $error');
      settle(false);
    }
  }

  /// 按 FFC4 → FFC8 → FFD2 的顺序订阅通知。
  ///
  /// universal_ble 在 `subscribeNotifications` 完成时即表示 CCCD 写成功，
  /// 因此三个 Future 全部完成等价于原版「三个 CCCD 都写完」。
  void _subscribeNotifications() {
    _subscribe(serviceFfc0, charFfc4Ack, _handleAck);
    _subscribe(serviceFfc0, charFfc8ParamValue, _handleParamValue);
    _subscribe(serviceFfd0, charFfd2CommandResponse, (_) {
      // 记录类命令不在本次重构范围内，忽略 FFD2 的异步数据。
    });
  }

  void _subscribe(
    String service,
    String characteristic,
    void Function(Uint8List) handler,
  ) {
    if (!_has(characteristic)) return;
    // 先挂监听再订阅，避免首个通知丢失。
    _subscriptions.add(
      transport
          .values(deviceId, service, characteristic)
          .listen(handler, onError: (Object _) {}),
    );
    // 订阅失败不致命：设备可能没有 CCCD，此时只是收不到通知。
    unawaited(
      transport.subscribe(deviceId, service, characteristic).catchError((_) {}),
    );
  }

  /// 主动关闭：取消订阅并断开。**不**做任何 gatt.close 类清理（插件负责）。
  Future<void> close() async {
    _closed = true;
    _ready = false;
    _connectTimer?.cancel();
    _connectTimer = null;
    // 不 await cancel()：取消订阅只是本地清理，等它没有任何收益，
    // 反而会在 fake_async 里因为 Future 落在别的 zone 而卡住。
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
    try {
      await transport.disconnect(deviceId);
    } catch (_) {
      // 已经断开时忽略。
    }
  }

  // ------------------------------------------------------------- 通知分流

  void _handleAck(Uint8List raw) {
    final text = latin1.decode(raw, allowInvalid: true);
    final ack = parseFfc4Ack(text);
    switch (ack.kind) {
      case AckKind.password:
        if (_pendingChangePwd) {
          _pendingChangePwd = false;
          onPasswordChanged?.call(ack.ok, ack.error);
        } else {
          onPassword?.call(ack.ok, ack.error);
        }
        break;
      case AckKind.unlock:
        onUnlock?.call(ack.ok, ack.error);
        break;
      case AckKind.accelThreshold:
        onAccelThreshold?.call(
          ack.ok,
          ack.ok
              ? null
              : (ack.text.contains('#') ? '设备未授权: ${ack.text}' : ack.error),
        );
        break;
      case AckKind.param:
        onParam?.call(ack.ok, ack.error);
        break;
      case AckKind.unknown:
        break;
    }
  }

  void _handleParamValue(Uint8List raw) {
    final reading = parseParamResponse(raw);
    if (reading != null) onParamRead?.call(reading);
  }

  // --------------------------------------------------------------- 写命令

  /// 密码验证。
  Future<void> verifyPassword(String password) async {
    final bytes = verifyPasswordCmd(password);
    if (!_has(charFfc3Password)) {
      onPassword?.call(false, '未找到密码特征');
      return;
    }
    try {
      await transport.write(deviceId, serviceFfc0, charFfc3Password, bytes);
    } catch (_) {
      onPassword?.call(false, '写入失败');
    }
  }

  /// 修改密码。
  Future<void> changePassword(String password) async {
    final bytes = changePasswordCmd(password);
    if (!_has(charFfc3Password)) {
      onPasswordChanged?.call(false, '未找到密码特征');
      return;
    }
    _pendingChangePwd = true;
    try {
      await transport.write(deviceId, serviceFfc0, charFfc3Password, bytes);
    } catch (_) {
      _pendingChangePwd = false;
      onPasswordChanged?.call(false, '写入失败');
    }
  }

  /// 解除报警：F0CA 写单字节 0xA7。
  Future<void> unlockAlarm() async {
    if (!_has(charF0caUnlock)) {
      onUnlock?.call(false, '未找到解锁特征');
      return;
    }
    try {
      await transport.write(
        deviceId,
        serviceFfc0,
        charF0caUnlock,
        unlockAlarmCmd(),
      );
    } catch (_) {
      onUnlock?.call(false, '写入失败');
    }
  }

  /// 写设备名（≤10 字节 ASCII）。
  Future<void> writeName(String name) async {
    final encoded = encodeDeviceName(name);
    if (!encoded.isOk) {
      onParam?.call(false, encoded.error);
      return;
    }
    await _writeParam(serviceFfc0, charFfc2Name, encoded.bytes!, 'DeviceName');
  }

  /// 写 iBeacon UUID。
  Future<void> writeUuid(String uuidHex) async {
    final encoded = encodeUuid(uuidHex);
    if (!encoded.isOk) {
      onParam?.call(false, encoded.error);
      return;
    }
    await _writeParam(serviceFfa0, charFfa1Uuid, encoded.bytes!, 'UUID');
  }

  Future<void> writeMajor(int v) =>
      _writeParam(serviceFfa0, charFfa2Major, majorCmd(v), 'Major');

  Future<void> writeMinor(int v) =>
      _writeParam(serviceFfa0, charFfa3Minor, minorCmd(v), 'Minor');

  Future<void> writeInterval(int code) =>
      _writeParam(serviceFfa0, charFfa6Interval, intervalCmd(code), 'Interval');

  Future<void> writeTxPower(int code) =>
      _writeParam(serviceFfa0, charFfa7TxPower, txPowerCmd(code), 'TxPower');

  Future<void> writeMeasurePower(int dbm) => _writeParam(
    serviceFfa0,
    charFfa8MeasurePower,
    measurePowerCmd(dbm),
    'MeasurePower',
  );

  /// 读加速度传感器灵敏度阈值（FFA9，单字节）。
  ///
  /// 设备不支持或读取失败返回 null：上层保留 "--" 占位，但仍允许编辑。
  Future<int?> readAccelThreshold() async {
    if (!_has(charFfa9AccelThreshold)) return null;
    try {
      final raw = await transport.read(
        deviceId,
        serviceFfa0,
        charFfa9AccelThreshold,
      );
      if (raw.isEmpty) return null;
      return raw[0] & 0xFF;
    } catch (_) {
      return null;
    }
  }

  /// 写加速度传感器灵敏度阈值：FFA9 裸单字节（1~255），结果走 C7 回执。
  Future<void> writeAccelThreshold(int value) async {
    if (!_has(charFfa9AccelThreshold)) {
      onAccelThreshold?.call(false, '未找到灵敏度特征');
      return;
    }
    if (value < accelThresholdMin || value > accelThresholdMax) {
      onAccelThreshold?.call(false, '灵敏度阈值必须为 1~255');
      return;
    }
    try {
      await transport.write(
        deviceId,
        serviceFfa0,
        charFfa9AccelThreshold,
        accelThresholdCmd(value),
      );
    } catch (_) {
      onAccelThreshold?.call(false, '写入失败');
    }
  }

  /// 广播模式：iBeacon / Eddystone / 不可连接 / 可连接。
  Future<void> writeMode(String mode) async {
    final code = switch (mode) {
      'iBeacon' => 0x30,
      'Eddystone' => 0x31,
      'NonConnectable' => 0x32,
      'Connectable' => 0x33,
      _ => 0x30,
    };
    if (!_has(charFfc1Mode)) {
      onParam?.call(false, '未找到模式特征');
      return;
    }
    try {
      await transport.write(deviceId, serviceFfc0, charFfc1Mode, modeCmd(code));
    } catch (_) {
      onParam?.call(false, '写入失败');
    }
  }

  /// 读参数：FFC7 写 `24 code`，结果从 FFC8 通知回来。
  Future<void> readParam(int code) async {
    if (!_has(charFfc7ReadParam)) return;
    try {
      await transport.write(
        deviceId,
        serviceFfc0,
        charFfc7ReadParam,
        readParamCmd(code),
      );
    } catch (_) {
      // 原版此处只打日志，不回调。
    }
  }

  /// 读固件版本（DIS 0x2A26）。UI 不展示，只用于诊断与真机核对。
  Future<String?> readFirmware() async {
    if (!_has(charFirmwareRevision)) return null;
    try {
      final raw = await transport.read(
        deviceId,
        serviceDis,
        charFirmwareRevision,
      );
      return utf8.decode(raw, allowMalformed: true).trim();
    } catch (_) {
      return null;
    }
  }

  /// 直读 iBeacon 三元组（0xFFA1/0xFFA2/0xFFA3）。
  ///
  /// 新固件把 UUID/Major/Minor 特征放开为可读，直接返回当前生效参数：
  /// UUID 16 字节（按广播顺序）、Major/Minor 各 2 字节（大端）。
  /// 旧固件这三个特征是 Write-only，读取会抛 ATT 异常，此时返回 null。
  /// 为兼容把写入缓冲区原样读回的固件（带 `$` 前缀），允许去掉首字节 0x24。
  Future<({String uuidHex, int major, int minor})?> readIdentity() async {
    if (!hasIdentityReadSupport) return null;
    try {
      final rawUuid = await transport.read(deviceId, serviceFfa0, charFfa1Uuid);
      final rawMajor = await transport.read(
        deviceId,
        serviceFfa0,
        charFfa2Major,
      );
      final rawMinor = await transport.read(
        deviceId,
        serviceFfa0,
        charFfa3Minor,
      );
      final u = _identityPayload(rawUuid, 16);
      final ma = _identityPayload(rawMajor, 2);
      final mi = _identityPayload(rawMinor, 2);
      if (u == null || ma == null || mi == null) return null;
      return (
        uuidHex: bytesToHex(u),
        major: (ma[0] << 8) | ma[1],
        minor: (mi[0] << 8) | mi[1],
      );
    } catch (_) {
      // ATT 读不允许（旧固件）或链路异常：按不支持回读处理。
      return null;
    }
  }

  /// 取三元组载荷：优先按「纯数据」解析；若读回的是带 `$` 前缀的
  /// 写入缓冲区（长度超过纯数据长度且首字节为 0x24），去掉前缀。
  static Uint8List? _identityPayload(Uint8List raw, int length) {
    if (raw.length >= length + 1 && raw[0] == 0x24) {
      return Uint8List.sublistView(raw, 1, 1 + length);
    }
    if (raw.length >= length) {
      return Uint8List.sublistView(raw, 0, length);
    }
    return null;
  }

  Future<void> _writeParam(
    String service,
    String characteristic,
    List<int> bytes,
    String tag,
  ) async {
    if (!_has(characteristic)) {
      onParam?.call(false, '未找到 $tag 特征');
      return;
    }
    try {
      await transport.write(deviceId, service, characteristic, bytes);
    } catch (_) {
      onParam?.call(false, '写入失败');
    }
  }

  bool _has(String characteristicUuid) {
    final target = characteristicUuid.toLowerCase();
    for (final s in _services) {
      if (s.characteristics.any((c) => c.toLowerCase() == target)) return true;
    }
    return false;
  }
}
