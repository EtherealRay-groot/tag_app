# 03 · UI 清单档案（Kotlin + Jetpack Compose → Dart/Flutter 1:1 复刻基准）

**路径约定**：正文所有 `文件:行` 中的 Kotlin 文件路径相对于
`app/src/main/java/com/tag/config/`（`ble/` 子目录单独写出），资源/清单文件写出完整相对路径（相对工程根）。

工程根：`D:\AndroidStudioProjects\Tag_Config_v1.0\`
Compose Material3（`androidx.compose.material3`）、单 Activity、无 Navigation 组件、无 ViewModel 以外的状态容器。

---

## 0. 应用骨架（决定所有页面的宿主）

| 事实 | 精确值 | 来源 |
|---|---|---|
| 单 Activity | `MainActivity : ComponentActivity`，`android:exported="true"`，LAUNCHER | `MainActivity.kt:17`、`app/src/main/AndroidManifest.xml:37-47` |
| 边到边 | `enableEdgeToEdge()` 在 `setContent` 之前调用，无参（默认 `SystemBarStyle.auto`） | `MainActivity.kt:25` |
| 根容器 | `Surface(fillMaxSize, color = MaterialTheme.colorScheme.background)` | `MainActivity.kt:29-32` |
| 页面切换 | `if (uiState.showDetailPage) DeviceDetailScreen(viewModel) else BleScannerScreen(viewModel)` —— **无 NavHost、无 AnimatedContent、无转场动画**，纯条件重组 | `MainActivity.kt:33-37` |
| 主题包装 | `TagConfigTheme { ... }`，不传 `darkTheme`/`dynamicColor`（走默认值 `isSystemInDarkTheme()` / `true`） | `MainActivity.kt:27`、`Theme.kt:37-41` |
| ViewModel 注入 | `by viewModels { BluetoothLeViewModelFactory(application) }` | `MainActivity.kt:19-21` |
| 状态源 | 唯一 `uiState: StateFlow<BleScannerUiState>`，`collectAsState()` | `MainActivity.kt:28`、`BleScannerScreen.kt:115`、`DeviceDetailScreen.kt:35` |
| Manifest 主题 | `@style/Theme.TagConfig` = `parent="android:Theme.Material.Light.NoActionBar"`，无任何 `<item>` 覆盖（无 statusBarColor / windowLightStatusBar 设置） | `app/src/main/AndroidManifest.xml:36`、`app/src/main/res/values/themes.xml:4` |
| Manifest 其它 | `allowBackup=true`、`supportsRtl=true`、`icon/roundIcon=@drawable/app`、`label=@string/app_name`；**无** `android:screenOrientation`、**无** `configChanges`、**无** `windowSoftInputMode` | `app/src/main/AndroidManifest.xml:28-48` |
| 应用名 | `app_name` = `Tag Config v1.0`（注意：TopAppBar 标题是 `Tag_Config_v1.0`，下划线，两者不同） | `app/src/main/res/values/strings.xml:2`、`BleScannerScreen.kt:204` |

---

## A. 主题（Color / Theme / Type）

### A.1 颜色常量（Color.kt，11 行全文）

| 名称 | 值 | 用途 | 来源 |
|---|---|---|---|
| `Purple80` | `Color(0xFFD0BCFF)` | 深色主题 primary | `ui/theme/Color.kt:5` |
| `PurpleGrey80` | `Color(0xFFCCC2DC)` | 深色主题 secondary | `ui/theme/Color.kt:6` |
| `Pink80` | `Color(0xFFEFB8C8)` | 深色主题 tertiary | `ui/theme/Color.kt:7` |
| `Purple40` | `Color(0xFF6650a4)` | 浅色主题 primary | `ui/theme/Color.kt:9` |
| `PurpleGrey40` | `Color(0xFF625b71)` | 浅色主题 secondary | `ui/theme/Color.kt:10` |
| `Pink40` | `Color(0xFF7D5260)` | 浅色主题 tertiary | `ui/theme/Color.kt:11` |

### A.2 ColorScheme 组装

- 深色：`darkColorScheme(primary = Purple80, secondary = PurpleGrey80, tertiary = Pink80)` —— **只覆盖 3 个角色，其余 30+ 角色取 M3 默认**。`Theme.kt:14-18`
- 浅色：`lightColorScheme(primary = Purple40, secondary = PurpleGrey40, tertiary = Pink40)`。`Theme.kt:20-24`
- `Theme.kt:25-33` 是一段**被注释掉的**参考块（`background = 0xFFFFFBFE`、`surface = 0xFFFFFBFE`、`onPrimary = White`、`onBackground = 0xFF1C1B1F`、`onSurface = 0xFF1C1B1F`），**未生效**，不要当成应用值。
- 结论：`background`/`surface`/`surfaceVariant`/`primaryContainer`/`error` 等全部是 Material3 基线值（Flutter 侧须用 `ColorScheme.light/dark` M3 基线对齐，而不是自己造色）。

### A.3 动态取色与深色模式策略

```kotlin
darkTheme: Boolean = isSystemInDarkTheme()
dynamicColor: Boolean = true
```
- 判定顺序：`dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S(31)` → `dynamicDarkColorScheme(context)` / `dynamicLightColorScheme(context)`；否则 `darkTheme ? DarkColorScheme : LightColorScheme`。`Theme.kt:43-51`
- **默认 `dynamicColor = true`**，即 Android 12+ 上 `Purple*` 常量**根本不会被使用**，实际取系统壁纸色。调用方 `MainActivity` 没有传参，所以这是线上真实行为。`Theme.kt:40`、`MainActivity.kt:27`
- 深色模式：无手动开关、无 `AppCompatDelegate` 调用，**纯跟随系统**。

### A.4 Typography（Type.kt）

源码只显式定义 **1 个** 层级：

```kotlin
bodyLarge = TextStyle(fontFamily = FontFamily.Default, fontWeight = FontWeight.Normal,
                      fontSize = 16.sp, lineHeight = 24.sp, letterSpacing = 0.5.sp)
```
`Type.kt:10-17`（其余 14 个层级未定义 → M3 基线；`Type.kt:18-33` 是注释掉的 `titleLarge`/`labelSmall` 示例，未生效）

| 层级 | fontSize | lineHeight | letterSpacing | weight | 来源 |
|---|---|---|---|---|---|
| displayLarge | 57 sp | 64 sp | -0.25 sp | Normal(400) | M3 基线（Type.kt 未覆盖） |
| displayMedium | 45 sp | 52 sp | 0 sp | Normal | M3 基线 |
| displaySmall | 36 sp | 44 sp | 0 sp | Normal | M3 基线 |
| headlineLarge | 32 sp | 40 sp | 0 sp | Normal | M3 基线 |
| headlineMedium | 28 sp | 36 sp | 0 sp | Normal | M3 基线 |
| headlineSmall | 24 sp | 32 sp | 0 sp | Normal | M3 基线 |
| titleLarge | 22 sp | 28 sp | 0 sp | Normal | M3 基线 |
| **titleMedium** | **16 sp** | **24 sp** | **0.15 sp** | **Medium(500)** | M3 基线（UI 高频使用） |
| titleSmall | 14 sp | 20 sp | 0.1 sp | Medium | M3 基线 |
| **bodyLarge** | **16 sp** | **24 sp** | **0.5 sp** | **Normal** | **Type.kt:11-17 显式** |
| bodyMedium | 14 sp | 20 sp | 0.25 sp | Normal | M3 基线 |
| **bodySmall** | **12 sp** | **16 sp** | **0.4 sp** | **Normal** | M3 基线（UI 最高频） |
| labelLarge | 14 sp | 20 sp | 0.1 sp | Medium | M3 基线 |
| labelMedium | 12 sp | 16 sp | 0.5 sp | Medium | M3 基线 |
| labelSmall | 11 sp | 16 sp | 0.5 sp | Medium | M3 基线 |

> 复刻要点：`bodyLarge` 的显式值与 M3 基线完全相同，因此**整套排版等于纯 M3 基线**；唯一“非基线”的排版是各处 `.copy(fontSize = ...)`：`19.sp`（扫描页标题）、`11.sp`（设备卡 value 列）。
> 字体族：`FontFamily.Default`（Android = Roboto）；等宽处使用 `FontFamily.Monospace`（`BleScannerScreen.kt:761,858,870-881`、`DeviceDetailScreen.kt:382`、`RecordDialog.kt:479-486`、`ParamDialog.kt:102`、`DeviceDetailScreen.kt:217`）。

### A.5 遗留 `colors.xml`（Compose 未引用）

`purple_200 #FFBB86FC`、`purple_500 #5A398A`、`purple_700 #FF3700B3`、`teal_200 #FF03DAC5`、`teal_700 #FF018786`、`black #FF000000`、`white #FFFFFFFF` ——`app/src/main/res/values/colors.xml:3-9`。`Theme.TagConfig` 没有任何 item 引用它们，属于模板残留，**Flutter 侧忽略**。

---

## B. 扫描页 `BleScannerScreen`

入口：`BleScannerScreen.kt:114`；状态全部来自 `uiState`（`BleScannerScreen.kt:115`）。

### B.1 布局树（精确嵌套）

