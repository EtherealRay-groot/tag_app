// 端到端：RSSI 无效的扫描结果不能进入设备列表。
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

  test('RSSI 为正（iOS 保留值 127 / 0）的设备不进列表', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      // 正常设备
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));
      expect(container.read(appControllerProvider).devices.length, 1);

      // 127 dBm：iOS 表示「RSSI 不可用」
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:02', rssi: 127);
      async.elapse(const Duration(milliseconds: 250));
      // 0 dBm
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:03', rssi: 0);
      async.elapse(const Duration(milliseconds: 250));

      final ids = container.read(appControllerProvider).devices.keys.toSet();
      expect(ids, contains('AA:AA:AA:AA:AA:01'));
      expect(ids, isNot(contains('AA:AA:AA:AA:AA:02')),
          reason: '127 是 iOS 保留值，必须丢弃');
      expect(ids, isNot(contains('AA:AA:AA:AA:AA:03')),
          reason: '正的真实信号不存在，0 也要丢弃');
    });
  });

  test('阈值即使放到最松，无效 RSSI 也不会漏进来', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();
      // rssiFilter=0 -> 阈值 -40；这是最松的一档
      controller().setRssiFilter(0);

      fake.emitScan(deviceId: 'BB:BB:BB:BB:BB:01', rssi: 127);
      async.elapse(const Duration(milliseconds: 400));

      expect(container.read(appControllerProvider).devices, isEmpty);
    });
  });
}
