# Tag_Config v1.0 — Flutter 重构设计

日期：2026-12-08
源工程：`D:\AndroidStudioProjects\Tag_Config_v1.0`（Kotlin + Jetpack Compose，单 Activity）
目标工程：`D:\Flutter\tag_app`（Flutter，Android 验收 + iOS 骨架）
参考范本：`D:\Flutter\tl_app`（同一作者的 TL 温湿度记录仪 Flutter 重构，架构与工具链约定沿用）
源码档案：`docs/refactor/01-protocol.md`、`02-state-machine.md`、`03-ui-inventory.md`

## 1. 目标与非目标

**目标**

- 用 Flutter 重建 BP2001 BLE Beacon 配置工具，用户可见行为与原 Compose 版对齐：
  扫描 / 多设备连接 / 密码验证 / 详情页参数读写 / 解除报警 / 二维码回填 MAC / 中英双语。
- UI 1:1（Material 3、同一套界面双端共用），文案、配色、字段顺序、两套间隔标签的差异全部保留。
- 纯逻辑（广播解析、命令编码、参数编解码、ACK 分类）用 Dart 重写并带单元测试。
- Android 真机验收：`flutter analyze` 零 issue、`flutter test` 全绿、`flutter build apk --debug` 成功。

**非目标**

- 不重新设计 UI/UX，不新增原版没有的业务功能。
- 不移植零调用点的死代码（见 §3）。
- 不做后台扫描、后台连接、数据持久化、云同步。
- iOS 真机验收：本机无 Mac，只能做到工程与权限配置就绪 + CI 无签名编译。

## 2. 关键技术决策

| 领域 | 选择 | 理由 |
|---|---|---|
| BLE | `universal_ble` ^3.4.2 | 跨 Android/iOS；暴露 serviceData / manufacturerData / RSSI；无商业授权 |
| 状态管理 | `flutter_riverpod` ^3.5.0 | `Notifier<AppState>` 替代原 `StateFlow`，不依赖 BuildContext，可单测 |
| 二维码 | `mobile_scanner` ^7.5.0 | Android 走 ML Kit、iOS 走 AVFoundation，替代 CameraX + ML Kit 手写实现 |
| 动态取色 | `dynamic_color` | 对齐原版 `dynamicColor = true`（Android 12+ 取壁纸色） |
| 测试 | `package:test` + `fake_async` | 纯逻辑单测 + 假传输层状态机测试 |
| 平台标识 | 不透明 `deviceId` | Android = MAC，iOS = CBPeripheral UUID；业务层禁止假设是 MAC |

## 3. 范围裁剪

**移植（原版可达路径）**：扫描页全部、连接重试、密码弹窗、详情页 9 行参数与编辑弹窗、
三个滚轮选择器、解除报警（F0CA `0xA7`）、二维码扫描叠加层、参数回读队列。

**不移植（零调用点 / 死代码）**：

| 代码 | 原因 |
|---|---|
| `RecordDialog.kt` 全文（温湿度记录） | `showRecordDialog()` 无调用点；TL 业务遗留，与 Beacon 配置无关 |
| `ParamDialog.kt` 全文 | `showParamEditor()` 无调用点；能力已被详情页覆盖 |
| `WheelPicker`（DeviceDetailScreen:394-461） | 无调用点 |
| 扫描页版 `DetailRow` / `bytesToHexString`（BleScannerScreen:912-961） | 无调用点 |
| 分块读 `startChunkRead` / `0x08+index+count` | 无调用点，`readChunkAddress` 恒 null |
| `0x0A` 按时间段读 | UI 走「读全部 + 本地过滤」 |
| `FFD1 0x02/0x03/0x05/0x07/0x08`、`FFD2` 记录解析、`FFD3/FFD4` | 仅被记录弹窗消费 |

**死字段也不进入新状态模型**：`deviceFirstTime`、`deviceLastTime`、`pendingSegmentPick`、
`recordDeviceName/Address`、`currentDeviceName/Uuid/Major/Minor`、`deviceRecordCount`、
`unlockResult`（其可见反馈本就是 `editResult`）。

## 4. 分层与目录

依赖方向：`ui → state → ble → BleTransport`；`core/` 是纯 Dart，禁止 `import 'package:flutter/...'`。

