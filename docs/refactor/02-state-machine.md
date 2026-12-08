# 02 状态机与业务流程档案（Tag_Config_v1.0 → Flutter 1:1 复刻）

## 0. 取证范围与引用约定

**引用基准**：`BASE = app/src/main/java/com/tag/config/`（原工程根目录 `D:\AndroidStudioProjects\Tag_Config_v1.0`）。本文所有标注均为 `BASE 相对路径:行号`，例如 `ble/BluetoothLeViewModel.kt:154`。

**两个高频文件的简写（全文统一）**：
- `VM:N` / 省略文件名的 `…:N` —— 一律指 `ble/BluetoothLeViewModel.kt`
- `CM:N` —— 一律指 `ble/BluetoothLeConnectionManager.kt`

其它文件（`BleScannerScreen.kt`、`DeviceDetailScreen.kt`、`RecordDialog.kt`、`ParamDialog.kt`、`PasswordDialog.kt`、`MainActivity.kt`、`AppStrings.kt`）在 `BASE` 下无同名冲突，直接写文件名。

**已全文逐行读完的文件**（read 工具，含总行数）：

| 文件（BASE 相对） | 总行数 | 用途 |
|---|---|---|
| `ble/BluetoothLeViewModel.kt` | 1482 | 主状态机、全部业务动作 |
| `BluetoothLeViewModelFactory.kt` | 16 | ViewModel 构造 |
| `MainActivity.kt` | 42 | 页面路由 |
| `ble/BluetoothLeConnectionManager.kt` | 690 | 协议字面量、GATT 时序（UUID/字节/超时来源） |
| `AppStrings.kt` | 8 | 中英双语取值规则 |
| `PasswordDialog.kt` | 69 | 密码框 UI |
| `BleScannerScreen.kt` | 962 | 扫描页 UI 表现 |
| `DeviceDetailScreen.kt` | 461 | 详情页 UI 表现 |
| `RecordDialog.kt` | 514 | 记录弹窗 UI 表现 |

**双语规则**：所有面向用户字符串都走 `AppStrings.str(zh, en)`，取 `Locale.getDefault().language == "zh"` 决定中文（`AppStrings.kt:4-7`）。下文以 `中 / 英` 形式记录原文。

**路由规则**：只有一个 `Boolean` 决定两页，无导航栈：`uiState.showDetailPage` 为真渲染 `DeviceDetailScreen`，否则 `BleScannerScreen`（`MainActivity.kt:33-37`）。`ViewModel` 由 `BluetoothLeViewModelFactory` 以 `applicationContext` 构造（`BluetoothLeViewModelFactory.kt:11-12`），无 SavedStateHandle，进程死亡即丢全部状态。

---

## A. 数据类全字段

### A1. `BleDevice`（`ble/BluetoothLeViewModel.kt:29-63`）

| 字段 | 类型 | 默认值 | 含义 |
|---|---|---|---|
| `name` | `String?` | 无默认（必填） | 设备名，扫描回调中保证非空（见 C） |
| `address` | `String` | 必填 | MAC 地址，同时是 `scannedDevices` 的 Map key（`…:397`）与所有 `Set<String>` 状态的元素 |
| `rssi` | `Int` | 必填 | 本次广播的 RSSI（dBm，负值），用于阈值过滤 |
| `timestamp` | `Long` | 必填 | `System.currentTimeMillis()`，本包到达时刻 |
| `scanIntervalMs` | `Long` | `0` | 与上一包的间隔毫秒：`nowMillis - prevDevice.timestamp`，首包为 `0`（`…:560-562`） |
| `scanRecordBytes` | `ByteArray?` | `null` | 原始广播字节 `result.scanRecord?.bytes` |
| `sensorData` | `SensorData?` | `null` | 扫描回调内**一次性**解析结果，避免筛选时重复解析（`…:571`） |
| `deviceType` | `Int` | `BluetoothDevice.DEVICE_TYPE_LE`（`=2`） | `API>=18` 取 `device.type`，否则常量 LE（`…:572`） |
| `isLegacy` | `Boolean` | `true` | `API>=26` 取 `result.isLegacy`，否则 `true`（`…:573`） |

**复刻硬约束（equals 语义被手写，与 data class 默认不同）**：`equals` 只比较 `name / address / rssi / timestamp / scanRecordBytes(内容) `，**故意不比较** `scanIntervalMs`、`sensorData`、`deviceType`、`isLegacy`（`…:40-53`）；`hashCode` 同样只用 `name / address / rssi / timestamp / scanRecordBytes`（`…:55-62`）。Dart 侧如需等式语义必须手写，且不能把 `sensorData` 纳入相等性——否则每包都是新对象。

### A2. `SensorData`（`ble/BluetoothLeViewModel.kt:1407-1449`）

| 字段 | 类型 | 默认值 | 含义 / 提取偏移 |
|---|---|---|---|
| `intervalCode` | `Int` | `5` | 广播间隔码，单位 100ms，取 AD 0x16 的服务数据 `d[4]`（`…:342`） |
| `txPowerLevel` | `Int` | `0` | 发射功率 dBm；优先 `d[5]`（非 0 时），否则 AD 0x0A 的 `value[0]`（`…:344,352,313`） |
| `macAddress` | `String` | `""` | 12 位大写无分隔 HEX，由 `d[6..11]` 拼接（`…:345-346`） |
| `battery` | `Int` | `0` | 电池电压 **mV**（大端 `d[2]<<8|d[3]`，例 `0x0BD9`=3033mV）（`…:341,340`） |
| `uuidHex` | `String` | `""` | iBeacon UUID，取厂商数据 AD 0xFF 的 `v[4..19]` 共 16 字节转 HEX（`…:317-318`） |
| `major` | `Int` | `0` | `v[20]<<8|v[21]`（大端）（`…:319`） |
| `minor` | `Int` | `0` | `v[22]<<8|v[23]`（大端）（`…:320`） |
| `isMoving` | `Boolean` | `false` | iBeacon 第 24 字节（RSSI@1m 位）bit1：`(statusByte and 0x02) != 0`（`…:326`） |
| `isButtonPressed` | `Boolean` | `false` | 同字节 bit0：`(statusByte and 0x01) != 0`，1=拆卸/SOS（`…:327`） |

仅当广播含合法 0x16 服务数据（`size>=12` 且 `d[0]==0x4C && d[1]==0x4B`）时才返回 `SensorData`，否则返回 `null`（`…:333-337,360`）。AD 0xFF 分支要求 `v.size >= 24`，状态位要求 `v.size >= 25`（`…:317,324`）。

**`SensorData` 静态换算（必须逐字照搬）**：
- `intervalCodeToMs(code) = code * 100`（`…:1423`）
- `intervalCodeToDisplay(code)`：`1..10` → `"${code*100} ms"`；`11`→`"1.5 s"`；`12`→`"2 s"`；`13`→`"2.5 s"`；`14`→`"3 s"`；`15`→`"5 s"`；`16`→`"10 s"`；其它按 `code*100` 线性：`<1000`→`"$ms ms"`，整千→`"${ms/1000} s"`，否则→`"${ms/1000}.${(ms%1000)/100} s"`（`…:1429-1441`）
- `txPowerDbmToCode(dbm)`：`4→1, 0→2, -4→3, -8→4, -12→5, -16→6, -20→7, -40→8`，其它→`2`（`…:1444-1447`）

### A3. `AdStructure`（`ble/BluetoothLeViewModel.kt:1455-1475`）

| 字段 | 类型 | 含义 |
|---|---|---|
| `length` | `Int` | AD 长度字节（含 type，不含自身） |
| `type` | `Int` | AD Type |
| `value` | `ByteArray` | `bytes[i+2 .. i+length]` |

解析循环：`length==0` 或 `i+length+1 > size` 即 `break`，`i += length + 1`（`…:245-252`）。`equals/hashCode` 基于 `value.contentEquals/contentHashCode`（`…:1460-1474`）。

### A4. `RecordEntry`（`ble/BluetoothLeConnectionManager.kt:686-690`）

| 字段 | 类型 | 含义 |
|---|---|---|
| `timestamp` | `Long` | **秒**级 Unix 时间戳（Flash 内 4 字节小端） |
| `temperature` | `Float` | 摄氏度，`int16 小端 / 100f`（可为负） |
| `humidity` | `Int` | 普通记录为湿度百分比 0-100；`0xEE`(238) 为"间隔标记"；起始/结束哨兵靠 `temperature` 与 `humidity` 组合判定（见 G5） |

无默认值，全部必填。**没有** segment id、没有原始字节字段。

### A5. `TemperatureUnit`（`ble/BluetoothLeViewModel.kt:1479-1482`）

```kotlin
enum class TemperatureUnit(val symbol: String) { CELSIUS("℃"), FAHRENHEIT("℉") }
```
符号即 `℃`（U+2103）与 `℉`（U+2109）；换算 `f = c*9/5+32`，格式 `"%.2f%s"`（`…:1376-1378`）。默认 `CELSIUS`（`…:133`）。

### A6. `BleScannerUiState` 全字段（`ble/BluetoothLeViewModel.kt:69-139`）

唯一状态载体，`MutableStateFlow` + `asStateFlow()`（`…:373-374`）。**共 48 个字段**，逐条列于 B 节。

---

## B. 顶层状态字段清单（写入方 / 读取方）

图例：`W`=写入点，`R`=读取点。UI 文件缩写 `SCAN`=`BleScannerScreen.kt`，`DETAIL`=`DeviceDetailScreen.kt`，`REC`=`RecordDialog.kt`，`PARAM`=`ParamDialog.kt`。