```
Box(fillMaxSize)                                            BleScannerScreen.kt:193
├─ Scaffold                                                  :194
│  ├─ snackbarHost = SnackbarHost(snackbarHostState)          :195   ← state 创建后从未 showSnackbar，永久空
│  ├─ topBar = TopAppBar                                     :197-234
│  │  ├─ colors: container=primary, title/nav/action=onPrimary :198-203
│  │  ├─ title = Text("Tag_Config_v1.0", maxLines=1, softWrap=false,
│  │  │            titleMedium.copy(fontSize=19.sp))          :204
│  │  └─ actions:
│  │     ├─ IconButton(QrCodeScanner)                         :207-217
│  │     └─ if isScanning: IconButton(Stop) else IconButton(Refresh)  :218-232
│  └─ content Column(fillMaxSize + padding(innerPadding) + padding(horizontal=16.dp))  :237-242
│     └─ when {                                               :243
│        !bluetoothLeSupported   → DeviceStatusCard(BluetoothDisabled)       :245-251
│        !bluetoothEnabled       → DeviceStatusCard(BluetoothDisabled, Enable):254-271
│        !permissionGranted      → DeviceStatusCard(Bluetooth, Enable)       :274-283
│        else → 扫描主体                                       :286-521
│           ├─ errorMessage?.let { Text(error color, padding vertical 8.dp) } :297-303
│           ├─ Surface(筛选面板, surfaceVariant α0.4, shapes.small)          :306-466
│           │  ├─ Row(clickable 切换 showFilter, padding h12/v8)             :312-341
│           │  │  ├─ Icon(Search, 16.dp, onSurfaceVariant)
│           │  │  ├─ Text("筛选"/"Filter", labelMedium, weight 1f)
│           │  │  ├─ Text("N 个设备"/"N devices", labelSmall, onSurfaceVariant)
│           │  │  └─ Text("▲"/"▼", labelSmall)
│           │  └─ if showFilter:                             :342-464
│           │     ├─ Spacer(0.5.dp, outlineVariant)           :343
│           │     ├─ OutlinedTextField(MAC)                   :345-361
│           │     ├─ OutlinedTextField(Major)                 :363-380
│           │     ├─ OutlinedTextField(Minor)                 :382-399
│           │     └─ Row(RSSI 标签 48.dp + Canvas 高 32.dp)    :401-462
│           ├─ Spacer(6.dp)                                   :467
│           └─ if (isScanning && devices.isEmpty()) ScanningIndicator()      :469-470
│              else LazyColumn(weight 1f)                     :472-519
│                 ├─ items(connectedList) → BleDeviceItem(isConnected=true) + 0.5.dp 分隔线  :473-495
│                 └─ items(scannedList)   → BleDeviceItem(...)              + 0.5.dp 分隔线  :496-518
├─ PasswordDialog  if showPasswordDialog                      :527-533
├─ ParamDialog     if showParamDialog                         :536-552
├─ RecordDialog    始终调用（内部 !show 时 return）             :555-578
└─ QrScannerScreen  if showQrScanner（全屏覆盖，画在 Scaffold 之上）:582-598
```

**没有** BottomAppBar、**没有** FloatingActionButton、**没有** 底部主按钮、**没有** 分组标题（Connected / Scanned 两个列表在同一 `LazyColumn` 里直接顺序排列，无 header）。参考 `BleScannerScreen.kt:472-519`。

### B.2 组件 → 内容 → 交互 → 字符串

| 组件 | 内容（精确） | 交互 | 使用字符串 | 来源 |
|---|---|---|---|---|
| TopAppBar 标题 | `Tag_Config_v1.0`，titleMedium 19.sp，单行不换行 | 无 | 硬编码，无 i18n | `BleScannerScreen.kt:204` |
| 顶部动作 1 | `Icons.Default.QrCodeScanner` 图标 | 有 CAMERA 权限 → `showQrScanner = true`；否则 `cameraPermissionLauncher.launch(CAMERA)`；拒绝 → Toast | `扫描二维码`/`Scan QR`（contentDescription） | `:207-217`、`:172-184` |
| 顶部动作 2（未扫描） | `Icons.Default.Refresh` | `permissionGranted ? startScan() : permissionLauncher.launch(getRequiredPermissions())` | 无可见文字；contentDescription 硬编码 `"Start Scan"` | `:222-231` |
| 顶部动作 2（扫描中） | `Icons.Default.Stop` | `stopScan()` | contentDescription 硬编码 `"Stop Scan"` | `:218-221` |
| 状态卡：BLE 不支持 | 图标 `BluetoothDisabled` + 标题 + 说明，**无按钮** | 无 | 标题 `BLE Not Supported`、说明 `This device does not support Bluetooth Low Energy.`（**硬编码英文，不随语言切换**） | `:245-251`、`:249`、`:632-671` |
| 状态卡：蓝牙未开 | `BluetoothDisabled` + 标题 + 说明 + `Button("Enable")` | API≥31 → `startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))`；API≤30 → `enableBluetoothLauncher.launch(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE))` | `Bluetooth Disabled` / `Please enable Bluetooth to scan for devices.` / `Enable`（全硬编码英文） | `:254-271`、`:666` |
| 状态卡：权限被拒 | `Bluetooth` + 标题 + 说明 + `Button("Enable")` | `permissionLauncher.launch(BluetoothLeViewModel.getRequiredPermissions())` | `Permission Required` / `Please grant Bluetooth permissions to scan for devices.` / `Enable`（硬编码英文） | `:274-283` |
| 状态卡样式 | `Card(fillMaxWidth, padding vertical 16.dp)`；内部 `Column(padding 16.dp, 居中)`：Icon(bottom 8.dp) → 标题 titleMedium → Spacer 8.dp → 说明 bodyMedium → Spacer 16.dp → Button | — | — | `:638-670` |
| 错误文字 | `uiState.errorMessage` 非空时，error 色，`padding(vertical 8.dp)`，无背景 | 只读 | VM 产生：`Scan failed: $errorCode`（F.1）与 `连接失败，请重试`（F 表 #79） | `:297-303` |
| 筛选面板容器 | `Surface(fillMaxWidth, surfaceVariant.copy(alpha=0.4f), MaterialTheme.shapes.small)` | 整行可点：`showFilter = !showFilter` | — | `:306-316` |
| 筛选面板标题行 | Search 图标 16.dp → Spacer 8.dp → `筛选`/`Filter` labelMedium(weight 1f) → `"N " + "个设备"` labelSmall → Spacer 4.dp → 箭头 | 见上 | `筛选`/`Filter`；`个设备`/` devices` | `:319-340`、`:327,332` |
| 设备计数 N | `connectedList.size + scannedList.size`（**已过滤后的数量**） | — | — | `:332` |
| 折叠箭头 | `▲`（展开）/ `▼`（收起） | 同上 | 硬编码 | `:337-340` |
| MAC 筛选框 | `OutlinedTextField`，placeholder bodySmall，trailing Close 图标(16.dp) 仅非空时显示，singleLine，bodySmall | `onValueChange → setFilterText`；Clear → `setFilterText("")` | `筛选 MAC 地址`/`Filter MAC address`；`"Clear"` | `:345-361`、`:355` |
| Major 筛选框 | 同上，`keyboardType = Number` | `setMajorFilter` | `筛选 Major`/`Filter Major` | `:363-380` |
| Minor 筛选框 | 同上 | `setMinorFilter` | `筛选 Minor`/`Filter Minor` | `:382-399` |
| RSSI 滑块 | **自绘 Canvas，不是 Material Slider**：高 32.dp，左侧 Text 宽 48.dp 显示 `RSSI -NN`，轨道 padding 8.dp、线宽 2.dp（`outlineVariant`）、激活段 `primary α0.5`、圆点半径 5.dp（`primary`） | 仅水平拖动（`detectHorizontalDragGestures`，无点击、无涟漪）；拖动结束才 `setRssiFilter(sliderValue.toInt())` | `RSSI ${rssiLabel}` | `:401-462` |
| RSSI 值映射 | `sliderValue ∈ [0,60]`，`rssiLabel = -(sliderValue.toInt() + 40)` → 0 → `-40`，60 → `-100`；初值 `uiState.rssiFilter(默认 60)` | — | `RSSI -100`（默认态） | `:288-289`、`BluetoothLeViewModel.kt:71` |
| 筛选自动收起 | 开始扫描时 `showFilter = false` | `LaunchedEffect(uiState.isScanning)` | — | `:292-294` |
| 扫描中指示器 | 垂直居中 `CircularProgressIndicator()` + Spacer 16.dp + 文本 | 仅在 `isScanning && devices.isEmpty()` | 硬编码英文 `Scanning for BLE devices...`（**不本地化**） | `:469-470`、`:606-616` |
| 设备列表 | `LazyColumn(weight 1f)`；connected 在前（key `"conn_"+address`、contentType `"connected"`），scanned 在后（key `"scan_"+address`、contentType `"scanned"`）；每项后接 0.5.dp `outlineVariant` 分隔线 | 点击卡片 → `onDeviceSelected`（再点同一设备取消选中） | — | `:472-519`、`BluetoothLeViewModel.kt:591-595` |
| 空列表态 | 非扫描且无设备时：LazyColumn 为空 → **屏幕上只有筛选面板 + 6.dp spacer，没有任何“无设备”文案** | — | 无 | `:467-472` |
| 权限被拒再次请求 | 首次进入 `LaunchedEffect(Unit)` 自动弹权限系统框 | — | — | `:187-189` |

### B.3 设备卡 `BleDeviceItem`（展开前 / 展开后）

函数签名与默认值：`BleScannerScreen.kt:681-690`
`device, modifier = Modifier, isExpanded = false, onClick = {}, isConnected = false, isConnecting = false, isAuthenticated = false, onConnect = {}`
（`isAuthenticated` 传入但**函数体内未使用**）

**卡片容器**：`Card(fillMaxWidth, padding(horizontal 4.dp), clickable)`；`containerColor = if (isConnected || isExpanded) Color(0xFF81D4FA) else MaterialTheme.colorScheme.surface`。`BleScannerScreen.kt:699-710`
（注意：**选中展开的卡片和已连接卡片同色 `0xFF81D4FA` 浅蓝**，与主题无关的硬编码色）

**展开前可见内容**（2 行头部 + 5 行数据 + 1 行操作，共 8 行）：

| 行 | 左 | 右/后续 | 样式 | 来源 |
|---|---|---|---|---|
| 1 | `device.name ?: "Unknown Device"` | `${device.rssi} dBm` | 左 titleMedium；右 bodyMedium、`colorScheme.primary` | `:713-729` |
| 2 | `device.address` | `Δ${device.scanIntervalMs}ms`（**仅当 `scanIntervalMs > 0`**） | 均 bodySmall、`onSurfaceVariant`；`SpaceBetween` | `:731-749` |
| 3 | `"UUID: "` + `sensorData.uuidHex` | — | 标签 bodySmall(onSurfaceVariant)；值 bodySmall **fontSize 11.sp**、Monospace、onSurface；UUID 值单行 `maxLines=1`（超长截断） | `:759-762` |
| 4 | `"Major: "` + value（weight 1f） | `"Minor: "` + value（weight 1f） | 同上 | `:764-773` |
| 5 | `"Tx Pwr: "` + `"${txPowerLevel} dBm"` | `"Interval: "` + `intervalCodeToDisplay(intervalCode)` | 同上 | `:775-785` |
| 6 | `"Battery: " + "%.3f".format(battery / 1000f) + "V"` | — | 同上，单行 | `:788` |
| 7 | `"Move: "` + `运动中`/`静止` + `Icons.Filled.Info` 14.dp + 12.dp 间隔 + `"Btn: "` + `已拆卸`/`未拆卸` | — | Move 色：运动 `0xFFE65100` / 静止 `0xFF757575`；Btn 色：拆卸 `0xFFD32F2F` / 未拆卸 `0xFF757575`；Info 图标 tint `0xFF9E9E9E` | `:790-807` |
| 8 | 操作行（`padding bottom = if (isExpanded) 0.dp else 8.dp`） | 若 `isConnecting` → `CircularProgressIndicator(size 20.dp, strokeWidth 2.dp)`；否则若 `!isConnected` → `Button("连接"/"Connect", labelSmall)` → `onConnect()`；已连接则不渲染任何东西 | `:812-829` |

