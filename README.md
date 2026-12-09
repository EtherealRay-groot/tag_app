# Tag Config v1.0 — Flutter 重构版

BP2001 BLE Beacon（温湿度资产标签）的配置工具。本工程是
`D:\AndroidStudioProjects\Tag_Config_v1.0`（Kotlin + Jetpack Compose）的 Flutter 重构，
用户可见行为与原版对齐，架构参照同一作者的 `D:\Flutter\tl_app`。

## 功能

- 扫描 BP2001 广播（AD Type 0x16 服务数据 `4C 4B`），展示电池 / 广播间隔 / 发射功率 /
  MAC / iBeacon UUID / Major / Minor / 运动与拆卸状态，可展开查看 AD 原始字节。
- 多设备连接（3 次重试、autoConnect 交替、15s/30s 双超时）。
- 密码验证（≥4 位、3s 无响应兜底、取消即断开）。
- 详情页参数读写：设备名 / UUID / Major / Minor / 发射功率 / 广播间隔 / 参考功率 / 密码；
  参数回读队列（`0x00`~`0x05`，首条 500ms、每条 250ms，写入后 500ms 保护窗口）。
- 解除报警（F0CA 写 `0xA7`）。
- 二维码扫描回填 MAC 筛选（`mobile_scanner`）。
- 中英双语（系统语言为 zh 时中文）、Android 12+ 动态取色、跟随系统深色模式。

## 环境

Flutter 3.47.9 / Dart 3.13.7，JDK 21 在 `D:\Flutter\jdk-21.0.13+9`，
Android SDK 在 `D:\Android_SDK`。

```powershell
$env:JAVA_HOME='D:\Flutter\jdk-21.0.13+9'
$env:ANDROID_HOME='D:\Android_SDK'
$env:PUB_HOSTED_URL='https://pub.flutter-io.cn'
$env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'

D:\Flutter\flutter\bin\flutter.bat pub get
D:\Flutter\flutter\bin\flutter.bat analyze
D:\Flutter\flutter\bin\flutter.bat test
D:\Flutter\flutter\bin\flutter.bat build apk --debug
D:\Flutter\flutter\bin\flutter.bat run -d <device-id>
```

## 目录

```
lib/
  main.dart / app.dart           入口、主题、两个页面的零动画切换
  ble/ble_transport.dart        唯一平台边界（抽象）
  ble/universal_ble_transport.dart
  ble/device_connection.dart     每设备 GATT 会话
  core/protocol/                 纯 Dart：UUID、AD 解析、命令编码、ACK 分类、文案表
  state/                         AppState + AppController（Riverpod Notifier）
  ui/                            扫描页、详情页、二维码叠加层、弹窗、组件
test/                            协议单测 + 控制器状态机测试（假传输层）
docs/refactor/                   原工程源码档案（协议 / 状态机 / UI 清单）
docs/superpowers/specs/          重构设计
docs/superpowers/plans/          实施计划
```

依赖方向：`ui → state → ble → BleTransport`；`core/` 不依赖 Flutter。

## 协议要点（不要改错）

- 设备识别只认 AD `0x16` 且服务数据前两字节 `4C 4B`、长度 ≥ 12；没有 Scan Response 就不会显示设备。
- 端序逐字段照抄：命令 Major/Minor/间隔大端、`0x16` 电池大端、`0xFF` Major/Minor 大端。
- `0xFF` 第 24 字节是复合状态字节（电量/运动/按键），**不是 RSSI**。
- FFC0/FFA0 写 → FFC4 文本 ACK（判 `@`）；FFC7 写 → FFC8 二进制。
- 解除报警是裸单字节 `0xA7`，没有 `0x24` 前缀。
- 小米/红米断开时不要 `gatt.close()`（插件已规避）。
- 不加 `neverForLocation`，否则 vivo/小米/OPPO 收不到 Scan Response。

## 状态

- Android：`flutter analyze` 零 issue，76 个测试通过，debug APK 可构建。
- 真机（vivo V2072A / Android 13）已验证：扫描 100+ 台 BP2001、连接（含 3 次重试）、
  密码验证、详情页参数回显、写参数（`✅ 修改成功`）、返回断开、二维码叠加层。
  截图：`docs/refactor/screenshot-*.png`。
- iOS：套装 ID `com.kunlunlink.tagconfig`，store 证书 + 描述文件已就绪；
  云端 Actions 无签名编译已通过（analyze / test / xcodebuild 全绿），
  签名包走 TestFlight，流程见 [docs/ios-testflight.md](docs/ios-testflight.md)。真机待验收。

### iOS 专项处理

- **MAC 只能从广播取**：iOS 的 `deviceId` 是 CBPeripheral UUID，平台不给 MAC。
  MAC 从 AD 0x16 字节 6-11 解析（`DeviceState.mac`），列表与详情页用
  `displayAddress` 显示，筛选也按它匹配——否则手输 / 扫码的 MAC 在 iOS 上一台都筛不出。
- **筛选面板常驻**：面板默认展开；扫描中的转圈只占列表区域，不再替换整个 body。
  早期版本一进页面收起、点扫描又自动收起，导致扫描时筛选条件完全不可见。
