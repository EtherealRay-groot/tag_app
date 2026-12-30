import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/ble/ibeacon_channel.dart';
import 'package:tag_app/core/ibeacon/beacon_registry.dart';

void main() {
  IBeaconReading reading(String uuid, int major, int minor, int rssi) =>
      IBeaconReading(uuidHex: uuid, major: major, minor: minor, rssi: rssi);

  test('唯一 CLBeacon 候选：直接绑定', () {
    final ch = IBeaconChannel(registry: BeaconRegistry());
    ch.pushReading(reading('FDA50693A4E24FB1AFCFC6EB07647825', 10816, 1, -58));

    expect(ch.bindSelected(mac: 'AA:BB:CC:DD:EE:01', rssi: -57), isTrue);
    final triple = ch.registry.lookupByMac('AA:BB:CC:DD:EE:01');
    expect(triple, isNotNull);
    expect(triple!.major, 10816);
    expect(triple.minor, 1);
  });

  test('多候选且最优显著领先（≥10dB）：绑最优', () {
    final ch = IBeaconChannel(registry: BeaconRegistry());
    ch.pushReading(reading('FDA50693A4E24FB1AFCFC6EB07647825', 10816, 1, -50));
    ch.pushReading(reading('FDA50693A4E24FB1AFCFC6EB07647825', 200, 2, -70));

    expect(ch.bindSelected(mac: 'AA:BB:CC:DD:EE:01', rssi: -51), isTrue);
    expect(ch.registry.lookupByMac('AA:BB:CC:DD:EE:01')!.major, 10816);
  });

  test('多候选 RSSI 相近：拒绝绑定（宁可空也不串号）', () {
    final ch = IBeaconChannel(registry: BeaconRegistry());
    ch.pushReading(reading('FDA50693A4E24FB1AFCFC6EB07647825', 10816, 1, -58));
    ch.pushReading(reading('FDA50693A4E24FB1AFCFC6EB07647825', 200, 2, -60));

    expect(ch.bindSelected(mac: 'AA:BB:CC:DD:EE:01', rssi: -59), isFalse);
    expect(ch.registry.lookupByMac('AA:BB:CC:DD:EE:01'), isNull);
  });

  test('已绑定的候选三元组不会重复分配给其它设备', () {
    final ch = IBeaconChannel(registry: BeaconRegistry());
    ch.pushReading(reading('FDA50693A4E24FB1AFCFC6EB07647825', 10816, 1, -58));

    expect(ch.bindSelected(mac: 'AA:BB:CC:DD:EE:01', rssi: -58), isTrue);
    // 该三元组已归属 01，即使 02 也唯一可见也不再绑。
    expect(ch.bindSelected(mac: 'AA:BB:CC:DD:EE:02', rssi: -58), isFalse);
    expect(ch.registry.lookupByMac('AA:BB:CC:DD:EE:02'), isNull);
  });
}
