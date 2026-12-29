/// 设备类型：扫描响应 AD `0x16` 服务数据 `value[12]` 的 `Bit[7:5]`。
///
/// | Bit[7:5] | 类型 |
/// | --- | --- |
/// | 000 | 标准信标 |
/// | 001 | 资产标签 |
/// | 010 | 人员工卡 |
/// | 其余 | 未知 |
library;

enum DeviceType { beacon, assetTag, workCard, unknown }

/// 把 `0x16` 服务数据的类型字节解析成 [DeviceType]。
///
/// `null`（12 字节老包，没有 `value[12]`）与未定义值一律返回
/// [DeviceType.unknown]。
DeviceType deviceTypeFromStatusByte(int? statusByte) {
  if (statusByte == null) return DeviceType.unknown;
  return switch ((statusByte & 0xE0) >> 5) {
    0 => DeviceType.beacon,
    1 => DeviceType.assetTag,
    2 => DeviceType.workCard,
    _ => DeviceType.unknown,
  };
}