字符串：`Unknown Device`（硬编码）、`UUID: `、`Major: `、`Minor: `、`Tx Pwr: `、`Interval: `、`Battery: `、`Move: `、`Btn: `、`运动中`/`Moving`、`静止`/`Still`、`已拆卸`/`Detached`、`未拆卸`/`Attached`、`连接`/`Connect`。（`BleScannerScreen.kt:721,760,766,770,778,782,788,795,806,790,792,826`）
**没有 RSSI 信号强度图标、没有电池图标、没有连接状态图标**——所有指标都是纯文字（与“卡片带图标”的常见设想不同，必须按此复刻）。

**展开后追加**（`isExpanded == true`，`padding(start 16, end 16, bottom 16)`）：

1. `DividerText("原始数据"/"Raw Data")` —— `primary` 色 labelMedium，背景 `primaryContainer α0.3`，`shapes.small`，padding h8/v4。`BleScannerScreen.kt:854`、`:933-946`
2. 原始字节串：`scanRecordBytes` **去掉尾部 0x00**（`while (end > 0 && bytes[end-1] == 0.toByte()) end--`）后按 `"%02X"` 空格分隔；为空时显示 `(无数据)` / `(No data)`（带 ASCII 圆括号）。bodySmall、Monospace。`:834-861`
3. 若 `parseAdStructures` 结果非空：
   - `DividerText("AD Structures")`（硬编码，无 i18n）；`:865`
   - 1.dp `outline` 分隔线；表头 `Len`(weight 0.12f) / `Type`(0.25f) / `Value`(0.63f)，labelSmall、Monospace；再 1.dp `outline` 分隔线；`:868-874`
   - 每行：`"0x%02X".format(length)`、`"0x%02X".format(type)`、`value` 的 `%02X` 空格串（bodySmall、Monospace），行间 0.5.dp `outlineVariant` 分隔线，行 padding vertical 2.dp。`:876-884`

**Move 行 ℹ️ 说明弹窗**（`BleScannerScreen.kt:891-907`；`showMoveInfoDialog` 状态在 `:697`）：

| 项 | 值 |
|---|---|
| 触发 | 点击 `Move:` 后的 Info 图标（14.dp，tint `0xFF9E9E9E`） |
| 标题 | `运动状态` / `Move Status` |
| 正文 | `如果资产标签不带加速度传感器，则运动状态默认为"静止"，此值没有任何实际意义。` / `If the asset tag does not have an accelerometer, the Move status defaults to "Stationary" and this value has no practical meaning.` |
| 确认按钮 | `知道了` / `Got it` → `showMoveInfoDialog = false` |
| 取消按钮 | **无**（`dismissButton` 未提供） |
| 样式 | M3 `AlertDialog` 默认（见 C.0） |

### B.4 列表过滤逻辑（UI 可见效果）

- `filter = uiState.filterText.trim().replace(":", "").uppercase()`；匹配条件 `device.address.replace(":", "").contains(filter)`（大小写不敏感，因为两侧都去掉冒号且 filter 已大写，地址在扫描时为大写）。`BleScannerScreen.kt:143-145,152,164`
- `majorFilter`/`minorFilter`：`toIntOrNull()` 为 null 时不过滤；否则要求 `sensorData?.major/minor` 精确相等（`sensorData == null` 的设备会被过滤掉）。`:148-154,160-166`
- **RSSI 不参与列表过滤**（`rssiFilter` 只被 `setRssiFilter` 记录，UI 列表 filter 里没有它）——对比 `:146-169` 与 `BluetoothLeViewModel.kt:71`。
- connectedList = `address in connectedDevices`；scannedList = `address !in connectedDevices`。`:151,163`

---

## C. 弹窗总览（7 个业务弹窗 + 4 个日期/时刻选择窗口）

按 Compose 树的位置分类：3 个由 `uiState` 驱动的独立弹窗（Password / Param / Record）、2 个 RecordDialog 内的嵌套子弹窗（读取方式、时间范围）、1 个扫描页内联弹窗（Move 说明）、1 个详情页内联弹窗（字段编辑）；时间范围弹窗还会再叠 4 个 DatePicker/TimePicker 窗口。

### C.0 通用样式（全部弹窗共用 M3 默认值）

所有弹窗都是 `androidx.compose.material3.AlertDialog`，未传 `shape`/`containerColor`/`tonalElevation`/`properties`，因此：
- `shape = AlertDialogDefaults.shape` = **28 dp 圆角**（`RoundedCornerShape(28.dp)`）
- `containerColor = MaterialTheme.colorScheme.surfaceContainerHigh`（M3 1.2+ 默认）
- `tonalElevation = 6.dp`
- 宽度：`DialogProperties` 默认 `usePlatformDefaultWidth = true` → 宽度受限（≤ 560 dp，min 280 dp），非全屏
- `title` = titleLarge(22.sp)，`text` = bodyMedium(14.sp)
- 点击外部/返回键 → `onDismissRequest`
- 按钮区：`confirmButton` 在右，`dismissButton` 在左；`Button` 是 filled，`TextButton` 是文字

| # | 弹窗 | 定义位置 | 显示条件 | 关闭方式 |
|---|---|---|---|---|
| 1 | `PasswordDialog` | `PasswordDialog.kt:29-69` | `uiState.showPasswordDialog == true` | 验证按钮 / 取消 / 点外部 |
| 2 | `ParamDialog` | `ParamDialog.kt:41-229` | `uiState.showParamDialog == true` | 关闭按钮 / 点外部 |
| 3 | `RecordDialog` | `RecordDialog.kt:47-498` | `uiState.showRecordDialog == true`（`show=false` 时函数体 `return`，`:70`） | 关闭按钮 / 点外部 |
| 4 | 读取方式弹窗（嵌套在 RecordDialog 内） | `RecordDialog.kt:174-197` | 局部 `showReadOptions = true`（点“读取”） | 选一项 / 取消 |
| 5 | 时间范围弹窗（嵌套） | `RecordDialog.kt:342-397` | `pendingTimePick && records.isNotEmpty()` | 取消 / 确认 |
| 6 | 日期 / 时间选择器（嵌套，最多 4 个独立 window） | `RecordDialog.kt:214-241`（起始日）、`:244-275`（起始时刻）、`:278-305`（结束日）、`:308-339`（结束时刻） | 各局部布尔 | 下一步 / 取消 / 确认 |
| 7 | Move 状态说明（扫描页内联） | `BleScannerScreen.kt:891-907` | 局部 `showMoveInfoDialog` | 知道了 |
| 8 | 字段编辑弹窗（详情页内联） | `DeviceDetailScreen.kt:194-303` | 局部 `editingField != null` | 确认 / 取消 |

> #6 的 4 个窗口互相排斥（同一时刻最多显示 1 个），且它们与 #5 是父子叠加关系：#5 保持在下层，选择器关闭后回到 #5。

### C.1 PasswordDialog（`PasswordDialog.kt:29-69`）

| 项 | 精确值 | 来源 |
|---|---|---|
| 标题 | `密码验证` / `Password Verification` | `:37` |
| 输入框 | `OutlinedTextField`，label `请输入密码`/`Enter password`，`singleLine = true`，`PasswordVisualTransformation()`（圆点掩码），`KeyboardType.NumberPassword`（数字密码键盘） | `:48-55` |
| 错误行 | `errorMessage != null` 时，error 色 bodySmall 文本 + Spacer 8.dp，位于输入框**上方** | `:40-47` |
| 确认按钮 | `Button` 文本 `验证`/`Verify` → `onVerify(password)`；**始终 enabled**（无禁用条件） | `:58-62` |
| 取消按钮 | `TextButton` 文本 `取消`/`Cancel` → `onDismiss` | `:63-67` |
| 本地状态 | `var password by remember(errorMessage) { mutableStateOf("") }` → **每次 errorMessage 变化都会清空输入框** | `:34` |
| 校验（调用方 VM） | 长度 `< 4` → `passwordError = 密码至少4位/Password must be at least 4 characters`，不发包 | `ble/BluetoothLeViewModel.kt:907-910` |
| 其它校验 | 设备正在重连 → `设备重连中，请稍候…`；设备不在 connectedDevices → `设备已断开，请重新连接`；3 秒无响应 → `设备无响应，请重试` | `ble/BluetoothLeViewModel.kt:913-928` |
| 成功后关闭 | 由 VM 关闭：`onPwdResult(success)` → `showPasswordDialog = false, passwordError = null`，并 `authenticatedDevices += address`；400 ms 后 `navigateToDetail(address)` | `ble/BluetoothLeViewModel.kt:684-703` |
| 取消后果 | `dismissPasswordDialog()`：若该地址未认证 → **主动断开连接** | `ble/BluetoothLeViewModel.kt:896-903` |
| 触发时机 | 连接成功回调里自动置 `showPasswordDialog = true`（`connectToDevice` 之后） | `ble/BluetoothLeViewModel.kt:637-645` |

### C.2 ParamDialog（`ParamDialog.kt:41-229`）

标题：`设备参数` / `Device Parameters`（`:65`）。内容体 `Column(verticalScroll(rememberScrollState()))`（`:67`）。

