import 'dart:convert';
import 'dart:typed_data';

import 'device_type.dart';
import 'ble_ids.dart';

/// 从广播包里解析出的 BP2001 遥测数据。
///
/// 字段与默认值逐条对应原 `BluetoothLeViewModel.kt:1407-1449`。
class SensorData {
  /// 广播间隔编码（1~16），单位 100ms。
  final int intervalCode;

  /// 发射功率 dBm（有符号；0 时回退到 AD 0x0A）。
  final int txPowerLevel;

  /// 电池电压，单位 mV，大端解析。
  final int battery;

  /// 12 位大写 HEX，无分隔符。
  final String macAddress;

  /// iBeacon UUID，32 位大写 HEX。
  final String uuidHex;

  final int major;
  final int minor;

  /// 复合状态字节 bit1。
  final bool isMoving;

  /// 复合状态字节 bit0：拆卸/SOS。
  final bool isButtonPressed;

  /// 扫描响应 0x16 服务数据 value[12] 的 Bit[7:5] 设备类型。
  ///
  /// 12 字节老固件包没有该字节，保持 [DeviceType.unknown]。
  final DeviceType deviceType;

  const SensorData({
    this.intervalCode = 5,
    this.txPowerLevel = 0,
    this.battery = 0,
    this.macAddress = '',
    this.uuidHex = '',
    this.major = 0,
    this.minor = 0,
    this.isMoving = false,
    this.isButtonPressed = false,
    this.deviceType = DeviceType.unknown,
  });

  /// 电池电压（伏），用于设备卡显示。
  double get batteryVolts => battery / 1000.0;

  SensorData copyWith({
    int? intervalCode,
    int? txPowerLevel,
    int? battery,
    String? macAddress,
    String? uuidHex,
    int? major,
    int? minor,
    bool? isMoving,
    bool? isButtonPressed,
    DeviceType? deviceType,
  }) {
    return SensorData(
      intervalCode: intervalCode ?? this.intervalCode,
      txPowerLevel: txPowerLevel ?? this.txPowerLevel,
      battery: battery ?? this.battery,
      macAddress: macAddress ?? this.macAddress,
      uuidHex: uuidHex ?? this.uuidHex,
      major: major ?? this.major,
      minor: minor ?? this.minor,
      isMoving: isMoving ?? this.isMoving,
      isButtonPressed: isButtonPressed ?? this.isButtonPressed,
      deviceType: deviceType ?? this.deviceType,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SensorData &&
        other.intervalCode == intervalCode &&
        other.txPowerLevel == txPowerLevel &&
        other.battery == battery &&
        other.macAddress == macAddress &&
        other.uuidHex == uuidHex &&
        other.major == major &&
        other.minor == minor &&
        other.isMoving == isMoving &&
        other.isButtonPressed == isButtonPressed &&
        other.deviceType == deviceType;
  }

  @override
  int get hashCode => Object.hash(intervalCode, txPowerLevel, battery, macAddress,
      uuidHex, major, minor, isMoving, isButtonPressed, deviceType);
}

/// 一条 AD 结构（长度字节已剥离）。
class AdStructure {
  /// AD Type。
  final int type;

  /// value 部分（不含长度字节与 type 字节）。
  final Uint8List value;

  const AdStructure(this.type, this.value);

