// iOS CoreBluetooth 约定：RSSI 为 127 表示「该值不可用」（Apple 官方文档：
// "A value of 127 is reserved and indicates the RSSI was not available."）。
// universal_ble 原样透传，不做处理，于是列表里会冒出 127 dBm 的设备。
//
// 这里锁住：这类无效值必须被归一化，不能显示成正数、也不能进入列表。
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

/// 复刻扫描结果归一化规则（与 UniversalBleTransport 内部一致）。
int normalizeRssi(int raw) {
  // iOS: 127 保留值；Android: 偶尔也回到 0 或正值，一并视为无效
  if (raw >= 0) return invalidRssi;
  return raw;
}

/// 无效 RSSI 的哨兵值（-127 dBm，比任何真实信号都弱）。
const int invalidRssi = -127;

void main() {
  group('RSSI 归一化', () {
    test('iOS 保留值 127 -> 标记为无效', () {
      expect(normalizeRssi(127), invalidRssi);
    });

    test('其它非负值（0、正数）同样视为无效', () {
      expect(normalizeRssi(0), invalidRssi);
      expect(normalizeRssi(20), invalidRssi);
    });

    test('正常负值保持不变', () {
      expect(normalizeRssi(-38), -38);
      expect(normalizeRssi(-100), -100);
      expect(normalizeRssi(-126), -126);
    });
  });

  group('无效 RSSI 的设备不应进入列表', () {
    test('RSSI 127 的设备被丢弃', () {
      // 复刻 AppController._onScanResult 的准入：先看 AD，再看 RSSI
      final rssi = normalizeRssi(127);
      // -127 低于任何阈值（最松也是 -100），必然被剔除
      expect(rssi < -(0 + 40), isTrue, reason: '被判无效后应低于任何阈值');
      expect(rssi < -(60 + 40), isTrue, reason: '阈值调到最松也应剔除');
    });

    test('正常设备不受影响', () {
      final rssi = normalizeRssi(-45);
      // 阈值 -(rssiFilter+40)：rssiFilter=30 时为 -70，-45 高于它应保留
      expect(rssi < -(30 + 40), isFalse, reason: '-45 在 -70 阈值内，应保留');
      // 归一化后的无效值则一定被剔除
      expect(normalizeRssi(127) < -(30 + 40), isTrue);
    });
  });

  group('0xFF 厂商数据只在确实存在时才解析', () {
    test('没有 0xFF 时 UUID/Major/Minor 保持默认值', () {
      // 只有 0x16 服务数据（无 0xFF）：BP2001 仍能被识别，但厂商字段为空
      final onlyService = <int>[
        0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xF9, 0x0A, 0x00,
        0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      ];
      final s = parseSensorData(parseAdStructures(onlyService))!;
      expect(s.uuidHex, isEmpty);
      expect(s.major, 0);
      expect(s.minor, 0);
      expect(s.macAddress, 'F02026120901', reason: 'MAC 来自 0x16，不受 0xFF 影响');
    });

    test('有 0xFF 时正常解析 UUID/Major/Minor', () {
      final withMfr = <int>[
        0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15,
        0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1,
        0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25,
        0x26, 0x12, 0x09, 0x01, 0xC5,
        0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xF9, 0x0A, 0x00,
        0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      ];
      final s = parseSensorData(parseAdStructures(withMfr))!;
      expect(s.uuidHex, 'FDA50693A4E24FB1AFCFC6EB07647825');
      expect(s.major, 0x2612);
      expect(s.minor, 0x0901);
    });
  });
}