| # | 字段 | 类型 = 默认 | W（VM 行号） | R（消费点） |
|---|---|---|---|---|
| 1 | `isScanning` | `Boolean=false` | 504(`true`)、525(`false`)、586(scanFailed)、883(断开后) | `SCAN:218`(图标切换) `SCAN:292-293`(关过滤器) `SCAN:469`(初次指示器) `SCAN:586`(扫码后自启) |
| 2 | `rssiFilter` | `Int=60` | 453 | 438（换算阈值） |
| 3 | `filterText` | `String=""` | 459 | `SCAN:144`（UI 侧过滤） |
| 4 | `majorFilter` | `String=""` | 463 | `SCAN:148-154` |
| 5 | `minorFilter` | `String=""` | 467 | `SCAN:149-155` |
| 6 | `devices` | `List<BleDevice>=[]` | 447(`applyFilter`)、484(启动扫描清空保留集) | `SCAN:150,162,469` |
| 7 | `bluetoothEnabled` | `Boolean=false` | 426-429 | `startScan` 前置判断 487；`SCAN:254`（蓝牙未开状态卡） |
| 8 | `bluetoothLeSupported` | `Boolean=false` | 426-429 | `SCAN:245` |
| 9 | `permissionGranted` | `Boolean=false` | 434 | `SCAN:224`（决定直接扫描还是再请求）、`SCAN:274`（无权限状态卡） |
| 10 | `errorMessage` | `String?=null` | 484(清空)、488、508、511、586、643(连接成功清空)、677(重试耗尽)、763(onConnError)、838(开始连接清空) | `SCAN:297-303`：扫描页"正常扫描状态"分支顶部的红字 `Text`（非 Snackbar；`SnackbarHostState` 在 `SCAN:191` 创建但从未 `showSnackbar`） |
| 11 | `selectedDevice` | `BleDevice?=null` | 593（点击切换：同址则置 null） | `SCAN:481,504`（展开态） |
| 12 | `connectedDevices` | `Set<String>=emptySet()` | 639(+)、672(−)、871(−) | `SCAN:151,163,506`（列表分区/已连接态）；`startScan` 保留集 482；`verifyPassword` 守卫 918 |
| 13 | `connectingDevices` | `Set<String>=emptySet()` | 837(+)、638(−)、671(−)、872(−) | `SCAN:484,507`（转圈）；`verifyPassword` 守卫 913 |
| 14 | `dialogDeviceAddress` | `String?=null` | 640(连接成功)、950(`showParamEditor`)、1095(`navigateToDetail`)、1178(`showRecordDialog`) | 全量目标地址：654/674-676/874-877(按址收弹窗)、911/937/965/978/989/1000/1011/1022/1039/1056/1073、1141、1203/1211/1218/1228/1287/1299/1312/1333；`DETAIL:171,196` |
| 15 | `showPasswordDialog` | `Boolean=false` | 641(连接成功自动弹)、654/674(失败收起)、692(验证成功收起)、711(改密后收起)、874(断开收起)、893、899、1306(清空前置)、1318(执行后收起) | `SCAN:527`（渲染 `PasswordDialog`） |
| 16 | `passwordError` | `String?=null` | 642、696、893、899、908、914、919、922、1306、1319 | `SCAN:529`→`PasswordDialog:40-47`（红字） |
| 17 | `currentPassword` | `String=""` | 922(验证时原文保存)、939(改密原文) | `DETAIL:162-163`（Password 行显示与编辑初值，**明文**） |
| 18 | `authenticatedDevices` | `Set<String>=emptySet()` | 691(+)、673(−)、873(−) | `SCAN:485,508`（认证态标记）；`dismissPasswordDialog` 守卫 900 |
| 19 | `showParamDialog` | `Boolean=false` | 675/875(按址收起)、951、960 | `SCAN:536`→`ParamDialog` |
| 20 | `currentIntervalCode` | `Int=5` | 952、970 | `PARAM:38`（初始选中） |
| 21 | `currentTxPower` | `Int=4` | 953、970 | `PARAM:39` |
| 22 | `currentDeviceName` | `String=""` | **无写入点**（永远 `""`） | `PARAM:44,58` |
| 23 | `currentUuid` | `String=""` | **无写入点** | `SCAN:541`→`PARAM:41` |
| 24 | `currentMajor` | `Int=0` | **无写入点** | `SCAN:542`→`PARAM:42` |
| 25 | `currentMinor` | `Int=0` | **无写入点** | `SCAN:543`→`PARAM:43` |
| 26 | `editResult` | `String?=null` | 707/710(改密)、758/759(参数写)、934/939(密码校验)、954(开参数框清空)、969/981/992/1003/1014/1025/1042/1059/1078(各写操作"正在…")、1105(进详情清空)、1137(手动清)、1145(返回清)、822/827(报警，与 unlockResult 同步) | `DETAIL:85-93`(顶部文字，含 `❌` 则 error 色)、`DETAIL:250-257`(改密失败红字)、`PARAM:68-71`(弹窗内文字) |
| 27 | `showDetailPage` | `Boolean=false` | 877(断开时按址关)、1094(进详情)、1145(返回) | `MainActivity:33`（页面切换）；1130(超时保护条件) |
| 28 | `detailDeviceMac` | `String=""` | 1096 | `DETAIL:106` |
| 29 | `detailDeviceName` | `String=""` | 982(写名前乐观更新)、1097 | `DETAIL:101` |
| 30 | `detailUuid` | `String=""` | 772(0x00 回读)、993(写前乐观)、1100(广播解析) | `DETAIL:109` |
| 31 | `detailMajor` | `Int=0` | 776、1004、1101 | `DETAIL:114` |
| 32 | `detailMinor` | `Int=0` | 780、1015、1102 | `DETAIL:119` |
| 33 | `detailTxPower` | `Int=0` | 793(0x04 回读)、971(`writeAllParams`)、1026、1103 | `DETAIL:124-132`（写入时传的是 code） |
| 34 | `detailMeasurePower` | `Int=0` | 786(0x03 回读)、1060 | `DETAIL:148-157`（-100..-30 dBm） |
| 35 | `detailInterval` | `Int=0` | 799(0x05 回读)、971、1043、1099 | `DETAIL:136-144` |
| 36 | `detailBattery` | `Int=0` | 1098（仅广播解析，mV） | 未见 UI 消费（已读片段无引用） |
| 37 | `detailFirmware` | `String=""` | 644(连接成功置空)、807 | 未见 UI 消费 |
| 38 | `detailMode` | `String="iBeacon"` | 1078（`writeDeviceMode`，无 UI 调用方） | 未见 UI 消费 |
| 39 | `detailParamsLoaded` | `Boolean=false` | 1104(进详情置 false)、1117(不支持读参数)、1131(10s 超时)、1158(队列读完) | `DETAIL:95-98`（**进度条开关**） |
| 40 | `showRecordDialog` | `Boolean=false` | 676/876(按址收起)、1179、1194 | `SCAN:556`→`REC:70` |
| 41 | `recordInterval` | `Int=3` | 813(FFD3 同步)、1198(`coerceIn(1,3600)`) | `REC:100-152`（按钮选中态） |
| 42 | `isRecording` | `Boolean=false` | 732-736(命令回执)、813/815(FFD3)、1205(开始)、1334(停止) | `REC:104,136,160,163,166,169`（按钮 enable 与配色）**全局单值，非按设备** |
| 43 | `recordResult` | `String?=null` | 731、752、1180(开弹窗清空)、1205、1212、1220、1230、1257、1270、1290、1301、1317、1334 | `REC:77-86`（文字，`❌` 则 error 色） |
| 44 | `records` | `List<RecordEntry>=[]` | 751、1181(已有缓存)、1269、1301(清空)、1316 | `REC:199,399-490` |
| 45 | `deviceRecordCount` | `Int=0` | 751、1184(开弹窗归零)、1269 | 未见 UI 消费 |
| 46 | `deviceFirstTime` | `Long=0L` | **无写入点** | **无读取点**（死字段） |
| 47 | `deviceLastTime` | `Long=0L` | **无写入点** | **无读取点**（死字段） |
| 48 | `filterStartTime` | `Long?=null` | 1220/1230(清空)、1277(选取)、1291(按时间读)、1301、1320 | `REC:401-409`（本地过滤 + 标题） |
| 49 | `filterEndTime` | `Long?=null` | 1220/1230、1277、1292、1301、1321 | `REC:402-409` |
| 50 | `pendingSegmentPick` | `Boolean=false` | **无写入点**（永远 `false`） | **无读取点**（死字段，"按段读取"未实现） |
| 51 | `pendingTimePick` | `Boolean=false` | 1220、1230(`true`)、1277、1283、1301、1322 | `SCAN:562`→`REC:199`（时间选择弹窗） |
| 52 | `deviceInterval` | `Int=0` | 766(FFD4 回读)、1185(开弹窗：记录中保留否则 0)、1205(开始记录时=用户选值) | `REC:101,133`（设备实际间隔高亮）；812(FFD3 联动) |
| 53 | `alarmThresholdLow` | `String=""` | 1353（`updateAlarmThresholdLow`，**无 UI 调用方**） | `REC:453,455`（超限变红）；`SCAN:567` |
| 54 | `alarmThresholdHigh` | `String=""` | 1357（同上，无调用方） | `REC:454,456`；`SCAN:568` |
| 55 | `temperatureUnit` | `TemperatureUnit=CELSIUS` | 1370（`toggleTemperatureUnit`，**无 UI 调用方**） | `REC:449-452`；`SCAN:566` |
| 56 | `recordDeviceName` | `String=""` | 1182 | 未见 UI 消费（已读片段） |
| 57 | `recordDeviceAddress` | `String=""` | 1183 | 未见 UI 消费（已读片段） |
| 58 | `unlockResult` | `String?=null` | 822、827、1341、1344、1349(清空) | 未见 Snackbar 绑定（已读片段无消费点） |

> 注：任务书提到的 `detailDeviceAddress` 在源码中**不存在**，实际字段名是 `dialogDeviceAddress`（`…:84`）。

