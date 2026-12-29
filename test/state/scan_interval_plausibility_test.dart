// 扫描间隔 Δ 的可信性过滤。
//
// iOS CoreBluetooth 繁忙时会批量投递发现回调，universal_ble 的 native
// 时间戳是回调执行时刻，同一设备的两次回调可能只差 1ms；而设备真实
// 广播周期是 intervalCode × 100ms（最小 100ms）。明显小于真实周期一半
// 的差值是批量投递伪影，不是真实间隔：应保留上一次可信间隔（粘滞），
// 不能让 Δ 闪成 1ms。
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';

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

  void startScan(FakeAsync async) {
    controller().startScan();
    async.flushMicrotasks();
  }

  /// 广播间隔 intervalCode=8（fake 默认），真实周期 800ms。
  int intervalOf(String deviceId) =>
      container.read(appControllerProvider).devices[deviceId]!.scanIntervalMs;

  test('批量投递伪影：1ms 差值保留上一次可信间隔', () {
    fakeAsync((async) {
      startScan(async);
      // 第一包（无 prev，Δ=0，不显示）
      fake.emitScan();
      async.elapse(const Duration(milliseconds: 250));
      expect(intervalOf('F0:C8:90:02:10:9B'), 0);
      // 第二包：真实 800ms 周期 → Δ=800
      fake.emitScan(intervalMs: 800);
      async.elapse(const Duration(milliseconds: 250));
      expect(intervalOf('F0:C8:90:02:10:9B'), 800);
      // 第三包：iOS 批量投递，1ms 后又收到一包
      fake.emitScan(intervalMs: 1);
      async.elapse(const Duration(milliseconds: 250));
      expect(intervalOf('F0:C8:90:02:10:9B'), 800);
    });
  });

  test('首个间隔就遇伪影时保持隐藏（Δ=0）', () {
    fakeAsync((async) {
      startScan(async);
      fake.emitScan();
      async.elapse(const Duration(milliseconds: 250));
      // 紧接着 1ms 伪影，且之前没有可信间隔可粘滞
      fake.emitScan(intervalMs: 1);
      async.elapse(const Duration(milliseconds: 250));
      expect(intervalOf('F0:C8:90:02:10:9B'), 0);
    });
  });

  test('真实短周期（intervalCode=1 → 100ms）不被误伤', () {
    fakeAsync((async) {
      startScan(async);
      fake.emitScan();
      async.elapse(const Duration(milliseconds: 250));
      // intervalCode=1 的设备真实周期 100ms，Δ=99ms 是可信的
      fake.emitScan(
        intervalMs: 99,
        rawAd: bp2001Ad(intervalCode: 1),
      );
      async.elapse(const Duration(milliseconds: 250));
      expect(intervalOf('F0:C8:90:02:10:9B'), 99);
    });
  });
}