| 顺序 | 字段 | 约束 / 交互 | 按钮 | 来源 |
|---|---|---|---|---|
| 0 | 结果行 `editResult` | 非空时 bodySmall；含 `❌` → error 色，否则 primary 色；下接 Spacer 8.dp | — | `:68-78` |
| 1 | 设备名称 | `OutlinedTextField`，`onValueChange = { if (it.length <= 10) deviceName = it }`（**硬截断 10 字符，超出输入被丢弃**），singleLine，label `设备名称（最长10字符）`/`Device Name (max 10 chars)` | `Button(写入名称/Write Name, labelSmall, fillMaxWidth, contentPadding h4/v0)`，`enabled = deviceName.isNotEmpty()` | `:80-93` |
| 2 | UUID | `OutlinedTextField`，无长度限制，singleLine，label `UUID（16字节HEX）`/`UUID (16 bytes HEX)`，textStyle bodySmall + Monospace | `Button(写入 UUID/Write UUID)`，`enabled = uuid.isNotEmpty()` | `:96-110` |
| 3 | Major + Minor | 两框并排 `Row(spacedBy 8.dp)`，各 `weight(1f)`；`onValueChange = { it.toIntOrNull()?.let { v -> if (v in 0..65535) major = v } }`（**非数字/越界直接忽略，输入框保留旧值**），`KeyboardType.Number`；label `Major`/`Minor` | `Button(写入 Major/Minor/Write Major/Minor)` → `onWriteMajor(major); onWriteMinor(minor)`；**无 enabled 条件** | `:112-136` |
| 4 | 广播间隔 | `ExposedDropdownMenuBox` + 只读 `OutlinedTextField`，label `广播间隔`/`Broadcast Interval`，`menuAnchor(PrimaryNotEditable)`，trailing 下拉箭头；选项 16 条（见下表）；显示按 `intervalCode` 查表，未命中显示 `""` | 选中即写回本地 `intervalCode` 并收起 | `:138-173` |
| 5 | 发射功率 | 同上，label `发射功率`/`Tx Power`；未命中显示 `"${txPower} dBm"`；选项 16 条（见下表） | 选中即写回 `txPower` | `:175-217` |
| 确认 | `Button(确认修改/Confirm)` → `onWriteAllParams(intervalCode, txPower)` → VM `writeAllParams`；**不关闭弹窗**（结果回显在顶部结果行） | | `:220-224` |
| 关闭 | `TextButton(关闭/Close)` → `onDismiss` = `dismissParamDialog()`（只置 false） | | `:225-227` |
| 初始值 | 来自 `uiState.currentIntervalCode`(默认 5)、`currentTxPower`(默认 4)、`currentDeviceName`("")、`currentUuid`("")、`currentMajor`(0)、`currentMinor`(0)，均为 `remember{}`，**只在打开时快照一次** | | `:56-61`、`ble/BluetoothLeViewModel.kt:90-95` |
| 校验（VM） | `intervalCode !in 1..16` → `editResult = Interval 编码 1-16` 并 return | | `ble/BluetoothLeViewModel.kt:967` |

**广播间隔选项（code → label，`ParamDialog.kt:139-143`）**：
`1→"100ms"`, `2→"200ms"`, `3→"300ms"`, `4→"400ms"`, `5→"500ms"`, `6→"600ms"`, `7→"700ms"`, `8→"800ms"`, `9→"900ms"`, `10→"1000ms"`, `11→"1500ms"`, `12→"2000ms"`, `13→"2500ms"`, `14→"3000ms"`, `15→"5000ms"`, `16→"10000ms"`（**数字与 ms 之间无空格**）

**发射功率选项（code(Int) → label，`ParamDialog.kt:176-187`；注意负值以字节形式书写，实际 Int 值见括号）**：
`0x7F(127)→"Auto (~0 dBm)"`, `0x09(9)→"+9.5 dBm"`, `0x08(8)→"+8.5 dBm"`, `0x07(7)→"+7.5 dBm"`, `0x06(6)→"+6.5 dBm"`, `0x05(5)→"+5.5 dBm"`, `0x04(4)→"+4.5 dBm"`, `0x03(3)→"+3.5 dBm"`, `0x02(2)→"+2.5 dBm"`, `0x01(1)→"+1.5 dBm"`, `0x00(0)→"0 dBm"`, `0xFF(-1)→"-0.5~-1 dBm"`, `0xFB(-5)→"-5 dBm"`, `0xF7(-9)→"-9 dBm"`, `0xEE(-18)→"-18 dBm"`, `0xD1(-47)→"-47 dBm"`

> ⚠ **可达性事实**：`showParamDialog` 只在 `showParamEditor(address)`（`ble/BluetoothLeViewModel.kt:944-957`）里被置 true，而全工程**没有任何调用点**调用 `showParamEditor`（全库检索仅命中定义）。即 ParamDialog 在当前版本**无法从 UI 打开**。复刻时应保留其完整规格，但需确认产品意图后再接线。

### C.3 RecordDialog（`RecordDialog.kt:47-498`）

标题 `温湿度记录` / `Temperature & Humidity Log`（`:74`）；`confirmButton = {}`（空，`:493`）；`dismissButton = TextButton(关闭/Close)`（`:494-496`）；正文 `Column(verticalScroll)`（`:76`）。

| 区块 | 内容 | 状态/禁用条件 | 来源 |
|---|---|---|---|
| 结果行 | `recordResult` 非空：bodySmall；含 `❌` → error 色，否则 primary；+ Spacer 8.dp | — | `:77-86` |
| 间隔标题 | `记录间隔:` / `Record Interval:`（bodyMedium，**冒号是 ASCII `:`**） | — | `:88` |
| 间隔按钮组 1 | 3 个等宽 `Button(weight 1f, contentPadding h4/v0)`：`3秒/3s`、`10秒/10s`、`30秒/30s` | `enabled = !isRecording`；配色：`isDevInterval && isRecording` → container+**disabledContainer 均为 error**；否则 `isSelected` → container primary；否则 container surfaceVariant / content onSurfaceVariant | `:90-120` |
| 间隔按钮组 2 | `1分钟/1min`、`5分钟/5min`、`10分钟/10min` | 同上 | `:122-152` |
| `isDevInterval` 定义 | `deviceInterval > 0 && deviceInterval == sec`（设备回报的实际间隔） | — | `:101,133` |
| 操作行 | 4 个等宽 Button：`开始/Start`(`enabled=!isRecording`)、`停止/Stop`(`enabled=isRecording`)、`读取/Read`(`enabled=!isRecording`，打开子弹窗)、`清空/Clear`(`enabled=!isRecording`) | 见左 | `:156-172` |
| 记录列表标题 | 有过滤时间 → `本段 `+N+` 条（最近10条）`；无过滤 → `共 `+N+` 条（最近10条）`；均为 `DividerText` 样式 | — | `:408-412` |
| 记录行 | 每行 `Column(background(bg), padding h8/v3)`：marker 行（可选，若 marker）→ `Row(SpaceBetween)`：`yyyy-MM-dd HH:mm:ss`(bodySmall Monospace)、`"%.2f%s".format(temp, sym)`、`"${humidity}%"`；取 `takeLast(10)`；`isSegmentStart` 之间插 24.dp 空隙 | — | `:435-489` |
| 斑马纹 | `i % 2 == 0 → surface`，否则 `surfaceVariant α0.3`；marker 行 `tertiaryContainer α0.4` | — | `:444-448` |
| 温度报警色 | 非 marker 且（`temp < alarmThresholdLow` 或 `temp > alarmThresholdHigh`，阈值 `String.toFloatOrNull()`）→ error 色；marker → `onTertiaryContainer`；否则 `onSurface` | — | `:453-461` |
| 温度单位 | `TemperatureUnit.CELSIUS("℃")` / `FAHRENHEIT("℉")`；华氏换算 `t * 9f / 5f + 32f` | — | `ble/BluetoothLeViewModel.kt:1479-1482`、`RecordDialog.kt:449-452` |
| Marker 判定 | `起始`：`temperature > 100f && humidity == 255`；`间隔`：`humidity == 0xEE`(238)；`结束`：`temperature < -100f && humidity == 0`；marker 文本 `[起始]`/`[间隔]`/`[结束]`，颜色分别为 primary / tertiary / error | — | `:418-434`、`:462-474` |
| 时间格式 | `SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault())`，`timeZone = TimeZone.getDefault()`；时间戳单位 **秒**（`* 1000` 转毫秒） | — | `:440-442` |

**嵌套弹窗 4：读取方式（`:174-197`）** 标题 `选择读取方式`/`Select Read Mode`；两个 `fillMaxWidth` Button：`所有记录`/`All Records` → `onReadAllRecords()`；`按时间读取`/`By Time` → `onReadAllRecordsForTime()`；两者都先 `showReadOptions = false`；`confirmButton = {}`；`dismissButton = TextButton(取消/Cancel)`；内容 `Column(horizontalAlignment = CenterHorizontally)` + 8.dp 间隔。

**嵌套弹窗 5：时间范围（`:342-397`）** 显示条件 `pendingTimePick && records.isNotEmpty()`（`:199`）。
- 标题 `选择时间范围`/`Select Time Range`
- `数据范围: <min> ~ <max>`（`数据范围`/`Data range` + `": "` + 完整 `yyyy-MM-dd HH:mm:ss`，bodySmall、onSurfaceVariant）
- `起始时间`/`Start Time`（labelMedium）→ Row：日期 TextButton（weight 1f，`yyyy-MM-dd`）+ 时刻 TextButton（`HH:mm:ss`）
- `结束时间`/`End Time` 同理
- `pickEndTime <= pickStartTime` → error 色 bodySmall `结束时间必须晚于起始时间`/`End time must be after start time`
- `确认`/`Confirm`：`enabled = pickEndTime > pickStartTime` → `onSelectTimeRange(start, end)`
- `取消`/`Cancel` → `onCancelTimePick`
- 默认 `pickStartTime = 数据最小时间戳`、`pickEndTime = 数据最大时间戳`（`:200-207`）

**嵌套弹窗 6：日期/时间选择**
- 日期：`DatePickerDialog` + `DatePicker(rememberDatePickerState(initialSelectedDateMillis = pick*1000))`，确认 `下一步`/`Next`：保留原小时/分钟，秒置 0，然后**自动立即打开时刻选择器**（`showStartTimePicker = true`）；取消 `取消`/`Cancel`。`:214-241`、`:278-305`
- 时刻：`Dialog` + `Surface(shape = MaterialTheme.shapes.extraLarge, tonalElevation = 6.dp)` + `Column(padding 24.dp)`：标题 `选择起始时间`/`Select Start Time`（或 `选择结束时间`/`Select End Time`，titleMedium）→ Spacer 16 → `TimePicker(is24Hour = true)` → Spacer 16 → Row(End)：`取消`/`Cancel` + 8.dp + `确认`/`OK`。`:244-275`、`:308-339`

> ⚠ **可达性事实**：`showRecordDialog` 只在 `showRecordDialog(address)`（`ble/BluetoothLeViewModel.kt:1168-1191`）中置 true，全工程**无调用点**。RecordDialog 同样无法从 UI 打开，但字段/文案/尺寸需完整保留。

### C.4 详情页字段编辑弹窗（`DeviceDetailScreen.kt:194-303`）

