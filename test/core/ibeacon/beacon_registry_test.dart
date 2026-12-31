// iOS 上 CoreBluetooth 会剥离以 0x004C(Apple) 开头的厂商数据，
// 因此 iBeacon 的 UUID / Major / Minor 必须走 CoreLocation 读取，
// 再按「推断出的 MAC」合并回广播解析结果。
//
// 这里锁定合并规则本身（纯 Dart，可测），原生侧只负责提供 CLBeacon 数据。
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/ibeacon/beacon_registry.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

void main() {
  group('BeaconRegistry：按 UUID/Major/Minor 找到对应设备', () {
    late BeaconRegistry registry;

    setUp(() {
      registry = BeaconRegistry();
    });

    test('记录后能按三元组取回 MAC', () {
      registry.record(
        uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
        major: 0x2612,
        minor: 0x0901,
        mac: 'F02026120901',
      );
      final mac = registry.lookup(
        uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
        major: 0x2612,
        minor: 0x0901,
      );
      expect(mac, 'F02026120901');
    });

    test('UUID 大小写不敏感', () {
      registry.record(
        uuidHex: 'fda50693a4e24fb1afcfc6eb07647825',
        major: 1,
        minor: 2,
        mac: 'AABBCCDDEEFF',
      );
      expect(
        registry.lookup(
          uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
          major: 1,
          minor: 2,
        ),
        'AABBCCDDEEFF',
      );
    });

    test('查不到时返回 null', () {
      expect(
        registry.lookup(
          uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
          major: 999,
          minor: 999,
        ),
        isNull,
      );
    });

    test('同三元组重复记录时覆盖（设备换位置）', () {
      registry.record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'OLD');
      registry.record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'NEW');
      expect(registry.lookup(uuidHex: 'AAA', major: 1, minor: 1), 'NEW');
    });

    test('同一 MAC 的旧三元组会被清掉（设备改了 Major）', () {
      registry.record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'MAC1');
      // 设备把 Major 从 1 改成 2，MAC 不变
      registry.record(uuidHex: 'AAA', major: 2, minor: 1, mac: 'MAC1');
      expect(registry.lookup(uuidHex: 'AAA', major: 1, minor: 1), isNull,
          reason: '旧 Major 映射应失效，避免指向同一台设备的陈旧数据');
      expect(registry.lookup(uuidHex: 'AAA', major: 2, minor: 1), 'MAC1');
    });
  });

  group('把 CLBeacon 合并进广播结构', () {
    test('缺 0xFF 时用 CLBeacon 数据补出 UUID/Major/Minor', () {
      // 只有 0x16 段（无 0xFF）：模拟 iOS 被剥离后的输入
      final onlyService = <int>[
        0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xF9, 0x0A, 0x00,
        0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      ];
      final merged = injectBeaconAd(
        onlyService,
        uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
        major: 0x2612,
        minor: 0x0901,
      );
      final s = parseSensorData(parseAdStructures(merged))!;
      expect(s.uuidHex, 'FDA50693A4E24FB1AFCFC6EB07647825');
      expect(s.major, 0x2612);
      expect(s.minor, 0x0901);
      // 0x16 的字段必须保持原样
      expect(s.macAddress, 'F02026120901');
      expect(s.battery, 0x0AF9);
    });

    test('补出的 0xFF 段结构与真机一致（iBeacon 格式）', () {
      final onlyService = <int>[
        0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xF9, 0x0A, 0x00,
        0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      ];
      final merged = injectBeaconAd(
        onlyService,
        uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
        major: 0x2612,
        minor: 0x0901,
      );
      // 段头应是 1A FF 4C 00 02 15 + 16B UUID + 4B Major/Minor
      expect(merged.contains(0x1A), isTrue);
      final idx = merged.indexOf(0x1A);
      expect(merged[idx + 1], 0xFF);
      expect(merged.sublist(idx + 2, idx + 4), [0x4C, 0x00]);
      expect(merged.sublist(idx + 4, idx + 6), [0x02, 0x15]);
    });

    test('已有 0xFF 时不重复插入', () {
      final withMfr = <int>[
        0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15,
        0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1,
        0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25,
        0x26, 0x12, 0x09, 0x01, 0xC5,
        0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xF9, 0x0A, 0x00,
        0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      ];
      final merged = injectBeaconAd(
        withMfr,
        uuidHex: 'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF',
        major: 1,
        minor: 2,
      );
      expect(merged, equals(withMfr), reason: '已有 0xFF 时保持原始数据不变');
    });
  });

  group('绑定来源标记（GATT 精确 vs RSSI 猜测）', () {
    late BeaconRegistry registry;

    setUp(() {
      registry = BeaconRegistry();
    });

    test('默认 record 是猜的来源（bindSelected RSSI 路径）', () {
      registry.record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'MAC1');
      expect(registry.isExact('MAC1'), isFalse);
    });

    test('exact:true 记录后 isExact 为真（GATT 读回路径）', () {
      registry
          .record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'MAC1', exact: true);
      expect(registry.isExact('MAC1'), isTrue);
    });

    test('同一 MAC 先猜后 GATT：来源升级为精确', () {
      registry.record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'MAC1');
      registry
          .record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'MAC1', exact: true);
      expect(registry.isExact('MAC1'), isTrue);
    });

    test('同一 MAC 改参数后重新猜：精确标记被清除', () {
      registry.record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'MAC1',
          exact: true);
      // 设备改了 Major，重新展开时只能按 RSSI 猜，来源退回非精确。
      registry.record(uuidHex: 'AAA', major: 2, minor: 1, mac: 'MAC1');
      expect(registry.isExact('MAC1'), isFalse);
    });

    test('未知 MAC 与 clear() 后都是 false', () {
      registry.record(uuidHex: 'AAA', major: 1, minor: 1, mac: 'MAC1',
          exact: true);
      expect(registry.isExact('NOPE'), isFalse);
      registry.clear();
      expect(registry.isExact('MAC1'), isFalse);
    });
  });
}
