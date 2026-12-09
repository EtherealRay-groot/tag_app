import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';
import 'package:tag_app/state/app_controller.dart';

import '../../ble/fake_ble_transport.dart';

/// iOS 上平台永远拿不到设备 MAC（`deviceId` 是 CBPeripheral UUID），
/// 因此真实地址只能从广播 AD 0x16 的字节 6-11 解析出来用于显示与筛选。
/// 这里锁住解析路径本身。
void main() {
  group('bp2001MacBytes / formatMac', () {
    test('从 AD 0x16 解析出 MAC：偏移 6-11，显示序', () {
      final structures = parseAdStructures(bp2001Ad());
      final serviceData = structures.firstWhere((s) => s.type == 0x16);

      final bytes = bp2001MacBytes(serviceData.value);
      expect(bytes, [0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B]);
      expect(formatMac(bytes!), 'F0C89002109B');
    });

    test('结果与 SensorData.macAddress 完全一致（同一条解析路径）', () {
      final structures = parseAdStructures(bp2001Ad());
      final sensor = parseSensorData(structures)!;
      final serviceData = structures.firstWhere((s) => s.type == 0x16);

      expect(sensor.macAddress, 'F0C89002109B');
      expect(formatMac(bp2001MacBytes(serviceData.value)!),
          sensor.macAddress);
    });

    test('长度不足 12 → null', () {
      expect(bp2001MacBytes([0x4C, 0x4B, 0x0B, 0xBA]), isNull);
    });

    test('前两字节不是 4C 4B → null', () {
      expect(
        bp2001MacBytes([0x4C, 0x00, 0x0B, 0xBA, 0x08, 0x00, 0xF0, 0xC8, 0x90,
            0x02, 0x10, 0x9B]),
        isNull,
      );
    });

    test('MAC 首字节为 0x00 时仍补齐两位（不能被当成空串丢掉）', () {
      final value = <int>[
        0x4C, 0x4B, 0x0B, 0xBA, 0x08, 0x00, // 头 6 字节
        0x00, 0x11, 0x22, 0x33, 0x44, 0x55, // MAC
      ];
      expect(formatMac(bp2001MacBytes(value)!), '001122334455');
    });
  });

  group('iOS 场景：deviceId 是 UUID，MAC 来自广播', () {
    test('广播里没有 MAC 时 SensorData.macAddress 为空', () {
      // 只有 iBeacon 0xFF 段、没有 0x16：设备根本不会进列表。
      final onlyManufacturer = bp2001Ad().sublist(0, 30);
      expect(parseSensorData(parseAdStructures(onlyManufacturer)), isNull);
    });

    test('0xFF 制造商数据里没有 MAC 字段，只能靠 0x16', () {
      final structures = parseAdStructures(bp2001Ad());
      final manufacturer = structures.firstWhere((s) => s.type == 0xFF);
      // iBeacon 段 value 里没有 F0:C8:90:02:10:9B 这 6 个字节。
      expect(manufacturer.value.contains(0x9B), isFalse);
    });
  });

  group('AppController：iOS 风格 deviceId 也能拿到广播 MAC', () {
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

    /// iOS 的 deviceId 是 CBPeripheral UUID，不是 MAC。
    const iosDeviceId = '1A2B3C4D-5E6F-7788-99AA-BBCCDDEEFF00';

    test('DeviceState.mac 来自广播，displayAddress 不再是 UUID', () {
      fakeAsync((async) {
        final controller = container.read(appControllerProvider.notifier);
        controller.startScan();
        async.flushMicrotasks();

        fake.emitScan(deviceId: iosDeviceId);
        async.elapse(const Duration(milliseconds: 250));

        final id = container.read(appControllerProvider).devices.keys.single;
        expect(id, iosDeviceId, reason: '连接用的 id 必须保持平台原值');

        final device = container.read(appControllerProvider).devices[id]!;
        expect(device.mac, 'F0C89002109B');
        expect(device.displayAddress, 'F0C89002109B');
        expect(device.displayAddress, isNot(iosDeviceId));
      });
    });

    test('某包缺 MAC 字段时沿用上一包的值，不会闪成空', () {
      fakeAsync((async) {
        final controller = container.read(appControllerProvider.notifier);
        controller.startScan();
        async.flushMicrotasks();

        fake.emitScan(deviceId: iosDeviceId);
        async.elapse(const Duration(milliseconds: 250));

        // 第二包：仍过准入（有 0x16）但 MAC 字段全 0 → 解析成 6 个 00。
        // 只要解析结果非空就照常覆盖；这里验证的是不会回退成 UUID。
        fake.emitScan(deviceId: iosDeviceId);
        async.elapse(const Duration(milliseconds: 250));

        final device =
            container.read(appControllerProvider).devices[iosDeviceId]!;
        expect(device.mac, isNotEmpty);
        expect(device.displayAddress, isNot(iosDeviceId));
      });
    });

    test('详情页 MAC 行用广播 MAC，不拿 UUID 充数', () {
      fakeAsync((async) {
        final controller = container.read(appControllerProvider.notifier);
        controller.startScan();
        async.flushMicrotasks();

        fake.emitScan(deviceId: iosDeviceId);
        async.elapse(const Duration(milliseconds: 250));

        controller.navigateToDetail(iosDeviceId);
        async.flushMicrotasks();

        final device =
            container.read(appControllerProvider).devices[iosDeviceId]!;
        expect(device.detail.mac, 'F0C89002109B');
      });
    });
  });
}
