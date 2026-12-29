import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/device_type.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';

/// 17 字节 value 的 0x16 服务数据（BP1004 扫描响应格式）。
List<int> serviceDataAd(int typeByte) => [
      0x12, 0x16, // Len=18, Type=0x16
      0x4C, 0x4B, // Service UUID
      0x0B, 0xBA, // 电池 mV（大端）
      0x08, // 间隔编码
      0x00, // 功率
      0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B, // MAC
      typeByte, // value[12]：Bit[7:5]=类型
      0x00, 0x1C, 0x5D, 0x26, // 保留 + 温度/湿度
    ];

/// 12 字节 value 的老固件 0x16 服务数据。
List<int> legacyServiceDataAd() => [
      0x0D, 0x16, //
      0x4C, 0x4B, 0x0B, 0xBA, 0x08, 0x00, //
      0xF0, 0xC8, 0x90, 0x02, 0x10, 0x9B,
    ];

void main() {
  group('deviceTypeFromStatusByte', () {
    test('000 → 信标', () {
      expect(deviceTypeFromStatusByte(0x00), DeviceType.beacon);
    });

    test('001 → 资产标签', () {
      expect(deviceTypeFromStatusByte(0x20), DeviceType.assetTag);
    });

    test('010 → 工卡', () {
      expect(deviceTypeFromStatusByte(0x40), DeviceType.workCard);
    });

    test('未定义值与缺字节 → 未知', () {
      expect(deviceTypeFromStatusByte(0x60), DeviceType.unknown);
      expect(deviceTypeFromStatusByte(0xE0), DeviceType.unknown);
      expect(deviceTypeFromStatusByte(null), DeviceType.unknown);
    });

    test('低 5 位不影响类型判定', () {
      expect(deviceTypeFromStatusByte(0x4F), DeviceType.workCard);
      expect(deviceTypeFromStatusByte(0x3F), DeviceType.assetTag);
    });
  });

  group('parseSensorData 的 deviceType', () {
    test('17 字节 0x16 → 010 工卡', () {
      final d = parseSensorData(parseAdStructures(serviceDataAd(0x40)))!;
      expect(d.deviceType, DeviceType.workCard);
    });

    test('17 字节 0x16 → 001 资产标签', () {
      final d = parseSensorData(parseAdStructures(serviceDataAd(0x20)))!;
      expect(d.deviceType, DeviceType.assetTag);
    });

    test('12 字节 0x16 → 未知', () {
      final d = parseSensorData(parseAdStructures(legacyServiceDataAd()))!;
      expect(d.deviceType, DeviceType.unknown);
    });
  });
}
