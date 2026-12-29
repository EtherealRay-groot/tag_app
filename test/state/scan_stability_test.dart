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

  test('重复扫描保持首次发现顺序且已入列设备不因 RSSI 越界消失', () {
    fakeAsync((async) {
      final controller = container.read(appControllerProvider.notifier);
      controller.startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'AA:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));
      fake.emitScan(deviceId: 'AA:02', rssi: -55);
      async.elapse(const Duration(milliseconds: 250));
      expect(container.read(appControllerProvider).order, ['AA:01', 'AA:02']);

      controller.setRssiFilter(30);
      fake.emitScan(deviceId: 'AA:01', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));
      fake.emitScan(deviceId: 'AA:02', rssi: -80);
      async.elapse(const Duration(milliseconds: 400));

      final state = container.read(appControllerProvider);
      expect(state.order, ['AA:01', 'AA:02']);
      expect(state.devices.keys, containsAll(<String>['AA:01', 'AA:02']));
    });
  });

  test('下拉刷新重新按 RSSI 门槛筛选并允许新设备重新入列', () {
    fakeAsync((async) {
      final controller = container.read(appControllerProvider.notifier);
      controller.startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'BB:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));
      controller.setRssiFilter(30);
      expect(container.read(appControllerProvider).devices, isNotEmpty);

      controller.startScan(restart: true);
      async.flushMicrotasks();
      expect(container.read(appControllerProvider).devices, isEmpty);

      fake.emitScan(deviceId: 'BB:01', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));
      expect(container.read(appControllerProvider).devices, isEmpty);

      fake.emitScan(deviceId: 'BB:02', rssi: -50);
      async.elapse(const Duration(milliseconds: 400));
      expect(container.read(appControllerProvider).order, ['BB:02']);
    });
  });
}