**非 State 的实例级可变状态（Flutter 侧需用等价的非 UI 容器承载）**：

| 成员 | 位置 | 说明 |
|---|---|---|
| `connections: MutableMap<String, BluetoothLeConnectionManager>` | `…:377` | 按 MAC 的连接池 |
| `deviceRecords: MutableMap<String, List<RecordEntry>>` | `…:380` | 按 MAC 记录缓存 |
| `readChunkAccumulator / readChunkNextIndex / readChunkExpectedTotal / readChunkAddress` | `…:383-386` | 分块读累积器（实际不可达，见 G6） |
| `pendingClearAfterPwd: Boolean` | `…:389` | "清空记录待密码"标志 |
| `connectionRetryCount: MutableMap<String,Int>` | `…:392` | 每设备已重试次数 |
| `connectionTimeoutRunnables: MutableMap<String,Runnable>` | `…:393` | 每设备 30s 超时句柄 |
| `MAX_CONNECTION_RETRIES = 3` | `…:394` | 重试上限 |
| `scannedDevices: MutableMap<String,BleDevice>` | `…:397` | 按 MAC 去重表 |
| `handler`(main looper) | `…:400` | 全部延时都走主线程 |
| `paramWritePending: MutableSet<String>` | `…:403` | 正在写参数的地址集 |
| `deviceFirmwares: MutableMap<String,String>` | `…:412` | 固件缓存，`getDeviceFirmware` 暴露（`…:450`，无 UI 调用） |
| `lastFilterApply` / `FILTER_DEBOUNCE_MS = 200L` | `…:415-416` | 列表刷新节流 |
| `pendingReads: MutableMap<String, MutableList<Int>>` | `…:1083` | 参数回读队列 |

---

## C. 扫描流程

### C1. 触发
- 扫描页顶栏右侧：未扫描时显示刷新图标，点击后若 `permissionGranted` 直接 `startScan()`，否则重新请求权限（`BleScannerScreen.kt:218-232`）。
- 首次进入页面即请求权限数组（`BleScannerScreen.kt:187-189` → `getRequiredPermissions()`，`…:158-169`）。
- 扫码成功后自动补一次 `startScan()`（若未在扫描）（`BleScannerScreen.kt:584-588`）。
- 断开连接后由 `disconnectFromDevice` 强制重启（见 D7）。

### C2. 步骤（精确参数）
1. 若 `isScanning==true` 直接 return（`…:479`）。
2. **保留集**：`keep = connectedDevices + connectingDevices`，从 `scannedDevices` 中删掉不在 keep 内的 key，随即把 `devices = scannedDevices.values.toList()` 并清空 `errorMessage`（`…:482-484`）。
3. 若 `bluetoothEnabled == false` → 写 `errorMessage = "Bluetooth is not enabled."` 并 return（`…:487-490`）。注意此串**未走** `AppStrings`，恒为英文。
4. `ScanSettings`：`setScanMode(SCAN_MODE_LOW_LATENCY)` + `setUseHardwareFilteringIfSupported(false)`（禁用控制器硬件去重，确保每包都回调）（`…:492-496`）。
5. `handler.postDelayed(scanTimeoutRunnable, SCAN_PERIOD)`，`SCAN_PERIOD = 300000L`（5 分钟）（`…:154,499`）。超时 Runnable 只打日志并 `stopScan()`（`…:406-409`）。
6. `scanner.startScan(null, settings, scanCallback)` —— **filter 传 null**（注释说明 nRF Connect 同样用 null 才能收到 Scan Response）（`…:503`）。
7. 成功后 `isScanning = true`（`…:504`）。

### C3. 过滤条件（设备准入）
`onScanResult` 内：用 `scanRecordQuickCheck(rawBytes)` **单次遍历**同时判 BP2001 与取名称；`if (!isBP2001) return` —— 只有含 AD 0x16 且服务数据 `value>=12` 字节、`value[0]==0x4C && value[1]==0x4B`（小端 0x4B4C）的包才入列表（`…:553-554`，判定体 `…:211-223`）。名称取 `result.scanRecord?.deviceName ?: parsedName ?: device.name ?: "Unknown"`，且空串回退 `"Unknown"`（`…:556-558,565`）。

**RSSI 阈值**：`threshold = -(rssiFilter + 40)`；`rssiFilter` 默认 `60` → 阈值 `-100 dBm`（`…:438,71`）。只有 `rssi >= threshold` 进入 `devices`（`…:446`）。
**UI 侧另有三种过滤**（不进 ViewModel）：`filterText`（去 `:` 转大写后按子串匹配 address）、`majorFilter`、`minorFilter`（对 `sensorData.major/minor` 等值匹配），且按 `connectedDevices` 拆成两张列表（`BleScannerScreen.kt:143-169`）。

### C4. 去重策略
`scannedDevices[device.address] = bleDevice` —— 以 MAC 为键**覆盖写**，同一设备永远只有一条，且每次回调**新建** `BleDevice` 对象（`…:564-576`）。`scanIntervalMs` 由上一包 `timestamp` 相减得出（`…:561-562`）。列表渲染用 `key = "conn_"+address` / `"scan_"+address`（`BleScannerScreen.kt:476,499`），不依赖 `equals`。

### C5. 200ms 节流（非去抖）
`applyFilter()` 是**前沿节流**：`if (now - lastFilterApply < FILTER_DEBOUNCE_MS) return`，被丢弃的调用**不会补发**；`FILTER_DEBOUNCE_MS = 200L`（`…:415-416,441-444`）。`setRssiFilter` 会把 `lastFilterApply = 0L` 后立即刷新（`…:452-456`）。
> 源码注释存在两处自相矛盾：`…:414` 写"延迟更新"、`…:440` 写"最多每 FILTER_DEBOUNCE_MS=500ms"，但常量实为 **200**，且行为是节流不是延迟。以常量与代码为准。

### C6. RSSI 排序
**未实现**。`applyFilter` 只做 `filter`，不 `sortedBy`（`…:446-447`）；`…:578` 的注释"按 RSSI 信号强度排序"与代码不符。UI 两张列表也只 `filter`，不排序（`BleScannerScreen.kt:146-169`）。实际顺序 = `HashMap` 迭代顺序（不可预期）。**Flutter 复刻若排序，即为行为差异**。

### C7. 状态字段变化
`isScanning:false→true`（504）；`devices` 重置为保留集（484）→ 每 ≤200ms 刷新（447）；`errorMessage: null`（484）或错误串（488/508/511/586）。

### C8. UI 效果
- 顶部按钮在 `Stop` 与 `Refresh` 图标间切换（`BleScannerScreen.kt:218-232`）。
- `isScanning && devices.isEmpty()` → 居中 `CircularProgressIndicator` + 文案 `"Scanning for BLE devices..."`（`BleScannerScreen.kt:469-470,606-615`）。
- 已连接设备在 `connectedList` 区块、其余在 `scannedList` 区块，两块共享同一个 `LazyColumn`（`BleScannerScreen.kt:473-519`）。
- 扫描开始会 `showFilter = false`（`BleScannerScreen.kt:292-293`）。
- 设备行顶部固定一行 MAC 地址，右侧 `Δ${device.scanIntervalMs}ms` 仅在 `scanIntervalMs > 0` 时显示（`BleScannerScreen.kt:730-749`）。
- 展开后共 **5 行**遥测（`sensorData != null` 时）：行1 `UUID:`、行2 `Major:`+`Minor:`、行3 `Tx Pwr:`+`Interval:`、行4 `Battery:`、行5 `Move:`+`Btn:`（`BleScannerScreen.kt:750-808`）。其中 Battery 用 `"%.3f".format(battery/1000f)` + `"V"`（mV→V，三位小数）；Move 文案 `运动中/静止`（`Moving/Still`，色 `0xFFE65100` / `0xFF757575`）；Btn 文案 `已拆卸/未拆卸`（`Detached/Attached`，色 `0xFFD32F2F` / `0xFF757575`），Move 标签旁有 14dp 信息图标点击弹说明（`BleScannerScreen.kt:788-807`）。

### C9. 停止扫描
`stopScan()`：`isScanning==false` 直接 return；移除超时回调；`isScanning=false`；`stopScan(scanCallback)` 包 try-catch，SecurityException 与通用异常**都只打日志、不改状态**（`…:520-535`）。**已扫描到的设备列表不清空**，已连接设备仍留在 `devices` 中（因为 `devices` 未被动过，且下次 `startScan` 会靠 keep 集保留）。

### C10. 扫描与连接的"互斥"约束
**源码中不存在互斥**：`connectToDevice` 不停扫描，扫描期间连接/连接后扫描继续跑；`startScan` 也不会因有连接而拒绝。真正的约束只有三条：
1. `startScan` 只在启动瞬间清掉"非连接中/非已连接"的缓存（`…:482-483`）。
2. `connectToDevice` 对已在 `connectedDevices` 或 `connectingDevices` 的地址直接 return（`…:603`）。
3. `disconnectFromDevice` 会强制 `stopScan→600ms→startScan` 重建扫描（`…:881-889`）。

---

## D. 连接流程

### D1. 触发
设备行"连接"按钮 → `connectToDevice(address)`（`BleScannerScreen.kt:486,509`）。

