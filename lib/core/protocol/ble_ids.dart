/// BP2001 Beacon 的 GATT 标识常量。
///
/// 全部使用 128 位展开形式，与通用 BLE 栈的字符串 UUID 一致。
/// 来源：原工程 `ble/BluetoothLeConnectionManager.kt:31-62`。
library;

/// 配置服务：密码、设备名、参数读、广播模式、解除报警。
const String serviceFfc0 = '0000FFC0-0000-1000-8000-00805F9B34FB';

/// iBeacon 参数服务：UUID / Major / Minor / 间隔 / 功率。
const String serviceFfa0 = '0000FFA0-0000-1000-8000-00805F9B34FB';

/// 命令服务：记录类命令（本 App 不使用）。
const String serviceFfd0 = '0000FFD0-0000-1000-8000-00805F9B34FB';

/// 标准 Device Information Service，固件版本在 0x2A26。
const String serviceDis = '0000180A-0000-1000-8000-00805F9B34FB';

const String charFfc1Mode = '0000FFC1-0000-1000-8000-00805F9B34FB';
const String charFfc2Name = '0000FFC2-0000-1000-8000-00805F9B34FB';
const String charFfc3Password = '0000FFC3-0000-1000-8000-00805F9B34FB';
const String charFfc4Ack = '0000FFC4-0000-1000-8000-00805F9B34FB';
const String charFfc7ReadParam = '0000FFC7-0000-1000-8000-00805F9B34FB';
const String charFfc8ParamValue = '0000FFC8-0000-1000-8000-00805F9B34FB';
const String charF0caUnlock = '0000F0CA-0000-1000-8000-00805F9B34FB';

const String charFfa1Uuid = '0000FFA1-0000-1000-8000-00805F9B34FB';
const String charFfa2Major = '0000FFA2-0000-1000-8000-00805F9B34FB';
const String charFfa3Minor = '0000FFA3-0000-1000-8000-00805F9B34FB';
const String charFfa6Interval = '0000FFA6-0000-1000-8000-00805F9B34FB';
const String charFfa7TxPower = '0000FFA7-0000-1000-8000-00805F9B34FB';
const String charFfa8MeasurePower = '0000FFA8-0000-1000-8000-00805F9B34FB';
const String charFfa9AccelThreshold = '0000FFA9-0000-1000-8000-00805F9B34FB';

/// 加速度传感器灵敏度阈值（STK8325 SLOPETHD 原始值）。
///
/// 固件直接写 SLOPETHD：1 LSB = 3.91 mg（±2g），值越大越不灵敏；
/// 固件把范围钳在 1~255（0 视为 1），未写入时默认 30。
const int accelThresholdMin = 1;
const int accelThresholdMax = 255;
const int accelThresholdDefault = 30;

const String charFfd1Command = '0000FFD1-0000-1000-8000-00805F9B34FB';
const String charFfd2CommandResponse = '0000FFD2-0000-1000-8000-00805F9B34FB';

const String charFirmwareRevision = '00002A26-0000-1000-8000-00805F9B34FB';

/// 广播里 BP2001 的服务数据标识：AD Type 0x16，值前两字节线上是 `4C 4B`。
const int adTypeServiceData = 0x16;
const int bp2001ServiceDataByte0 = 0x4C;
const int bp2001ServiceDataByte1 = 0x4B;

/// Service Data 的最小长度（含 2 字节 UUID）。
const int bp2001ServiceDataMinLength = 12;

/// 广播间隔编码上界（1~16）。
const int intervalCodeMin = 1;
const int intervalCodeMax = 16;

/// 密码最短长度。
const int passwordMinLength = 4;

/// 设备名最大字节数。
const int deviceNameMaxBytes = 10;
