// 锁定固件放开 FFA1/FFA2/FFA3 可读后的三元组直读解析与旧固件回退。
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/ble/ble_transport.dart';
import 'package:tag_app/ble/device_connection.dart';
import 'package:tag_app/core/protocol/ble_ids.dart';

import 'fake_ble_transport.dart';

void main() {
  test('FFA1/2/3 可读：纯 16/2/2 字节解析为大端三元组', () async {
    final fake = FakeBleTransport();
    fake.readValues[charFfa1Uuid.toLowerCase()] = hexBytes(
      '112233445566778899AABBCCDDEEFF00',
    );
    fake.readValues[charFfa2Major.toLowerCase()] = Uint8List.fromList([
      0x00,
      0x64,
    ]);
    fake.readValues[charFfa3Minor.toLowerCase()] = Uint8List.fromList([
      0x01,
      0x02,
    ]);
    final conn = DeviceConnection(deviceId: 'id', transport: fake);

    await conn.connect();
    addTearDown(conn.close);
    expect(conn.hasIdentityReadSupport, isTrue);

    final identity = await conn.readIdentity();
    expect(identity, isNotNull);
    expect(identity!.uuidHex, '112233445566778899AABBCCDDEEFF00');
    expect(identity.major, 100);
    expect(identity.minor, 258);
    expect(
      fake.readLog.where((r) => r.contains('id|')),
      containsAll([
        'id|$charFfa1Uuid',
        'id|$charFfa2Major',
        'id|$charFfa3Minor',
      ]),
    );
  });

  test(r'兼容带 $ 前缀的写入缓冲区回读（17/3/3 字节）', () async {
    final fake = FakeBleTransport();
    fake.readValues[charFfa1Uuid.toLowerCase()] = Uint8List.fromList([
      0x24,
      ...hexBytes('112233445566778899AABBCCDDEEFF00'),
    ]);
    fake.readValues[charFfa2Major.toLowerCase()] = Uint8List.fromList([
      0x24,
      0x2A,
      0x40,
    ]);
    fake.readValues[charFfa3Minor.toLowerCase()] = Uint8List.fromList([
      0x24,
      0x00,
      0x07,
    ]);
    final conn = DeviceConnection(deviceId: 'id', transport: fake);
    await conn.connect();
    addTearDown(conn.close);

    final identity = await conn.readIdentity();
    expect(identity, isNotNull);
    expect(identity!.uuidHex, '112233445566778899AABBCCDDEEFF00');
    expect(identity.major, 0x2A40);
    expect(identity.minor, 7);
  });

  test('旧固件只写不可读（读抛异常）：返回 null，不崩', () async {
    final fake = FakeBleTransport();
    fake.failingReads.addAll([
      charFfa1Uuid.toLowerCase(),
      charFfa2Major.toLowerCase(),
      charFfa3Minor.toLowerCase(),
    ]);
    final conn = DeviceConnection(deviceId: 'id', transport: fake);
    await conn.connect();
    addTearDown(conn.close);

    expect(conn.hasIdentityReadSupport, isTrue);
    expect(await conn.readIdentity(), isNull);
  });

  test('缺 FFA1/2/3：能力为 false，readIdentity 返回 null 且不发读请求', () async {
    final fake = FakeBleTransport();
    final base = fullDeviceServices();
    final ffa0 = base.firstWhere((s) => s.uuid == serviceFfa0.toLowerCase());
    fake.services = [
      for (final s in base)
        if (s.uuid != ffa0.uuid) s,
      BleServiceInfo(
        uuid: ffa0.uuid,
        characteristics: [charFfa6Interval.toLowerCase()],
      ),
    ];
    final conn = DeviceConnection(deviceId: 'id', transport: fake);
    await conn.connect();
    addTearDown(conn.close);

    expect(conn.hasIdentityReadSupport, isFalse);
    expect(await conn.readIdentity(), isNull);
    expect(fake.readLog, isEmpty);
  });
}
