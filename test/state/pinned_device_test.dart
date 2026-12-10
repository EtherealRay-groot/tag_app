// 锁定需求：**当前展开的那台设备**即使超出范围 / 停止广播，也要留在列表里；
// 展开切走后，之前那台就不再保留。
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/ble/ble_transport.dart';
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

  /// RSSI 阈值放到很严（-70dBm），用于把弱设备挤出列表。
  void setStrictRssi() {
    // rssiFilter 0..60 -> 阈值 -(0+40) .. -(60+40)
    controller().setRssiFilter(30); // 阈值 -70 dBm
  }

  test('展开的设备即使 RSSI 低于阈值也留在列表', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:02', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));

      expect(readState().devices.length, 2);

      // 展开 01
      controller().toggleExpanded('AA:AA:AA:AA:AA:01');
      expect(readState().expandedDeviceId, 'AA:AA:AA:AA:AA:01');

      setStrictRssi();

      // 两台都掉到阈值以下
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:01', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));
      fake.emitScan(deviceId: 'AA:AA:AA:AA:AA:02', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));

      final ids = readState().devices.keys.toSet();
      expect(ids, contains('AA:AA:AA:AA:AA:01'),
          reason: '当前展开的设备必须保留');
      expect(ids, isNot(contains('AA:AA:AA:AA:AA:02')),
          reason: '没展开的弱设备应照常被剔除');
    });
  });

  test('展开设备停止广播后仍留在列表（不再有新包）', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'BB:BB:BB:BB:BB:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));
      fake.emitScan(deviceId: 'BB:BB:BB:BB:BB:02', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));

      controller().toggleExpanded('BB:BB:BB:BB:BB:01');
      setStrictRssi();

      // 只有 02 继续广播（且变弱）；01 彻底不发了
      fake.emitScan(deviceId: 'BB:BB:BB:BB:BB:02', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));

      final ids = readState().devices.keys.toSet();
      expect(ids, contains('BB:BB:BB:BB:BB:01'));
      expect(ids, isNot(contains('BB:BB:BB:BB:BB:02')));
    });
  });

  test('切走展开后，原来那台不再被保留', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      for (final id in ['CC:CC:CC:CC:CC:01', 'CC:CC:CC:CC:CC:02']) {
        fake.emitScan(deviceId: id, rssi: -50);
        async.elapse(const Duration(milliseconds: 250));
      }

      controller().toggleExpanded('CC:CC:CC:CC:CC:01');
      // 切到 02 展开（展开是单选的）
      controller().toggleExpanded('CC:CC:CC:CC:CC:02');
      expect(readState().expandedDeviceId, 'CC:CC:CC:CC:CC:02');

      setStrictRssi();
      fake.emitScan(deviceId: 'CC:CC:CC:CC:CC:01', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));
      fake.emitScan(deviceId: 'CC:CC:CC:CC:CC:02', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));

      final ids = readState().devices.keys.toSet();
      expect(ids, isNot(contains('CC:CC:CC:CC:CC:01')),
          reason: '不再是当前展开的设备，应照常剔除');
      expect(ids, contains('CC:CC:CC:CC:CC:02'));
    });
  });

  test('收起当前展开后，该设备恢复正常剔除规则', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'DD:DD:DD:DD:DD:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));

      controller().toggleExpanded('DD:DD:DD:DD:DD:01');
      setStrictRssi();
      fake.emitScan(deviceId: 'DD:DD:DD:DD:DD:01', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));
      expect(readState().devices.keys, contains('DD:DD:DD:DD:DD:01'));

      // 再点一次 = 收起
      controller().toggleExpanded('DD:DD:DD:DD:DD:01');
      expect(readState().expandedDeviceId, isNull);

      fake.emitScan(deviceId: 'DD:DD:DD:DD:DD:01', rssi: -90);
      async.elapse(const Duration(milliseconds: 400));
      expect(readState().devices.keys, isNot(contains('DD:DD:DD:DD:DD:01')));
    });
  });

  test('已连接设备仍不受阈值影响（原有行为不回归）', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'EE:EE:EE:EE:EE:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));

      controller().connect('EE:EE:EE:EE:EE:01');
      async.elapse(const Duration(seconds: 2));
      expect(readState().devices.values.single.conn, ConnStatus.connected);

      setStrictRssi();
      fake.emitScan(deviceId: 'EE:EE:EE:EE:EE:01', rssi: -95);
      async.elapse(const Duration(milliseconds: 400));

      expect(readState().devices.keys, contains('EE:EE:EE:EE:EE:01'));
    });
  });

  test('原始广播数据不会被清空（保留的设备仍能展开查看）', () {
    fakeAsync((async) {
      controller().startScan();
      async.flushMicrotasks();

      fake.emitScan(deviceId: 'FF:FF:FF:FF:FF:01', rssi: -50);
      async.elapse(const Duration(milliseconds: 250));

      final before = readState().devices['FF:FF:FF:FF:FF:01']!;
      expect(before.rawAd, isNotEmpty);
      final rawBefore = Uint8List.fromList(before.rawAd);

      controller().toggleExpanded('FF:FF:FF:FF:FF:01');
      setStrictRssi();
      fake.emitScan(deviceId: 'FF:FF:FF:FF:FF:01', rssi: -95);
      async.elapse(const Duration(milliseconds: 400));

      final after = readState().devices['FF:FF:FF:FF:FF:01']!;
      expect(after.rawAd, equals(rawBefore));
      expect(after.adStructures, isNotEmpty);
    });
  });
}