| 项 | 精确值 | 来源 |
|---|---|---|
| 显示条件 | 局部 `editingField != null`（取值：`设备名称` / `UUID Value` / `Major Value` / `Minor Value` / `Password`） | `:37`、`:101-165` |
| 标题 | 直接显示 `field` 原文（**中文/英文混排硬编码，不本地化**） | `:200` |
| 设备名称 | `OutlinedTextField`，`if (it.length <= 10)`，singleLine，label `设备名称（最长10字符）`/`Device Name (max 10 chars)` | `:203-210` |
| UUID Value | 无长度限制，singleLine，Monospace bodySmall，label `UUID（16字节HEX）`/`UUID (16 bytes HEX)` | `:211-219` |
| Major Value | 输入过滤 `it.filter { c -> c.isDigit() }` 并 `validationError = null`；label `Major (0~65535)`（硬编码）；下方错误文本（error 色 bodySmall，padding top 4.dp） | `:220-233` |
| Minor Value | 同上，label `Minor (0~65535)` | `:234-247` |
| Password | 若 `editResult` 含 `❌` 先显示 error 文本（bottom 8.dp）；输入框 `PasswordVisualTransformation`、`NumberPassword`、label `新密码（至少4位）`/`New Password (min 4 chars)` | `:248-268` |
| 确认 | `Button(确认/Confirm)`：名称/UUID/密码 → 直接调用对应 VM 方法后关窗；Major/Minor → 校验 `0..65535`，合法才写并关窗，非法保留弹窗并置 `validationError` = `Major 必须为 0~65535` / `Minor 必须为 0~65535` | `:271-298` |
| 取消 | `TextButton(取消/Cancel)` → `editingField = null` | `:299-301` |
| 密码校验（VM） | 长度 `< 4` → `editResult = 密码至少4位` 且 return（弹窗已关，错误显示在详情页顶部） | `ble/BluetoothLeViewModel.kt:932-936` |

---

## D. 详情页 `DeviceDetailScreen`

入口 `DeviceDetailScreen.kt:34`；`Scaffold`（无 snackbarHost、无 FAB）。`:61`

### D.1 布局树

```
Scaffold                                                     DeviceDetailScreen.kt:61
├─ topBar = TopAppBar                                        :63-75
│  ├─ colors: container=primary, title=onPrimary, nav=onPrimary（无 actionIconContentColor）:64-68
│  ├─ title  = Text("设备详情"/"Device Detail", maxLines=1, titleSmall)          :69
│  └─ navigationIcon = IconButton(36.dp box){ ArrowBack 20.dp } → viewModel.navigateBack()
│                     contentDescription = "返回"（硬编码中文）                    :70-74
└─ content Column(fillMaxSize + innerPadding + padding(8.dp) + verticalScroll)  :78-84
   ├─ editResult?.let { Text(labelSmall; 含 ❌ → error 否则 primary; padding bottom 4.dp) }  :85-93
   ├─ if (!detailParamsLoaded) LinearProgressIndicator(fillMaxWidth, height 3.dp) + Spacer 4.dp :95-98
   ├─ DetailRow("设备名称",    detailDeviceName, editable)                     :101
   ├─ DetailRow("MAC 地址",    detailDeviceMac)                // 不可编辑          :106
   ├─ DetailRow("UUID Value",  detailUuid, editable)                            :109
   ├─ DetailRow("Major Value", detailMajor.toString(), editable)                :114
   ├─ DetailRow("Minor Value", detailMinor.toString(), editable)                :119
   ├─ DetailRow("Transmitting Power", txPowerLabels[detailTxPower] ?: "${detailTxPower} dBm", editable) :124
   │   └─ if expandedTxPower → ScrollingOptionSelector(8 项)                    :127-133
   ├─ DetailRow("Broadcast Interval", intervalCodeToDisplay(detailInterval), editable) :136
   │   └─ if expandedInterval → ScrollingOptionSelector(16 项)                    :139-145
   ├─ DetailRow("Measure Power", "${detailMeasurePower} dBm", editable)         :148
   │   └─ if expandedMeasurePower → ScrollingOptionSelector(-100..-30, 71 项)    :151-159
   ├─ DetailRow("Password", currentPassword.ifEmpty { "********" }, editable)   :162
   ├─ Spacer 8.dp                                                              :167
   ├─ Button("解除报警"/"Clear Alarm")  containerColor = error, fillMaxWidth      :170-179
   ├─ Spacer 4.dp                                                              :181
   └─ Button("返回"/"Back")  fillMaxWidth                                        :183-189
```

**注意：详情页 9 个行标题全部是硬编码，其中 8 个为英文或中英混排（`MAC 地址`、`UUID Value`、`Major Value`、`Minor Value`、`Transmitting Power`、`Broadcast Interval`、`Measure Power`、`Password`），只有 `设备名称` 是纯中文，不随系统语言变化**（`:101-162`）。**页面上不显示 detailBattery / detailFirmware / detailMode**（这三项在 state 中存在，UI 未渲染）。

### D.2 `DetailRow`（详情页专用版本，`DeviceDetailScreen.kt:359-392`）

| 属性 | 值 |
|---|---|
| 容器 | `Card(fillMaxWidth, padding vertical 1.5.dp)`，`containerColor = surfaceVariant.copy(alpha = 0.5f)` |
| 内边距 | `Row(padding horizontal 8.dp, vertical 5.dp)`，垂直居中 |
| 标签列 | `Text` 宽 **100.dp**，labelSmall，`onSurfaceVariant` |
| 值列 | `Text` weight 1f，bodySmall，`FontFamily.Monospace`（**不省略、不换行限制**） |
| 编辑按钮 | 仅 `editable == true && onEdit != null`：`IconButton(size 28.dp)` 内 `Icon(Edit, 14.dp)`，contentDescription `"编辑"`（硬编码中文） |
| 点击行为 | **只有编辑图标可点**，整行不可点（`:386`） |

编辑方式：点击 ✏️ 图标 → 打开 C.4 的 AlertDialog；滚轮字段（Transmitting Power / Broadcast Interval / Measure Power）则切换 `expandedXxx` 布尔，在**行下方就地插入**滚轮，选中后立即写入并收起。

### D.3 `ScrollingOptionSelector` 规格（`DeviceDetailScreen.kt:308-356`）

| 规格项 | 精确值 | 来源 |
|---|---|---|
| 容器 | `Card(fillMaxWidth, padding(start 16.dp, end 8.dp, bottom 4.dp))` | `:318-322` |
| 高度 | `Box(Modifier.height(220.dp))` —— **固定 220 dp，不是按行数算** | `:323` |
| 可见项数 | 未设行高，行内容 = `padding(vertical 10.dp)` + bodySmall(12 sp / lineHeight 16 sp) ≈ **36 dp/行** → 220/36 ≈ **6.1 行**（首尾各半行）。**没有** `contentPadding`，所以滚动到顶/底不会留空位 | `:337-350`、`:323` |
| 行高 | 隐式：`Row(padding horizontal 12.dp, vertical 10.dp)`，随字号自适应（**不要硬编码 44 dp，那是未使用的 WheelPicker**） | `:337-338` |
| 渐变遮罩 | **无**（没有 `Brush.verticalGradient` 上下淡出、没有 blur）。视觉边界就是 Card 的裁剪 | `:318-355` |
| 吸附 | `flingBehavior = rememberSnapFlingBehavior(listState)`（M3 `SnapPosition.Center` 默认 → 吸附使目标项居中） | `:316` |
| 初始位置 | `rememberLazyListState(initialFirstVisibleItemIndex = options.indexOfFirst { it.first == currentCode }.coerceAtLeast(0))` —— **初始把已选项滚到列表顶部（不是居中）**，这是需要 1:1 保留的已知偏差 | `:313-315` |
| 项渲染 | `Surface(onClick = { onSelect(code) }, color = if (isSelected) primaryContainer else surfaceVariant α0.3)`；`Text(label, bodySmall, fontWeight = if (isSelected) Bold else Normal)`；选中项右侧追加 `Text("✓", primary, bodySmall)` | `:332-351` |
| 交互 | 点任意项 → `onSelect(code)` → `viewModel.writeXxx(code)` 并立即收起滚轮（`expandedXxx = false`） | `:131,143,157` |
| 选项集 | Transmitting Power：8 项 map；Broadcast Interval：16 项 map；Measure Power：`(-100..-30).map { it to "$it dBm" }`（71 项，步长 1） | `:46-59`、`:153` |

**Transmitting Power 标签表（`DeviceDetailScreen.kt:46-51`）**：
`1→"4 dBm"`, `2→"0 dBm"`, `3→"-4 dBm"`, `4→"-8 dBm"`, `5→"-12 dBm"`, `6→"-16 dBm"`, `7→"-20 dBm"`, `8→"-40 dBm"`

**Broadcast Interval 标签表（`DeviceDetailScreen.kt:52-59`）**：
`1→"100 ms"`, `2→"200 ms"`, `3→"300 ms"`, `4→"400 ms"`, `5→"500 ms"`, `6→"600 ms"`, `7→"700 ms"`, `8→"800 ms"`, `9→"900 ms"`, `10→"1 s"`, `11→"1.5 s"`, `12→"2 s"`, `13→"2.5 s"`, `14→"3 s"`, `15→"5 s"`, `16→"10 s"`（**数字与单位之间有空格**，与 ParamDialog 的 `"100ms"` 不同，必须区分）

**`WheelPicker`（`DeviceDetailScreen.kt:394-461`）是死代码**：全文件无调用点。规格备查：`itemHeight = 44.dp`、`visibleItems = 5`（总高 220 dp 恰好等于上面 Card 的高度，疑似早期版本）、中心高亮带 `primaryContainer α0.4` 高 44 dp、`contentPadding = vertical itemHeight*(5/2) = 110 dp`、无吸附 fling（靠 `LaunchedEffect` + `snapshotFlow` 取「越过半行则 +1」的中心项，`filter { !isScrollInProgress }` 后回调 `onSelected`）、无渐变遮罩。

### D.4 解除报警

| 项 | 值 | 来源 |
|---|---|---|
| 位置 | 9 个 `DetailRow` 之后、`Spacer(8.dp)` 之后，列表倒数第二个元素 | `:167-179` |
| 外观 | `Button(fillMaxWidth, contentPadding h8/v4)`，`colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error)`，文本 `解除报警`/`Clear Alarm`，labelSmall | `:170-179` |
| 点击 | `uiState.dialogDeviceAddress?.let { viewModel.unlockAlarm(it) }`（**地址为 null 时静默无操作**） | `:171` |
| 结果展示 | 不使用 Snackbar：`unlockAlarm` 同时写 `unlockResult` 与 `editResult`（`正在解除报警...` → `✅ 报警已解除` / `❌ 解除失败`；未连接 → `设备未连接`），详情页顶部 `editResult` 文本行显示（❌ → error 色，否则 primary） | `ble/BluetoothLeViewModel.kt:1339-1349,818-830`、`DeviceDetailScreen.kt:85-93` |
| 备用 | `uiState.unlockResult` 字段存在但**详情页/扫描页都没有渲染它**（扫描页 `snackbarHostState` 从未调用 `showSnackbar`） | `:191-195`、`ble/BluetoothLeViewModel.kt:138` |

### D.5 底部“返回”按钮

