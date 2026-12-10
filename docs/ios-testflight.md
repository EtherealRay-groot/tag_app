# iOS 构建与 TestFlight 发布（Windows 无 Mac）

> 关联：`D:\Flutter\ios-windows-testflight-runbook.md`（账号 ID、密钥、签名流水等内网信息在那个文件里，
> **不进本仓库**）。本文件只记录本项目专属的配置与命令，可以公开。

## 结论先看

Windows 上**不能**本地编译 iOS，全链路是：

```
Windows 提交 → GitHub Actions（公开仓库，macOS runner 免费）
  → flutter pub get / analyze / test / xcodebuild archive（App Store 签名）
  → ipa 产物 → Windows 取回 → builder ios upload → App Store Connect
  → TestFlight 内测组 → iPhone 安装
```

## 本项目固定值

| 项 | 值 | 说明 |
|---|---|---|
| 套装 ID | `com.kunlunlink.tagconfig` | **创建后不可改**；pbxproj 6 处 + `builder.json` 已同步 |
| App 名称 | Tag Config v1.0 | `CFBundleDisplayName` |
| 仓库 | `EtherealRay-groot/tag_app` | 必须 public，macOS runner 才免费 |
| 构建流水线 | `.github/workflows/ios-build.yml` | builder 生成，**不要手改** |
| 编译自检 | `.github/workflows/ios-unsigned.yml` | 不签名，只验证能编过 |
| 签名 profile | `store`（Apple Distribution，无设备列表） | 用于 TestFlight / App Store |
| 最低系统 | iOS 15.0 | `IPHONEOS_DEPLOYMENT_TARGET` |

`builder.json` 是构建参数的单一来源（`builder init` 重新生成会覆盖手改，见 runbook §6.5）。

## 每次发版的步骤

### 1. 本地回归

```powershell
D:\Flutter\flutter\bin\flutter.bat analyze
D:\Flutter\flutter\bin\flutter.bat test
```

> CI 里 `flutter analyze` 有 warning 就会让任务失败。本地 analyze 偶尔会吃缓存，
> 改完测试文件后用 `flutter analyze lib test` 再确认一次。

### 2. 推送（必须推到 main 分支 → 本项目用 master）

`workflow_dispatch` 从分支 checkout，**未提交的改动不会进包**。

```powershell
git status --short      # 应为空
git push origin master
```

> 本机 `github.com:443` 会间歇性 `Connection was reset` / 超时（多网卡 + VPN）。
> 直接重试通常就好；连续失败就等一会儿再试。

### 3. 派发签名构建

```powershell
$tok = (Get-Content "$env:APPDATA\ios-builder\token" -Raw).Trim()
$h = @{ Authorization = "token $tok"; "User-Agent" = "dsh"; Accept = "application/vnd.github+json" }
$body = @{
  ref = "master"
  inputs = @{
    build_id        = "1"                 # 任意标识，出现在 run 名称里
    ios_path        = "ios"
    scheme          = "Runner"
    use_signing     = $true               # 必须 true，否则出未签名包
    configuration   = "Release"
    flutter_version = "3.47.9"
    jdk_version     = "17"
    profile         = '{"name":"store","env":{},"distribution":"store"}'
    build_number    = "1"                 # 打进 CFBundleVersion，必须递增
  }
} | ConvertTo-Json -Depth 5

Invoke-RestMethod -Method Post `
  -Uri "https://api.github.com/repos/EtherealRay-groot/tag_app/actions/workflows/ios-build.yml/dispatches" `
  -Headers $h -Body $body -ContentType "application/json"
```

查状态：

```powershell
(Invoke-RestMethod "https://api.github.com/repos/EtherealRay-groot/tag_app/actions/runs?per_page=3" -Headers $h).workflow_runs |
  ForEach-Object { "{0} {1} {2} {3}" -f $_.id, $_.name, $_.status, $_.conclusion }
```

### 4. 取包

```powershell
.\scripts\get-ipa.ps1 -RunId <run-id>
# 输出：D:\Flutter\tag_app\dist\TagConfig-<run-id>.ipa
```

用脚本而不是 `builder` 的下载器：后者走 Go 的 DNS 解析，本机会报
`lookup productionresultssaNN.blob.core.windows.net: no such host`。

### 5. 上传前验收（没有 Mac 也能做）

```powershell
python -c @"
import zipfile, plistlib
z = zipfile.ZipFile(r'dist\TagConfig-<run-id>.ipa')
d = plistlib.loads(z.read('Payload/Runner.app/Info.plist'))
for k in ['CFBundleIdentifier','CFBundleVersion','CFBundleShortVersionString']:
    print(k, '=', d.get(k))
print('signed:', 'Payload/Runner.app/_CodeSignature/CodeResources' in z.namelist())
print('profile:', 'Payload/Runner.app/embedded.mobileprovision' in z.namelist())
"@
```

必须满足：`CFBundleIdentifier = com.kunlunlink.tagconfig`、版本号符合预期、签名与描述文件都在。

### 6. 上传并等处理

```powershell
D:\Flutter\tools\builder.exe ios upload --ipa dist\TagConfig-<run-id>.ipa --wait
```

期望 `delivery: COMPLETE` → `build: VALID`。`90725`（iOS 26.5 SDK）是可忽略的警告。

### 7. 加进 TestFlight 内测组

```powershell
D:\Flutter\tools\builder.exe ios submit --testflight --group "内部测试" --notes "本轮改动与验证点"
```

内部组**必须先有 build 才能邀请测试员**。

## Info.plist 必备项（已配置）

