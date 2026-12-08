# Tag_Config Flutter 重构 —— 实施计划

> **For agentic workers:** 按 task 顺序执行，每个 task 结束必须跑对应测试命令并确认输出。步骤用 `- [x]` 跟踪。

**Goal:** 把 `D:\AndroidStudioProjects\Tag_Config_v1.0`（Kotlin + Compose 的 BP2001 Beacon 配置工具）重建为 `D:\Flutter\tag_app`，行为 1:1、Android 真机可用。

**Architecture:** `ui → state → ble → BleTransport` 单向依赖，`core/` 为纯 Dart 协议层；Riverpod `Notifier<AppState>` 替代原 `StateFlow`；`universal_ble` 收口平台差异。

**Tech Stack:** Flutter 3.47.9 / Dart 3.13.7、flutter_riverpod 3.5、universal_ble 3.4.2、mobile_scanner 7.5、dynamic_color 2.1、test + fake_async。

## Global Constraints

- 包名 `com.tag.config`，应用名 `Tag Config v1.0`，minSdk 23，targetSdk 36。
- 所有用户可见文案走 `S(zh, en)`，判定 `系统语言 == zh`；硬编码中英混排的详情页行标题按原样保留。
- `lib/core/` 下禁止出现 `package:flutter` 导入。
- 常量：15000 / 30000 / 3000 / 2500?（无）→ 见 `timings.dart`：`connectInner=15s`、`connectOuter=30s`、`maxRetries=3`、`retryDelayFirst=1s`、`retryDelayRest=2s`、`listThrottle=200ms`、`passwordTimeout=3s`、`toDetailDelay=400ms`、`detailReReadDelay=800ms`、`paramRetry=1s`、`paramFirstDelay=500ms`、`paramStepDelay=250ms`、`writeGuard=500ms`、`mtu=247`、`mtuDelay=300ms`、`scanPeriod=300s`、`rescanStopDelay=400ms`、`rescanStartDelay=600ms`。
- 端序：命令 Major/Minor/间隔大端；`0x16` 电池大端；`0xFF` Major/Minor 大端；`0xFF` 状态字节 `&0xFF`；`0x16 d[5]` 保留符号。

---

### Task 1: 工程配置与主题骨架

**Files:** Modify `android/app/build.gradle.kts`、`android/app/src/main/AndroidManifest.xml`、`ios/Runner/Info.plist`、`pubspec.yaml`、`analysis_options.yaml`；Create `lib/theme/app_theme.dart`、`lib/l10n/s.dart`、`lib/app.dart`、`lib/main.dart`。

**Interfaces — Produces:** `TagConfigTheme.build({required bool dark, ColorScheme? dynamic})`；`S(zh, en)` 顶层函数；`isChineseLocale()`。

- [x] build.gradle.kts：`namespace`/`applicationId` 改 `com.tag.config`，`minSdk 23`、`targetSdk 36`、`versionCode 1`、`versionName "1.0"`；MainActivity 移到 `com/tag/config/`。
- [x] Manifest：权限 `BLUETOOTH_SCAN`（**不加 neverForLocation**）、`BLUETOOTH_CONNECT`、`BLUETOOTH`、`BLUETOOTH_ADMIN`（maxSdk 30）、`ACCESS_FINE_LOCATION`、`CAMERA`、`uses-feature bluetooth_le required=true`。
- [x] Info.plist：`NSBluetoothAlwaysUsageDescription`、`NSCameraUsageDescription`、`UIBackgroundModes` 不加。
- [x] 主题：浅色 primary `0xFF6650a4` / secondary `0xFF625b71` / tertiary `0xFF7D5260`；深色 `0xFFD0BCFF` / `0xFFCCC2DC` / `0xFFEFB8C8`；`DynamicColorBuilder` 优先，textTheme 覆盖 bodyLarge(16/24/0.5)。
- [x] `flutter analyze` 通过后提交。

### Task 2: core/protocol 纯逻辑 + 单测

**Files:** Create `lib/core/protocol/{uuids,timings,ad_parser,sensor_data,ack,param_codec,labels}.dart`；Test `test/core/protocol/*_test.dart`。

**Interfaces — Produces:**
- `List<AdStructure> parseAdStructures(List<int> bytes)`；`class AdStructure {int length;int type;Uint8List value;}`
- `bool isBp2001(List<AdStructure>)`；`SensorData? parseSensorData(List<AdStructure>)`
- `String? deviceNameFromAd(List<AdStructure>)`；`int? txPowerFromAd(List<AdStructure>)`
- `AckKind classifyAck(String ascii)` → `{password, passwordChange, unlock, param, unknown}` + `bool ok`
- `Uint8List cmdPassword(String pwd)` / `cmdPasswordChange` / `cmdDeviceName` / `cmdUuid(String)` / `cmdMajor(int)` / `cmdMinor(int)` / `cmdInterval(int)` / `cmdTxPower(int)` / `cmdMeasurePower(int)` / `cmdMode(int)` / `cmdReadParam(int)` / `cmdUnlock()`
- `ParamReading parseParamResponse(Uint8List)` → `{code, uuidHex, major, minor, measurePower(int8), txPowerDbm, interval}`
- `String intervalCodeToDisplay(int)`；`String txPowerLabel(int)`；`int txPowerDbmToCode(int)`

