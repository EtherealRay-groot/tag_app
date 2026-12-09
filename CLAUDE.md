# CLAUDE.md

本文件为 Claude Code（claude.ai/code）提供本仓库的工作指导。

## 这是什么

`D:\AndroidStudioProjects\Tag_Config_v1.0`（Kotlin + Jetpack Compose 的 BP2001 Beacon 配置工具）
的 Flutter 重构版。**这是移植，不是重新设计**：界面文案、配色、字段顺序、
两套间隔标签的差异、解除报警靠页面顶部文本反馈等细节都按原版 1:1 保留。

原工程始终是行为与协议的权威参照；协议表不要在两边各抄一份，改协议请改原工程文档。

## 环境与命令

```powershell
$env:JAVA_HOME='D:\Flutter\jdk-21.0.13+9'
$env:ANDROID_HOME='D:\Android_SDK'
$env:PUB_HOSTED_URL='https://pub.flutter-io.cn'
$env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'

D:\Flutter\flutter\bin\flutter.bat pub get
D:\Flutter\flutter\bin\flutter.bat analyze
D:\Flutter\flutter\bin\flutter.bat test
D:\Flutter\flutter\bin\flutter.bat test test/state/app_controller_test.dart   # 单文件
D:\Flutter\flutter\bin\flutter.bat test --plain-name "扫描：只收 BP2001"
D:\Flutter\flutter\bin\flutter.bat build apk --debug
D:\Flutter\flutter\bin\flutter.bat devices
D:\Flutter\flutter\bin\flutter.bat run -d <device-id>
```

Flutter 3.47.9 / Dart 3.13.7，JDK 21 在 `D:\Flutter\jdk-21.0.13+9`，Android SDK 在 `D:\Android_SDK`。
Windows 上 Gradle 偶尔会报 `Could not close incremental caches`，删掉 `build/<module>` 后重试即可。

## 架构

依赖方向：`ui → state → ble → BleTransport`；`core/` 是纯 Dart，禁止 import Flutter。

```
lib/main.dart                     ProviderScope → TagConfigApp
lib/app.dart                      MaterialApp、主题、按 showDetailPage 切页（零动画）+ 叠加层
lib/theme/app_theme.dart          浅/深 ColorScheme、动态取色
lib/l10n/s.dart                   S(zh, en)，按系统语言判定
lib/core/protocol/
  ble_ids.dart                    所有 UUID、AD 常量、长度上限
  timings.dart                    全部超时/节流常量（改之前先看 docs/refactor）
  sensor_data.dart                AD 遍历、BP2001 识别、SensorData、名称兜底
  ack.dart                        FFC4 文本 ACK 分类
  param_codec.dart                命令编码、FFC8 解析
  labels.dart                     间隔/功率标签表（两套间隔文案都在这里）
lib/ble/
  ble_transport.dart              抽象接口 + BleScanResult/BleServiceInfo
  universal_ble_transport.dart    唯一实现；负责把解析结果还原成原始 AD 字节
  device_connection.dart          每设备 GATT 会话：订阅顺序、ACK 分流、写命令
lib/state/
  app_state.dart                  AppState / DeviceState / DeviceDetail
  app_controller.dart             Notifier<AppState>：扫描、重试、密码、参数队列、写保护
lib/ui/                           扫描页、详情页、二维码、弹窗、组件
```

### 关键约定

- **一设备一会话**：`DeviceConnection` 绑定唯一 `deviceId`，所有回调都带自己的设备标识。
  不要再引入「全局弹窗设备地址」这类单指针，否则多设备会串台。
- **状态切分**：`AppState.devices` 按设备索引；`activeDeviceId` 只决定弹窗/详情页操作谁。
- **列表顺序**：按首次发现顺序稳定排列（原版 HashMap 顺序不可预期，这是有意改进）。
- **返回键**：详情页返回 = 断开 + 回列表（原版直接退进程且不断连，这是有意改进）。

### BLE 层

- `BleTransport` 是唯一平台边界；测试用 `test/ble/fake_ble_transport.dart`。
- `universal_ble` 把广播拆成 `serviceData` / `manufacturerDataList`，
  而协议层只吃原始 AD 字节：`UniversalBleTransport._buildRawAd` 负责还原
  （service data 要补回 16 位 UUID 的两个字节，manufacturer data 要补回 company id）。
- `deviceId` 不透明：Android 是 MAC（小写），iOS 是 CBPeripheral UUID。禁止解析成 MAC 使用。
- 连接就绪 = FFC4、FFC8、FFD2 三个订阅完成（不是 connect 返回）。
  订阅前有 300ms MTU 延迟与 300ms 订阅延迟（鸿蒙兼容），`requestMtu(247)` 失败也继续。
