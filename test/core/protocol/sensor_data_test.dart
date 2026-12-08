import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

/// 协议文档里的广播样本（Advertising + Scan Response 拼在一起）。
///
/// - `02 01 06`                Flags
/// - `1A FF ...`               Manufacturer Data（iBeacon）
/// - `02 0A 00`                Tx Power Level
/// - `0D 16 ...`               Service Data（BP2001 遥测）
/// - `08 09 ...`               Complete Local Name
List<int> sampleScanRecord() => [
      0x02, 0x01, 0x06, //
      0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15, //
      0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1, //
      0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25, //
      0x2A, 0x40, 0x00, 0x01, 0x79, //
      0x02, 0x0A, 0x00, //
      0x0D, 0x16, 0x4C, 0x4B, 0x0B, 0xBA, 0x08, 0x00, //
      0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B, //
      0x08, 0x09, 0x4B, 0x30, 0x32, 0x31, 0x30, 0x39, 0x62,
    ];

void main() {
  group('parseAdStructures', () {
    test('按长度字节逐段遍历，不越界', () {
      final s = parseAdStructures(sampleScanRecord());
      expect(s.map((e) => e.type).toList(), [0x01, 0xFF, 0x0A, 0x16, 0x09]);
      expect(s[0].value, [0x06]);
      expect(s[2].value, [0x00]);
      // Service Data 的 value 是 12 字节（不含 AD type）。
      expect(s[3].value.length, 12);
      expect(s[3].value.sublist(0, 2), [0x4C, 0x4B]);
    });

    test('长度字节为 0 时停止', () {
      final s = parseAdStructures([0x02, 0x01, 0x06, 0x00, 0x02, 0x01, 0x06]);
      expect(s.length, 1);
    });

    test('尾部越界的残段被丢弃', () {
      final s = parseAdStructures([0x02, 0x01, 0x06, 0x1A, 0xFF, 0x4C]);
      expect(s.map((e) => e.type).toList(), [0x01]);
    });
  });

  group('hasBp2001ServiceData', () {
    test('含合法 0x16 服务数据 → true', () {
      expect(hasBp2001ServiceData(parseAdStructures(sampleScanRecord())), isTrue);
    });

    test('只有 0xFF 制造商数据 → false（必须拿到 Scan Response）', () {
      final onlyManufacturer = sampleScanRecord().sublist(0, 3 + 27);
      expect(hasBp2001ServiceData(parseAdStructures(onlyManufacturer)), isFalse);
    });

    test('0x16 长度不足 12 → false', () {
      final bytes = [0x05, 0x16, 0x4C, 0x4B, 0x0B, 0xBA];
      expect(hasBp2001ServiceData(parseAdStructures(bytes)), isFalse);
    });

    test('0x16 前两字节不是 4C 4B → false', () {
      final bytes = [
        0x0D, 0x16, 0x4C, 0x00, 0x0B, 0xBA, 0x08, 0x00, //
        0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B,
      ];
      expect(hasBp2001ServiceData(parseAdStructures(bytes)), isFalse);
    });
  });

  group('parseSensorData', () {
    test('解析电池（大端 mV）、间隔、MAC、iBeacon 字段', () {
      final d = parseSensorData(parseAdStructures(sampleScanRecord()))!;
      // 0x0BBA = 3002 mV —— 大端，不是 0xBA0B。
      expect(d.battery, 3002);
      expect(d.intervalCode, 8);
      expect(d.macAddress, 'F0C89002109B');
      expect(d.uuidHex, 'FDA50693A4E24FB1AFCFC6EB07647825');
      expect(d.major, 10816); // 0x2A40
      expect(d.minor, 1);
    });

    test('状态字节 0x79 不是 RSSI：bit0=1 按键、bit1=0 未运动', () {
      final d = parseSensorData(parseAdStructures(sampleScanRecord()))!;
      expect(d.isButtonPressed, isTrue);
      expect(d.isMoving, isFalse);
    });

    test('0x16 里功率为 0 时回退 AD 0x0A 的值', () {
      final bytes = [
        0x02, 0x0A, 0x04, // Tx Power = +4
        0x0D, 0x16, 0x4C, 0x4B, 0x0B, 0xBA, 0x08, 0x00, //
        0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B,
      ];
      final d = parseSensorData(parseAdStructures(bytes))!;
      expect(d.txPowerLevel, 4);
    });

    test('0x16 里的负功率保留符号（0xF4 = -12 dBm）', () {
      final bytes = [
        0x0D, 0x16, 0x4C, 0x4B, 0x0B, 0xBA, 0x08, 0xF4, //
        0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B,
      ];
      final d = parseSensorData(parseAdStructures(bytes))!;
      expect(d.txPowerLevel, -12);
    });

    test('没有 0x16 → null', () {
      final bytes = [0x02, 0x01, 0x06, 0x02, 0x0A, 0x00];
      expect(parseSensorData(parseAdStructures(bytes)), isNull);
    });

    test('0xFF 长度 24 时取 UUID/Major/Minor 但不读状态字节', () {
      final bytes = <int>[
        0x19, 0xFF, 0x4C, 0x00, 0x02, 0x15, //
        0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1, //
        0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25, //
        0x2A, 0x40, 0x00, 0x01,
        0x0D, 0x16, 0x4C, 0x4B, 0x0B, 0xBA, 0x08, 0x00, //
        0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B,
      ];
      final d = parseSensorData(parseAdStructures(bytes))!;
      expect(d.major, 10816);
      expect(d.minor, 1);
      expect(d.isMoving, isFalse);
      expect(d.isButtonPressed, isFalse);
    });
  });

  group('deviceNameFromAd', () {
    test('从 AD 0x09 取完整名', () {
      final name = deviceNameFromAd(parseAdStructures(sampleScanRecord()));
      expect(name, 'K02109b');
    });

    test('没有名称结构 → null', () {
      final bytes = [0x02, 0x01, 0x06];
      expect(deviceNameFromAd(parseAdStructures(bytes)), isNull);
    });
  });

  test('toInt8 / bytesToHex', () {
    expect(toInt8(0xF4), -12);
    expect(toInt8(0x00), 0);
    expect(bytesToHex([0x0B, 0xBA]), '0BBA');
  });
}