```
lib/
  main.dart                      ProviderScope → TagConfigApp
  app.dart                       MaterialApp、主题、按 showDetailPage 切页（零动画）
  theme/app_theme.dart           浅/深 ColorScheme + 动态取色 + TextTheme
  l10n/s.dart                    S(zh, en)：系统语言 zh → 中文，否则英文
  core/
    protocol/uuids.dart          FFC0/FFA0/FFD0/DIS、FFC1..FFC8、F0CA、0x2A26、CCCD
    protocol/timings.dart        超时/节流常量（见 §6）
    protocol/ad_parser.dart      AD 结构遍历、BP2001 识别、设备名兜底
    protocol/sensor_data.dart    SensorData、ScanRecord 重建（universal_ble 原始字节还原）
    protocol/ack.dart            FFC4 ASCII ACK 分类
    protocol/param_codec.dart    参数 code 0x00~0x05 编解码、写入帧构造
    protocol/labels.dart         间隔/功率标签表、intervalCodeToDisplay、txPowerDbmToCode
  ble/
    ble_transport.dart           abstract BleTransport + BleScanResult/BleService/BleCharacteristic
    universal_ble_transport.dart 唯一平台边界实现
    device_connection.dart       每设备 GATT 会话状态机
  state/
    app_state.dart               AppState / DeviceState / DeviceDetail（全部不可变）
    app_controller.dart          Notifier<AppState>：扫描、连接、密码、参数回读、解锁
  ui/
    scanner_screen.dart
    detail_screen.dart
    qr_scanner_screen.dart
    widgets/status_card.dart
    widgets/filter_panel.dart
    widgets/device_card.dart
    widgets/detail_row.dart
    widgets/option_selector.dart
    dialogs/password_dialog.dart
    dialogs/field_edit_dialog.dart
    dialogs/move_info_dialog.dart
test/
  core/protocol/*_test.dart
  ble/fake_ble_transport.dart
  state/app_controller_test.dart
```

## 5. 状态模型

```dart
class AppState {
  final bool isScanning, bluetoothEnabled, bleSupported, permissionGranted;
  final String? errorMessage;             // 扫描页顶部红字
  final Map<String, DeviceState> devices; // key = 不透明 deviceId
  final List<String> order;               // 首次发现顺序（偏差 D2）
  final String? expandedDeviceId;         // 同时只展开一个
  final String? activeDeviceId;           // 弹窗/详情页目标
  final bool showPasswordDialog; final String? passwordError;
  final bool showQrScanner;
  final String filterText, majorFilter, minorFilter; final int rssiFilter;
  final String? editResult;               // 详情页顶部
}

class DeviceState {
  final String id, name; final int rssi, scanIntervalMs;
  final int timestamp; final Uint8List? scanRecord; final SensorData? sensorData;
  final ConnStatus conn;        // disconnected / connecting / connected
  final bool authenticated;
  final DeviceDetail detail;    // mac/uuid/major/minor/txPowerCode/intervalCode/measurePower/password/name
  final bool paramsLoaded; final String firmware;
}
```

每个 BLE 回调绑定自己的 `deviceId`，从结构上消除原版「全局 `dialogDeviceAddress` 串设备」的隐患；
UI 仍是单弹窗、单展开项，观感与原版一致。

## 6. 协议约束（不可回退）

1. 设备识别只认 AD `0x16`，值长度 ≥ 12 且 `value[0]==0x4C && value[1]==0x4B`；没有 Scan Response 就不显示设备。
2. 端序逐字段照抄：命令里 Major/Minor/间隔/count/data_len **大端**；`0x16` 电池 **大端**；`0xFF` Major/Minor **大端**。
3. 有符号点：`0x16 d[5]` 保留符号；`0xFF` 状态字节 `& 0xFF`；`FFC8 0x03/0x04` 按 `>127 → -256`；`FFA8` 负值补码。
4. 三条 ACK 通道：FFC0/FFA0 写 → FFC4 文本（判 `@` + 后缀 `C3`/`CA`/`C[12]|A[1-3678]`）；FFC7 写 → FFC8 二进制（`raw[1]` 为 code）。
5. 连接就绪 = FFC4、FFC8、FFD2 三个通知订阅全部完成（偏差 D5）；订阅前 300ms 延迟与 `requestMtu(247)` 保留。
6. 参数回读：`[0,1,2,3,4,5]` 队列，首条 500ms、其后每条响应后 250ms；写保护窗口 500ms 内丢弃 `0x03/0x04/0x05`；队列空 → `paramsLoaded=true`；10s 兜底。
7. 常量：连接内层 15000ms、外层 30000ms、重试 3 次（1s/2s 退避、autoConnect 交替）、列表节流 200ms、扫码后 400ms 停扫 + 600ms 重扫、密码 3000ms、进详情 400ms、详情补读 800ms、参数重试 1000ms、扫描 300000ms。

