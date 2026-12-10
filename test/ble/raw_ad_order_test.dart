// 锁定「原始数据」与 nRF Connect 的解析结果一致：
// 段顺序必须是 0x01(Flags) -> 0xFF(iBeacon) -> 0x16(Service Data) -> 0x09(Name)。
//
// 真机事实（K120901，nRF Connect 抓到 58 字节）：
//   02 01 06
//   1A FF 4C 00 02 15 FD A5 06 93 A4 E2 4F B1 AF CF C6 EB 07 64 78 25 26 12 09 01 C5
//   12 16 4C 4B 0A F9 0A 00 F0 20 26 12 09 01 28 00 00 00 00
//   08 09 4B 31 32 30 39 30 31
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_ble/universal_ble.dart' as ub;
import 'package:tag_app/ble/universal_ble_transport.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

/// nRF Connect 抓到的完整广播（58 字节）。
List<int> nrfRaw() => [
      0x02, 0x01, 0x06,
      0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15,
      0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1,
      0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25,
      0x26, 0x12, 0x09, 0x01, 0xC5,
      0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xF9, 0x0A, 0x00,
      0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      0x08, 0x09, 0x4B, 0x31, 0x32, 0x30, 0x39, 0x30, 0x31,
    ];

/// 用 plugin 的解析结果模拟一次扫描回调（这是 App 实际拿到的形态）。
ub.BleDevice deviceOf(List<int> raw) {
  final structures = parseAdStructures(raw);
  final serviceData = <String, Uint8List>{};
  final manufacturer = <ub.ManufacturerData>[];
  String? name;

  for (final s in structures) {
    if (s.type == 0x16 && s.value.length >= 4) {
      // universal_ble 的 serviceData value 不含 UUID 两字节
      serviceData['00004b4c-0000-1000-8000-00805f9b34fb'] =
          Uint8List.fromList(s.value.sublist(2));
    } else if (s.type == 0xFF && s.value.length >= 2) {
      final companyId = (s.value[0] & 0xFF) | ((s.value[1] & 0xFF) << 8);
      manufacturer.add(ub.ManufacturerData(
        companyId,
        Uint8List.fromList(s.value.sublist(2)),
      ));
    } else if (s.type == 0x09) {
      name = String.fromCharCodes(s.value);
    }
  }

  return ub.BleDevice(
    deviceId: 'F0:20:26:12:09:01',
    name: name,
    rssi: -26,
    services: const [],
    manufacturerDataList: manufacturer,
    serviceData: serviceData,
  )
    // Android 8+ / iOS 都会给出 connectable；BP2001 是可连接设备。
    ..connectable = true;
}

void main() {
  // UniversalBleTransport 构造函数会订阅 platform channel，单测里需要 binding。
  TestWidgetsFlutterBinding.ensureInitialized();

  late UniversalBleTransport transport;

  setUp(() {
    transport = UniversalBleTransport();
  });

  test('段顺序与 nRF Connect 一致：01 -> FF -> 16 -> 09', () {
    final rebuilt = transport.debugBuildRawAd(deviceOf(nrfRaw()));
    final types = parseAdStructures(rebuilt).map((e) => e.type).toList();
    expect(types, [0x01, 0xFF, 0x16, 0x09]);
  });

  test('重建结果与 nRF 逐字节一致', () {
    final rebuilt = transport.debugBuildRawAd(deviceOf(nrfRaw()));
    expect(rebuilt, equals(nrfRaw()));
  });

  test('Flags 段：connectable 为 true 时还原为 02 01 06', () {
    final dev = deviceOf(nrfRaw())..connectable = true;
    final rebuilt = transport.debugBuildRawAd(dev);
    expect(rebuilt.sublist(0, 3), equals([0x02, 0x01, 0x06]));
  });

  test('Flags 段：connectable 为 null/false 时不编造', () {
    for (final c in <bool?>[null, false]) {
      final dev = deviceOf(nrfRaw())..connectable = c;
      final rebuilt = transport.debugBuildRawAd(dev);
      final types = parseAdStructures(rebuilt).map((e) => e.type).toList();
      expect(types.first, isNot(0x01),
          reason: 'connectable=$c 时不能凭空造 Flags 段');
    }
  });

  test('重建后的服务数据仍能正确解析（不能只顾顺序丢了内容）', () {
    final rebuilt = transport.debugBuildRawAd(deviceOf(nrfRaw()));
    final sensor = parseSensorData(parseAdStructures(rebuilt))!;
    expect(sensor.macAddress, 'F02026120901');
    expect(sensor.battery, 0x0AF9);
    expect(sensor.intervalCode, 0x0A);
    expect(sensor.major, 0x2612);
    expect(sensor.minor, 0x0901);
  });
}