`Button(fillMaxWidth, contentPadding h8/v4)`，文本 `返回`/`Back`（labelSmall），`onClick = viewModel.navigateBack()`——与顶部返回箭头行为完全相同（`navigateBack` 会 **断开当前连接** 并置 `showDetailPage = false`、`editResult = null`）。`:183-189`、`ble/BluetoothLeViewModel.kt:1140-1146`

---

## E. 二维码扫描 `QrScannerScreen`

`QrScannerScreen.kt:82-372`；**不是 Dialog**，直接作为兄弟节点叠在 `Box` 顶层（`BleScannerScreen.kt:581-598`），注释明确说明“避免 CameraX 生命周期问题”。

### E.1 结构

```
Box(fillMaxSize)                                            QrScannerScreen.kt:226
├─ AndroidView { PreviewView }  fillMaxSize                 :99-194   ← CameraX 预览，铺满全屏
├─ Canvas(fillMaxSize) 遮罩+扫描框+扫描线                    :231-281
├─ Box(TopCenter, padding top 80.dp) 圆角提示条              :283-297
├─ Box(BottomCenter, padding bottom 120.dp) 提示文字         :300-311
├─ if (errorMessage != null) Box(Center, padding top 140.dp) :314-329
├─ IconButton(TopStart, padding 16.dp, size 44.dp)          :332-346
└─ IconButton(BottomCenter, padding bottom 60.dp, size 52.dp):349-370
```

### E.2 相机与识别（精确参数）

| 项 | 值 | 来源 |
|---|---|---|
| 预览 | `Preview.Builder().build()`，`surfaceProvider = PreviewView.surfaceProvider` | `:107-109` |
| 分析 | `ImageAnalysis.Builder().setTargetResolution(Size(1280, 720)).setBackpressureStrategy(STRATEGY_KEEP_ONLY_LATEST)` | `:110-113` |
| 分析线程 | `Executors.newSingleThreadExecutor()`，`onDispose` 时 `shutdownNow()` | `:95`、`:197-204` |
| 摄像头 | `CameraSelector.DEFAULT_BACK_CAMERA`，`provider.bindToLifecycle(lifecycleOwner, camera, preview, imageAnalysis)` | `:162-167` |
| 识别库 | ML Kit `BarcodeScanning.getClient()`，**全局单例**（`private val barcodeScanner`，文件级） | `:66` |
| 取结果 | `barcodes.firstOrNull()` 的 `rawValue`，`rawValue.trim()` | `:126-144` |
| 自动变焦 | 若 `boundingBox` 面积占画面比 `< 0.08f` 且 `zoomRatio < 4f` → `newZoom = (zoomRatio * 1.5f).coerceAtMost(4f)`，本轮不出结果（`return@addOnSuccessListener`）；即最多放大到 4× | `:131-142` |
| 防重复 | 命中后 `scanningEnabled.value = false`（校验失败则恢复 true） | `:143`、`:153` |
| 校验 | `isValidMac(text)`：去 `:` 与 `-` 后必须匹配 `^[0-9A-Fa-f]{12}$` | `:71-74`、`:146` |
| 失败提示 | `二维码内容不是有效的 MAC 地址` / `QR content is not a valid MAC address`，**2 秒自动消失** | `:149-152`、`:207-212` |
| 启动失败 | `无法启动摄像头` / `Failed to start camera`（catch 任意 Exception） | `:168-170` |
| 点击对焦 | `PreviewView.setOnTouchListener`，`ACTION_UP` 用 `SurfaceOrientedMeteringPointFactory(pv.width, pv.height)` 建点 → `FocusMeteringAction.Builder(point).build()` → `startFocusAndMetering` | `:174-190` |
| 闪光灯 | `torchOn = !torchOn` → `camera?.cameraControl?.enableTorch(torchOn)` | `:350-352` |

### E.3 叠加层视觉规格

| 元素 | 精确值 | 来源 |
|---|---|---|
| 遮罩 | 四块矩形，`Color.Black` α **0.7**，围绕正方形框（frame 外全遮，框内不加色） | `:231-244` |
| 扫描框尺寸 | `frameSize = 240.dp`，屏幕居中：`left=(w-240dp)/2`、`top=(h-240dp)/2` | `:232-234` |
| 四角角标 | 颜色 `Color(0xFFFFD700)` 金黄；`Stroke(width = 3.dp)`；每角两条 24.dp 边（`cl = 24.dp`），共 4 段 Path | `:246-262` |
| 扫描线 | 竖直位置 `top + offset*240dp`，`offset` 由 `rememberInfiniteTransition` 的 `animateFloat(0f→1f, tween(2000ms), RepeatMode.Restart)` 驱动（**每 2 秒从上到下循环，无回程**） | `:215-223`、`:265` |
| 扫描线光晕 | 高 `36.dp`，竖直渐变（`Brush.verticalGradient`）：`0.00 Transparent` → `0.44 #00E676 α0.15` → `0.47 α0.6` → `0.50 #00E676 全不透明` → `0.53 α0.6` → `0.56 α0.15` → `1.00 Transparent`；`glowTop` 被 clamp 在框内 | `:266-280` |
| 顶部提示 | 距顶 80.dp，`Color.Black α0.6` 背景、`RoundedCornerShape(20.dp)`、padding h20/v10；文本 `将二维码放入框内`/`Align QR code in frame`，`Color.White`，15.sp，Medium，居中 | `:283-297` |
| 底部提示 | 距底 120.dp；`点击画面自动对焦`/`Tap to focus`，`Color.White α0.7`，12.sp，居中 | `:300-311` |
| 错误条 | 居中 + `padding(top 140.dp)`，`Black α0.8`、`RoundedCornerShape(12.dp)`、padding h20/v12；文本金色 `0xFFFFD700`，14.sp | `:314-329` |
| 关闭按钮 | 左上，padding 16.dp，44.dp 圆形（`CircleShape`）`Black α0.5` 底，白色 `Close` 图标 24.dp，contentDescription `关闭`/`Close` | `:332-346` |
| 闪光灯按钮 | 底部居中，距底 60.dp，52.dp 圆形；开 = `#FFD700 α0.8` 底 + 黑色 `FlashOn`，关 = `Black α0.5` 底 + 白色 `FlashOff`；图标 26.dp，contentDescription `闪光灯`/`Flashlight` | `:349-370` |

### E.4 结果回填（关键链路）

1. `onQrScanned(mac)` → `viewModel.setFilterText(mac)` —— **结果填入「MAC 地址筛选框」**（`uiState.filterText`），不是任何详情/参数字段。`BleScannerScreen.kt:584-586`
2. 若当前未扫描 → `viewModel.startScan()`（自动开扫）。`:586-588`
3. `showQrScanner = false`（关闭全屏叠加层，不走 Dialog dismiss）。`:589`
4. Toast：`已扫描 MAC: $mac` / `MAC scanned: $mac`（`Toast.LENGTH_SHORT`）。`:590-594`
5. 因 `filter` 会被规范化（去冒号 + 大写）再 `contains` 匹配，带冒号的 MAC 也能命中。`:144`、`:152`

---

## F. `AppStrings.kt` 全文对照表

### F.0 机制（全文只有 8 行）

```kotlin
object AppStrings {
    private val isChinese: Boolean
        get() = java.util.Locale.getDefault().language == "zh"
    fun str(zh: String, en: String): String = if (isChinese) zh else en
}
```
`AppStrings.kt:1-8`

**这是全部逻辑**：没有资源文件、没有 `values-zh/`、没有 `stringResource`；判定依据是 **`Locale.getDefault().language == "zh"`**（`zh`、`zh-CN`、`zh-TW`、`zh-HK` 全部命中中文；其余语言一律英文）。翻译是**调用点内联**的，所以“全文对照表”= 全工程所有 `AppStrings.str(zh, en)` 调用点。下表已去重，`出现位置` 列出全部调用点。

统计：**118 条唯一 zh/en 对**（含 1 条带 `$mac` 插值的模板 #24，以及 4 条首尾带空格、用于字符串拼接的片段 #20/#61/#62/#63）。重复出现的中英对只占一行，全部调用点列在末列。

