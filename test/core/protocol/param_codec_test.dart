import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/param_codec.dart';

void main() {
  group('命令编码', () {
    test('密码验证前缀 24 00 + ASCII', () {
      expect(verifyPasswordCmd('1234'), [0x24, 0x00, 0x31, 0x32, 0x33, 0x34]);
    });

    test('改密前缀 24 01 + ASCII', () {
      expect(changePasswordCmd('abc'), [0x24, 0x01, 0x61, 0x62, 0x63]);
    });

    test('解除报警是裸单字节 A7，没有 24 前缀', () {
      expect(unlockAlarmCmd(), [0xA7]);
    });

    test('广播模式 24 31 + 模式字节', () {
      expect(modeCmd(0x30), [0x24, 0x31, 0x30]);
    });

    test('Major/Minor 大端', () {
      expect(majorCmd(0x2A40), [0x24, 0x2A, 0x40]);
      expect(minorCmd(0x0001), [0x24, 0x00, 0x01]);
    });

    test('参考功率负值用补码', () {
      expect(measurePowerCmd(-60), [0x24, 0xC4]);
      expect(measurePowerCmd(-30), [0x24, 0xE2]);
    });

    test('读参数 24 + code', () {
      expect(readParamCmd(0x05), [0x24, 0x05]);
    });

    test('灵敏度阈值是裸单字节（无 24 前缀），1~255 全范围可编码', () {
      expect(accelThresholdCmd(1), [0x01]);
      expect(accelThresholdCmd(30), [0x1E]);
      expect(accelThresholdCmd(255), [0xFF]);
    });
  });

  group('encodeUuid', () {
    test('接受带连字符的 32 位 HEX', () {
      final r = encodeUuid('FDA50693-A4E2-4FB1-AFCF-C6EB07647825');
      expect(r.isOk, isTrue);
      expect(r.bytes!.length, 17);
      expect(r.bytes![0], 0x24);
      expect(r.bytes![1], 0xFD);
      expect(r.bytes![16], 0x25);
    });

    test('长度不是 16 字节 → UUID 需要16字节', () {
      final r = encodeUuid('AABB');
      expect(r.isOk, isFalse);
      expect(r.error, 'UUID 需要16字节');
    });

    test('奇数长度 → UUID 格式错误', () {
      final r = encodeUuid('ABC');
      expect(r.error, 'UUID 格式错误');
    });

    test('非 HEX 字符 → UUID 格式错误', () {
      final r = encodeUuid('ZZ' * 16);
      expect(r.error, 'UUID 格式错误');
    });
  });

  group('encodeDeviceName', () {
    test('10 字节以内可写', () {
      final r = encodeDeviceName('K02109b');
      expect(r.isOk, isTrue);
      expect(r.bytes!.length, 8);
    });

    test('超过 10 字节报错', () {
      final r = encodeDeviceName('12345678901');
      expect(r.isOk, isFalse);
      expect(r.error, '名称最长10个字符');
    });
  });

  group('parseParamResponse', () {
    test('0x00 → UUID HEX', () {
      final raw = Uint8List.fromList([
        0x24, 0x00, //
        0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1, //
        0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25,
      ]);
      expect(parseParamResponse(raw)!.uuidHex,
          'FDA50693A4E24FB1AFCFC6EB07647825');
    });

    test('0x01/0x02 → Major/Minor 大端', () {
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x01, 0x2A, 0x40]))!.major, 10816);
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x02, 0x00, 0x01]))!.minor, 1);
    });

    test('0x03 → 有符号参考功率', () {
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x03, 0xC4]))!.measurePower, -60);
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x03, 0x1E]))!.measurePower, 30);
    });

    test('0x04 → dBm 换算成协议编码', () {
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x04, 0xF4]))!.txPowerCode, 5); // -12 dBm
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x04, 0x00]))!.txPowerCode, 2); // 0 dBm
    });

    test('0x05 → 间隔大端秒', () {
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x05, 0x00, 0x03]))!.interval, 3);
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x05, 0x02, 0x58]))!.interval, 600);
    });

    test('长度不足 2 → null', () {
      expect(parseParamResponse(Uint8List.fromList([0x24])), isNull);
    });

    test('未知 code → null', () {
      expect(parseParamResponse(Uint8List.fromList([0x24, 0x09, 0x00])), isNull);
    });
  });
}