测试向量：协议文档广播样本 `02 01 06 1A FF 4C 00 02 15 FDA50693... 2A40 0001 79` →
UUID `FDA50693A4E24FB1AFCFC6EB07647825`、major 10816、minor 1、isMoving=true、isButtonPressed=true；
Service Data `4C 4B 0B BA 08 00 F0 C8 90 02 10 9B 09 ...` → battery 3002、intervalCode 8、mac `F0C89002109B`。

- [x] 写失败测试 → 实现 → 测试全绿 → 提交。

### Task 3: BLE 传输抽象 + universal_ble 实现

**Files:** Create `lib/ble/ble_transport.dart`、`lib/ble/universal_ble_transport.dart`；Test `test/ble/fake_ble_transport.dart`。

**Interfaces — Produces:** `BleTransport` 的 `startScan()/stopScan()` 返回 `Stream<BleScanResult>`、`connect(deviceId,{bool autoConnect})`、`disconnect(deviceId)`、`discoverServices(deviceId)`、`read/write/subscribe(deviceId, serviceUuid, charUuid, ...)`、`requestMtu(deviceId, mtu)`、`Stream<BleConnectionEvent> connectionEvents`；`BleScanResult{deviceId,name,rssi,serviceDataRaw,manufacturerDataRaw,rawAd}`。

- [x] universal_ble 的 `serviceData` 是 `Map<String,List<int>>`（UUID 字符串）→ 在 transport 内重建为 AD `0x16` / `0xFF` 原始字节序列（`ScanRecordBuilder`）。
- [x] `FakeBleTransport` 支持脚本化回放、手动 `emit(...)`、记录写日志。

### Task 4: DeviceConnection（每设备 GATT 会话）

**Files:** Create `lib/ble/device_connection.dart`；Test `test/ble/device_connection_test.dart`。

**Interfaces — Produces:** `DeviceConnection(id, transport)`，方法 `connect({bool autoConnect})`、`close()`、`verifyPassword`、`changePassword`、`writeName`、`writeUuid`、`writeMajor`、`writeMinor`、`writeInterval`、`writeTxPower`、`writeMeasurePower`、`writeMode`、`readParam(int)`、`unlockAlarm()`；回调 `onReady(bool)`、`onPassword(bool,String?)`、`onPasswordChanged(bool,String?)`、`onParam(bool,String?)`、`onUnlock(bool,String?)`、`onParamRead(ParamReading)`、`onError(String)`、`onDisconnected()`。

- [x] 连接时序：discover → 300ms → requestMtu(247) → 300ms → subscribe FFC4 → FFC8 → FFD2 → onReady(true)，整体 15s 超时。
- [x] FFC4 文本 ACK 分流；FFC8 二进制分流；特征缺失返回 `未找到 xxx 特征`、写失败 `写入失败`。

### Task 5: AppState + AppController 状态机

**Files:** Create `lib/state/app_state.dart`、`lib/state/app_controller.dart`；Test `test/state/app_controller_test.dart`。

**Interfaces — Produces:** `appControllerProvider`；`AppState`/`DeviceState`/`DeviceDetail` 全字段；行为方法 `startScan/stopScan/toggleExpanded/connect/disconnect/verifyPassword/dismissPasswordDialog/writeXxx/unlockAlarm/navigateBack/setFilterXxx/setRssiFilter/onQrScanned`。

- [x] 扫描：识别 BP2001 才入列、200ms 节流、5 分钟自动停、断开后 400ms 停扫 + 600ms 重扫。
- [x] 连接：3 次重试 + autoConnect 交替 + 1s/2s 退避 + 30s 外层超时；成功后自动弹密码。
- [x] 密码：≥4 位、3s 无响应、取消断开、成功 400ms 进详情。
- [x] 参数回读队列 + 500ms 写保护 + 10s 兜底；乐观更新。

### Task 6: UI 复刻

**Files:** Create `lib/ui/scanner_screen.dart`、`detail_screen.dart`、`qr_scanner_screen.dart`、`ui/widgets/*`、`ui/dialogs/*`。

- [x] 扫描页：TopAppBar（primary 容器、标题 `Tag_Config_v1.0` 19sp）、状态卡、筛选面板（含 RSSI 滑杆）、分组列表、设备卡展开遥测与 AD 原始数据。
- [x] 详情页：9 行 + 进度条 + 解除报警 + 返回；`DetailRow` 宽 100dp 标签、等宽值列；滚轮 220dp、SnapPosition.center、选中 `✓`。
- [x] 弹窗：密码框、字段编辑（名称/UUID/Major/Minor/密码）、Move 说明。
- [x] 二维码：全屏叠加层、240dp 框、金色角标、2s 扫描线、关闭/闪光灯按钮、MAC 校验。

### Task 7: 构建、真机验收与文档

- [x] `flutter analyze` 零 issue；`flutter test` 全绿。
- [x] `flutter build apk --debug` 成功；`flutter install -d 9593579965003V2`。
- [x] 真机：扫描 → 连接 → 密码 → 参数回读 → 改参数 → 解除报警 → 返回；二维码回填。
- [x] 写 `README.md`、`CLAUDE.md`，更新本计划勾选状态。
