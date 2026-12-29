// 准入过滤：只显示 BP1004 资产标签。
//
// 广播协议 BP1004v1.02：0x16 服务数据 value[12] 的 Bit[7:5] 是设备类型，
// 001 = 资产标签（本 App 的目标设备）。000 标准信标、010 人员工卡、
// 以及没有状态字节的老固件 12 字节包一律不准入列表。
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';

import '../ble/fake_ble_transport.dart';

/// 老固件 12 字节 value 的 0x16 广播（无状态字节）。
Uint8List legacyAd() => Uint8List.fromList([
      0x02, 0x01, 0x06,
      0x0D, 0x16, 0x4C, 0x4B, 0x0B, 0xBA, 0x08, 0x00,
      0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B,
      0x08, 0x09, 0x4B, 0x30, 0x32, 0x31, 0x30, 0x39, 0x62,
    ]);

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

  int devicesCount() => container.read(appControllerProvider).devices.length;

  void startScan(FakeAsync async) {
    controller().startScan();
    async.flushMicrotasks();
  }

  test('Bit[7:5]=001 资产标签进入列表', () {
    fakeAsync((async) {
      startScan(async);
      fake.emitScan(rawAd: bp2001Ad());
      async.elapse(const Duration(milliseconds: 250));
      expect(devicesCount(), 1);
    });
  });

  test('Bit[7:5]=000 标准信标不准入', () {
    fakeAsync((async) {
      startScan(async);
      fake.emitScan(deviceId: 'AA:BB:CC:DD:EE:01', rawAd: bp2001Ad(beaconStatusByte: 0x00));
      async.elapse(const Duration(milliseconds: 250));
      expect(devicesCount(), 0);
    });
  });

  test('Bit[7:5]=010 人员工卡不准入', () {
    fakeAsync((async) {
      startScan(async);
      fake.emitScan(deviceId: 'AA:BB:CC:DD:EE:02', rawAd: bp2001Ad(beaconStatusByte: 0x40));
      async.elapse(const Duration(milliseconds: 250));
      expect(devicesCount(), 0);
    });
  });

  test('低 5 位不影响类型：0x2F 仍是资产标签', () {
    fakeAsync((async) {
      startScan(async);
      fake.emitScan(rawAd: bp2001Ad(beaconStatusByte: 0x2F));
      async.elapse(const Duration(milliseconds: 250));
      expect(devicesCount(), 1);
    });
  });

  test('无状态字节的老固件 12 字节包不准入', () {
    fakeAsync((async) {
      startScan(async);
      fake.emitScan(deviceId: 'AA:BB:CC:DD:EE:03', rawAd: legacyAd());
      async.elapse(const Duration(milliseconds: 250));
      expect(devicesCount(), 0);
    });
  });
}