  @override
  String toString() => 'AdStructure(0x${type.toRadixString(16)}, $value)';
}

/// 单字节按有符号解释（等价 Kotlin `Byte.toInt()`）。
int toInt8(int v) => v >= 128 ? v - 256 : v;

/// 从 AD 0x16 的 value 里取 MAC 的 6 个字节（偏移 6..11）；不合法返回 null。
///
/// 判据与 [hasBp2001ServiceData] 一致。单独抽出来是为了让 iOS 侧能判断
/// 广播里到底有没有 MAC（iOS 永远拿不到平台 MAC，只能靠这里）。
List<int>? bp2001MacBytes(List<int> serviceDataValue) {
  if (serviceDataValue.length < bp2001ServiceDataMinLength) return null;
  if (serviceDataValue[0] != bp2001ServiceDataByte0) return null;
  if (serviceDataValue[1] != bp2001ServiceDataByte1) return null;
  return serviceDataValue.sublist(6, 12);
}

/// 6 字节 MAC → 12 位大写 HEX（无分隔符），用于比较/匹配。
///
/// iOS 的 `deviceId` 是 CBPeripheral UUID，不含 MAC，因此**必须**走这条路径；
/// Android 上则与平台 MAC 一致，两边显示与筛选行为统一。
String formatMac(List<int> bytes) => bytesToHex(bytes);

/// 字节序列转大写 HEX。
String bytesToHex(List<int> bytes) {
  final sb = StringBuffer();
  for (final b in bytes) {
    sb.write((b & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0'));
  }
  return sb.toString();
}

/// 去掉尾部的 `0x00` 填充。
///
/// 原版在解析与展示前都会先裁掉尾部 0x00
/// （`BleScannerScreen.kt:836-846`：先 `copyOf(end)` 再 `parseAdStructures`）。
/// 本工程的重建广播不带填充，但保留这一步是为了与原文口径一致、
/// 并且在将来能拿到平台原始 scanRecord 时行为不变。
List<int> trimTrailingZeros(List<int> bytes) {
  var end = bytes.length;
  while (end > 0 && (bytes[end - 1] & 0xFF) == 0) {
    end--;
  }
  return bytes.sublist(0, end);
}

/// 遍历广播字节里的全部 AD 结构。
///
/// 规则照抄原 `parseAdStructures`（`BluetoothLeViewModel.kt:241-254`）：
/// 长度字节为 0 或越界即停止；`i += length + 1`。
List<AdStructure> parseAdStructures(List<int> bytes) {
  final result = <AdStructure>[];
  var i = 0;
  while (i < bytes.length) {
    final length = bytes[i] & 0xFF;
    if (length == 0 || i + length + 1 > bytes.length) break;
    final type = bytes[i + 1] & 0xFF;
    final value = Uint8List.fromList(bytes.sublist(i + 2, i + length + 1));
    result.add(AdStructure(type, value));
    i += length + 1;
  }
  return result;
}

/// BP2001 识别：存在 AD 0x16，值长度 ≥ 12 且前两字节为 `4C 4B`。
///
/// 这是唯一的准入判据——不认 0xFF、不认 Company ID、不认设备名。
bool hasBp2001ServiceData(List<AdStructure> structures) {
  for (final s in structures) {
    if (s.type == 0x16 &&
        s.value.length >= 12 &&
        s.value[0] == 0x4C &&
        s.value[1] == 0x4B) {
      return true;
    }
  }
  return false;
}

/// 解析广播遥测；不含合法 0x16 服务数据时返回 null。
SensorData? parseSensorData(List<AdStructure> structures) {
  var intervalCode = 5;
  var txPowerLevel = 0;
  var battery = 0;
  var macAddress = '';
  var uuidHex = '';
  var major = 0;
  var minor = 0;
  // 0xFF 状态字节（老固件的唯一来源；iOS 拿不到 0xFF）。
  var isMovingFF = false;
  var isButtonFF = false;
  var isMoving16 = false;
  var isButton16 = false;
  var deviceType = DeviceType.unknown;
  var identified = false;

  // BP1004v1.02 扫描响应 0x16 value[13]：运动/拆卸字节（Bit1 运动，Bit0 拆卸/SOS）。
  // iOS 上 CoreBluetooth 会剥离 0x004C 的 0xFF 厂商数据，运动位只能从这来；
  // 扫描响应比 Advertising 段新鲜，因此该字节存在时优先于 0xFF。
  var hasMotionByte16 = false;

  // AD 0x0A（Tx Power Level）作为 0x16 里功率为 0 时的兜底。
  var adTxPower = 0;

  for (final s in structures) {
    switch (s.type) {
      case 0x0A:
        if (s.value.isNotEmpty) adTxPower = toInt8(s.value[0]);
        break;
      case 0x16:
        if (s.value.length >= 12 &&
            s.value[0] == 0x4C &&
            s.value[1] == 0x4B) {
          identified = true;
          // 电池电压：大端，高字节在偏移 2。
          battery = (s.value[2] & 0xFF) << 8 | (s.value[3] & 0xFF);
          intervalCode = s.value[4] & 0xFF;
          // 功率保留符号，与原实现一致。
          txPowerLevel = toInt8(s.value[5]);
          // MAC 是显示序（`F0 C8 90 02 10 9B` → `F0C89002109B`）。
          macAddress = formatMac(bp2001MacBytes(s.value)!);
          // 设备类型：value[12] 的 Bit[7:5]；老固件 12 字节包没有该字节。
          deviceType = deviceTypeFromStatusByte(
            s.value.length >= 13 ? s.value[12] : null,
          );
          // 运动/拆卸：value[13] 的 Bit1/Bit0。
          if (s.value.length >= 14) {
            final motionByte = s.value[13] & 0xFF;
            isMoving16 = (motionByte & 0x02) != 0;
            isButton16 = (motionByte & 0x01) != 0;
            hasMotionByte16 = true;
          }
        }
        break;
      case 0xFF:
        final v = s.value;
        if (v.length >= 24) {
          uuidHex = bytesToHex(v.sublist(4, 20));
          major = (v[20] & 0xFF) << 8 | (v[21] & 0xFF);
          minor = (v[22] & 0xFF) << 8 | (v[23] & 0xFF);
          if (v.length >= 25) {
            // 该字节不是 RSSI：bit7-2 电量、bit1 运动、bit0 按键。
            final status = v[24] & 0xFF;
            isMovingFF = (status & 0x02) != 0;
            isButtonFF = (status & 0x01) != 0;
          }
        }
        break;
    }
  }

  if (!identified) return null;

  // 0x16 value[13] 存在时优先（扫描响应比 Advertising 新），
  // 否则回退 0xFF 状态字节（老固件唯一来源）。
  return SensorData(
    intervalCode: intervalCode,
    txPowerLevel: txPowerLevel != 0 ? txPowerLevel : adTxPower,
    battery: battery,
    macAddress: macAddress,
    uuidHex: uuidHex,
    major: major,
    minor: minor,
    isMoving: hasMotionByte16 ? isMoving16 : isMovingFF,
    isButtonPressed: hasMotionByte16 ? isButton16 : isButtonFF,
    deviceType: deviceType,
  );
}

/// 从 AD 0x08 / 0x09 里兜底解析设备名。
///
/// 解析失败、空串一律返回 null（调用方再回退到 "Unknown"）。
String? deviceNameFromAd(List<AdStructure> structures) {
  for (final s in structures) {
    if (s.type != 0x08 && s.type != 0x09) continue;
    if (s.value.isEmpty) continue;
    final name = utf8.decode(s.value, allowMalformed: true).trim();
    if (name.isNotEmpty) return name;
  }
  return null;
}

/// AD 0x0A 的发射功率（有符号）。
int? txPowerFromAd(List<AdStructure> structures) {
  for (final s in structures) {
    if (s.type == 0x0A && s.value.isNotEmpty) return toInt8(s.value[0]);
  }
  return null;
}