## 7. 行为偏差（已与用户确认）

| # | 偏差 | 原因 |
|---|---|---|
| D1 | 详情页系统返回键 → 执行「返回」（断开 + 回列表） | 原版直接退进程且不断连，资源泄漏 |
| D2 | 列表按首次发现顺序稳定排列 | 原版 HashMap 迭代顺序不可预期 |
| D3 | 密码错误后不清空已输入内容 | 原版 `remember(errorMessage)` 会清空输入 |
| D4 | 删除 §3 死代码 | 零调用点 |
| D5 | 连接就绪判定改为三个订阅完成 | universal_ble 不暴露 CCCD 写回调 |
| D6 | 不调 `gatt.close()` | 插件管理生命周期 |

其余全部 1:1，包括：两套间隔标签（详情页 `100 ms` / 参数弹窗 `100ms`）、
详情页中英混排行标题、解除报警用 `editResult` 反馈、筛选面板 RSSI 滑杆不影响列表实际过滤。

## 8. 测试与验收

- `flutter analyze` 零 issue。
- `flutter test`：广播解析（用协议文档样本字节）、ACK 分类、参数编解码、标签表；
  控制器用 `FakeBleTransport` + `fakeAsync` 覆盖连接重试、密码流程、参数回读队列与写保护窗口。
- `flutter build apk --debug` 成功。
- Android 真机（vivo V2072A / Android 13）：扫描出 BP2001 → 连接 → 密码 → 参数回读 → 改参数并回读 → 解除报警 → 返回；二维码扫 MAC 回填。

## 9. 真机验证记录（vivo V2072A / Android 13）

2026-12-08 首次真机跑通，结论如下，后续改动请保留这些前提：

1. **扫描**：一次能收到 100~350 台 BP2001 广播，AD 0x16 的电池/间隔/功率/MAC 与
   0xFF 的 UUID/Major/Minor/状态位全部解析正确。
2. **连接必须先保持扫描**。曾按「Android 连接前先停扫描更稳」的经验改成停止扫描再连接，
   结果稳定拿到 GATT status 133；恢复成原版的边扫边连后恢复正常。
   现有重试链（3 次、1s/2s 退避、autoConnect 交替）仍然必要，首连失败 1~2 次是常态。
3. **固件差异大**：实测某台的 GATT 只有 `1800/1801/180A/FFA0/FFB0/FFC0/FFAF`，
   没有 FFD0、没有 FFC8，FFC0 只有 5 个特征。这类设备参数回读队列不会启动，
   详情页数值只能来自广播，`Measure Power` 恒 0。`hasReadParamSupport` 的降级路径必须保留。
4. **解除报警回执**在该固件上是 `$&0A1` 而不是 `$&0CA`，会落到参数 ACK 分支并显示
   「❌ 设备拒绝: $&0A1」。这与原版一致，不要"修正"成更友好的文案。
5. 平台层 `connect()` 显式传 15s 超时，否则 autoConnect 分支会挂到插件默认 60s。

## 10. 风险

| 风险 | 应对 |
|---|---|
| vivo/小米 Scan Response 缺失 | 不加 `neverForLocation`，沿用 `ACCESS_FINE_LOCATION` + `BLUETOOTH_SCAN/CONNECT`；真机验证 |
| universal_ble 的 serviceData 键格式与原始 AD 不同 | 在 transport 层重建 AD 字节，业务层只吃原始字节 |
| MTU 247 协商失败 | 与原版一致：失败也继续订阅 |
| iOS 无 Mac 验收 | 工程与权限配置就绪 + CI 编译；明确标注未验收 |