### D2. 步骤
1. 守卫：`address in connectedDevices || address in connectingDevices` → return（`…:603`）。
2. `connectionRetryCount.remove(address)` 重置计数（`…:605`）→ `tryConnect(address, attempt = 1)`（`…:606`）。
3. `tryConnect` 内部（`…:610-853`）：
   - `bluetoothAdapter?.getRemoteDevice(address) ?: return`（`…:611`）。
   - 关闭并移除旧 `connections[address]`，取消旧超时（`…:614-617`）。
   - **autoConnect 交替**：`useAutoConnect = (attempt % 2 == 0)` → 第 1 次 `false`（直连）、第 2 次 `true`（后台）、第 3 次 `false`（直连）（`…:620`）。
   - 新建 `BluetoothLeConnectionManager`，装配 11 个回调（`…:624-832`，详见下）。
   - `connections[address] = mgr`；`connectingDevices += address`；`errorMessage = null`（`…:834-840`）。
   - `mgr.connect(device, useAutoConnect)`（`…:841`）。
   - **外层 30s 超时**：`handler.postDelayed(timeoutRunnable, 30000)`，到点若仍在 `connectingDevices` 则 `connections[address]?.close()`，借 `STATE_DISCONNECTED → onConnected(false)` 进入重试（`…:844-852`）。
4. `BluetoothLeConnectionManager.connect`（`CM:116-139`）：`close()`→`connectGatt(context, useAutoConnect, cb, TRANSPORT_LE)`（API≥23）；`gatt==null` → `onConnected(false)`；否则建 **15s** 定时器，未收到 `connectedNotified` 就 `onConnected(false)`（`CM:120-138`）。
   > **双超时并存**：外层 30s（VM）+ 内层 15s（Manager）。两者都在同一次 `tryConnect` 内注册，15s 必然先到期并触发 `onConnected(false)`；30s 那个只在"15s 已触发但重试又失败"的链路上兜底，且它会直接 `close()` 连接。

### D3. 连接成功后的动作序列（严格时序）
`onConnectionStateChange(STATE_CONNECTED)` → 取消 15s 计时器 → `discoverServices()`（`CM:420-425`）。
`onServicesDiscovered` 成功 → 绑定全部特征（见下表）→ `ffd2CccdWritten=false` → **300ms 后** `requestMtu(247)`（`CM:439-479`）。
`onMtuChanged`（无论成败）→ **300ms 后**：
- 写 FFC4 CCCD（`ENABLE_NOTIFICATION_VALUE`）；
- 写 FFC8 CCCD；
- 若 FFC4 CCCD 没写成功 → 立刻 `tryWriteFfd2Cccd`，FFD2 也没有 CCCD 时直接 `onConnected(true)`（`CM:517-556`）。
`onDescriptorWrite`：FFD2 写完 → `connectedNotified=true; onConnected(true)`；否则先补写 FFD2 CCCD，写不了也 `onConnected(true)`（`CM:568-584`）。

VM 侧 `onConnected(true)`（`…:624-647`）：
- `connectionRetryCount.remove`、取消超时（`…:628-629`）；
- `handler.postDelayed(…, 300)` 内依次 `readFirmwareVersion()` → `readRecordingStatus()` → `readRecordInterval()`（`…:632-636`）；
- 状态批量更新：`connectingDevices −= address`、`connectedDevices += address`、`dialogDeviceAddress = address`、`showPasswordDialog = true`、`passwordError = null`、`errorMessage = null`、`detailFirmware = ""`（`…:637-645`）。
  → **连接成功即弹密码框**，这是唯一自动弹框入口。

### D4. 特征绑定表（`ble/BluetoothLeConnectionManager.kt:444-468`）

| 特征 | UUID | 用途 |
|---|---|---|
| FFC0 服务 | `0000FFC0-0000-1000-8000-00805F9B34FB` | 密码/模式/参数读 |
| FFA0 服务 | `0000FFA0-…` | 参数写 |
| FFD0 服务 | `0000FFD0-…` | 命令/数据 |
| FFC1 | `0000FFC1-…` | 广播模式写 |
| FFC2 | `0000FFC2-…` | 设备名写 |
| FFC3 | `0000FFC3-…` | 密码写（验证/修改） |
| FFC4 | `0000FFC4-…` | 操作结果通知（ASCII） |
| FFC7 | `0000FFC7-…` | 参数读取请求 |
| FFC8 | `0000FFC8-…` | 参数读取响应通知 |
| F0CA | `0000F0CA-…` | 解除报警 |
| FFA1/FFA2/FFA3 | `0000FFA1/…A2/…A3` | UUID/Major/Minor 写 |
| FFA6/FFA7/FFA8 | `0000FFA6/…A7/…A8` | 间隔/发射功率/参考功率 写 |
| FFD1 | `0000FFD1-…` | 命令特征 |
| FFD2 | `0000FFD2-…` | 命令响应/记录数据通知 |
| FFD3 | `0000FFD3-…` | 记录状态读（`0x01`=记录中） |
| FFD4 | `0000FFD4-…` | 记录间隔读（2 字节大端，秒） |
| DIS 服务 / 固件特征 | `0000180A-0000-1000-8000-00805F9B34FB` / `00002A26-0000-1000-8000-00805F9B34FB` | 固件版本读取 |
| CCCD | `00002902-0000-1000-8000-00805F9B34FB` | 通知开关 |

### D5. 失败与重试
`onConnected(false)`（`…:648-681`）：
- `retries < MAX_CONNECTION_RETRIES(3)` 时：若当前弹窗属于该地址则收起密码框；`connectionRetryCount[address] = retries+1`；`nextAttempt = attempt+1`；**延迟** `nextAttempt==2 → 1000ms`，否则 `2000ms`（即第 2 次等 1s、第 3 次等 2s）；再 `tryConnect(address, nextAttempt)`（`…:650-663`）。
- 超过上限（`retries == 3`）：清计数、清超时句柄、移除连接池；`connectingDevices −= address`、`connectedDevices −= address`、`authenticatedDevices −= address`；按址收起密码/参数/记录三个弹窗；`errorMessage = "连接失败，请重试" / "Connection failed, try again"`（`…:664-680`）。
  → 总计最多 **3 次尝试 + 2 次重试等待（1s、2s）**。

### D6. 其它失败回调（`…:762-764`）
`onConnError` → `errorMessage = error`。产生点：`"断开(status=$status)"`（`…:431`）、`"服务发现失败"`（`…:442`）。

### D7. 断开
`disconnectFromDevice(address)`（`…:856-890`）：`close()`、移除连接池/重试计数/超时、`deviceRecords.remove`、若正在分块读则清空累积器、`pendingReads.remove`；状态：从三个 Set 移除、按址收起密码/参数/记录弹窗、按址关详情页（`…:869-879`）；随后 **400ms** 后强制停扫描 + `cancelDiscovery()`，再 **600ms** 后 `startScan()`（`…:881-889`）。
`navigateBack()`：先 `disconnectFromDevice(dialogDeviceAddress)`，再 `showDetailPage=false, editResult=null`（`…:1140-1146`）。
`Manager.close()` **故意不调 `gatt.close()`**，只 `disconnect()`（注释：小米/红米上 `close()` 会损坏控制器状态导致设备不再广播）（`ble/BluetoothLeConnectionManager.kt:141-148`）。

### D8. UI 效果
- `connectingDevices` 含该地址 → 行内 20dp、2dp 粗的 `CircularProgressIndicator` 取代连接按钮（`BleScannerScreen.kt:819-823`）。
- 已连接 → 行归入上方 `connectedList` 区块，不再显示连接按钮（`BleScannerScreen.kt:824`）。
- 连接成功立即弹出密码框（`SCAN:527`）。

---

## E. 密码流程

### E1. 弹出时机（三处）
1. **连接成功后自动弹**：`showPasswordDialog = true`（`…:641`）。
2. **清空记录前**：`clearRecords()` 里 `pendingClearAfterPwd = true` 且 `showPasswordDialog = true, passwordError = null`（`…:1298-1307`）。
3. 手动：`showPasswordDialog()`（`…:892-894`，无 UI 调用方）。

### E2. 提交前校验（`verifyPassword`，`…:906-929`）——按顺序短路
| 条件 | 结果 |
|---|---|
| `password.length < 4` | `passwordError = "密码至少4位" / "Password must be at least 4 characters"`，return（`…:907-910`） |
| `dialogDeviceAddress == null` | 静默 return（`…:911`） |
| `addr in connectingDevices` | `passwordError = "设备重连中，请稍候…" / "Device reconnecting, please wait..."`（`…:913-916`） |
| `addr !in connectedDevices` | `passwordError = "设备已断开，请重新连接" / "Device disconnected, please reconnect"`（`…:918-921`） |
| 通过 | `passwordError = null`、`currentPassword = password`；`connections[addr]?.verifyPwd(password)`；启动 **3000ms** 无响应定时器（`…:922-928`） |

3000ms 内若仍 `showPasswordDialog && passwordError == null` → `passwordError = "设备无响应，请重试" / "No response, try again"`（`…:924-928`）。

### E3. 协议侧
- 验证：写 **FFC3**，字节 `0x24 0x00` + 密码的 ASCII（`CM:171`）。特征缺失 → `onPwdResult(false, "未找到密码特征")`；写失败 → `onPwdResult(false, "写入失败")`（`CM:170,174`）。
- 修改：写 FFC3，`0x24 0x01` + 新密码 ASCII，置 `pendingChangePwd = true`（`CM:181-182`）。
- 回执：FFC4 通知转 ASCII 并 `trim()`；`ok = s.contains('@')`；失败文案 `"设备拒绝: $s"`；`s.endsWith("C3")` → 密码结果（`pendingChangePwd` 为真走 `onChangePwdResult`，否则 `onPwdResult`）；`s.endsWith("CA")` → `onUnlockResult`；`s.matches(".*(C[12]|A[1-3678])$")` → `onParamResult`（`CM:597-614`）。

### E4. 成功 / 失败分支（VM）
`onPwdResult`（`…:684-703`）：
- `success && pendingClearAfterPwd` → 只调 `executeClearRecords()`，**不**跳详情、**不**改 `showPasswordDialog`（由 `executeClearRecords` 收尾）。
- 否则：`success` → `authenticatedDevices += address`、`showPasswordDialog = false`、`passwordError = null`，并在 400ms 后 `navigateToDetail(address)`（`…:689-694,699-701`）。
- `!success` → `passwordError = error ?: "密码错误，请重试" / "Wrong password, try again"`（`…:696`）。弹窗保持打开。

