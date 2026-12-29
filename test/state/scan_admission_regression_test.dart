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

      final raw = hexBytes(
        '0D 16 4C 4B 0B BA 08 00 F0 C8 90 02 10 00',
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
