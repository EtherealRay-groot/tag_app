// 用真机广播（对比 nRF Connect 抓包）锁定「原始数据」的解析与展示口径。
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

/// 真机 K120901 的完整广播（nRF Connect 抓包，58 字节）：
///   02 01 06                                      Flags
///   1A FF ...                                     iBeacon Manufacturer Data
///   12 16 4C 4B ...                               BP2001 Service Data
///   08 09 4B 31 32 30 39 30 31                    Complete Local Name
List<int> realAd() => [
      0x02, 0x01, 0x06,
      0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15,
      0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1,
      0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25,
      0x26, 0x12, 0x09, 0x01, 0xC5,
      0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xDA, 0x0A, 0x00,
      0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      0x08, 0x09, 0x4B, 0x31, 0x32, 0x30, 0x39, 0x30, 0x31,
    ];

void main() {
  group('真机广播：AD 结构必须与 nRF Connect 逐条对齐', () {
    test('一共 4 段：0x01 / 0xFF / 0x16 / 0x09，顺序一致', () {
      final s = parseAdStructures(realAd());
      expect(s.map((e) => e.type).toList(), [0x01, 0xFF, 0x16, 0x09]);
    });

    test('每段的 (长度, type, value) 与 nRF 完全一致', () {
      final s = parseAdStructures(realAd());

      // Len 是原始长度字节 = value.length + 1
      expect(s[0].value.length + 1, 0x02);
      expect(s[0].value, [0x06]);

      expect(s[1].value.length + 1, 0x1A);
      expect(s[1].value.first, 0x4C);
      expect(s[1].value[1], 0x00);

      expect(s[2].value.length + 1, 0x12);
      expect(s[2].value.sublist(0, 2), [0x4C, 0x4B]);

      expect(s[3].value.length + 1, 0x08);
      expect(s[3].value, [0x4B, 0x31, 0x32, 0x30, 0x39, 0x30, 0x31]);
    });

    test('BP2001 遥测字段解析正确（电池/间隔/功率/MAC）', () {
      final d = parseSensorData(parseAdStructures(realAd()))!;
      // 0x16 value: 4C 4B 0A DA 0A 00 F0 20 26 12 09 01 28 00 00 00 00
      expect(d.battery, 0x0ADA); // 大端 mV
      expect(d.intervalCode, 0x0A);
      expect(d.txPowerLevel, 0x00);
      expect(d.macAddress, 'F02026120901');
    });

    test('尾部 0x00 填充要先裁掉再解析（与原版口径一致）', () {
      final padded = [...realAd(), 0x00, 0x00, 0x00];
      expect(trimTrailingZeros(padded).length, realAd().length);
      final s = parseAdStructures(trimTrailingZeros(padded));
      expect(s.map((e) => e.type).toList(), [0x01, 0xFF, 0x16, 0x09]);
    });

    test('厂商数据里含 Flags 以外的 0x01 字节不会误判成 Flags 段', () {
      // 只按 AD type 判定，不按 value 内容判定
      final s = parseAdStructures(realAd());
      final flags = s.where((e) => e.type == 0x01).toList();
      expect(flags.length, 1);
      expect(flags.single.value, [0x06]);
    });
  });
}