| # | 中文（逐字） | 英文（逐字） | 出现位置（文件:行） |
|---|---|---|---|
| 1 | `密码验证` | `Password Verification` | PasswordDialog.kt:37 |
| 2 | `请输入密码` | `Enter password` | PasswordDialog.kt:51 |
| 3 | `验证` | `Verify` | PasswordDialog.kt:60 |
| 4 | `取消` | `Cancel` | PasswordDialog.kt:65；DeviceDetailScreen.kt:300；RecordDialog.kt:194,236,260,300,324,395 |
| 5 | `设备参数` | `Device Parameters` | ParamDialog.kt:65 |
| 6 | `设备名称（最长10字符）` | `Device Name (max 10 chars)` | ParamDialog.kt:83；DeviceDetailScreen.kt:207 |
| 7 | `写入名称` | `Write Name` | ParamDialog.kt:93 |
| 8 | `UUID（16字节HEX）` | `UUID (16 bytes HEX)` | ParamDialog.kt:99；DeviceDetailScreen.kt:215 |
| 9 | `写入 UUID` | `Write UUID` | ParamDialog.kt:110 |
| 10 | `Major` | `Major` | ParamDialog.kt:117 |
| 11 | `Minor` | `Minor` | ParamDialog.kt:125 |
| 12 | `写入 Major/Minor` | `Write Major/Minor` | ParamDialog.kt:136 |
| 13 | `广播间隔` | `Broadcast Interval` | ParamDialog.kt:154 |
| 14 | `发射功率` | `Tx Power` | ParamDialog.kt:198 |
| 15 | `确认修改` | `Confirm` | ParamDialog.kt:222 |
| 16 | `关闭` | `Close` | ParamDialog.kt:226；RecordDialog.kt:495 |
| 17 | `需要摄像头权限来扫描二维码` | `Camera permission needed for QR scanning` | BleScannerScreen.kt:180 |
| 18 | `扫描二维码` | `Scan QR` | BleScannerScreen.kt:216 |
| 19 | `筛选` | `Filter` | BleScannerScreen.kt:327 |
| 20 | `个设备` | `␣devices`（**英文以空格开头**） | BleScannerScreen.kt:332 |
| 21 | `筛选 MAC 地址` | `Filter MAC address` | BleScannerScreen.kt:351 |
| 22 | `筛选 Major` | `Filter Major` | BleScannerScreen.kt:369 |
| 23 | `筛选 Minor` | `Filter Minor` | BleScannerScreen.kt:388 |
| 24 | `已扫描 MAC: %s` | `MAC scanned: %s` | BleScannerScreen.kt:592 |
| 25 | `运动中` | `Moving` | BleScannerScreen.kt:790 |
| 26 | `静止` | `Still` | BleScannerScreen.kt:790 |
| 27 | `已拆卸` | `Detached` | BleScannerScreen.kt:792 |
| 28 | `未拆卸` | `Attached` | BleScannerScreen.kt:792 |
| 29 | `运动状态说明` | `Move status info` | BleScannerScreen.kt:799 |
| 30 | `连接` | `Connect` | BleScannerScreen.kt:826 |
| 31 | `无数据` | `No data` | BleScannerScreen.kt:839（外层再包 `(` `)`） |
| 32 | `原始数据` | `Raw Data` | BleScannerScreen.kt:854 |
| 33 | `运动状态` | `Move Status` | BleScannerScreen.kt:894 |
| 34 | `如果资产标签不带加速度传感器，则运动状态默认为"静止"，此值没有任何实际意义。` | `If the asset tag does not have an accelerometer, the Move status defaults to "Stationary" and this value has no practical meaning.` | BleScannerScreen.kt:896-899 |
| 35 | `知道了` | `Got it` | BleScannerScreen.kt:903 |
| 36 | `温湿度记录` | `Temperature & Humidity Log` | RecordDialog.kt:74 |
| 37 | `记录间隔:` | `Record Interval:` | RecordDialog.kt:88 |
| 38 | `3秒` | `3s` | RecordDialog.kt:92 |
| 39 | `10秒` | `10s` | RecordDialog.kt:92 |
| 40 | `30秒` | `30s` | RecordDialog.kt:92 |
| 41 | `1分钟` | `1min` | RecordDialog.kt:124 |
| 42 | `5分钟` | `5min` | RecordDialog.kt:124 |
| 43 | `10分钟` | `10min` | RecordDialog.kt:124 |
| 44 | `开始` | `Start` | RecordDialog.kt:162 |
| 45 | `停止` | `Stop` | RecordDialog.kt:165 |
| 46 | `读取` | `Read` | RecordDialog.kt:168 |
| 47 | `清空` | `Clear` | RecordDialog.kt:171 |
| 48 | `选择读取方式` | `Select Read Mode` | RecordDialog.kt:177 |
| 49 | `所有记录` | `All Records` | RecordDialog.kt:184 |
| 50 | `按时间读取` | `By Time` | RecordDialog.kt:189 |
| 51 | `下一步` | `Next` | RecordDialog.kt:233,297 |
| 52 | `选择起始时间` | `Select Start Time` | RecordDialog.kt:255 |
| 53 | `确认` | `OK` | RecordDialog.kt:270,334 |
| 54 | `选择结束时间` | `Select End Time` | RecordDialog.kt:319 |
| 55 | `选择时间范围` | `Select Time Range` | RecordDialog.kt:344 |
| 56 | `数据范围` | `Data range` | RecordDialog.kt:348 |
| 57 | `起始时间` | `Start Time` | RecordDialog.kt:354 |
| 58 | `结束时间` | `End Time` | RecordDialog.kt:367 |
| 59 | `结束时间必须晚于起始时间` | `End time must be after start time` | RecordDialog.kt:381 |
| 60 | `确认` | `Confirm` | RecordDialog.kt:392；DeviceDetailScreen.kt:297 |
| 61 | `本段␣` | `This segment:␣`（**两者都以空格结尾**） | RecordDialog.kt:409 |
| 62 | `␣条（最近10条）` | `␣records (last 10)`（**两者都以空格开头**） | RecordDialog.kt:409,411 |
| 63 | `共␣` | `Total:␣` | RecordDialog.kt:411 |
| 64 | `起始` | `Start` | RecordDialog.kt:422,465 |
| 65 | `间隔` | `Interval` | RecordDialog.kt:425 |
| 66 | `结束` | `End` | RecordDialog.kt:428,466 |
| 67 | `设备详情` | `Device Detail` | DeviceDetailScreen.kt:69 |
| 68 | `解除报警` | `Clear Alarm` | DeviceDetailScreen.kt:178 |
| 69 | `返回` | `Back` | DeviceDetailScreen.kt:188 |
| 70 | `新密码（至少4位）` | `New Password (min 4 chars)` | DeviceDetailScreen.kt:262 |
| 71 | `Major 必须为 0~65535` | `Major must be 0~65535` | DeviceDetailScreen.kt:282 |
| 72 | `Minor 必须为 0~65535` | `Minor must be 0~65535` | DeviceDetailScreen.kt:291 |
| 73 | `二维码内容不是有效的 MAC 地址` | `QR content is not a valid MAC address` | QrScannerScreen.kt:149-152 |
| 74 | `无法启动摄像头` | `Failed to start camera` | QrScannerScreen.kt:169 |
| 75 | `将二维码放入框内` | `Align QR code in frame` | QrScannerScreen.kt:291 |
| 76 | `点击画面自动对焦` | `Tap to focus` | QrScannerScreen.kt:306 |
| 77 | `关闭` | `Close` | QrScannerScreen.kt:342 |
| 78 | `闪光灯` | `Flashlight` | QrScannerScreen.kt:366 |
| 79 | `连接失败，请重试` | `Connection failed, try again` | ble/BluetoothLeViewModel.kt:677 |
| 80 | `密码错误，请重试` | `Wrong password, try again` | ble/BluetoothLeViewModel.kt:696 |
| 81 | `密码修改成功` | `Password changed` | ble/BluetoothLeViewModel.kt:708 |
| 82 | `修改失败` | `Failed` | ble/BluetoothLeViewModel.kt:710 |
| 83 | `开始记录` | `Start recording` | ble/BluetoothLeViewModel.kt:722 |
| 84 | `停止记录` | `Stop recording` | ble/BluetoothLeViewModel.kt:723 |
| 85 | `数据已清空` | `Data cleared` | ble/BluetoothLeViewModel.kt:724 |
| 86 | `清除数据失败` | `Clear data failed` | ble/BluetoothLeViewModel.kt:725 |
| 87 | `设备没有数据` | `No data on device` | ble/BluetoothLeViewModel.kt:726 |
| 88 | `共` | `Total` | ble/BluetoothLeViewModel.kt:752 |
| 89 | `条` | `records` | ble/BluetoothLeViewModel.kt:752 |
| 90 | `修改成功` | `Modified successfully` | ble/BluetoothLeViewModel.kt:758 |
| 91 | `修改失败` | `Modification failed` | ble/BluetoothLeViewModel.kt:759 |
| 92 | `报警已解除` | `Alarm cleared` | ble/BluetoothLeViewModel.kt:822 |
| 93 | `解除失败` | `Unlock failed` | ble/BluetoothLeViewModel.kt:827 |
| 94 | `密码至少4位` | `Password must be at least 4 characters` | ble/BluetoothLeViewModel.kt:908,934 |
| 95 | `设备重连中，请稍候…` | `Device reconnecting, please wait...` | ble/BluetoothLeViewModel.kt:914 |
| 96 | `设备已断开，请重新连接` | `Device disconnected, please reconnect` | ble/BluetoothLeViewModel.kt:919 |
| 97 | `设备无响应，请重试` | `No response, try again` | ble/BluetoothLeViewModel.kt:926 |
| 98 | `正在修改密码...` | `Changing password...` | ble/BluetoothLeViewModel.kt:939 |
| 99 | `Interval 编码 1-16` | `Interval code 1-16` | ble/BluetoothLeViewModel.kt:967 |
| 100 | `正在写入...` | `Writing...` | ble/BluetoothLeViewModel.kt:969 |
| 101 | `正在写入设备名称...` | `Writing device name...` | ble/BluetoothLeViewModel.kt:981 |
| 102 | `正在写入 UUID...` | `Writing UUID...` | ble/BluetoothLeViewModel.kt:992 |
| 103 | `正在写入 Major...` | `Writing Major...` | ble/BluetoothLeViewModel.kt:1003 |
| 104 | `正在写入 Minor...` | `Writing Minor...` | ble/BluetoothLeViewModel.kt:1014 |
| 105 | `正在写入发射功率...` | `Writing Tx Power...` | ble/BluetoothLeViewModel.kt:1025 |
| 106 | `正在写入广播间隔...` | `Writing Interval...` | ble/BluetoothLeViewModel.kt:1042 |
| 107 | `正在写入参考功率...` | `Writing measure power...` | ble/BluetoothLeViewModel.kt:1059 |
| 108 | `正在切换模式...` | `Switching mode...` | ble/BluetoothLeViewModel.kt:1078 |
| 109 | `正在开始记录...` | `Starting recording...` | ble/BluetoothLeViewModel.kt:1205 |
| 110 | `正在读取最近10条记录...` | `Reading last 10 records...` | ble/BluetoothLeViewModel.kt:1212 |
| 111 | `正在读取所有记录...` | `Reading all records...` | ble/BluetoothLeViewModel.kt:1220 |
| 112 | `正在读取记录...` | `Reading records...` | ble/BluetoothLeViewModel.kt:1230 |
| 113 | `正在读取...` | `Reading...` | ble/BluetoothLeViewModel.kt:1257 |
| 114 | `正在按时间段读取...` | `Reading by time range...` | ble/BluetoothLeViewModel.kt:1290 |
| 115 | `正在清除设备数据...` | `Clearing device data...` | ble/BluetoothLeViewModel.kt:1317 |
| 116 | `正在停止记录...` | `Stopping recording...` | ble/BluetoothLeViewModel.kt:1334 |
| 117 | `设备未连接` | `Device not connected` | ble/BluetoothLeViewModel.kt:1341 |
| 118 | `正在解除报警...` | `Clearing alarm...` | ble/BluetoothLeViewModel.kt:1344 |

> 上表共 **118 行**（`␣` 表示该处有一个 U+0020 空格，必须逐字保留，否则中英切换后拼接出的文字会粘连）。
> 去重说明：同一 zh/en 对只占一行，重复出现全部列在「出现位置」；`取消/Cancel`、`关闭/Close`、`确认/Confirm`、`确认/OK`、`设备名称（最长10字符）`、`UUID（16字节HEX）` 均为一行多址。

### F.1 未本地化的硬编码字符串（Flutter 侧必须决定是否补 i18n；1:1 复刻则保持原样）

