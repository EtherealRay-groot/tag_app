import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/scan_prefilter.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

import '../../ble/fake_ble_transport.dart';

bool fullAdmission(Uint8List rawAd) =>
    hasBp2001ServiceData(parseAdStructures(rawAd));

void main() {
  final bp2001NoNameEndingZero = hexBytes(
    '0D 16 4C 4B 0B BA 08 00 F0 C8 90 02 10 00',
  );

  test('BP2001 完整广播和尾部含有效 00 的广播都放行', () {
    for (final raw in [bp2001Ad(), bp2001NoNameEndingZero]) {
      expect(fullAdmission(raw), isTrue);
      expect(mayContainBp2001Advertisement(raw), isTrue);
    }
  });

  test('无关或畸形广播直接拒绝', () {
    final rejected = <Uint8List>[
      Uint8List(0),
      hexBytes('02 01 06'),
      hexBytes('06 09 4F 74 68 65 72'),
      // iBeacon 厂商数据不是 BP2001。
      hexBytes('0A FF 4C 00 02 15 01 02 03 04 05'),
      // 0x16 值只有 11 字节。
      hexBytes('0C 16 4C 4B 01 02 03 04 05 06 07 08'),
      // 0x16 前缀 4C 4A。
      hexBytes('0D 16 4C 4A 01 02 03 04 05 06 07 08 09'),
      // 声明长度越界。
      hexBytes('0D 16 4C 4B 01 02'),
    ];
    for (final raw in rejected) {
      expect(fullAdmission(raw), isFalse, reason: '$raw');
      expect(mayContainBp2001Advertisement(raw), isFalse, reason: '$raw');
    }
  });

  test('0 长度段之后的字节不再解析，真实尾部补零仍可识别', () {
    final afterZero = Uint8List.fromList([0x00, ...bp2001Ad()]);
    expect(fullAdmission(afterZero), isFalse);
    expect(mayContainBp2001Advertisement(afterZero), isFalse);

    final padded = Uint8List.fromList([...bp2001Ad(), 0, 0, 0, 0]);
    expect(fullAdmission(padded), isTrue);
    expect(mayContainBp2001Advertisement(padded), isTrue);
  });

  test('任意截断前缀：完整解析能准入的，预筛一定放行', () {
    for (final sample in [bp2001Ad(), bp2001NoNameEndingZero]) {
      for (var end = 0; end <= sample.length; end++) {
        final raw = sample.sublist(0, end);
        if (fullAdmission(raw)) {
          expect(mayContainBp2001Advertisement(raw), isTrue,
              reason: 'prefix len=$end raw=$raw');
        }
      }
    }
  });
}
