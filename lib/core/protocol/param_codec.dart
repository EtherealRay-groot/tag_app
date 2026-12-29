import 'dart:convert';
import 'dart:typed_data';

import 'labels.dart';

/// 参数写命令的编码结果：要么得到字节，要么得到一条可直接展示的错误。
class EncodeResult {
  final Uint8List? bytes;
  final String? error;

  const EncodeResult.ok(Uint8List this.bytes) : error = null;
  const EncodeResult.fail(String this.error) : bytes = null;

  bool get isOk => bytes != null;
}

/// 所有 FFC0/FFA0 写命令都以 0x24 打头；但F0CA 的解除报警是裸单字节 0xA7。
Uint8List _p(int a) => Uint8List.fromList([a]);
Uint8List _p2(int a, int b) => Uint8List.fromList([a, b]);

/// 密码验证：`24 00` + ASCII 密码。
Uint8List verifyPasswordCmd(String password) {
  final pwd = ascii.encode(password);
  final out = Uint8List(2 + pwd.length);
  out[0] = 0x24;
  out[1] = 0x00;
  out.setRange(2, out.length, pwd);
  return out;
}

/// 修改密码：`24 01` + ASCII 新密码。
Uint8List changePasswordCmd(String password) {
  final pwd = ascii.encode(password);
  final out = Uint8List(2 + pwd.length);
  out[0] = 0x24;
  out[1] = 0x01;
  out.setRange(2, out.length, pwd);
  return out;
}

/// 解除报警：F0CA 写入单字节 `A7`（无 0x24 前缀）。
Uint8List unlockAlarmCmd() => _p(0xA7);

/// 广播间隔：`24` + 编码（1~16）。
Uint8List intervalCmd(int code) => _p2(0x24, code & 0xFF);

/// 发射功率：`24` + 原始字节（该入口直接写字节，不做 dBm 换算）。
Uint8List txPowerCmd(int code) => _p2(0x24, code & 0xFF);

/// 参考功率：`24` + 有符号字节的补码。
Uint8List measurePowerCmd(int dbm) => _p2(0x24, dbm & 0xFF);

/// 加速度传感器灵敏度阈值：FFA9 裸单字节 1~255，**没有** 0x24 前缀。
Uint8List accelThresholdCmd(int value) => _p(value & 0xFF);

/// 广播模式：`24 31` + 模式字节（0x30 iBeacon / 0x31 Eddystone / 0x32 不可连接 / 0x33 可连接）。
Uint8List modeCmd(int modeCode) => Uint8List.fromList([0x24, 0x31, modeCode & 0xFF]);

/// 读参数：`24` + 参数码（FFC7）。
Uint8List readParamCmd(int code) => _p2(0x24, code & 0xFF);

/// 设备名：`24` + ASCII，超过 10 字节报错。
EncodeResult encodeDeviceName(String name) {
  final bytes = ascii.encode(name);
  if (bytes.length > 10) return const EncodeResult.fail('名称最长10个字符');
  final out = Uint8List(1 + bytes.length);
  out[0] = 0x24;
  out.setRange(1, out.length, bytes);
  return EncodeResult.ok(out);
}

/// iBeacon UUID：`24` + 16 字节。
///
/// 允许输入里带 `-` 和空格；长度不是 16 字节时分别报两种错误（与原实现一致）。
EncodeResult encodeUuid(String uuidHex) {
  final cleaned = uuidHex.replaceAll('-', '').replaceAll(' ', '');
  if (cleaned.length.isOdd) {
    return const EncodeResult.fail('UUID 格式错误');
  }
  final bytes = <int>[];
  for (var i = 0; i < cleaned.length; i += 2) {
    final v = int.tryParse(cleaned.substring(i, i + 2), radix: 16);
    if (v == null) return const EncodeResult.fail('UUID 格式错误');
    bytes.add(v);
  }
  if (bytes.length != 16) {
    return const EncodeResult.fail('UUID 需要16字节');
  }
  final out = Uint8List(1 + bytes.length);
  out[0] = 0x24;
  out.setRange(1, out.length, bytes);
  return EncodeResult.ok(out);
}

/// Major：`24` + 大端 2 字节。
Uint8List majorCmd(int v) => Uint8List.fromList([0x24, (v >> 8) & 0xFF, v & 0xFF]);

/// Minor：`24` + 大端 2 字节。
Uint8List minorCmd(int v) => Uint8List.fromList([0x24, (v >> 8) & 0xFF, v & 0xFF]);

/// FFC8 通知解析出的单个参数值。只填当前 code 对应的字段。
class ParamReading {
  final int code;
  final String? uuidHex;
  final int? major;
  final int? minor;
  final int? measurePower;
  final int? txPowerCode;
  final int? interval;

  const ParamReading({
    required this.code,
    this.uuidHex,
    this.major,
    this.minor,
    this.measurePower,
    this.txPowerCode,
    this.interval,
  });

  @override
  String toString() =>
      'ParamReading(code=$code, uuid=$uuidHex, major=$major, minor=$minor, '
      'measure=$measurePower, txCode=$txPowerCode, interval=$interval)';
}

int _u8(int v) => v & 0xFF;

int _int8(int v) => v >= 128 ? v - 256 : v;

/// 解析 FFC8：`[0x24, code, data...]`（首字节不校验，与原实现一致）。
ParamReading? parseParamResponse(Uint8List raw) {
  if (raw.length < 2) return null;
  final code = _u8(raw[1]);
  final data = raw.sublist(2);

  switch (code) {
    case 0x00:
      return ParamReading(
        code: code,
        uuidHex: data
            .map((b) => _u8(b).toRadixString(16).toUpperCase().padLeft(2, '0'))
            .join(),
      );
    case 0x01:
      if (data.length < 2) return ParamReading(code: code, major: 0);
      return ParamReading(
        code: code,
        major: (_u8(data[0]) << 8) + _u8(data[1]),
      );
    case 0x02:
      if (data.length < 2) return ParamReading(code: code, minor: 0);
      return ParamReading(
        code: code,
        minor: (_u8(data[0]) << 8) + _u8(data[1]),
      );
    case 0x03:
      if (data.isEmpty) return const ParamReading(code: 0x03, measurePower: 0);
      return ParamReading(code: code, measurePower: _int8(_u8(data[0])));
    case 0x04:
      // 设备回的是 dBm，状态里存的是编码。
      if (data.isEmpty) {
        return ParamReading(code: code, txPowerCode: txPowerDbmToCode(0));
      }
      return ParamReading(
        code: code,
        txPowerCode: txPowerDbmToCode(_int8(_u8(data[0]))),
      );
    case 0x05:
      if (data.length < 2) return const ParamReading(code: 0x05, interval: 0);
      return ParamReading(
        code: code,
        interval: (_u8(data[0]) << 8) + _u8(data[1]),
      );
    default:
      return null;
  }
}