| 键 | 原因 |
|---|---|
| `NSBluetoothAlwaysUsageDescription` | iOS 13+ 蓝牙必需（`universal_ble`） |
| `NSBluetoothPeripheralUsageDescription` | 兼容旧系统 |
| `NSCameraUsageDescription` | 二维码扫码（`mobile_scanner`） |
| `ITSAppUsesNonExemptEncryption=false` | 自动回答出口合规，省一步 |

App 图标 `Icon-App-1024x1024@1x.png` 是 RGB 无 alpha（已核对），不会触发 `ITMS-90717`。
图标由 `assets/icon/app_icon_1024.png`（1024 满版母图）分发而来，换图标只需：

```powershell
# 1. 把新图放到 assets/icon/app_icon_source.png（可以是圆角展示图，脚本会重建成满版）
# 2. 生成方形满版 1024 母图（去掉白角/圆角，转 RGB）
python scripts\build_app_icon.py
# 3. 分发到 iOS 全部尺寸与 Android 各密度
python scripts\generate_app_icons.py
```

> 注意：App Store 图标必须是**满版、不透明、无自带圆角**的正方形。
> 带白底圆角的展示图直接上传会被拒，或装上手机后被 iOS 二次裁圆角露出白边。

## iOS 与 Android 的关键差异（已在本项目处理）

| 差异 | 处理位置 |
|---|---|
| **拿不到设备 MAC**，`deviceId` 是 CBPeripheral UUID | MAC 从广播 AD 0x16 字节 6-11 解析，见 `DeviceState.mac` / `displayAddress` |
| 列表筛选按 MAC 匹配 | 用 `displayAddress`，不能拿 UUID 去匹配 |
| 拿不到 Scan Response 里的名称 | `deviceNameFromAd` 从 AD 0x08/0x09 兜底 |
| **RSSI = 127 表示「不可用」** | `UniversalBleTransport._normalizeRssi`，见下 |
| MTU 由系统管理 | `universal_ble_transport.dart` |
| 连接只用不透明 `deviceId` | 禁止把 `deviceId` 当 MAC 解析 |

### RSSI 127 会冒出来一批假设备（已修）

Apple 文档明确写着：

> A value of 127 is reserved and indicates the RSSI was not available.
> （[CoreBluetooth didDiscover 参数说明](https://nordicsemi.github.io/IOS-CoreBluetooth-Mock/documentation/corebluetoothmock/cbmcentralmanagerdelegateproxy/centralmanager(_:diddiscover:advertisementdata:rssi:)/#1)）

`universal_ble` 原样透传这个值、不做任何处理（iOS 端是 `rssi: RSSI as? Int64`），于是：

- 列表里会时不时冒出 **127 dBm** 的设备；
- 127 是正数，**远高于任何 RSSI 阈值**，所以能绕过过滤进入列表；
- 这些包本身不可信，显示出来只会被误当成「很近的设备」。

修复分两层：

1. `UniversalBleTransport._normalizeRssi`：`null` 或**任何非负值**一律归一化为 `-127`（真实 2.4G 信号不可能为正 dBm；Android 偶尔也会给 0）。
2. `AppController._onScanResult`：`rssi >= 0` 的扫描结果直接丢弃，双保险。

### 0xFF 厂商数据在 iOS 上会丢吗？

**不会。** iOS 端从 `CBAdvertisementDataManufacturerDataKey` 取数据并完整传给 Dart：

```swift
if let msd = manufacturerData, msd.count > 2 {
  let companyIdentifier = msd.prefix(2).withUnsafeBytes { $0.load(as: UInt16.self) }
  ...
}
```

UUID / Major / Minor 只来自 0xFF 段（`parseSensorData` 的 `case 0xFF`），所以只要设备真的广播了 0xFF 就能解析出来。

需要注意的只有一点：**条件要求 `msd.count > 2`**，即厂商数据至少 3 字节（含 2 字节 Company ID）。BP2001 的 0xFF 段有 27 字节，不受影响。

如果 iOS 上确实看到 UUID/Major/Minor 全为空，先看「原始数据」里有没有 `1A FF ...` 段：
- **没有** → 设备/系统没给 0xFF，不是 App 的问题；
- **有但没解析** → 才是需要排查的 bug。

## 首次发布前还缺的东西（App Store 记录）

代码与签名已就绪，但 **App Store Connect 的 App 记录必须在浏览器里建**（API 建不了）：

1. App Store Connect → 我的 App → **+** → 新建 App
2. 套装 ID 选 `com.kunlunlink.tagconfig`（已在 `builder signing setup` 时注册成功）
3. 名称、SKU（建议 `tagconfig-ios-001`）、主语言按需填写

建好之后才能 `builder ios upload`，否则 App Store Connect 会报找不到对应 App。

## 排错速查

| 症状 | 先看 |
|---|---|
| CI 在 `flutter analyze` 失败 | 本地 `flutter analyze lib test` 复现，warning 也会失败 |
| 构建失败 | Actions run 的 `Build IPA` / `Install certificate and provisioning profile` 日志 |
| 上传后 FAILED | 90xxx 错误码，多为 Info.plist 用途文案 / 签名 / 版本号重复 |
| `ITMS-90189` | build number 重复，取 ASC 现有最大值 +1 |
| `no such host` / `TLS handshake timeout` | 本机 DNS 抖动，重试；取包用 `scripts/get-ipa.ps1` |
| `git push` 连接被重置 | 直接重试（本机多网卡 + VPN 的已知问题） |

## 已知限制

- Windows 不能本地编译或调试 iOS；TestFlight 包是 Release，没有 Dart 日志
- 崩溃报告只能在 App Store Connect / Xcode Organizer 看
- 真机 BLE 行为（扫描、连接、参数写入）只能装上手机验
