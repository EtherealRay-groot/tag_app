/// 全部超时/节流常量，逐条对应原 Kotlin 工程里的字面量。
///
/// 改这里之前先看 `docs/refactor/02-state-machine.md` §7 的出处表：
/// 这些数字是设备/厂商行为约束，不是随手调的性能参数。
library;

/// `BluetoothLeConnectionManager` 内层连接超时：15s 未进入 STATE_CONNECTED 即失败。
const Duration connectInnerTimeout = Duration(seconds: 15);

/// ViewModel 外层超时：30s 仍未连接则强制 close，触发重试。
const Duration connectOuterTimeout = Duration(seconds: 30);

/// 连接失败后的最大重试次数（不含首次）。
const int maxConnectionRetries = 3;

/// 第 2 次尝试前的等待。
const Duration retryDelayFirst = Duration(seconds: 1);

/// 第 3、4 次尝试前的等待。
const Duration retryDelayRest = Duration(seconds: 2);

/// 设备列表刷新前沿节流。
const Duration listThrottle = Duration(milliseconds: 200);

/// 密码验证无响应的兜底时间。
const Duration passwordTimeout = Duration(seconds: 3);

/// 加速度传感器灵敏度阈值写入的回执等待时间（新功能，原工程无对应常量）。
const Duration accelThresholdAckTimeout = Duration(seconds: 3);

/// 密码通过后进入详情页的延迟。
const Duration toDetailDelay = Duration(milliseconds: 400);

/// 进入详情页后补读固件版本 + getInfo 的延迟。
const Duration detailReReadDelay = Duration(milliseconds: 800);

/// 设备暂不支持参数读取时的补偿重试间隔。
const Duration paramRetryDelay = Duration(seconds: 1);

/// 参数回读队列首条延迟。
const Duration paramFirstDelay = Duration(milliseconds: 500);

/// 每收到一个 FFC8 响应后，读下一条的间隔。
const Duration paramStepDelay = Duration(milliseconds: 250);

/// 参数写入保护窗口：窗口内丢弃 0x03/0x04/0x05 的回读值。
const Duration paramWriteGuard = Duration(milliseconds: 500);

/// 参数加载兜底：10s 后强制认为已加载。
const Duration paramsLoadedFallback = Duration(seconds: 10);

/// 请求的 MTU（载荷 244 字节）。
const int requestedMtu = 247;

/// 服务发现完成后到请求 MTU 的延迟（鸿蒙兼容）。
const Duration mtuDelay = Duration(milliseconds: 300);

/// MTU 回调完成后到写 CCCD 的延迟（鸿蒙兼容）。
const Duration subscribeDelay = Duration(milliseconds: 300);

/// 扫描自动停止时间。
const Duration scanPeriod = Duration(minutes: 5);

/// 断开连接后强制停扫描的延迟。
const Duration rescanStopDelay = Duration(milliseconds: 400);

/// 停扫描后重新开扫描的延迟。
const Duration rescanStartDelay = Duration(milliseconds: 600);

/// RSSI 滑杆值与阈值的换算：threshold = -(slider + 40)。
const int rssiFilterDefault = 60;
