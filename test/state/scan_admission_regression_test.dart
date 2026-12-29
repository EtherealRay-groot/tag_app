import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';

import '../ble/fake_ble_transport.dart';

void main() {
  test('MAC 末字节为 00 的 BP2001 广播不会被尾部裁剪误丢', () {
    fakeAsync((async) {
      final fake = FakeBleTransport();
      final container = ProviderContainer(
        overrides: [bleTransportProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);
      addTearDown(fake.dispose);

      final controller = container.read(appControllerProvider.notifier);
      controller.startScan();
      async.flushMicrotasks();

      // BP1004 扫描响应 0x16：17 字节 value（末尾状态字节 0x20=资产标签
      // + 运动 + 温湿度），MAC 末字节为 00，整体再带尾部 0x00 填充。
      // 裁尾部 0x00 会把填充裁掉没关系，但不能误裁结构本体。
      final raw = hexBytes(
        '11 16 4C 4B 0B BA 08 00 F0 C8 90 02 10 00 20 00 1C 5D 26 00',
      );
      fake.emitScan(
        deviceId: 'F0:C8:90:02:10:00',
        rawAd: raw,
        name: 'K021000',
      );
      async.elapse(const Duration(milliseconds: 250));

      final devices = container.read(appControllerProvider).devices;
      expect(devices, contains('F0:C8:90:02:10:00'));
      final d = devices['F0:C8:90:02:10:00']!;
      expect(d.sensorData!.macAddress, 'F0C890021000');
      expect(d.sensorData!.battery, 0x0BBA);
      expect(d.rawAd.last, 0);
    });
  });
}
