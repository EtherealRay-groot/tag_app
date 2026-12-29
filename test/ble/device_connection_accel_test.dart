// 锁定 DeviceConnection 对 FFA9/C7 的原始读写、能力判断与错误映射。
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/ble/device_connection.dart';
import 'package:tag_app/core/protocol/ble_ids.dart';
import 'package:tag_app/core/protocol/timings.dart';

import 'fake_ble_transport.dart';

void main() {
  test('暴露 FFA9：裸字节读写、读失败返回 null、C7 结果映射', () async {
    final fake = FakeBleTransport();
    final conn = DeviceConnection(deviceId: 'id', transport: fake);
    final results = <(bool, String?)>[];
    conn.onAccelThreshold = (ok, error) => results.add((ok, error));

    await conn.connect();
    addTearDown(conn.close);
    expect(conn.isReady, isTrue);
    expect(conn.hasAccelThresholdSupport, isTrue);

    expect(await conn.readAccelThreshold(), 30);
    expect(fake.readLog.last, 'id|$charFfa9AccelThreshold');

    fake.failingReads.add(charFfa9AccelThreshold.toLowerCase());
    expect(await conn.readAccelThreshold(), isNull);
    fake.failingReads.clear();

    fake.readValues[charFfa9AccelThreshold.toLowerCase()] = Uint8List(0);
    expect(await conn.readAccelThreshold(), isNull);
    fake.readValues[charFfa9AccelThreshold.toLowerCase()] = Uint8List.fromList([
      0x01,
    ]);
    expect(await conn.readAccelThreshold(), 1);

    // 写入非法值：底层入口同样拦截，不发包、不产生 pending。
    await conn.writeAccelThreshold(0);
    expect(results.last, (false, '灵敏度阈值必须为 1~255'));
    await conn.writeAccelThreshold(256);
    expect(results.last, (false, '灵敏度阈值必须为 1~255'));
    expect(
      fake.writeLog.where((w) => w.contains(charFfa9AccelThreshold)),
      isEmpty,
    );

    await conn.writeAccelThreshold(125);
    final write = fake.writeLog.last;
    expect(write, 'id|$charFfa9AccelThreshold|7D');

    fake.emitAck('id', r'$@0C7');
    await Future<void>.delayed(Duration.zero);
    expect(results.last, (true, null));

    fake.emitAck('id', r'$&0C7');
    await Future<void>.delayed(Duration.zero);
    expect(results.last.$1, isFalse);
    expect(results.last.$2, contains('设备拒绝'));
    expect(results.last.$2, contains(r'$&0C7'));

    fake.emitAck('id', r'$#0C7');
    await Future<void>.delayed(Duration.zero);
    expect(results.last, (false, r'设备未授权: $#0C7'));
  });

  test('无 FFA9：能力为 false，读返回 null，写被拦截且不发包', () async {
    final fake = FakeBleTransport()
      ..services = fullDeviceServices(includeAccelThreshold: false);
    final conn = DeviceConnection(deviceId: 'id', transport: fake);
    String? error;
    var called = false;
    conn.onAccelThreshold = (ok, e) {
      called = true;
      error = e;
    };

    await conn.connect();
    addTearDown(conn.close);
    expect(conn.isReady, isTrue);
    expect(conn.hasAccelThresholdSupport, isFalse);
    expect(await conn.readAccelThreshold(), isNull);

    await conn.writeAccelThreshold(100);
    expect(called, isTrue);
    expect(error, '未找到灵敏度特征');
    expect(fake.writeLog, isEmpty);

    // 3s 回执超时常数独立可用。
    expect(accelThresholdAckTimeout, const Duration(seconds: 3));
  });
}
