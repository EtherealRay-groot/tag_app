// 锁定需求（用户 2026-12-30）：调整 RSSI 筛选门槛时，立即对当前扫到的设备生效，
// 已入列但低于新门槛的设备马上消失，不等下拉刷新。
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

  test('调严 RSSI 门槛后，已入列的弱设备立即被移除', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      // 默认 rssiFilter=60 -> 阈值 -100，-60 能入列
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:01', rssi: -60);
      async.elapse(const Duration(milliseconds: 250));
      expect(readState().devices.keys, contains('AA:AA:AA:AA:AA:01'));

      // 收紧到阈值 -40（rssiFilter=0）：-60 的设备必须立刻消失
      controller().setRssiFilter(0);
      expect(readState().devices.keys, isNot(contains('AA:AA:AA:AA:AA:01')));

      // 后续 -100 的广播也不能把它加回来
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:01', rssi: -100);
      async.elapse(const Duration(milliseconds: 400));
      expect(readState().devices.keys, isNot(contains('AA:AA:AA:AA:AA:01')));
    });
  });

  test('调松 RSSI 门槛后，仍在广播的设备立即回到列表', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      // 门槛 -40 时 -100 进不来
      controller().setRssiFilter(0);
      fake.emitScan(deviceId: 'BB:BB:BB:BB:BB:01', rssi: -100);
      async.elapse(const Duration(milliseconds: 250));
      expect(readState().devices.keys, isNot(contains('BB:BB:BB:BB:BB:01')));

      // 放宽到阈值 -100（rssiFilter=60）：立即入列
      controller().setRssiFilter(60);
      expect(readState().devices.keys, contains('BB:BB:BB:BB:BB:01'));
    });
  });

  test('当前展开的设备在收紧门槛时保留（与入列保留规则一致）', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'CC:CC:CC:CC:CC:01', rssi: -60);
      async.elapse(const Duration(milliseconds: 250));
      controller().toggleExpanded('CC:CC:CC:CC:CC:01');

      controller().setRssiFilter(0); // 阈值 -40
      expect(readState().devices.keys, contains('CC:CC:CC:CC:CC:01'),
          reason: '展开（钉住）的设备不被门槛剔除');
    });
  });
}