| 文本 | 位置 |
|---|---|
| `Tag_Config_v1.0`（TopAppBar 标题） | BleScannerScreen.kt:204 |
| `Scanning for BLE devices...` | BleScannerScreen.kt:614 |
| `BLE Not Supported` / `This device does not support Bluetooth Low Energy.` | BleScannerScreen.kt:248-249 |
| `Bluetooth Disabled` / `Please enable Bluetooth to scan for devices.` | BleScannerScreen.kt:257-258 |
| `Permission Required` / `Please grant Bluetooth permissions to scan for devices.` | BleScannerScreen.kt:277-278 |
| `Enable`（状态卡按钮） | BleScannerScreen.kt:666 |
| `Start Scan` / `Stop Scan`（contentDescription） | BleScannerScreen.kt:220,230 |
| `Clear`（筛选框清除图标 contentDescription） | BleScannerScreen.kt:355,373,392 |
| `Unknown Device` | BleScannerScreen.kt:721 |
| `AD Structures` / `Len` / `Type` / `Value` | BleScannerScreen.kt:865,870-872 |
| `UUID: ` / `Major: ` / `Minor: ` / `Tx Pwr: ` / `Interval: ` / `Battery: ` / `Move: ` / `Btn: ` | BleScannerScreen.kt:760,766,770,778,782,788,795,806 |
| `设备名称` / `MAC 地址` / `UUID Value` / `Major Value` / `Minor Value` / `Transmitting Power` / `Broadcast Interval` / `Measure Power` / `Password`（详情页行标题） | DeviceDetailScreen.kt:101-162 |
| `Major (0~65535)` / `Minor (0~65535)` | DeviceDetailScreen.kt:225,239 |
| `返回`（返回箭头 contentDescription） | DeviceDetailScreen.kt:72 |
| `编辑`（编辑图标 contentDescription） | DeviceDetailScreen.kt:387 |
| `********`（密码占位） | DeviceDetailScreen.kt:162 |
| `Error` 类：`Scan failed: $errorCode` | ble/BluetoothLeViewModel.kt:586 |
| `Auto (~0 dBm)` / `+9.5 dBm` … `-47 dBm`（16 个功率标签） | ParamDialog.kt:177-186 |
| `100ms` … `10000ms`（16 个间隔标签） | ParamDialog.kt:140-142 |
| `4 dBm` … `-40 dBm`（8 个功率标签） | DeviceDetailScreen.kt:48-49 |
| `100 ms` … `10 s`（16 个间隔标签） | DeviceDetailScreen.kt:54-57 |
| `-100 dBm` … `-30 dBm`（71 个 Measure Power 标签） | DeviceDetailScreen.kt:153 |
| `100 ms`…`10 s`（广播包解析用的 `intervalCodeToDisplay`） | ble/BluetoothLeViewModel.kt:1429-1441 |
| `Δ{ms}ms`、`{rssi} dBm` | BleScannerScreen.kt:744,725 |

---

## G. 交互细节

### G.1 返回键

- **全工程没有 `BackHandler`、没有 `onBackPressed` 覆盖、没有 `OnBackPressedDispatcher`**（检索 0 命中）。因此：
  - 扫描页：系统返回键 → **直接退出 Activity**（不是停止扫描）。
  - 详情页：系统返回键 → **同样直接退出 Activity**，且**不会调用 `navigateBack()`**，即**不会断开 BLE 连接**（连接随进程存活，`onCleared` 时才释放）。
  - 任何弹窗打开时：M3 `AlertDialog` 自带 `DialogProperties(dismissOnBackPress = true)` → 返回键触发 `onDismissRequest`（等价于各自 `onDismiss` 路径：`PasswordDialog → dismissPasswordDialog()` 会**断开未认证设备**；`ParamDialog/RecordDialog` 只置 false）。
  - 二维码页：它只是同层 `Box` 子节点，不是 Dialog，**返回键不会关闭它而是退出 Activity**（`QrScannerScreen` 无 BackHandler）；关闭只能点左上 ✕。
- 唯一“返回”入口是 UI 上的两个按钮：顶栏箭头（`DeviceDetailScreen.kt:71`）与底部 `返回/Back`（`:184`），二者都走 `navigateBack()` → 断开连接 + 回扫描页。
- Flutter 复刻建议：用单一 `PopScope`/路由栈时要注意，1:1 行为 = **详情页与 QR 页都不拦截系统返回**。

### G.2 页面切换动画

- 无。`MainActivity.kt:33-37` 的 `if/else` 直接替换 Composable，**没有 `AnimatedContent`、`AnimatedVisibility`、`Crossfade`、导航转场**。Flutter 侧若要 1:1：`showDetailPage` 切换应零动画（不要用 `MaterialPageRoute` 的默认 300 ms 过渡，除非接受差异）。
- 进入详情页的时机是「密码验证通过后延迟 400 ms」（`ble/BluetoothLeViewModel.kt:699-701`），这 400 ms 内仍停留在扫描页（密码弹窗已关）。这是唯一的“隐性转场延迟”。
- 弹窗出现/消失用 M3 默认（AlertDialog 自带 fade+scale）。

### G.3 edge-to-edge / 状态栏 / 导航栏

- `enableEdgeToEdge()`（`MainActivity.kt:25`，无参）：状态栏与导航栏**透明**，内容延伸到系统栏下方；系统栏图标明暗由调用默认策略 `SystemBarStyle.auto(TRANSPARENT, TRANSPARENT)` 决定（跟随系统深色模式），应用代码**没有**设置 `WindowCompat.setDecorFitsSystemWindows`、没有 `statusBarColor`、没有 `WindowInsetsControllerCompat`。
- 内容避让完全靠 Compose：
  - 扫描页 `Column.padding(innerPadding)`（`BleScannerScreen.kt:240`）——`Scaffold` 的 `innerPadding` 含 `TopAppBar` 高度 + 状态栏 inset。
  - `TopAppBar` 未传 `windowInsets` → 使用 `TopAppBarDefaults.windowInsets`（含 statusBars），因此 **primary 色背景会一直画到屏幕最顶端、覆盖状态栏区域**，其上的时间/电量图标为系统自动明暗（浅色主题下 = 深色图标压在 purple primary 上）。
  - 详情页 `Column.padding(innerPadding)`（`DeviceDetailScreen.kt:82`）。
  - 二维码页 `Box(fillMaxSize)` **不避让**任何系统栏（`:227`），因此关闭按钮距顶只有 16.dp，在刘海屏/状态栏下可能被压；顶部提示条距顶 80.dp 是有意避开状态栏。
- 导航栏（gesture bar）：内容延伸到导航栏；`LazyColumn` 底部无额外 `contentPadding`，最后一项可能贴住导航栏（`BleScannerScreen.kt:472`）。
- 键盘：Manifest 无 `windowSoftInputMode`；`ParamDialog`/`RecordDialog` 的正文是 `verticalScroll`，键盘弹出时依赖 `Dialog` 默认 `decorFitsSystemWindows` 行为（无 `imePadding`）。

### G.4 其它交互事实

| 项 | 事实 | 来源 |
|---|---|---|
| 选中设备 | 点卡片切换 `selectedDevice`（再点取消）；`isExpanded` 只取决于 `selectedDevice?.address == device.address` | `BleScannerScreen.kt:481,504`、`ble/BluetoothLeViewModel.kt:591-595` |
| 选中与展开耦合 | 展开详情与“选中”是同一状态，**同时只能展开一个设备** | 同上 |
| 连接 | 卡片内 `Button(连接)` → `connectToDevice`；成功后**自动弹密码框**；密码正确 → 详情页；密码取消 → 断开 | `BleScannerScreen.kt:486`、`ble/BluetoothLeViewModel.kt:600-607,637-645` |
| 连接重试 | `MAX_CONNECTION_RETRIES = 3`（`:394`）→ 初次 + 3 次重试 = **最多 4 次尝试**；`autoConnect = (attempt % 2 == 0)`，即第 1/3 次 `false`（直连）、第 2/4 次 `true`（后台）；首次重试延迟 1000 ms，其后均 2000 ms；4 次全败 → 清空连接态并置 `errorMessage = 连接失败，请重试` | `ble/BluetoothLeViewModel.kt:610-680,619-620,659` |
| 扫描超时 | `SCAN_PERIOD = 300000`（5 分钟）自动停止 | `ble/BluetoothLeViewModel.kt:154` |
| Toast | 仅 2 处：摄像头权限被拒、二维码扫描成功 | `BleScannerScreen.kt:178-182,590-594` |
| 权限请求时机 | 首帧 `LaunchedEffect(Unit)` 立即请求（无解释性引导页） | `BleScannerScreen.kt:187-189` |
| 无障碍 | 大量 `contentDescription = null`（筛选 Search 图标、状态卡图标）；关键操作有描述但部分为硬编码英文 | `BleScannerScreen.kt:321,651` |
| 状态恢复 | 无 `rememberSaveable`；旋转屏幕会重建 UI 局部状态（展开筛选、滚轮展开、`editingField`、密码输入全部丢失），VM 状态保留 | 全文检索：仅 `remember`/`mutableStateOf` |

---

## H. 复刻风险清单（按影响排序）

1. **`ParamDialog` 与 `RecordDialog` 无法从 UI 打开**：`showParamEditor` / `showRecordDialog(address)` / `showPasswordDialog()` 三个 public 方法全工程零调用（`ble/BluetoothLeViewModel.kt:892,944,1168`）。复刻时若照搬 UI 会得到两个“永不可见”的弹窗；需与产品确认是否补入口（例如详情页加按钮）。
2. **`WheelPicker`（`DeviceDetailScreen.kt:395-461`）是死代码**，真正生效的是 `ScrollingOptionSelector`（`:308-356`）。两者行高/可见项数/吸附策略完全不同，**不要实现错**。
3. `BleScannerScreen` 内的 `DetailRow`（`:912-930`）与 `bytesToHexString`（`:957-961`）同样是死代码；`snackbarHostState` 永不展示。
4. **中文标签硬编码**：详情页 9 行标题、状态卡 3 段文案、`Scanning for BLE devices...` 等切到英文环境仍是原样（见 F.1）。1:1 复刻需保留这一“缺陷”。
5. `rssiFilter` **不影响列表**，只驱动自绘滑块与 `RSSI -NN` 文本；Interval 存在两套写法不一致的标签（ParamDialog `"100ms"` vs 详情页 `"100 ms"`）。
6. 选中/已连接卡片同为 `0xFF81D4FA`，视觉上无法区分“已连接”与“仅展开”；**未连接且未展开时无任何状态角标**。
7. 空列表无空态文案；非扫描态也不提示“点击右上角开始扫描”。
8. `ScrollingOptionSelector` 初始把已选项放在顶部（非居中），且首/末项无法滚动到视口中心（无 contentPadding）——与 `WheelPicker` 的中心带设计不同。
9. 系统返回键不拦截：详情页退出即杀进程且不断连；QR 页返回键直接退出应用。
10. `PasswordDialog` 的输入框在每次 `passwordError` 变化时被清空（`remember(errorMessage)`），错误文案会“吃掉”用户已输入的密码。
