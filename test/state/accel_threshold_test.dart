// 加速度传感器灵敏度（FFA9 / 应答 C7）在状态层的行为锁定。
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

  String scanOneDevice(FakeAsync async) {
    controller().startScan();
    async.flushMicrotasks();
    fake.emitScan();
    async.elapse(const Duration(milliseconds: 250));
    return readState().devices.keys.first;
  }

  /// 连接、通过密码，停在详情页（navigateToDetail 会触发一次 FFA9 读取）。
  void connectAndAuth(FakeAsync async) {
    final id = scanOneDevice(async);
    controller().connect(id);
    async.elapse(const Duration(seconds: 2));
    controller().verifyPassword('1234');
    async.flushMicrotasks();
    fake.emitAck(id, r'$@0C3');
    async.elapse(const Duration(milliseconds: 500));
  }

  List<String> ffa9Writes() =>
      fake.writeLog.where((w) => w.contains(charFfa9AccelThreshold)).toList();

  int? thresholdOf() {
    final id = readState().activeDeviceId!;
    return readState().devices[id]!.detail.accelThreshold;
  }

  test('带 FFA9：进入详情页自动读取并回显（默认 30）', () {
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;
      final detail = readState().devices[id]!.detail;

      expect(detail.supportsAccelThreshold, isTrue);
      expect(detail.accelThreshold, 30);
      expect(
        fake.readLog.where((r) => r.contains(charFfa9AccelThreshold)).length,
        1,
        reason: '进入详情页应只读取一次 FFA9',
      );
    });
  });

  test('无 FFA9：不显示、不读取，写入被拒绝且不发包', () {
    fake.services = fullDeviceServices(includeAccelThreshold: false);
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;
      final detail = readState().devices[id]!.detail;

      expect(detail.supportsAccelThreshold, isFalse);
      expect(detail.accelThreshold, isNull);
      expect(fake.readLog.where((r) => r.contains('ffa9')), isEmpty);

      controller().writeAccelThreshold(80);
      async.flushMicrotasks();
      expect(readState().editResult, '❌ 设备不支持灵敏度设置');
      expect(ffa9Writes(), isEmpty);
      expect(thresholdOf(), isNull);
    });
  });

  test('读取失败：阈值保持 null（界面显示 --），但版本支持仍可写入', () {
    fake.failingReads.add(charFfa9AccelThreshold.toLowerCase());
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;
      expect(readState().devices[id]!.detail.supportsAccelThreshold, isTrue);
      expect(thresholdOf(), isNull);

      controller().writeAccelThreshold(45);
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 45);
      expect(readState().editResult, '✅ 传感器灵敏度已修改为 45');
    });
  });

  test('写入：FFA9 裸单字节，C7 成功后才更新显示值', () {
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;
      expect(thresholdOf(), 30);

      controller().writeAccelThreshold(125);
      async.flushMicrotasks();

      final writes = ffa9Writes();
      expect(writes, hasLength(1));
      expect(
        writes.single.split('|').last,
        '7D',
        reason: '125 = 0x7D，裸单字节无 24 前缀',
      );
      expect(readState().editResult, '正在写入传感器灵敏度...');
      expect(thresholdOf(), 30, reason: '收到 C7 成功应答前不得提前改显示值');

      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 125);
      expect(readState().editResult, '✅ 传感器灵敏度已修改为 125');
    });
  });

  test('边界值 1 与 255 可写入', () {
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;

      controller().writeAccelThreshold(1);
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 1);
      expect(ffa9Writes().last.split('|').last, '01');

      controller().writeAccelThreshold(255);
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 255);
      expect(ffa9Writes().last.split('|').last, 'FF');
    });
  });

  test('非法值 0 / 256：提示范围且不发包、不改状态', () {
    fakeAsync((async) {
      connectAndAuth(async);

      controller().writeAccelThreshold(0);
      async.flushMicrotasks();
      expect(readState().editResult, '灵敏度阈值必须为 1~255');

      controller().writeAccelThreshold(256);
      async.flushMicrotasks();
      expect(readState().editResult, '灵敏度阈值必须为 1~255');

      expect(ffa9Writes(), isEmpty);
      expect(thresholdOf(), 30);
    });
  });

  test('写入期间重复点击被拦截，只发一次包', () {
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;

      controller().writeAccelThreshold(60);
      async.flushMicrotasks();
      controller().writeAccelThreshold(70);
      async.flushMicrotasks();

      expect(ffa9Writes(), hasLength(1));
      expect(ffa9Writes().single.split('|').last, '3C');
      expect(readState().editResult, '正在写入灵敏度，请稍候...');

      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 60, reason: '第一次写入生效，第二次点击未发送');
    });
  });

  test(r'$&0C7 拒绝与 $#0C7 未授权：保持原值并报错，之后可重试', () {
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;

      controller().writeAccelThreshold(80);
      async.flushMicrotasks();
      fake.emitAck(id, r'$&0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 30);
      expect(readState().editResult, startsWith('❌'));
      expect(readState().editResult, contains('设备拒绝'));
      expect(readState().editResult, contains(r'$&0C7'));

      controller().writeAccelThreshold(90);
      async.flushMicrotasks();
      fake.emitAck(id, r'$#0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 30);
      expect(readState().editResult, r'❌ 设备未授权: $#0C7');

      controller().writeAccelThreshold(100);
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 100);
      expect(readState().editResult, '✅ 传感器灵敏度已修改为 100');
    });
  });

  test('3 秒无 C7 应答：提示无响应，迟迟到来的 C7 被忽略', () {
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;

      controller().writeAccelThreshold(120);
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 2999));
      expect(readState().editResult, '正在写入传感器灵敏度...');

      async.elapse(const Duration(milliseconds: 1));
      expect(readState().editResult, '❌ 设备无响应，请重试');
      expect(thresholdOf(), 30);

      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 30, reason: '超时后迟到的应答应被忽略');
      expect(readState().editResult, '❌ 设备无响应，请重试');
    });
  });

  test('传输层写入异常：提示写入失败并释放 pending，之后可重试', () {
    fake.failingWrites.add(charFfa9AccelThreshold.toLowerCase());
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;

      controller().writeAccelThreshold(50);
      async.flushMicrotasks();
      expect(readState().editResult, '❌ 写入失败');
      expect(thresholdOf(), 30);

      fake.failingWrites.clear();
      controller().writeAccelThreshold(55);
      async.flushMicrotasks();
      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(thresholdOf(), 55);
    });
  });

  test('写入中掉线：清理 pending 与定时器，迟到 C7 不影响状态', () {
    fakeAsync((async) {
      connectAndAuth(async);
      final id = readState().activeDeviceId!;

      controller().writeAccelThreshold(110);
      async.flushMicrotasks();
      expect(
        fake.writeLog.where((w) => w.contains(charFfa9AccelThreshold)),
        hasLength(1),
      );

      fake.emitDisconnect(id);
      async.elapse(const Duration(seconds: 5));
      expect(readState().showDetailPage, isFalse);

      // 旧连接已取消，不再有 pending 超时报错。
      expect(readState().editResult, isNull);
      expect(readState().devices[id]!.detail.accelThreshold, 30);
      fake.emitAck(id, r'$@0C7');
      async.flushMicrotasks();
      expect(readState().devices[id]!.detail.accelThreshold, 30);
    });
  });
}