`onChangePwdResult`（`…:704-715`）：`editResult = "✅ " + "密码修改成功"/"Password changed"` 或 `"❌ " + (error ?: "修改失败"/"Failed")`；同时 `showPasswordDialog = false`、`passwordError = null`。

### E5. 取消
`dismissPasswordDialog()`：`pendingClearAfterPwd = false`；`showPasswordDialog=false, passwordError=null`；若 `dialogDeviceAddress != null && 未认证` → **直接 `disconnectFromDevice(addr)`**（`…:896-903`）。即"取消密码 = 断开连接"。

### E6. 密码缓存在哪
- **没有**"已验证密码"缓存字段。认证态以集合 `authenticatedDevices` 表达（`…:88`），断开/重连即移除（`…:673,873`）。
- `currentPassword` 只是"用户最近一次输入的明文"：验证时保存（`…:922`）、改密时保存（`…:939`），并在详情页以明文渲染（`DeviceDetailScreen.kt:162-163`）。**不是**任何校验凭据。
- 设备侧无持久化凭据，密码明文存于明文广播之外的 GATT 会话中；App 进程重启不保留。

### E7. UI 效果
`PasswordDialog`：标题 `密码验证 / Password Verification`；输入框标签 `请输入密码 / Enter password`，`PasswordVisualTransformation` + `KeyboardType.NumberPassword`；`errorMessage != null` 时红字显示；按钮 `验证/Verify`、`取消/Cancel`（`PasswordDialog.kt:34-68`）。密码框输入状态为 `remember(errorMessage)` 作 key —— **错误信息一变化就清空输入**（`PasswordDialog.kt:34`）。

---

## F. 参数写入-回读机制

### F1. 参数读取协议
- 请求：写 **FFC7**，字节 `0x24` + `code`（`CM:265-268`）；FFC7 不存在只打日志，**不回调**（`CM:266`）。
- 响应：**FFC8** 通知，要求 `raw.size >= 2`；`code = raw[1]`，`data = raw[2..]`（`CM:590-596`）。
- 支持判定：`hasReadParamSupport() = chReadParam != null`（`CM:238`）。
- 通知使能：`enableReadParamNotify()` 单独入口（`CM:248-261`），实际连接流程里在 MTU 之后自动使能 FFC8 CCCD（`CM:538-547`）。

### F2. code → 字段映射（`…:768-804`）

| code | 解析 | 目标字段 | 受 `paramWritePending` 保护 |
|---|---|---|---|
| `0x00` | 全部字节转大写 HEX | `detailUuid` | 否 |
| `0x01` | `data[0]<<8|data[1]`（`size<2` 则 0） | `detailMajor` | 否 |
| `0x02` | 同上 | `detailMinor` | 否 |
| `0x03` | `raw` 转有符号（`>127` 则 `-256`） | `detailMeasurePower` | **是**（`…:783`） |
| `0x04` | `raw` 转有符号 → `SensorData.txPowerDbmToCode(dbm)` | `detailTxPower`（存的是 **code**） | **是**（`…:790`） |
| `0x05` | `data[0]<<8|data[1]` | `detailInterval` | **是**（`…:797`） |

每次响应末尾无条件 `handler.postDelayed({ readNextParam(address) }, 250)`（`…:803`）——即**逐条间隔 250ms**，不是 500ms。

### F3. 全量回读队列
`readAllDeviceParams(address)`（`…:1148-1152`）：`pendingReads[address] = [0x00,0x01,0x02,0x03,0x04,0x05]`；**500ms 后**首次 `readNextParam`。
`readNextParam`（`…:1154-1163`）：队列空 → `pendingReads.remove(address)` 且 `detailParamsLoaded = true`；否则 `removeAt(0)` 后 `readParam(code)`。

> **时序口径**：首条等待 **500ms**，其后每条由 FFC8 响应驱动、间隔 **250ms**；整轮 6 条约 `500 + 6×250 ≈ 2000ms` 理想值（不含 BLE 往返）。

### F4. `paramWritePending` 的 500ms 语义
- 在**写入前** `paramWritePending.add(addr)`，并 `pendingReads.remove(addr)`（停掉后台回读队列，防止旧值覆盖刚写入值）（`…:1028-1029,1045-1046,1062-1063`）。
- 写动作立即发出（`writeTxPwr/writeInterval/writeMeasurePwr`）。
- **500ms 后**：`paramWritePending.remove(addr)` → 立即 `readAllDeviceParams(addr)` 触发整轮回读（`…:1031-1034,1048-1051,1065-1068`）。
- 保护范围仅 `0x03/0x04/0x05`；`0x00/0x01/0x02` 即使处于写入窗口也会照常覆盖。
- `writeTxPwr` / `writeInterval` / `writeMeasurePower` 三个入口有该保护；**`writeAllParams` 没有**（见 F6）。

### F5. 单参数写入字节（全部在 `ble/BluetoothLeConnectionManager.kt`）

| 动作 | 特征 | 字节 | 行号 |
|---|---|---|---|
| 广播间隔 | FFA6 | `0x24, code` | 203 |
| 发射功率 | FFA7 | `0x24, v` | 205 |
| 设备名 | FFC2 | `0x24` + ASCII（`size>10` → `onParamResult(false,"名称最长10个字符")`） | 208-212 |
| UUID | FFA1 | `0x24` + 16 字节（HEX 去 `-`/空格，`chunked(2)`；解析失败→`"UUID 格式错误"`；`size!=16`→`"UUID 需要16字节"`） | 215-221 |
| Major | FFA2 | `0x24, (v shr 8), v` | 225 |
| Minor | FFA3 | `0x24, (v shr 8), v` | 230 |
| 参考功率 | FFA8 | `0x24, v` | 235 |
| 广播模式 | FFC1 | `0x24, 0x31, code`（`code` 映射 0x30=iBeacon/0x31=Eddystone/0x32=不可连接/0x33=可连接） | 274；映射在 `…:1074-1077` |

特征缺失统一 `onParamResult(false, "未找到 $tag 特征")`；写失败 `"写入失败"`（`CM:278-281`）。
VM 侧每个写入口都先写 `editResult = "正在写入…"` 具体文案：`正在写入设备名称...`、`正在写入 UUID...`、`正在写入 Major...`、`正在写入 Minor...`、`正在写入发射功率...`、`正在写入广播间隔...`、`正在写入参考功率...`、`正在切换模式...`（`…:981,992,1003,1014,1025,1042,1059,1078`，对应英译见源码同行）。并**乐观更新**对应 `detail*` 字段。

### F6. `writeAllParams`（"一次性写间隔+功率"）特殊路径
`…:964-974`：`dialogDeviceAddress`/`connections[addr]` 任一缺失 → 静默 return；`intervalCode !in 1..16` → `editResult = "Interval 编码 1-16" / "Interval code 1-16"`；通过则 `editResult = "正在写入..." / "Writing..."`，乐观写 `currentIntervalCode/currentTxPower/detailInterval/detailTxPower`；`writeInterval(code)`，再 **300ms 后** `writeTxPwr(txPower)`。
**差异点**：此路径不 `paramWritePending.add`、不清 `pendingReads`、写完不触发回读。若此时后台回读队列正在跑，`0x04/0x05` 的旧响应会直接覆盖乐观值。

### F7. `detailParamsLoaded` 何时为 true
只有三处置 `true`，唯一置 `false` 的地点是进入详情页（`…:1104`）：
1. 队列读空（`…:1156-1159`）；
2. 设备不支持参数读取（`hasReadParamSupport() != true`）→ 立即置 `true`，并 1000ms 后若已支持则补一次 `readAllDeviceParams`（`…:1116-1125`）；
3. 10s 兜底：`showDetailPage && !detailParamsLoaded` → 置 `true`（`…:1129-1133`）。

### F8. 进入详情页（`navigateToDetail`，`…:1085-1134`）
1. 名称来源优先级：`scannedDevices[address].name`（非 `"Unknown"`）→ `adapter.getRemoteDevice(address).name`（try-catch）→ `address`（`…:1088-1090`）。
2. 从广播解析的 `SensorData` 预填：`detailDeviceMac = sensorData.macAddress ?: address`、`detailBattery = battery ?: 0`、`detailInterval = intervalCode ?: 0`、`detailUuid = uuidHex ?: ""`、`detailMajor/Minor ?: 0`、`detailTxPower = txPowerDbmToCode(txPowerLevel) ?: 2`（`…:1096-1103`）。
3. `detailParamsLoaded = false`、`editResult = null`、`showDetailPage = true`、`dialogDeviceAddress = address`（`…:1092-1106`）。
4. **800ms 后**再读固件（DIS 可能延迟就绪）：`readFirmwareVersion()` + `getInfo()`（`…:1110-1113`）。

### F9. 并发写入如何避免"串台"
实际机制（及缺口）：
1. **单指针**：所有写操作都只认 `dialogDeviceAddress`（`…:965,978,989,1000,1011,1022,1039,1056`），同一时刻只有一个设备的编辑弹窗/详情页可操作 —— 用"UI 单例"代替并发控制。
2. **按址门控**：`paramWritePending` 是 `Set<String>`、`pendingReads` 是 `Map<String, List<Int>>`，回读响应带 `address` 闭包，不会跨设备写错字段。
3. **停旧队列**：每次受保护写入前 `pendingReads.remove(addr)`，避免队列里的旧 code 在写入后立刻拉回旧值（`…:1029`）。
4. **回读门控**：500ms 窗口内丢弃 `0x03/0x04/0x05` 的响应（`…:783,790,797`）。
5. **缺口（必须复刻或明确修正）**：
   - `isRecording`、`detail*`、`records`、`recordInterval` 都是**全局单值**，多设备同时连接时后到者覆盖前者；`onRecordingStatus` 来自任意设备都会改全局 `isRecording/recordInterval`（`…:809-817`）。
   - `writeAllParams` 绕过全部保护（F6）。
   - `writeDeviceName/Uuid/Major/Minor/Mode` 无 `paramWritePending` 保护（这些 code 本来也不在回读集合内，但 `editResult` 与 `onParamResult` 会互相覆盖）。
   - 500ms 是**固定墙钟**，不校验写入回执；若写入实际耗时 >500ms，回读仍可能读到旧值。