- 断开只 `disconnect()`，不要试图 `gatt.close()`。

## 协议不变量（不要回退）

1. 设备识别：AD `0x16`、值长度 ≥ 12、前两字节 `4C 4B`。没有 Scan Response 就没有设备。
2. `0x16` 电池是**大端** mV；`0xFF` 第 24 字节是复合状态字节，不是 RSSI。
3. 命令里 Major/Minor 是**大端**；`0x16 d[5]` 的功率保留符号。
4. FFC4 判成功只看是否含 `@`；尾缀 `C3` 密码、`CA` 解锁、`C[12]|A[1-3678]` 参数。
5. 解除报警写 F0CA 单字节 `0xA7`，无 `0x24` 前缀。
6. 参数回读：队列 `0x00`~`0x05`，首条 500ms、其后每条 250ms；写保护窗口 500ms 内丢弃
   `0x03/0x04/0x05`；10s 兜底置 `paramsLoaded`。
7. 连接重试：`MAX=3`，第 2 次等 1s，之后等 2s，`autoConnect` 交替 false/true/false/true。
8. 不要给 `BLUETOOTH_SCAN` 加 `neverForLocation`（vivo/小米/OPPO 会丢 Scan Response）。

## 测试

- `test/core/protocol/`：广播解析（协议文档样本）、ACK 分类、命令编码、标签表。
- `test/state/app_controller_test.dart`：用 `FakeBleTransport` + `fakeAsync` 覆盖
  扫描准入、重试耗尽、密码流程、参数回读队列、写保护窗口、解锁回执、特征缺失。
- `FakeBleTransport` 的 StreamController 建在测试 Zone 外层，所以
  `DeviceConnection.close()` 刻意不 `await sub.cancel()`——否则 fakeAsync 会卡住。
- 真机行为（扫描、连接、参数）只能上设备验，本机设备：vivo V2072A / Android 13。

## 状态

- Android：analyze 零 issue、76 个测试通过、debug APK 构建成功。
- 真机（vivo V2072A / Android 13）已验收：扫描、连接、密码、参数写入、返回、二维码叠加层。
  截图见 `docs/refactor/screenshot-*.png`。
- iOS：套装 ID `com.kunlunlink.tagconfig`，store 证书 / 描述文件 / 4 个 Actions secrets 已就绪；
  云端无签名编译通过（analyze / test / xcodebuild 全绿）。流程见 `docs/ios-testflight.md`。

## iOS 平台注意事项（改 BLE/UI 前先看）

1. **`deviceId` 在 iOS 是 CBPeripheral UUID，不是 MAC**。真实 MAC 只能从广播
   AD `0x16` 字节 6-11 解析（`bp2001MacBytes` / `formatMac` → `DeviceState.mac`）。
   - 展示、筛选一律用 `DeviceState.displayAddress`（优先 `mac`，退回 `id`）；
     **不要**再用 `device.id` 当 MAC 显示或做 MAC 匹配——iOS 上一台都匹配不上。
   - 连接仍然只用 `id`，禁止解析成 MAC。
2. **扫描时筛选面板必须常驻**。面板默认展开；扫描中的转圈只能占列表区域，
   不能 `return` 掉整个 body（早期写法会让面板在扫描期间完全消失）。
   回归测试：`test/ui/scanner_filter_panel_test.dart`。
3. CI 的 `flutter analyze` 对 warning 也判失败。改完测试文件后跑
   `flutter analyze lib test` 复核，别只看 `flutter analyze`（本机会吃缓存）。

## 真机实测结论（改代码前先看）

1. **不要在连接前停扫描**。停扫描后立刻 `connectGatt` 在这台 vivo 上稳定返回 GATT
   status 133；保持扫描（原版行为）连接成功率明显更高。已有的重试链（1s/2s 退避 +
   autoConnect 交替）是必要的，首连失败 1~2 次属正常，界面会先显示「连接失败(status=133)」。
2. 现网 BP2001 固件版本差异很大：实测某台的 GATT 只有
   `1800/1801/180A/FFA0/FFB0/FFC0/FFAF`，**没有 FFD0、没有 FFC8**，
   `FFC0` 只有 5 个特征。这种设备上：参数回读队列不会启动（`hasReadParamSupport=false`），
   详情页参数只能来自广播包，`Measure Power` 恒为 0。
3. 解除报警在该固件上回 `$&0A1`（不是 `$&0CA`），按 ACK 分类会落到 param 分支，
   界面显示「❌ 设备拒绝: $&0A1」——这与原版行为一致，不是 bug。
4. 平台层给 `connect()` 传了 15s 超时；不给的话 autoConnect 分支会挂到插件默认的 60s。

