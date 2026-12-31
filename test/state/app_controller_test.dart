import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/ble/ble_transport.dart';
import 'package:tag_app/core/protocol/ble_ids.dart';
import 'package:tag_app/state/app_controller.dart';
import 'package:tag_app/state/app_state.dart';

import '../ble/fake_ble_transport.dart';

void main() {
  late FakeBleTransport fake;
  late ProviderContainer container;

  setUp(() {
    fake = FakeBleTransport();
    container = ProviderContainer(
      overrides: [bleTransportProvider.overrideWithValue(fake)],
    );
  });

  tearDown(() {
    container.dispose();
    fake.dispose();
  });

  AppController controller() => container.read(appControllerProvider.notifier);

  AppState readState() => container.read(appControllerProvider);

  /// 开始扫描并让第一个 BP2001 设备进入列表，返回它的 deviceId。
  String scanOneDevice(FakeAsync async, {Uint8List? rawAd}) {
    controller().startScan();
    async.flushMicrotasks();
    fake.emitScan(rawAd: rawAd);
    async.elapse(const Duration(milliseconds: 250));
    return readState().devices.keys.first;
  }

  /// 连接并通过密码，停在详情页。
  void connectAndAuth(FakeAsync async, String id) {
    controller().connect(id);
    async.elapse(const Duration(seconds: 2));
    controller().verifyPassword('1234');
    async.flushMicrotasks();
    fake.emitAck(id, r'$@0C3');
    async.elapse(const Duration(milliseconds: 500));
  }

  test('扫描：只收 BP2001，解析电池/间隔/名称', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);

      expect(readState().isScanning, isTrue);
      expect(readState().devices.length, 1);

      final device = readState().devices[id]!;
      expect(device.sensorData!.battery, 3002);
      expect(device.sensorData!.intervalCode, 8);
      expect(device.sensorData!.macAddress, 'F0C89002109B');
      expect(device.name, 'K02109b');

      // 不含 0x16 的广播直接丢弃。
      fake.emitScan(
        deviceId: 'AA:BB:CC:DD:EE:FF',
        rawAd: Uint8List.fromList([0x02, 0x01, 0x06]),
      );
      async.elapse(const Duration(milliseconds: 250));
      expect(readState().devices.length, 1);
    });
  });

  test('连接失败 3 次重试后清空状态并报错', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      fake.failConnect = true;

      controller().connect(id);
      async.elapse(const Duration(seconds: 15));

      // 首次 + 3 次重试 = 4 次，autoConnect 交替 false/true/false/true。
      expect(fake.connectLog.length, 4);
      expect(fake.connectLog[0], endsWith('|false'));
      expect(fake.connectLog[1], endsWith('|true'));
      expect(fake.connectLog[2], endsWith('|false'));
      expect(fake.connectLog[3], endsWith('|true'));

      // 连接失败后设备仍留在列表里（扫描未停），状态回到未连接。
      expect(readState().devices[id]!.conn, ConnStatus.disconnected);
      expect(readState().errorMessage, '连接失败，请重试');
      expect(readState().showPasswordDialog, isFalse);
    });
  });

  test('连接成功自动弹密码框；短密码不发包', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      controller().connect(id);
      async.elapse(const Duration(seconds: 1));

      expect(readState().devices[id]!.conn, ConnStatus.connected);
      expect(readState().showPasswordDialog, isTrue);
      expect(readState().activeDeviceId, id);

      controller().verifyPassword('12');
      async.flushMicrotasks();
      expect(readState().passwordError, '密码至少4位');
      expect(
        fake.writeLog.where((w) => w.contains(charFfc3Password)).isEmpty,
        isTrue,
      );
    });
  });

  test('密码验证成功 → 认证 → 400ms 后进详情页并预填广播参数', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      controller().connect(id);
      async.elapse(const Duration(seconds: 1));

      controller().verifyPassword('1234');
      async.flushMicrotasks();
      // 24 00 + "1234"
      expect(
        fake.writeLog.any((w) => w.endsWith('|240031323334')),
        isTrue,
        reason: fake.writeLog.join('\n'),
      );

      fake.emitAck(id, r'$@0C3');
      async.elapse(const Duration(milliseconds: 500));

      final state = readState();
      expect(state.showPasswordDialog, isFalse);
      expect(state.showDetailPage, isTrue);
      expect(state.devices[id]!.authenticated, isTrue);
      expect(
        state.devices[id]!.detail.uuid,
        'FDA50693A4E24FB1AFCFC6EB07647825',
      );
      expect(state.devices[id]!.detail.major, 10816);
      expect(state.devices[id]!.detail.password, '1234');
    });
  });

  test('取消密码框会断开未认证设备', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      controller().connect(id);
      async.elapse(const Duration(seconds: 1));
      expect(readState().showPasswordDialog, isTrue);

      controller().dismissPasswordDialog();
      async.elapse(const Duration(milliseconds: 100));

      expect(readState().showPasswordDialog, isFalse);
      expect(readState().devices[id]!.conn, ConnStatus.disconnected);
      expect(readState().showDetailPage, isFalse);
    });
  });

  test('参数回读队列按 500ms/250ms 推进并写回详情', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      connectAndAuth(async, id);
      expect(readState().devices[id]!.paramsLoaded, isFalse);

      // 首条 500ms 后发出 0x00。
      async.elapse(const Duration(milliseconds: 600));
      expect(
        fake.writeLog.any(
          (w) => w.contains(charFfc7ReadParam) && w.endsWith('|2400'),
        ),
        isTrue,
      );

      fake.emitParamValue(id, [
        0x24, 0x00, //
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, //
        0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
      ]);
      async.elapse(const Duration(milliseconds: 300));
      expect(
        readState().devices[id]!.detail.uuid,
        '112233445566778899AABBCCDDEEFF00',
      );

      // 250ms 后读 0x01。
      expect(fake.writeLog.any((w) => w.endsWith('|2401')), isTrue);
      fake.emitParamValue(id, [0x24, 0x01, 0x00, 0x64]);
      async.elapse(const Duration(milliseconds: 300));
      expect(readState().devices[id]!.detail.major, 100);
    });
  });

  test('参数写入期间 500ms 内丢弃回读值，窗口结束后整轮回读', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      connectAndAuth(async, id);
      async.elapse(const Duration(milliseconds: 600));

      controller().writeInterval(6);
      async.flushMicrotasks();
      expect(readState().devices[id]!.detail.intervalCode, 6);

      // 写保护窗口内的旧值必须被忽略。
      fake.emitParamValue(id, [0x24, 0x05, 0x00, 0x08]);
      async.elapse(const Duration(milliseconds: 100));
      expect(readState().devices[id]!.detail.intervalCode, 6);

      // 500ms 后解除保护并触发整轮回读（第一条 0x00 再等 500ms 发出）。
      async.elapse(const Duration(milliseconds: 1200));
      final reads = fake.writeLog
          .where((w) => w.contains(charFfc7ReadParam))
          .map((w) => w.split('|').last)
          .toList();
      expect(reads.last, '2400');
    });
  });

  test('GATT 回读凑齐三元组后 exactBeaconBound 置位，且后续扫描保留', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      connectAndAuth(async, id);
      // 回读队列推进到 0x00（UUID）。
      async.elapse(const Duration(milliseconds: 600));
      fake.emitParamValue(id, [
        0x24, 0x00, //
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, //
        0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
      ]);
      async.elapse(const Duration(milliseconds: 300));
      // 0x01 Major。
      fake.emitParamValue(id, [0x24, 0x01, 0x00, 0x64]);
      async.elapse(const Duration(milliseconds: 300));
      // 0x02 Minor：凑齐三元组 → recordIBeaconTriple。
      fake.emitParamValue(id, [0x24, 0x02, 0x00, 0x01]);
      async.elapse(const Duration(milliseconds: 300));

      expect(readState().devices[id]!.exactBeaconBound, isTrue);

      // 后续扫描包必须保留该标记（不能被新广播清掉）。
      fake.emitScan(deviceId: id);
      async.elapse(const Duration(milliseconds: 250));
      expect(readState().devices[id]!.exactBeaconBound, isTrue);
    });
  });

  test('解除报警失败时把错误写进 editResult', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      connectAndAuth(async, id);

      controller().unlockAlarm();
      async.flushMicrotasks();
      expect(readState().editResult, '正在解除报警...');
      expect(fake.writeLog.any((w) => w.endsWith('|A7')), isTrue);

      fake.emitAck(id, r'$&0CA');
      async.flushMicrotasks();
      expect(readState().editResult!.startsWith('❌'), isTrue);

      controller().unlockAlarm();
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0CA');
      async.flushMicrotasks();
      expect(readState().editResult, '✅ 报警已解除');
    });
  });

  test('参数写入特征缺失时给出「未找到 xxx 特征」', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      // 只保留 FFC0 服务，去掉 FFA0 的全部特征（必须在连接前设置）。
      fake.services = [
        BleServiceInfo(
          uuid: serviceFfc0.toLowerCase(),
          characteristics: [
            charFfc3Password.toLowerCase(),
            charFfc4Ack.toLowerCase(),
            charFfc7ReadParam.toLowerCase(),
            charFfc8ParamValue.toLowerCase(),
          ],
        ),
      ];
      controller().connect(id);
      async.elapse(const Duration(seconds: 1));
      controller().verifyPassword('1234');
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C3');
      async.elapse(const Duration(milliseconds: 500));

      controller().writeTxPower(3);
      async.flushMicrotasks();
      expect(readState().editResult, '❌ 未找到 TxPower 特征');
    });
  });

  test('开始扫描立即进入扫描态；停止后迟到的启动回执不恢复扫描', () {
    fakeAsync((async) {
      readState();
      async.flushMicrotasks();
      final gate = Completer<void>();
      fake.scanStartCompleter = gate;

      controller().startScan();
      async.flushMicrotasks();
      expect(readState().isScanning, isTrue);

      controller().stopScan();
      async.flushMicrotasks();
      expect(readState().isScanning, isFalse);
      expect(fake.stopScanCalls, 1);

      gate.complete();
      async.flushMicrotasks();
      expect(readState().isScanning, isFalse);
      expect(readState().errorMessage, isNull);
    });
  });

  test('停止后才返回的启动失败不改回状态或报错', () {
    fakeAsync((async) {
      readState();
      async.flushMicrotasks();
      final gate = Completer<void>();
      fake.scanStartCompleter = gate;

      controller().startScan();
      async.flushMicrotasks();
      controller().stopScan();
      async.flushMicrotasks();

      gate.completeError(const BluetoothDisabledException());
      async.flushMicrotasks();
      expect(readState().isScanning, isFalse);
      expect(readState().bluetoothEnabled, isTrue);
      expect(readState().errorMessage, isNull);
    });
  });

  test('开始扫描时平台报告蓝牙未开启 → 退出扫描态并提示原文', () {
    fakeAsync((async) {
      readState();
      async.flushMicrotasks();
      fake.scanStartError = const BluetoothDisabledException();

      controller().startScan();
      async.flushMicrotasks();

      expect(readState().isScanning, isFalse);
      expect(readState().bluetoothEnabled, isFalse);
      expect(readState().errorMessage, 'Bluetooth is not enabled.');
    });
  });

  test('扫描回执一直缺席时，5 分钟计时仍从点击时开始并自动停止', () {
    fakeAsync((async) {
      readState();
      async.flushMicrotasks();
      final gate = Completer<void>();
      fake.scanStartCompleter = gate;

      controller().startScan();
      async.flushMicrotasks();
      expect(readState().isScanning, isTrue);

      async.elapse(const Duration(minutes: 5));
      expect(readState().isScanning, isFalse);
      expect(fake.stopScanCalls, 1);

      gate.complete();
      async.flushMicrotasks();
      expect(readState().isScanning, isFalse);
    });
  });

  test('停止扫描后迟到的广播不再更新列表；重新开始后恢复接收', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      final rssi = readState().devices[id]!.rssi;

      controller().stopScan();
      async.flushMicrotasks();
      expect(readState().isScanning, isFalse);

      // 停止后平台仍可能送来已排队的旧广播，不能改 RSSI 或新增设备。
      fake.emitScan(rssi: -40);
      fake.emitScan(deviceId: 'AA:BB:CC:DD:EE:01', rssi: -40);
      async.elapse(const Duration(milliseconds: 500));
      expect(readState().devices.length, 1);
      expect(readState().devices[id]!.rssi, rssi);

      controller().startScan();
      async.flushMicrotasks();
      fake.emitScan(deviceId: 'AA:BB:CC:DD:EE:02', rssi: -60);
      async.elapse(const Duration(milliseconds: 250));
      expect(readState().devices.keys, contains('AA:BB:CC:DD:EE:02'));
    });
  });

  test('resumeScan：回前台时重启底层扫描（修 iOS 后台回来不再上报）', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      expect(readState().isScanning, isTrue);
      final startCalls = fake.startScanCalls;
      final stopCalls = fake.stopScanCalls;

      controller().resumeScan();
      async.flushMicrotasks();
      // 重启底层扫描但保持扫描状态与 5 分钟计时，不清列表。
      expect(fake.stopScanCalls, stopCalls + 1);
      expect(fake.startScanCalls, startCalls + 1);
      expect(readState().isScanning, isTrue);
      expect(readState().devices.keys, contains(id));

      // 未在扫描时是 no-op。
      controller().stopScan();
      async.flushMicrotasks();
      controller().resumeScan();
      async.flushMicrotasks();
      expect(fake.startScanCalls, startCalls + 1);
    });
  });

  test('参数回读凑齐 UUID/Major/Minor 后登记精确 iBeacon 绑定', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      connectAndAuth(async, id);
      async.elapse(const Duration(milliseconds: 600));

      // 只读到 UUID 时还不登记（Major/Minor 未知会拼错三元组）。
      fake.emitParamValue(id, [
        0x24, 0x00, //
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, //
        0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
      ]);
      async.elapse(const Duration(milliseconds: 300));
      expect(fake.recordTripleCalls, 0);

      fake.emitParamValue(id, [0x24, 0x01, 0x00, 0x64]);
      async.elapse(const Duration(milliseconds: 300));
      expect(fake.recordTripleCalls, 0);

      fake.emitParamValue(id, [0x24, 0x02, 0x00, 0x01]);
      async.elapse(const Duration(milliseconds: 300));
      expect(fake.recordTripleCalls, 1);
      final t = fake.lastRecordedTriple!;
      // 登记键是广播 0x16 里的真实 MAC（与 bindSelected / 扫描合并同一套键）；
      // 不能用外设 UUID（iOS 的 state key）——那样回读登记永远查不到。
      expect(t.mac, 'F0C89002109B');
      expect(t.mac, isNot(id));
      expect(t.uuidHex, '112233445566778899AABBCCDDEEFF00');
      expect(t.major, 100);
      expect(t.minor, 1);

      // 三元组只登记一次，后续读参数不再重复。
      async.elapse(const Duration(milliseconds: 1000));
      expect(fake.recordTripleCalls, 1);
    });
  });

  test('重连进入详情页时，GATT 精确绑定值不被旧广播覆盖', () {
    fakeAsync((async) {
      final id = scanOneDevice(async);
      connectAndAuth(async, id);
      async.elapse(const Duration(milliseconds: 600));

      // GATT 回读给出真值（与广播里旧的 0x2A40/1 不同）。
      fake.emitParamValue(id, [
        0x24, 0x00, //
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, //
        0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
      ]);
      async.elapse(const Duration(milliseconds: 300));
      fake.emitParamValue(id, [0x24, 0x01, 0x00, 0x64]);
      async.elapse(const Duration(milliseconds: 300));
      fake.emitParamValue(id, [0x24, 0x02, 0x00, 0x07]);
      async.elapse(const Duration(milliseconds: 300));

      final bound = readState().devices[id]!;
      expect(bound.exactBeaconBound, isTrue);
      expect(bound.detail.uuid, '112233445566778899AABBCCDDEEFF00');
      expect(bound.detail.major, 100);
      expect(bound.detail.minor, 7);

      // 扫描列表里仍是旧广播（iOS 合并出的旧三元组）——但精确绑定已置位。
      fake.emitScan(deviceId: id);
      async.elapse(const Duration(milliseconds: 250));
      expect(readState().devices[id]!.sensorData!.major, 0x2A40);

      // 断开并重连，重新进入详情页：GATT 精确值必须赢过旧广播值。
      fake.emitDisconnect(id);
      async.elapse(const Duration(milliseconds: 100));
      expect(readState().showDetailPage, isFalse);

      controller().connect(id);
      async.elapse(const Duration(seconds: 2));
      controller().verifyPassword('1234');
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C3');
      async.elapse(const Duration(milliseconds: 500));

      final detail = readState().devices[id]!.detail;
      expect(detail.uuid, '112233445566778899AABBCCDDEEFF00');
      expect(detail.major, 100);
      expect(detail.minor, 7);
    });
  });

  test('连接就绪后直读 FFA1/2/3：填详情、置 exactBeaconBound 并登记精确绑定', () {
    fakeAsync((async) {
      fake.readValues[charFfa1Uuid.toLowerCase()] = hexBytes(
        '112233445566778899AABBCCDDEEFF00',
      );
      fake.readValues[charFfa2Major.toLowerCase()] = Uint8List.fromList([
        0x00,
        0x64,
      ]);
      fake.readValues[charFfa3Minor.toLowerCase()] = Uint8List.fromList([
        0x00,
        0x07,
      ]);
      final id = scanOneDevice(async);
      controller().connect(id);
      async.elapse(const Duration(seconds: 2));
      // 连接就绪 300ms 后立即直读（不等进详情页）。
      expect(fake.readLog.where((r) => r.endsWith(charFfa1Uuid)).length, 1);
      controller().verifyPassword('1234');
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C3');
      async.elapse(const Duration(milliseconds: 500));

      final dev = readState().devices[id]!;
      expect(dev.exactBeaconBound, isTrue);
      expect(dev.detail.uuid, '112233445566778899AABBCCDDEEFF00');
      expect(dev.detail.major, 100);
      expect(dev.detail.minor, 7);
      expect(dev.detail.identityConfirmed, isTrue);
      expect(fake.recordTripleCalls, 1);
      final t = fake.lastRecordedTriple!;
      expect(t.mac, 'F0C89002109B');
      expect(t.uuidHex, '112233445566778899AABBCCDDEEFF00');
      expect(t.major, 100);
      expect(t.minor, 7);
      expect(fake.patchIBeaconCalls, greaterThanOrEqualTo(1));
    });
  });

  test('直读后用精确绑定重建广播：列表传感器数据同步为设备真值', () {
    fakeAsync((async) {
      fake.readValues[charFfa1Uuid.toLowerCase()] = hexBytes(
        '112233445566778899AABBCCDDEEFF00',
      );
      fake.readValues[charFfa2Major.toLowerCase()] = Uint8List.fromList([
        0x00,
        0x64,
      ]);
      fake.readValues[charFfa3Minor.toLowerCase()] = Uint8List.fromList([
        0x00,
        0x07,
      ]);
      fake.patchedAd = bp2001Ad(major: 100, minor: 7);
      final id = scanOneDevice(async);
      controller().connect(id);
      async.elapse(const Duration(seconds: 2));

      final dev = readState().devices[id]!;
      expect(dev.exactBeaconBound, isTrue);
      expect(dev.sensorData, isNotNull);
      expect(dev.sensorData!.major, 100);
      expect(dev.sensorData!.minor, 7);
      expect(dev.rawAd, fake.patchedAd);
    });
  });

  test('旧固件（FFA1/2/3 不可读）：不登记、不置位，保持列表 "--" 的回退', () {
    fakeAsync((async) {
      fake.failingReads.addAll([
        charFfa1Uuid.toLowerCase(),
        charFfa2Major.toLowerCase(),
        charFfa3Minor.toLowerCase(),
      ]);
      final id = scanOneDevice(async);
      connectAndAuth(async, id);
      async.elapse(const Duration(milliseconds: 600));

      final dev = readState().devices[id]!;
      expect(dev.exactBeaconBound, isFalse);
      expect(fake.recordTripleCalls, 0);
      // 旧固件行为不变：详情仍是广播里的（iOS 上为猜测/空）。
      expect(dev.detail.major, 0x2A40);
    });
  });
}