### F10. UI 效果
- `DETAIL:95-98`：`!detailParamsLoaded` 时顶部一条 `LinearProgressIndicator`（高 3dp、宽度撑满、**indeterminate 无限循环**）。读完后消失。这就是详情页唯一的"进度条"。
- `DETAIL:85-93`：`editResult` 显示在页面顶部，含 `❌` 用 `colorScheme.error`，否则 `primary`。
- 各字段行点击进入编辑弹窗；确认后调对应 `write*`（`DeviceDetailScreen.kt:272-297`）；名称输入限制 ≤10 字符（`…:206`），Major/Minor 只允许数字且校验 `0..65535`，错误文案 `"Major 必须为 0~65535" / "Major must be 0~65535"`（`…:224,238,278-292`）。
- 发射功率/间隔/参考功率是 `ScrollingOptionSelector`：功率用 `txPowerLabels`，间隔用 `intervalLabels`，参考功率固定 `-100..-30` 共 71 项（`DeviceDetailScreen.kt:127-158`）。

---

## G. 记录读取流程

### G1. 命令字节总表（特征 FFD1 = `chCmd`；响应/数据走 FFD2）

| 动作 | 字节 | 行号（`ble/BluetoothLeConnectionManager.kt`） |
|---|---|---|
| 读设备信息 | `0x01` | 301 |
| 开始记录 | `0x02` + `ts`(4B **大端**) + `intervalSec`(2B **大端**) | 288-290 |
| 停止记录 | `0x03` | 296 |
| 清除记录 | `0x05` | 376 |
| 读最近 N 条 | `0x07, count` | 336 |
| 读全部（流式） | `0x08` | 343 |
| 分块读 | `0x08` + `startIndex`(2B BE) + `count`(2B BE) | 350-356 |
| 按时间段读 | `0x0A` + `start`(4B BE) + `end`(4B BE) | 365-369 |
| 取消流 | `0x09` | 305 |

`startRec` 的时间戳为 `System.currentTimeMillis()/1000`（秒）（`…:287`）。所有命令特征缺失 → `onCmdResult(false, "未找到命令特征")`；写失败 → `"写入失败"`。

### G2. 记录状态与间隔（读特征，非命令）
- FFD3：读值首字节 `== RECORDING_STATUS_MARKER(0x01)` → 记录中；空值或读失败 → `false`（`CM:64-65,481-505`）。
- FFD4：2 字节**大端**，单位秒（`CM:506-513`）。
- 连接成功后 300ms 会读一次两者（`…:632-636`）；打开记录弹窗再读一次（`…:1189-1190`）。

### G3. 开始 / 停止记录（VM，`…:1202-1207,1332-1336`）
触发：记录弹窗"开始/停止"按钮（`RecordDialog.kt:160-165`），且 `isRecording` 互斥（开始按钮 `enabled=!isRecording`，停止 `enabled=isRecording`）。
- 开始：`isRecording=true`、`deviceInterval=recordInterval`、`recordResult="正在开始记录..." / "Starting recording..."` → `startRec(interval)`。
- 停止：`isRecording=false`、`recordResult="正在停止记录..." / "Stopping recording..."` → `stopRec()`。
- 命令回执（`onCmdResult`，`…:716-743`）用**字符串匹配**判定是哪条命令：`message.contains("0x02")`→开始、`"0x03"`→停止、`"0x05"`→清除、`"0x07"/"0x08"`→读。然后：
  - `recordResult = if (success) "✅ $friendly" else "❌ $friendly"`；
  - `isRecording`：开始命令→`success`；停止命令→`!success`；其它→保持不变（`…:732-736`）；
  - 开始成功后重新 `readRecordInterval()`（`…:740-742`）。
  - `friendly` 文案：`开始记录/Start recording`、`停止记录/Stop recording`、`数据已清空/Data cleared`（成功）、`清除数据失败/Clear data failed`、`设备没有数据/No data on device`（读命令失败）。
- `onRecordingStatus`（`…:809-817`）：若 `isRecording && deviceInterval > 0` → `isRecording=true, recordInterval=deviceInterval`；否则 `isRecording=isRecording`（即设备状态为准）。

### G4. 读全部（流式）
`readAllRecords()`（`…:1217-1224`）：`recordResult="正在读取所有记录..." / "Reading all records..."`；清 `filterStartTime/filterEndTime`、`pendingTimePick=false`；`readChunkAddress=null`（绕过分块）；`readAllRecordsStream()` → 发 `0x08`。
数据经 FFD2 累积，**批次空闲 500ms** 判定结束并回调 `onRecordsResult(全部)`（`ble/BluetoothLeConnectionManager.kt:316-330`，常量 `BATCH_IDLE_TIMEOUT_MS = 500L`）。
VM 收口（`…:744-755`）：`readChunkAddress != address`（恒成立，见 G6）→ `deviceRecords[address]=records`；`records=records`；`deviceRecordCount=records.size`；`recordResult = "✅ " + "共"/"Total" + " N " + "条"/"records"`。

### G5. 记录解析（FFD2，`ble/BluetoothLeConnectionManager.kt:616-656`）
帧格式：`raw[0]=cmd`、`raw[1]=status`、`raw[2..3]=dataLen`（**大端**）、`raw[4..]=payload`。
- `ok = raw.size > 1 && raw[1] == 0`；否则 `onCmdResult(false, "命令 0x%02X 失败")`（`CM:619-621`）。
- 仅 `cmd ∈ {0x07,0x08,0x0A}` 且 `raw.size>=4` 才解析记录（`CM:623`）。
- `dataLen == 0`：
  - 若 `cmd ∈ {0x08,0x0A}` 且 `!hasReceivedRecords` → **忽略首个空 ack**（`CM:626-629`）；
  - `recordsFinalized` 则直接 return；
  - 否则 `dataLenZeroCount++` 并 `scheduleFallbackTimer()`（**视为批次边界**，重置 500ms 空闲计时器等下一批）（`CM:630-634`）。
- `dataLen > 0`：从 `off=4` 起每 **8 字节**一条：
  - `ts` = `off..off+3` **小端** 32 位无符号（`CM:642-645`）；
  - `tempRaw` = `off+4,off+5` 小端 16 位 → `toShort().toFloat()/100f`（**有符号**，`CM:646-647`）；
  - `hum` = `off+6` 单字节（`CM:648`）；
  - `RecordEntry(ts, temp, hum)`，`hasReceivedRecords = true`，`off += 8`（`CM:649-652`）。
  - 每帧处理后都 `scheduleFallbackTimer()`。
- 收尾：`recordsFinalized = true`，回调 `onRecordsResult(list)`，清累积器与 `hasReceivedRecords/dataLenZeroCount`（`CM:319-327`）。

**UI 侧哨兵语义**（`RecordDialog.kt:417-433`）——注意这些是**数据里预置的伪记录**，不是元数据字段：
| 判定 | 条件 | 标记文案 |
|---|---|---|
| 起始 | `temperature > 100f && humidity == 255` | `起始 / Start` |
| 间隔 | `humidity == 0xEE`（238） | `间隔 / Interval` |
| 结束 | `temperature < -100f && humidity == 0` | `结束 / End` |
其余为普通记录。标记行底色 `tertiaryContainer.copy(alpha=0.4f)`，普通行按 `i%2` 交替 `surface` / `surfaceVariant.copy(alpha=0.3f)`（`RecordDialog.kt:444-448`）。段首标记后插 24dp 空白（`…:437-439`）。

### G6. 分块读（存在但**不可达**）
`startChunkRead(address, totalExpected)` 定义于 `…:1236-1243`（`CHUNK_SIZE=30`），但**全工程无任何调用点**（grep `startChunkRead` 仅命中定义行）。因此 `readChunkAddress` 恒为 `null`，`onChunkReceived`（`…:1245-1273`）永不执行；`onRecordsResult` 永远走 `…:747-754` 的直通分支。
Flutter 侧建议：**只实现流式读取 + 500ms 空闲收尾**，分块逻辑可作为等价能力保留但不必接线。若要 1:1 复刻，需保留 `CHUNK_SIZE` 常量与"每 30 条一包"的注释语义。

### G7. 读最近 N 条 / 按时间段读（**均无 UI 入口**）
- `readRecords()`（`…:1210-1214`）→ `readRecentRecords(10)`（固定 10，`recordResult="正在读取最近10条记录..." / "Reading last 10 records..."`）。`RecordDialog` 的"读取"菜单只有 `所有记录 / All Records` 与 `按时间读取 / By Time` 两项（`RecordDialog.kt:174-197`），**未接线**此方法。
- `readRecordsByTime(start,end)`（`…:1286-1296`）同样**无调用点**；UI 的"按时间读取"实际是 `readAllRecordsForTime()`（`…:1227-1234`）：`recordResult="正在读取记录..."`、清过滤器、`pendingTimePick=true`、`readAllRecordsStream()`（读**全部**），随后在本地按时间过滤。

