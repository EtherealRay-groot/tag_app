// iOS 上 CLBeacon 只给 (UUID, Major, Minor)、不给 MAC，
// 而广播里永远没有 0xFF（被 CoreBluetooth 剥离）。
// 因此采用「选中设备时显式绑定」：用户展开哪台，就把当前 CLBeacon 绑给它。
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/ibeacon/beacon_registry.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

/// iOS 上真实收到的形态：只有 0x16 + 0x09，没有 0xFF。
List<int> iosRaw() => <int>[
      0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xF9, 0x0A, 0x00,
      0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      0x08, 0x09, 0x4B, 0x31, 0x32, 0x30, 0x39, 0x30, 0x31,
    ];

bool hasMfr(List<int> raw) =>
    parseAdStructures(raw).any((s) => s.type == 0xFF);

void main() {
  group('iOS 原始形态', () {
    test('确认测试样本本身没有 0xFF', () {
      expect(hasMfr(iosRaw()), isFalse);
    });

    test('0x16 解析正常（MAC 可用于绑定关联）', () {
      final s = parseSensorData(parseAdStructures(iosRaw()))!;
      expect(s.macAddress, 'F02026120901');
      expect(s.uuidHex, isEmpty, reason: '没有 0xFF 时 UUID 为空');
      expect(s.major, 0);
    });
  });

  group('绑定后的合并行为', () {
    test('未绑定：不补（宁可不显示也不串号）', () {
      final registry = BeaconRegistry();
      expect(registry.lookupByMac('F02026120901'), isNull);
      expect(hasMfr(iosRaw()), isFalse);
    });

    test('绑定后能按 MAC 取回三元组', () {
      final registry = BeaconRegistry();
      registry.record(
        uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
        major: 9746,
        minor: 2305,
        mac: 'F02026120901',
      );
      final got = registry.lookupByMac('F02026120901');
      expect(got, isNotNull);
      expect(got!.major, 9746);
      expect(got.minor, 2305);
      expect(got.uuidHex, 'FDA50693A4E24FB1AFCFC6EB07647825');
    });

    test('绑定后合并出的广播能被正确解析', () {
      final merged = injectBeaconAd(
        iosRaw(),
        uuidHex: 'FDA50693A4E24FB1AFCFC6EB07647825',
        major: 9746,
        minor: 2305,
      );
      expect(hasMfr(merged), isTrue, reason: '合并后应有 0xFF 段');

      final structures = parseAdStructures(merged);
      // 原有两段仍在
      expect(structures.any((s) => s.type == 0x16), isTrue);
      expect(structures.any((s) => s.type == 0x09), isTrue);

      final s = parseSensorData(structures)!;
      expect(s.uuidHex, 'FDA50693A4E24FB1AFCFC6EB07647825');
      expect(s.major, 9746);
      expect(s.minor, 2305);
      // 0x16 的字段不受影响
      expect(s.macAddress, 'F02026120901');
      expect(s.battery, 0x0AF9);
    });

    test('已有 0xFF 时绝不覆盖真实数据', () {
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
      expect(merged, equals(withMfr));
    });
  });
}