### G8. 按时间段（本地过滤）UI
`readAllRecordsForTime` 置 `pendingTimePick=true` → `RecordDialog` 在 `pendingTimePick && records.isNotEmpty()` 时弹出时间选择（`RecordDialog.kt:199`），范围默认取数据 `min/max` 时间戳，日期用 `yyyy-MM-dd`、时间用 `HH:mm:ss`、展示用 `yyyy-MM-dd HH:mm:ss`（`…:200-205`）。确认按钮 `enabled = pickEndTime > pickStartTime`（`…:390-392`）；`onSelectTimeRange` → VM `selectTimeRange` 写 `filterStartTime/filterEndTime`、`pendingTimePick=false`、`recordResult=null`（`…:1275-1280`）；取消 → `cancelTimePick` 只置 `pendingTimePick=false`（`…:1282-1284`）。
过滤在 UI：`records.sortedBy{timestamp}` 后 `filter { it.timestamp in ftStart..ftEnd }`，标题分 `本段 N 条（最近10条）/ This segment: N records (last 10)` 与 `共 N 条（最近10条）/ Total: N records (last 10)` 两种（`RecordDialog.kt:401-412`）。**列表只显示最后 10 条** `displayItems.takeLast(10)`（`…:435`）。

### G9. 进度字段与"进度条"含义
- **没有**确定进度条/百分比。进度只通过 `recordResult` 文案表达：
  - 开始 `正在开始记录...`；停止 `正在停止记录...`；读全部 `正在读取所有记录...`；按时间 `正在读取记录...`；按时间段命令 `正在按时间段读取...`；清除 `正在清除设备数据...`；完成 `✅ 共 N 条`。
  - 分块路径才会更新 `"正在读取... (N 条)"`（`…:1257`），但该路径不可达。
- `recordResult` 渲染在弹窗顶部，`❌` 前缀→error 色，否则 primary（`RecordDialog.kt:77-86`）。
- `deviceRecordCount` 被写入但当前 UI 未消费（已读片段）。
- 记录间隔按钮：`3/10/30` 秒一行、`60/300/600` 秒（`1分钟/5分钟/10分钟`）一行；`isRecording` 时全部 `disabled`，且"设备实际间隔"按钮用 `error` 色高亮（`RecordDialog.kt:90-152`）。
- 温度显示按 `temperatureUnit` 换算、`"%.2f%s"`；湿度 `"${humidity}%"`；温度低于 `alarmThresholdLow` 或高于 `alarmThresholdHigh` 时该行温度用 `error` 色（`RecordDialog.kt:449-461,480-486`）。由于 `alarmThreshold*` 无 UI 写入方，阈值恒为 `""` → **永不触发超限高亮**。

### G10. 清除记录
1. `clearRecords()`（`…:1298-1307`）：`dialogDeviceAddress == null` → 仅清本地 `records=[]`、`recordResult="✅ 数据已清空/Data cleared"`、清过滤器、`pendingTimePick=false`，return。
2. 有地址 → `pendingClearAfterPwd=true`、`showPasswordDialog=true`、`passwordError=null`（**复用密码弹窗**）。
3. 密码成功且 `pendingClearAfterPwd` → `executeClearRecords()`（`…:1310-1329`）：`pendingClearAfterPwd=false`、`deviceRecords.remove(addr)`、`records=[]`、`recordResult="正在清除设备数据..." / "Clearing device data..."`、`showPasswordDialog=false`、`passwordError=null`、清过滤器、`pendingTimePick=false`；
   **200ms 后**（切回主线程再写 GATT）`clearDeviceRecords()` → 发 `0x05`。
4. 回执走 `onCmdResult`：成功 `✅ 数据已清空`，失败 `❌ 清除数据失败`。
   ⚠ 注意：`executeClearRecords` 把 `recordResult` 设为"正在清除…"后，`0x05` 的成功回执文案由 `onCmdResult` 用 `isClearCmd` 分支给出 `数据已清空`。

---

## H. 解除报警与升级触发

### H1. 解除报警（F0CA，单字节 0xA7）
- 触发：详情页红色"解除报警 / Clear Alarm"按钮 → `unlockAlarm(dialogDeviceAddress)`（`DeviceDetailScreen.kt:170-179`）。
- VM（`…:1339-1346`）：`connections[address]` 为空 → `unlockResult = editResult = "设备未连接" / "Device not connected"`，return；否则两者都置 `"正在解除报警..." / "Clearing alarm..."`，调 `mgr.unlockAlarm()`。
- 协议（`ble/BluetoothLeConnectionManager.kt:192-199`）：写 **F0CA**，`byteArrayOf(0xA7.toByte())` —— **只有 1 个字节**，无 `0x24` 前缀。特征缺失 → `onUnlockResult(false, "未找到解锁特征")`；写失败 → `"写入失败"`。
- 回执：FFC4 通知 `s.endsWith("CA")` → `onUnlockResult(ok, err)`（`CM:610-612`）。
- VM 收口（`…:818-832`）：成功 → `unlockResult = editResult = "✅ 报警已解除" / "Alarm cleared"`；失败 → 两者 `"❌ " + (error ?: "解除失败"/"Unlock failed")`。
- `clearUnlockResult()` 只置 `unlockResult=null`（`…:1348-1350`，无 UI 调用方）。UI 目前没有任何 Snackbar/Toast 消费 `unlockResult`，实际可见反馈是页面顶部 `editResult` 文本。

### H2. 升级触发（0xB1）—— **源码中不存在**
对 `app/src/main` 全量检索 `0xB1`、`升级`、`upgrade`、`OTA`，**无任何命中**（命中项均为无关的 `RequiresPermission`、`total`、`rotationDegrees`、`B1` 子串误配）。工程内没有 DFU/OTA 特征、没有 Bootloader 入口、没有版本比较逻辑。
→ **结论：本 App 无升级/固件更新流程**。唯一与固件相关的是只读的 DIS `0x2A26` 固件版本读取（`CM:241-245,490-494`）与 `getInfo`（`0x01`）响应里附带的 UTF-8 固件串（`CM:657-667`）；`detailFirmware`/`deviceFirmwares` 都只写不显示。Flutter 复刻时不应臆造 0xB1 流程；若业务确需，需另行提供协议。

---

## I. 错误处理总表（字符串与状态）

> 引用约定：本表 `…:N` 一律指 `ble/BluetoothLeViewModel.kt`；凡在 `ble/BluetoothLeConnectionManager.kt` 的，均写全路径 `CM:N`（`CM` = `ble/BluetoothLeConnectionManager.kt`）。

| 触发条件 | 位置 | 产生的字符串（中/英） | 状态字段 |
|---|---|---|---|
| 扫描时蓝牙未开 | `…:488` | `Bluetooth is not enabled.`（恒英文，未走 AppStrings） | `errorMessage` |
| 扫描 SecurityException | `…:508` | `Permission denied for BLE scan`（恒英文） | `errorMessage` |
| 扫描其它异常 | `…:511` | `"Scan failed: ${e.message}"` | `errorMessage` |
| `onScanFailed(errorCode)` | `…:586` | `"Scan failed: $errorCode"` | `errorMessage`, `isScanning=false` |
| 连接重试耗尽 | `…:677` | `连接失败，请重试` / `Connection failed, try again` | `errorMessage` + 三弹窗收起 + 三个 Set 移除 |
| GATT 断开且 status≠0 | `ble/BluetoothLeConnectionManager.kt:431` | `断开(status=$status)`（仅中文） | 经 `onConnError` → `errorMessage` |
| 服务发现失败 | `CM:442` | `服务发现失败`（仅中文） | `errorMessage` |
| 密码特征缺失 | `CM:170` | `未找到密码特征` | `passwordError` |
| 密码写失败 | `CM:174` | `写入失败` | `passwordError` |
| 密码回执被拒 | `CM:600` | `"设备拒绝: $s"` | `passwordError` |
| 密码回执成功但无 `@` | 同上 | 同 `设备拒绝: $s` | `passwordError` |
| 密码 <4 位（验证） | `…:908` | `密码至少4位` / `Password must be at least 4 characters` | `passwordError` |
| 密码 <4 位（改密） | `…:934` | 同上 | `editResult` |
| 设备重连中 | `…:914` | `设备重连中，请稍候…` / `Device reconnecting, please wait...` | `passwordError` |
| 设备已断开 | `…:919` | `设备已断开，请重新连接` / `Device disconnected, please reconnect` | `passwordError` |
| 3s 无响应 | `…:926` | `设备无响应，请重试` / `No response, try again` | `passwordError` |
| 密码错误（设备回执） | `…:696` | `密码错误，请重试` / `Wrong password, try again` | `passwordError` |
| 改密成功 | `…:708` | `✅ 密码修改成功` / `Password changed` | `editResult` |
| 改密失败 | `…:710` | `❌ ` + error ?: `修改失败` / `Failed` | `editResult` |
| 参数写成功 | `…:758` | `✅ 修改成功` / `Modified successfully` | `editResult` |
| 参数写失败 | `…:759` | `❌ ${error ?: 修改失败/Modification failed}` | `editResult` |
| 参数特征缺失 | `CM:279` | `未找到 $tag 特征` | `editResult` |
| 设备名 >10 字节 | `CM:210` | `名称最长10个字符` | `editResult` |
| UUID 解析失败 / 非 16 字节 | `CM:218,219` | `UUID 格式错误` / `UUID 需要16字节` | `editResult` |
| Interval 越界 | `…:967` | `Interval 编码 1-16` / `Interval code 1-16` | `editResult` |
| 命令特征缺失 | `CM:286,295,300,335,342,349,364,375` | `未找到命令特征` | `recordResult` |
| 命令写失败 | `CM:291,296,301,343,358,370,376` | `写入失败` | `recordResult` |
| 命令回执 status≠0 | `CM:621` | `"命令 0x%02X 失败"` | `recordResult`（经 `onCmdResult(false)`） |
| 读记录失败 | `…:726` | `设备没有数据` / `No data on device` | `recordResult` |
| 解除报警特征缺失 | `CM:193` | `未找到解锁特征` | `unlockResult` + `editResult` |
| 解除报警写失败 | `CM:197` | `写入失败` | 同上 |
| 解除报警失败 | `…:827-828` | `❌ ` + error ?: `解除失败` / `Unlock failed` | `unlockResult` + `editResult` |
| 解除报警成功 | `…:822-823` | `✅ 报警已解除` / `Alarm cleared` | `unlockResult` + `editResult` |
| 设备未连接（解除报警） | `…:1341` | `设备未连接` / `Device not connected` | 同上 |
| 参数读/写回执（FFC4 通用） | `CM:613` | `设备拒绝: $s` | `editResult` |

**`onCmdResult` 的脆弱判定**：`isStartCmd/isStopCmd/isClearCmd/isReadCmd` 全部基于 `message.contains("0x02")` 之类子串匹配（`…:717-720`）。由于失败串也是 `"命令 0x02 失败"`，**失败也会被识别为"开始命令"**，进而 `isRecording = success = false`——行为上恰好正确，但属巧合，Flutter 侧建议改为显式命令码传递（若要求严格 1:1，需保留该副作用）。

**可见性与呈现缺口**：`errorMessage` 会以扫描页顶部红字呈现（`BleScannerScreen.kt:297-303`，且 `SnackbarHostState` 在 `SCAN:191` 建了但从未 `showSnackbar`）；而 `unlockResult`、`deviceRecordCount`、`detailBattery`、`detailFirmware`、`recordDeviceName`、`recordDeviceAddress` 在已读 UI 片段中**无任何消费点**，属"写入后无呈现"。解除报警的实际可见反馈只有详情页顶部 `editResult` 文本。复刻时不要为这些字段臆造 UI，除非另开需求。

---

## J. 状态转换一图流

```mermaid
stateDiagram-v2
    [*] --> ScannerIdle
    ScannerIdle --> Scanning: startScan()\nisScanning=true
    Scanning --> ScannerIdle: stopScan() / 5min timeout(300000ms)\nisScanning=false
    Scanning --> Connecting: connectToDevice(addr)\nconnectingDevices+=addr
    Connecting --> PasswordGate: onConnected(true)\n300ms后读固件/FFD3/FFD4\nshowPasswordDialog=true
    Connecting --> Connecting: onConnected(false) 且 retries<3\n第2次延时1000ms / 第3次延时2000ms\nautoConnect = attempt%2==0
    Connecting --> ScannerIdle: retries>=3\nerrorMessage=连接失败，请重试\n三弹窗收起、三Set移除
    PasswordGate --> PasswordGate: verifyPassword 失败\npasswordError=/3s无响应
    PasswordGate --> DetailPage: 认证成功\nauthenticatedDevices+=addr\n400ms后navigateToDetail
    PasswordGate --> ScannerIdle: dismissPasswordDialog()\n未认证则 disconnectFromDevice
    PasswordGate --> ClearingRecords: clearRecords() 后验证成功\npendingClearAfterPwd=true
    DetailPage --> DetailPage: 参数回读队列\n0x00→0x05, 首条+500ms, 每条+250ms\ndetailParamsLoaded=true(队列空/不支持/10s兜底)
    DetailPage --> DetailPage: 写参数 paramWritePending.add\n500ms后 remove + 全量回读
    DetailPage --> RecordDialogState: showRecordDialog=true
    RecordDialogState --> RecordDialogState: 开始/停止记录 isRecording
    RecordDialogState --> RecordDialogState: 读全部 0x08 流式\n500ms空闲即收尾
    RecordDialogState --> ClearingRecords: 清除需密码
    ClearingRecords --> RecordDialogState: 0x05 回执\nrecordResult=✅/❌
    DetailPage --> ScannerIdle: navigateBack()\ndisconnect→400ms停扫→600ms重扫
    ScannerIdle --> [*]: onCleared() 关全部连接
```

**编号版（等价，便于逐条对照实现）**
1. 空闲扫描页 →（`startScan` 且蓝牙开启、`isScanning=false`）→ 扫描中（`isScanning=true`，5min 后自动停）。
2. 扫描中 →（`connectToDevice`，地址不在两个 Set 内）→ 连接中（`connectingDevices+=addr`，30s 外层 / 15s 内层超时）。
3. 连接中 →（`onConnected(true)`，即 FFD2 CCCD 写完）→ 待验证（`connectedDevices+=addr`、`connectingDevices-=addr`、`showPasswordDialog=true`、`dialogDeviceAddress=addr`、300ms 后读固件/FFD3/FFD4）。
4. 连接中 →（`onConnected(false)` 且 `retries<3`）→ 连接中（延时 1s / 2s，`autoConnect` 交替 false,true,false）。
5. 连接中 →（`retries>=3`）→ 空闲扫描页（`errorMessage=连接失败，请重试`，清三 Set、收三弹窗）。
6. 待验证 →（验证成功）→ 详情页（`authenticatedDevices+=addr`、400ms 后 `navigateToDetail`，`detailParamsLoaded=false` 起进度条）。
7. 待验证 →（验证失败 / 3000ms 无响应）→ 待验证（`passwordError` 赋值，弹窗不关）。
8. 待验证 →（`dismissPasswordDialog`）→ 未认证则直接断开（`disconnectFromDevice`，400ms 停扫 + 600ms 重扫）→ 空闲扫描页。
9. 详情页 →（`readAllDeviceParams` 队列跑完 / 不支持 FFC7 / 10s 兜底）→ 详情页已加载（`detailParamsLoaded=true`，进度条消失）。
10. 详情页 →（任一 `write*` 或 `writeAllParams`）→ 详情页（乐观更新 + `editResult="正在写入…"`；受保护写入在 500ms 后自动全量回读）。
11. 详情页 →（`showRecordDialog`）→ 记录弹窗（读 FFD4/FFD3）。
12. 记录弹窗 →（开始/停止）→ `isRecording` 翻转（以 `onCmdResult`/FFD3 为准）。
13. 记录弹窗 →（读全部 0x08）→ 累积中，500ms 无新帧即收尾 → `records` 更新 + `✅ 共 N 条`。
14. 记录弹窗 →（清空）→ 待验证（`pendingClearAfterPwd=true`）→ 成功 → 发 `0x05`（200ms 后）→ 回到记录弹窗。
15. 详情页 →（`navigateBack` 或断开）→ 空闲扫描页（`showDetailPage=false`、`editResult=null`）。

---

## K. 复刻偏差清单（代码与注释/任务假设不一致处，务必以此为准）

| # | 任务/注释的说法 | 代码实际 | 依据 |
|---|---|---|---|
| 1 | 200ms 去抖（debounce，延迟合并） | **前沿节流**（throttle，丢弃而非延迟），`FILTER_DEBOUNCE_MS=200L` | `…:415-416,441-444` |
| 2 | 注释写"500ms 更新一次" | 常量是 200 | `…:440` vs `…:416` |
| 3 | 按 RSSI 排序 | **完全没有排序** | `…:441-448,578`；`BleScannerScreen.kt:146-169` |
| 4 | 连接超时 15s | **双超时**：Manager 15s + VM 30s | `ble/BluetoothLeConnectionManager.kt:137`；`…:852` |
| 5 | 参数回读逐条 500ms | 首条 500ms，此后**每条 250ms** | `…:1151,803` |
| 6 | `detailDeviceAddress` 字段 | 实际叫 `dialogDeviceAddress` | `…:84` |
| 7 | 升级触发 0xB1 | **源码不存在任何升级/OTA 流程** | 全量 grep 无命中 |
| 8 | 解除报警 "F0CA 0xA7" | 写入体就是单字节 `0xA7`，无前缀 | `ble/BluetoothLeConnectionManager.kt:194` |
| 9 | 读最近 N 条 | `readRecords()` 无 UI 调用方（固定 10 条） | `…:1210-1214`；`RecordDialog.kt:174-197` |
| 10 | 按时间段读（设备命令 0x0A） | VM `readRecordsByTime` 无调用方；UI 走"读全部 + 本地过滤" | `…:1286-1296` vs `…:1227-1234`；`RecordDialog.kt:399-412` |
| 11 | 分块读（CHUNK_SIZE=30） | `startChunkRead` 无调用方 → 整条分块链路不可达 | `…:1236-1243,1245-1273` |
| 12 | `pendingSegmentPick`（按段读取） | 无写入点、无读取点，纯死字段 | `…:125` |
| 13 | `deviceFirstTime`/`deviceLastTime` | 无写入点、无读取点 | `…:119-120` |
| 14 | 报警阈值/温度单位切换 | `updateAlarmThreshold*`、`toggleTemperatureUnit` 均无 UI 调用方 → 阈值恒 `""`，单位恒 `℃` | `…:1352-1372` |
| 15 | `currentDeviceName/currentUuid/currentMajor/currentMinor` | 均无写入点，恒为默认值 | `…:92-95` |
| 16 | "清空记录需密码"是独立弹窗 | 复用同一个 `showPasswordDialog`，靠 `pendingClearAfterPwd` 分流，且**成功后不跳详情页** | `…:685-686,1305` |
| 17 | 扫描与连接互斥 | **无互斥**，仅断开时强制重启扫描 | `…:881-889` |
| 18 | 断开时 `gatt.close()` | **故意不调**，只 `disconnect()`（厂商兼容） | `ble/BluetoothLeConnectionManager.kt:146-148` |
| 19 | 记录进度条 | 无进度条，仅 `recordResult` 文案 + 详情页 `LinearProgressIndicator` 两种不同语义 | `RecordDialog.kt:77-86`；`DeviceDetailScreen.kt:95-98` |
| 20 | `unlockResult` 有 Snackbar 提示 | `unlockResult` **无任何消费点**，用户只能在详情页顶部看到同步赋值的 `editResult`；`errorMessage` 则有红字呈现（扫描页顶部，非 Snackbar） | `DeviceDetailScreen.kt:85-93`；`BleScannerScreen.kt:297-303` |
