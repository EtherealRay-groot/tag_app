# 01 · 协议层档案（BP2001 BLE Beacon / Tag_Config v1.0）

> 路径基准：所有 `相对路径:行号` 均相对原工程根 `D:\AndroidStudioProjects\Tag_Config_v1.0\`。
> 代码基准：`app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt`（690 行，全文已读）、`app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt`（1482 行，全文已读）。
> 文档基准：`蓝牙配置协议.md`（BP02_V2.1，GATT 层，48 行）、`Beacon Protocol BP2001v1.01.md`（正文标题为 BP2001v1.02，广播层，42 行）、`CLAUDE.md`（工程说明，仅作交叉印证）。
> 引用简写展开（正文中 `CM:x` / `VM:x` 即下列完整相对路径）：
> - `CM` = `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt`
> - `VM` = `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt`
> 以下"代码事实"与"文档事实"分开标注；两者冲突处集中在 §9，**以代码为准复刻行为**，以文档为准解释语义。

---

## 1. 精确 UUID 常量全集

CM 中 UUID 全部硬编码为 `0000xxxx-0000-1000-8000-00805F9B34FB` 展开形式（`app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:31-62`）：

```text
服务
  FFC0 = 0000FFC0-0000-1000-8000-00805F9B34FB   // CM:31
  FFA0 = 0000FFA0-0000-1000-8000-00805F9B34FB   // CM:32
  FFD0 = 0000FFD0-0000-1000-8000-00805F9B34FB   // CM:33
  DIS  = 0000180A-0000-1000-8000-00805F9B34FB   // CM:61  (标准 Device Information Service)

FFC0 下特征
  FFC1 = 0000FFC1-0000-1000-8000-00805F9B34FB   // CM:36
  FFC2 = 0000FFC2-0000-1000-8000-00805F9B34FB   // CM:37
  FFC3 = 0000FFC3-0000-1000-8000-00805F9B34FB   // CM:38
  FFC4 = 0000FFC4-0000-1000-8000-00805F9B34FB   // CM:39
  FFC7 = 0000FFC7-0000-1000-8000-00805F9B34FB   // CM:40
  FFC8 = 0000FFC8-0000-1000-8000-00805F9B34FB   // CM:41
  F0CA = 0000F0CA-0000-1000-8000-00805F9B34FB   // CM:42

FFA0 下特征
  FFA1 = 0000FFA1-0000-1000-8000-00805F9B34FB   // CM:45
  FFA2 = 0000FFA2-0000-1000-8000-00805F9B34FB   // CM:46
  FFA3 = 0000FFA3-0000-1000-8000-00805F9B34FB   // CM:47
  FFA6 = 0000FFA6-0000-1000-8000-00805F9B34FB   // CM:48
  FFA7 = 0000FFA7-0000-1000-8000-00805F9B34FB   // CM:49
  FFA8 = 0000FFA8-0000-1000-8000-00805F9B34FB   // CM:50

FFD0 下特征
  FFD1 = 0000FFD1-0000-1000-8000-00805F9B34FB   // CM:53
  FFD2 = 0000FFD2-0000-1000-8000-00805F9B34FB   // CM:54
  FFD3 = 0000FFD3-0000-1000-8000-00805F9B34FB   // CM:55
  FFD4 = 0000FFD4-0000-1000-8000-00805F9B34FB   // CM:56

其它
  CCCD          = 00002902-0000-1000-8000-00805F9B34FB  // CM:58
  Firmware Rev  = 00002A26-0000-1000-8000-00805F9B34FB  // CM:62 (DIS 内)
```

---

## 2. A · GATT 服务/特征总表（代码实际绑定的集合）

绑定发生在 `onServicesDiscovered`：`app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:439-479`。

| 服务 | 特征 | 属性（代码用法） | 用途 | 数据格式（写入/读出） | 来源 |
| --- | --- | --- | --- | --- | --- |
| FFC0 | FFC1 | Write | 广播模式切换 | `24 31 XX`，XX=0x30/0x31/0x32/0x33 | CM:272-276；`蓝牙配置协议.md:17` |
| FFC0 | FFC2 | Write | 修改设备名称 | `24` + ASCII 名称，名称字节 ≤10 | CM:208-212；`蓝牙配置协议.md:18` |
| FFC0 | FFC3 | Write | 密码登录/修改 | `24 00` + pwd ASCII / `24 01` + pwd ASCII | CM:169-188；`蓝牙配置协议.md:19` |
| FFC0 | FFC4 | Notify（写 CCCD 开） | 命令响应（所有 FFC0/FFA0 写操作的 ACK） | ASCII 文本 `24 xxxx yyyy 0D 0A` | CM:597-615；`蓝牙配置协议.md:20` |
| FFC0 | FFC7 | Write | 触发读参数 | `24 XX`（XX=参数码 0x00~0x05） | CM:265-268；`蓝牙配置协议.md:23` |
| FFC0 | FFC8 | Notify（写 CCCD 开） | 读参数响应 | `24 code data...`（解析时忽略首字节） | CM:248-261,590-596；`蓝牙配置协议.md:24` |
| FFC0 | F0CA | Write | 解除报警（本 App 唯一用法） | 单字节 `A7` | CM:192-199；`CLAUDE.md:40,134` |
| FFA0 | FFA1 | Write | 改 iBeacon UUID | `24` + 16 字节 UUID | CM:215-221；`蓝牙配置协议.md:32` |
| FFA0 | FFA2 | Write | 改 Major | `24` + 2 字节（**大端**：`v>>8, v`） | CM:224-226；`蓝牙配置协议.md:33` |
| FFA0 | FFA3 | Write | 改 Minor | `24` + 2 字节（**大端**） | CM:229-231；`蓝牙配置协议.md:34` |
| FFA0 | FFA6 | Write | 改广播间隔 | `24` + 1 字节编码（1~16） | CM:203；`蓝牙配置协议.md:37` |
| FFA0 | FFA7 | Write | 改发射功率 | `24` + 1 字节编码（1~8 有效） | CM:205；`蓝牙配置协议.md:38` |
| FFA0 | FFA8 | Write | 改参考功率 | `24` + 1 字节（有符号，负值补码） | CM:234-236；`蓝牙配置协议.md:39` |
| FFD0 | FFD1 | Write | 记录类命令入口 | 见 §4 命令表 | CM:283-377 |
| FFD0 | FFD2 | Notify（写 CCCD 开） | 记录命令响应 + 记录数据流 | `cmd status data_len_hi data_len_lo payload...` | CM:616-672 |
| FFD0 | FFD3 | Read | 记录状态 | 1 字节：`0x01`=正在记录，`0x00`=停止 | CM:64-65,391-400,495-505 |
| FFD0 | FFD4 | Read | 记录间隔 | 2 字节**大端**秒数 | CM:380-388,506-513 |
| DIS 0x180A | 0x2A26 | Read | 固件版本字符串 | UTF-8 文本，`trim()` | CM:241-245,490-494 |

**文档中存在但代码从未绑定的特征**（复刻时可标记为"协议有、App 未用"）：
- `FFC5`（加速度传感器参数，写 `24 00/01 yyyy`，读 `00/01 yyyy`，yyyy=移动时广播间隔 20~10000ms）：`蓝牙配置协议.md:21`
- `FFC6`（温湿度传感器参数，`24 00/01 yyyy`，yyyy=采样间隔 3~3600 秒）：`蓝牙配置协议.md:22`
- `FFA4`（用户数据 6 字节，当前版本未使用）：`蓝牙配置协议.md:35`
- `FFA5`（CompanyId，`24 xxxx`，如 0x004C）：`蓝牙配置协议.md:36`

CM 中确实没有 FFC5/FFC6/FFA4/FFA5 常量（CM:31-62 全量常量已核对），故 §A 的"能力"只对代码绑定项成立。

### 2.1 CCCD / 连接就绪时序（复刻时必须照抄，否则收不到数据）

1. `STATE_CONNECTED` → `discoverServices()`（CM:417-425）。
2. 服务发现成功 → 延迟 **300ms** → `requestMtu(247)`（CM:474-478）。不等 MTU 成功。
3. `onMtuChanged`（成功或失败都继续）→ 延迟 **300ms** → 依次写 CCCD：先 FFC4，再 FFC8，再 FFD2（CM:517-556）。
4. `onDescriptorWrite` 用 `ffd2CccdWritten` 标志串行推进（代码不校验回调对应哪个特征）：标志为 false 时先写 FFD2 CCCD 并置位；标志已置位时下一个 `onDescriptorWrite` 即回调 `onConnected(true)`，且 `connectedNotified` 防重入（CM:568-584）。FFD2 无 CCCD 时也直接回调成功（CM:578-582）。
5. ViewModel 收到连接成功 → 延迟 **300ms** → `readFirmwareVersion()` + `readRecordingStatus()` + `readRecordInterval()`（VM:632-636）。

---

## 3. B · 广播包解析

### 3.1 完整广播/扫描响应字节布局（文档样本，可作单测向量）

`Beacon Protocol BP2001v1.01.md:9-22`（Advertising Data）：

| 文档原文偏移 | 长度 | 字段 | 样本值 | 说明 |
| --- | --- | --- | --- | --- |
| 0 | 1 | Data Length | `02` | |
| 1 | 1 | AD Type | `01` | Flags |
| 2 | 1 | Flag Data | `06` | |
| 3 | 1 | Data Length | `1A` | 26 |
| 4 | 1 | AD Type | `FF` | Manufacturer Specific |
| 5-6 | 2 | Company ID | `4C 00` | 文档写作 `0x4C00`（小端）= `0x004C`（Apple） |
| 7 | 1 | Beacon Type | `02` | |
| 8 | 1 | Data Length | `15` | 21 |
| 9-24 | 16 | UUID | `FDA50693A4E24FB1AFCFC6EB07647825` | |
| 25-26 | 2 | Major | `2A40` | 文档偏移列写法有误，见 §3.3 |
| 27-28 | 2 | Minor | `0001` | |
| 29 | 1 | "RSSI@1m"→实为复合状态字节 | `79` | 见 §3.4 |

> 上表偏移列照抄文档原文。按 `Data Length=0x1A`（结构总长 27 字节）重算，**正确绝对偏移**为：UUID 9-24、Major **22-23**、Minor **24-25**、状态字节 **26**；文档的 25/27/29 越界，见 §3.3 的说明。

`Beacon Protocol BP2001v1.01.md:28-42`（Scan Response）：

| 绝对偏移 | 长度 | 字段 | 样本值 | 说明 |
| --- | --- | --- | --- | --- |
| 0 | 1 | Data Length | `02` | |
| 1 | 1 | AD Type | `0A` | Tx Power Level |
| 2 | 1 | Tx Power | `00` | 0 dBm |
| 3 | 1 | Data Length | `0D` | 13 = 1(type) + 12(value) |
| 4 | 1 | AD Type | `16` | Service Data |
| 5-6 | 2 | Service UUID | `4C 4B` | 文档写作 `0x4C4B`，括号注明"小端 Service UUID: 4B4C" |
| 7-8 | 2 | 电池电压 | `0B BA` | **大端**，`0x0BBA`=3002 mV |
| 9 | 1 | 广播间隔编码 | `08` | 8×100ms = 800ms |
| 10 | 1 | 发射功率 | `00` | 0 dBm |
| 11-16 | 6 | MAC | `F0 C8 90 02 10 9B` | 正序 |
| 17 | 1 | Data Length | `08` | |
| 18 | 1 | AD Type | `09` | Complete Local Name |
| 19-25 | 7 | 设备名 | `K02109b` | ASCII/UTF-8 |

### 3.2 AD Type 0x16（Service Data）逐字节偏移表 — 代码解析口径

代码按 **AD structure 的 value 相对偏移** 解析（`parseSensorData`，VM:332-359）：value 长度必须 ≥ **12**，否则整条结构跳过（VM:334）。

| value 内偏移 | 长度 | 字段 | 端序 | 代码读取 | 典型值/换算 | 来源 |
| --- | --- | --- | --- | --- | --- | --- |
| 0-1 | 2 | Service UUID | 小端存放，字节序 `4C 4B` | 逐字节比对 `0x4C`,`0x4B` | = 16 位值 `0x4B4C` | VM:336-337；`Beacon Protocol BP2001v1.01.md:35` |
| 2-3 | 2 | 电池电压 mV | **大端** | `(d[2]<<8) or d[3]` | `0x0BD9`=3033 mV → 显示 3.033V | VM:339-341；`Beacon Protocol BP2001v1.01.md:36` |
| 4 | 1 | 广播间隔编码 | — | `d[4] and 0xFF` | ×100 ms，见 §5.3 | VM:342；`Beacon Protocol BP2001v1.01.md:37` |
| 5 | 1 | 发射功率 dBm | 有符号语义（见 §8 第 11 条） | `d[5].toInt()`（**保留 byte 符号**） | 0 = 0 dBm | VM:344,352；`Beacon Protocol BP2001v1.01.md:38` |
| 6-11 | 6 | MAC 地址 | 正序 | 各字节 `%02X` 拼接，**无冒号** | `F0C89002109B` | VM:345-346；`Beacon Protocol BP2001v1.01.md:39` |

取值优先级（VM:352）：`txPowerLevel = if (d[5] != 0) d[5] else AD 0x0A 的 value[0]`。若设备连 0x0A 都没有且 d[5]==0，则为初始值 `0`（VM:304）。

### 3.3 AD Type 0xFF（Manufacturer Data）逐字节偏移表 — 代码解析口径

`parseSensorData` 中 0xFF 分支（VM:314-329），按 **value 相对偏移**：

| value 内偏移 | 长度 | 字段 | 端序 | 代码读取 | 样本 | 来源 |
| --- | --- | --- | --- | --- | --- | --- |
| 0-1 | 2 | Company ID | 小端，字节 `4C 00` | **不解析**（仅注释） | `0x004C` | VM:316；`Beacon Protocol BP2001v1.01.md:16` |
| 2 | 1 | Beacon Type | — | 不解析（仅注释） | `0x02` | VM:316；`Beacon Protocol BP2001v1.01.md:17` |
| 3 | 1 | Data Length | — | 不解析（仅注释） | `0x15`=21 | VM:316；`Beacon Protocol BP2001v1.01.md:18` |
| 4-19 | 16 | iBeacon UUID | 正序（大端显示） | `v[4..19]` → 32 位大写 HEX 串 | `FDA50693A4E24FB1AFCFC6EB07647825` | VM:317-318 |
| 20-21 | 2 | Major | **大端** | `(v[20]<<8) or v[21]` | `0x2A40`=10816 | VM:319 |
| 22-23 | 2 | Minor | **大端** | `(v[22]<<8) or v[23]` | `0x0001`=1 | VM:320 |
| 24 | 1 | 复合状态字节（原 iBeacon Measured Power 位） | — | 见 §3.4 | `0x79` | VM:324-328；`CLAUDE.md:117,122` |

长度门槛：`v.size >= 24` 才取 UUID/Major/Minor（VM:317），`v.size >= 25` 才读状态字节（VM:324）。

> **文档偏移列错误**：`Beacon Protocol BP2001v1.01.md:20-22` 把 Major/Minor/状态写在绝对偏移 25/27/29，但同表 Data Length=`0x1A`(26) 只允许结构总长 27 字节；按 25+2/27+2/29+1 会越界。正确绝对偏移为 22-23/24-25/26；代码用的 value 相对偏移 20-21/22-23/24 与 iBeacon 标准一致，**以代码为准**。

### 3.4 状态字节（0xFF value[24]）位定义

| 位 | 含义 | 代码判定 | 来源 |
| --- | --- | --- | --- |
| bit0 | 按键：1=拆卸（资产标签类）/ 1=SOS 报警（工卡类） | `(b and 0x01) != 0` → `isButtonPressed` | VM:327；`Beacon Protocol BP2001v1.01.md:22` |
| bit1 | 加速度：1=运动，0=未运动；无传感器时恒 0 | `(b and 0x02) != 0` → `isMoving` | VM:326；`Beacon Protocol BP2001v1.01.md:22` |
| bit2-bit7 | 电量：6 位，0.1V 单位（如 `011110`=30 → 3.0V） | **代码不解析**，电量一律取 0x16 的 mV | `Beacon Protocol BP2001v1.01.md:22`（代码未用） |

**关键：该字节不是 RSSI。** 当状态字节为 `0x79` 时按有符号 RSSI 解读会得到 121，按无符号电量解读得 bit7..2=`011110`=30 → 3.0V。`CLAUDE.md:117,122` 明确警告。

### 3.5 设备识别判据（必须精确）

- 判据 = 存在 **AD Type 0x16** 且其 value 长度 ≥ 12 且 value[0]==`0x4C` 且 value[1]==`0x4B`（VM:211-222；对应 `hasBP2001ServiceData` VM:261-269 的 `0x4C`/`0x4B` 逐字节比对）。
- 线上字节顺序是 `4C 4B`；作为 16 位小端值它是 `0x4B4C`；`蓝牙配置协议.md:7` 的"基准服务 UUID `0000xxxx-...`"不参与识别。文档写法 `0x4C4B`（`Beacon Protocol BP2001v1.01.md:35`）是"字节串字面写法"，注释也写明"little-endian Service UUID: 4B4C"。
- **不**用 AD 0xFF、Company ID、设备名做识别。`scanRecordQuickCheck` 只对 0x16 置位（VM:210-223）。
- 后果：**只收到 Advertising（无 Scan Response）时 0x16 不存在 → 设备不显示在列表**（`scanCallback` 里 `if (!isBP2001) return`，VM:553-554）。0x16 位于 Scan Response 中（`Beacon Protocol BP2001v1.01.md:28-42`），所以必须拿到 SCAN_RSP。
- 文档阈值是 `valueLen >= 12`（VM:213-214），注意用 `length-1` 计算，不复制数组。

### 3.6 设备名兜底解析（AD 0x08 / 0x09）

优先级（VM:556-558）：
1. `result.scanRecord?.deviceName`（系统解析）
2. 手动解析 AD 0x08（Shortened Local Name）或 0x09（Complete Local Name）—— `scanRecordQuickCheck` 顺手提取（VM:224-232），独立实现见 `parseDeviceNameFromScanRecord`（VM:175-192）
3. `device.name`（需 try/catch，可能抛 SecurityException）
4. 全空 → 字符串 `"Unknown"`（VM:565）

解析细节：`length = bytes[i] and 0xFF`；`length==0` 或 `i+length+1 > size` 即停；名称字节区间 `i+2 .. i+length+1`（长度 `length-1`）；UTF-8 解码后 `trim()`，空串视为 null（VM:178-191）。0x08 与 0x09 **等价**，先到先得（VM:225：仅当 `deviceName == null` 才赋值）。

### 3.7 其它 AD 结构与辅助解析

- **AD 0x0A**（Tx Power Level）：`txPower = value[0].toInt()`（**保留 byte 符号**，VM:313）。设备列表显示 `${txPowerLevel} dBm`（`app/src/main/java/com/tag/config/BleScannerScreen.kt:779`）。
- **AD 0x01**（Flags）→ 字符串，仅用于"原始数据"展开面板（VM:275-288）：bit0 LimitedDiscoverable、bit1 GeneralDiscoverable、bit2 BrEdrNotSupported、bit3 SimultaneousLeBrEdr、bit4 SimultaneousLeBrEdrController；无位命中时输出 `0x%02X` 原值。
- **AD 结构通用遍历** `parseAdStructures`（VM:241-254）：`length==0` 或越界即 break；结构 = `(length, type, value=copyOfRange(i+2, i+length+1))`；`i += length+1`。UI 在解析前会裁掉尾部 `0x00` 填充（`app/src/main/java/com/tag/config/BleScannerScreen.kt:836-846`）。
- **UI 解析出的字段名/状态字段**（供 1:1 复刻 Flutter 侧模型）：`BleScannerUiState`/`SensorData` 定义见 VM:69-139 / VM:1407-1417；`SensorData` 字段：`intervalCode`(默认 5)、`txPowerLevel`(0)、`macAddress`("")、`battery`(0,mV)、`uuidHex`("")、`major`(0)、`minor`(0)、`isMoving`(false)、`isButtonPressed`(false)。

### 3.8 扫描参数（影响能否收到 0x16）

- `ScanSettings.SCAN_MODE_LOW_LATENCY` + `setUseHardwareFilteringIfSupported(false)`（关硬件去重，让每次广播都回调），filter 传 `null`（VM:492-503）。源码注释：nRF Connect 同样用 null 且能收到 Scan Response（VM:502）。
- 5 分钟自动停止（VM:154,499）。
- 权限：Android 12+ `BLUETOOTH_SCAN` + `BLUETOOTH_CONNECT` + `ACCESS_FINE_LOCATION`，**故意不加 `neverForLocation`**；12 以下只要 `ACCESS_FINE_LOCATION`（VM:158-169；`CLAUDE.md:132`）。

---

## 4. C · 命令协议总表

### 4.1 统一约定

- FFC0/FFA0 上的参数类写命令都以 `0x24` 打头（`蓝牙配置协议.md:46`）。**没有长度字节、没有校验和**，长度由 BLE 包长隐式给出。
- 所有 FFC0/FFA0 写命令的应答走 **FFC4 Notify**，ASCII 文本，形如 `24 xxxx yyyy 0D 0A`（`蓝牙配置协议.md:20`），其中 `xxxx`=`@0`(成功)/`&0`(失败)/`&#`(断开)，`yyyy`=目标特征短 UUID。
- 所有 FFD0 记录命令的应答走 **FFD2 Notify**，二进制帧头 `cmd status len_hi len_lo`。
- 读参数走 **FFC7 写 → FFC8 Notify**，二进制。
- 升级指令 `B1` 在文档里属于 F0CA，但**本 App 从未发送**（全仓 grep 无 `0xB1`）；本 App 对 F0CA 只发 `A7`。

### 4.2 命令表

| 命令名 | 请求字节（HEX，逐字节） | 目标特征 | 响应特征 | 响应格式 | 成功判据 |
| --- | --- | --- | --- | --- | --- |
| 密码登录 | `24 00` + pwd ASCII（例：4 位密码 → `24 00 31 32 33 34`，共 6 字节） | FFC3 | FFC4 | ASCII `24 40 30 43 33 0D 0A` 即 `$@0C3\r\n` | 字符串 `.trim().contains('@')` 且 `endsWith("C3")` |
| 修改密码 | `24 01` + newPwd ASCII | FFC3 | FFC4 | 同上，`...C3` | 同上（内部 `pendingChangePwd` 区分回调） |
| 广播模式切换 | `24 31 XX`（XX=30/31/32/33） | FFC1 | FFC4 | `...C1` | 含 `@` |
| 修改设备名称 | `24` + name(ASCII, ≤10B)（2~11 字节） | FFC2 | FFC4 | `...C2` | 含 `@` |
| 读参数 | `24 XX`（XX=00·UUID/01·Major/02·Minor/03·RSSI@1M/04·发射功率/05·广播间隔） | FFC7 | FFC8 | `24 code data...` | 二进制，无 `$@` 判据 |
| 改 UUID | `24` + 16 字节 UUID（17 字节） | FFA1 | FFC4 | `...A1` | 含 `@` |
| 改 Major | `24` + `hi` + `lo`（大端，3 字节） | FFA2 | FFC4 | `...A2` | 含 `@` |
| 改 Minor | `24` + `hi` + `lo`（3 字节） | FFA3 | FFC4 | `...A3` | 含 `@` |
| 改广播间隔 | `24` + code（2 字节，code=0x01~0x10，即十进制 1~16） | FFA6 | FFC4 | `...A6` | 含 `@` |
| 改发射功率 | `24` + code（2 字节） | FFA7 | FFC4 | `...A7` | 含 `@` |
| 改参考功率 | `24` + 有符号值（2 字节，如 -60 → `24 C4`） | FFA8 | FFC4 | `...A8` | 含 `@` |
| 解除报警 | `A7`（1 字节，**无 0x24 前缀**） | F0CA | FFC4 | `$@0CA` / `$&0CA` | 含 `@` 且 `endsWith("CA")` |
| 升级模式触发 | `B1`（1 字节） | F0CA | 未知 | — | **未实现**，仅文档：`蓝牙配置协议.md:16` |
| 读设备信息 | `01` | FFD1 | FFD2 | `01 status len_hi len_lo` + 文本 payload | `raw[1]==0`；payload 当固件版本 UTF-8 |
| 开始记录 | `02` + ts(4B **大端** epoch 秒) + intervalSec(2B **大端**)（共 7 字节） | FFD1 | FFD2 | `02 00 ...` | `raw[1]==0` |
| 停止记录 | `03` | FFD1 | FFD2 | `03 00 ...` | `raw[1]==0` |
| 清空设备记录 | `05` | FFD1 | FFD2 | `05 00 ...` | `raw[1]==0` |
| 读最近 N 条 | `07` + count（N=10） | FFD1 | FFD2 | `07 00 len_hi len_lo` + N×8B | `raw[1]==0`，记录解析见 §6 |
| 流式读全部 | `08` | FFD1 | FFD2 | 多帧，`dataLen=0` 表示批次边界 | `raw[1]==0` + 空闲 500ms 收尾 |
| 分块读 | `08` + startIndex(2B 大端) + count(2B 大端)（共 5 字节） | FFD1 | FFD2 | 同上 | 同上（**该路径实际不可达**，见 §6.5） |
| 按时间读 | `0A` + start(4B 大端) + end(4B 大端)（共 9 字节） | FFD1 | FFD2 | 同 0x08 | **UI 从不发送**，见 §6.5 |
| 取消推流 | `09` | FFD1 | — | 无 | 无（`cancelStream()` 全仓无调用点） |

### 4.3 FFC4 响应分发（精确匹配顺序）

代码见 CM:597-615：

1. `s = String(raw, Charsets.US_ASCII).trim()`；`ok = s.contains('@')`；失败消息固定为 `"设备拒绝: $s"`（CM:598-600）。
2. `s.endsWith("C3")` → 密码结果：若 `pendingChangePwd` 为真走 `onChangePwdResult`，否则 `onPwdResult`（CM:602-609）。
3. `s.endsWith("CA")` → `onUnlockResult`（CM:610-612）。
4. `s.matches(Regex(".*(C[12]|A[1-3678])$"))` → `onParamResult`（CM:613）。
   - 覆盖 C1、C2、A1、A2、A3、A6、A7、A8。**未覆盖 A4/A5**（代码根本不写这两个特征）。
5. 不匹配任何分支的响应被静默丢弃。

### 4.4 FFD2 响应解析（精确）

CM:616-672：

```
cmd    = raw[0] & 0xFF
ok     = raw.size > 1 && raw[1] == 0        // 失败提示 "命令 0x%02X 失败"
dataLen= (raw[2] & 0xFF) << 8 | (raw[3] & 0xFF)     // 大端
```
- `cmd ∈ {0x07,0x08,0x0A}` 且 `raw.size >= 4` → 记录流（§6）。
- `cmd == 0x01` 且 `raw.size > 4` → 固件信息：`infoBytes = raw[4 .. 4+dataLen-1]`，UTF-8 `trim()`，非空则当固件版本（CM:657-668）。
- 其它 → `onCmdResult(true, "命令 0x%02X 成功")`（CM:669-671）。

### 4.5 FFC8 响应解析（精确）

CM:590-596：要求 `raw.size >= 2`；`code = raw[1] & 0xFF`；`data = raw[2 until size]`。**首字节 `0x24` 不校验**。ViewModel 按 code 分派（VM:768-802）：

| code | 字段 | 解析 | 目标状态 |
| --- | --- | --- | --- |
| 0x00 | UUID | 全部字节 `%02X` 拼接 | `detailUuid` |
| 0x01 | Major | `(data[0]<<8) + data[1]`（需 ≥2B） | `detailMajor` |
| 0x02 | Minor | 同上 | `detailMinor` |
| 0x03 | RSSI@1m（参考功率） | `raw=data[0]`；`if raw>127 raw-256` | `detailMeasurePower` |
| 0x04 | 发射功率 | 有符号转换后 `txPowerDbmToCode(dbm)` 转回编码 | `detailTxPower` |
| 0x05 | 广播间隔 | `(data[0]<<8) + data[1]` | `detailInterval` |

保护：`code ∈ {0x03,0x04,0x05}` 时若地址在 `paramWritePending` 集合内则**丢弃**回读值（VM:783,790,797），防止刚写入的参数被旧值覆盖。每次响应后固定延迟 **250ms** 读下一项（VM:803）。

---

## 5. D · 参数项完整清单

### 5.1 可写参数（FFA0 / FFC0 侧）

| 参数 | 特征 | 字节偏移/宽度 | 取值范围（代码校验） | 默认值 | 单位 | 显示/换算 | 来源 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 设备名称 | FFC2 | `24` + 1..10 字节 ASCII | 长度 ≤10（超出报 `名称最长10个字符`） | UI state `currentDeviceName=""` | — | 原样显示 | CM:208-212；VM:92；`蓝牙配置协议.md:18` |
| 密码 | FFC3 | `24 00/01` + ASCII | 长度 ≥4（`密码至少4位`） | `currentPassword=""` | — | 详情页在 `currentPassword` 为空时显示 `********` | CM:169-188；VM:907-910,933-936；`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:162` |
| iBeacon UUID | FFA1 | `24` + 16 字节 | 必须恰好 16 字节（可含 `-`/空格，发送前剔除） | `""` | — | 32 位大写 HEX | CM:215-221；`蓝牙配置协议.md:32` |
| Major | FFA2 | `24` + 2 字节大端 | 0~65535 | `0` | — | 十进制 | CM:224-226；`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:278-283`；`蓝牙配置协议.md:33` |
| Minor | FFA3 | `24` + 2 字节大端 | 0~65535 | `0` | — | 十进制 | CM:229-231；`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:287-292`；`蓝牙配置协议.md:34` |
| 广播间隔 | FFA6 | `24` + 1 字节编码 | 编码 1~16（`Interval 编码 1-16`） | state `currentIntervalCode=5`；`SensorData.intervalCode=5` | 编码×100ms（1~10） | 见 §5.3 | CM:203；VM:90,967,1408；`蓝牙配置协议.md:37` |
| 发射功率 | FFA7 | `24` + 1 字节编码 | 编码 1~8 | state `currentTxPower=4`；detail 兜底 `2` | dBm | 见 §5.4 | CM:205；VM:91,1103；`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:46-51`；`蓝牙配置协议.md:38` |
| 参考功率 RSSI@1m | FFA8 | `24` + 1 字节**有符号**（补码） | UI 选择 -100~-30（71 项）；文档 -1~-127 | `detailMeasurePower=0` | dBm | `${v} dBm` | CM:234-236；VM:105；`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:148-158`；`蓝牙配置协议.md:39` |
| 广播模式 | FFC1 | `24 31 XX` | XX ∈ {0x30,0x31,0x32,0x33} | `detailMode="iBeacon"` | — | 0x30 iBeacon / 0x31 Eddystone / 0x32 不可连接 / 0x33 可连接 | CM:272-276；VM:1072-1080；`蓝牙配置协议.md:17` |
| 记录间隔（启动记录时下发） | FFD1 | `02` 帧末 2 字节大端 | UI 按钮 3/10/30/60/300/600 s；state `coerceIn(1,3600)` | `recordInterval=3` | 秒 | 按钮文字 `3秒/10秒/30秒/1分钟/5分钟/10分钟` | CM:285-292；VM:113,1197-1199；`app/src/main/java/com/tag/config/RecordDialog.kt:90-126` |

### 5.2 只读参数

| 参数 | 特征 | 格式 | 解析 | 来源 |
| --- | --- | --- | --- | --- |
| 记录状态 | FFD3 | 1 字节 | `raw[0]&0xFF == 0x01` → `isRecording=true`；`0x00` → false；空值 → false | CM:65,495-505 |
| 记录间隔 | FFD4 | 2 字节大端秒 | `(raw[0]<<8) + raw[1]`，需 `size>=2`，否则忽略 | CM:506-513 |
| 固件版本 | DIS 0x2A26 | UTF-8 文本 | `String(value, UTF_8).trim()` | CM:490-494 |
| 固件版本（备源） | FFD2 cmd=0x01 | 帧头 + 文本 | 见 §4.4 | CM:657-668 |

### 5.3 广播间隔编码表（1:1 复刻用）

| 编码 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 实际 | 100ms | 200ms | 300ms | 400ms | 500ms | 600ms | 700ms | 800ms | 900ms | 1000ms | 1500ms | 2000ms | 2500ms | 3000ms | 5000ms | 10000ms |

- 显示字符串（`intervalCodeToDisplay`，VM:1429-1441）：`1..10 → "${code*100} ms"`；`11→"1.5 s"`、`12→"2 s"`、`13→"2.5 s"`、`14→"3 s"`、`15→"5 s"`、`16→"10 s"`；其它走线性 `code*100ms` 再格式化为 `ms`/`s`/`x.y s`（小数取 `(ms%1000)/100`，只保留 1 位）。
- 毫秒换算（`intervalCodeToMs`，VM:1423）：`code * 100`。
- 两套 UI 文案不完全一致：详情页 `10 → "1 s"`（`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:55`）；扫描卡片为 `1000 ms`（`"${code*100} ms"`，VM:1430）；参数弹窗为 `1000ms`（无空格，`app/src/main/java/com/tag/config/ParamDialog.kt:141`）。复刻时按各自位置照抄。
- 设备列表卡片里显示 `Interval: ${intervalCodeToDisplay(...)}`（`app/src/main/java/com/tag/config/BleScannerScreen.kt:783`）；详情页行名 `Broadcast Interval`（`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:136`）。

### 5.4 发射功率编码表（两套，必须区分）

**协议编码（FFA7 / 详情页 / 回读）**：`txPowerDbmToCode`（VM:1444-1447）与 `txPowerLabels`（`app/src/main/java/com/tag/config/DeviceDetailScreen.kt:46-51`）：

| 编码 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 其它 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| dBm | +4 | 0 | -4 | -8 | -12 | -16 | -20 | -40 | → 2（默认 0 dBm） |

> `蓝牙配置协议.md:38` 写 "xx=1~7：对应 4/0/-4/-8/-12/-16/-20/-40 dBm"，值与项数不符（8 个值 vs 1~7）；代码明确 1~8，**以代码为准**。

**ParamDialog 的另一套字节（Eddystone 风格，直接写入 `24 xx`）**（`app/src/main/java/com/tag/config/ParamDialog.kt:175-187`）：

| 字节 | 0x7F | 0x09 | 0x08 | 0x07 | 0x06 | 0x05 | 0x04 | 0x03 | 0x02 | 0x01 | 0x00 | 0xFF | 0xFB | 0xF7 | 0xEE | 0xD1 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 标签 | Auto (~0 dBm) | +9.5 dBm | +8.5 | +7.5 | +6.5 | +5.5 | +4.5 | +3.5 | +2.5 | +1.5 | 0 dBm | -0.5~-1 | -5 | -9 | -18 | -47 |

⚠️ 该弹窗与详情页共用 `writeTxPwr(byte)`（CM:205 → `24 xx`），因此同一 App 存在两种互不兼容的功率字节语义（例：`0x09` 在弹窗表示 +9.5 dBm，在 FFA7 编码里表示 -20 dBm）。复刻时若要保持 1:1 行为，两处都照抄并保留此不一致。

### 5.5 温度/湿度/电量的显示换算

| 量 | 原始 | 换算 | 显示格式 | 来源 |
| --- | --- | --- | --- | --- |
| 记录温度 | `RecordEntry.temperature`（已是 °C Float，见 §6） | 摄氏；华氏 = `C*9/5+32` | `"%.2f%s".format(v, unit.symbol)`，symbol `℃`/`℉` | VM:1375-1379,1479-1482；`app/src/main/java/com/tag/config/RecordDialog.kt:449-452,481` |
| 记录湿度 | `Int` 0~255 | 原值 | `"${humidity}%"` | `app/src/main/java/com/tag/config/RecordDialog.kt:486` |
| 电池（广播） | `battery` mV（0x16 大端 2 字节） | `mV/1000f` | `Battery: ` + `"%.3f".format(V)` + `V`（例 `3.002V`） | `app/src/main/java/com/tag/config/BleScannerScreen.kt:788` |
| 电池（详情页） | `detailBattery` mV | 未换算，仅存 int | 详情页未展示电量行 | VM:1098 |
| 温度单位开关 | `temperatureUnit` 默认 `CELSIUS` | 切换 Celsius↔Fahrenheit | 广播/详情页共用一个 state（跨设备） | VM:133,1368-1372 |

单位枚举：`enum class TemperatureUnit(val symbol: String) { CELSIUS("℃"), FAHRENHEIT("℉") }`（VM:1479-1482）。

---

## 6. E · 记录数据（RecordEntry）字节布局与读取流程

### 6.1 模型

```kotlin
data class RecordEntry(
    val timestamp: Long,      // epoch 秒
    val temperature: Float,   // 摄氏度，= tempRaw/100
    val humidity: Int         // 0..255，%
)
```
`app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:685-690`

### 6.2 单条记录 8 字节布局（小端）

解析循环 CM:640-653：`while (off + 8 <= raw.size)`，`off` 从 **4** 起，每轮 `off += 8`。

| 记录内偏移 | 长度 | 字段 | 端序 | 代码 | 说明 |
| --- | --- | --- | --- | --- | --- |
| 0-3 | 4 | timestamp（epoch 秒，u32） | **小端**（源码注释"Flash 中记录为小端序存储"） | `b0 + (b1<<8) + (b2<<16) + (b3<<24)` | CM:642-645 |
| 4-5 | 2 | 温度原始值 | **小端**，按 **int16 有符号** 解释 | `tempRaw.toShort().toFloat() / 100f` | CM:646-647 |
| 6 | 1 | 湿度 % | — | `raw[off+6] & 0xFF` | CM:648 |
| 7 | 1 | 未使用（对齐填充） | — | 跳过 | CM:651（步进 8 隐含） |

### 6.3 帧结构（FFD2）

```
[0] cmd (0x07/0x08/0x0A)
[1] status (0=OK)
[2..3] data_len 大端（=本条通知里记录区的字节数）
[4..] N × 8 字节记录（N = data_len/8，代码实际按 raw.size 循环，不强校验 data_len）
```
CM:616-655。

### 6.4 流式读取状态机（复刻必须逐条还原）

1. 发命令前 `resetReadState()`：清空 `accumulatedRecords`、`hasReceivedRecords=false`、`recordsFinalized=false`、`dataLenZeroCount=0`、移除并清空空闲计时器（CM:307-314）。
2. 收到帧，`dataLen == 0`：
   - 若 `cmd ∈ {0x08,0x0A}` 且 `hasReceivedRecords == false` → **直接 return**（忽略流式推送开头的空 ack 包，CM:626-629）。
   - 若 `recordsFinalized` → return。
   - 否则 `dataLenZeroCount++`，视作**批次边界**，**重置 500ms 空闲计时器**继续等下一批（CM:631-634）。
3. 收到帧，`dataLen > 0`：`dataLenZeroCount=0`，追加解析记录，置 `hasReceivedRecords=true`，重置 500ms 空闲计时器（CM:635-655）。
4. 空闲 **500ms**（`BATCH_IDLE_TIMEOUT_MS`，CM:68）无新帧 → 认定传输结束：`recordsFinalized=true`，把累积列表整体回调 `onRecordsResult`（CM:316-330）。
5. ViewModel 收到回调整体替换 `records`，并把 `deviceRecordCount` 设为 `records.size`（VM:744-755）。
6. `readRecentRecords(10)`：`07 0A`（CM:333-337；VM:1213 传 10）。
7. `readAllRecordsStream()`：`08`（CM:340-344），UI"所有记录"与"按时间读取"都用它（VM:1217-1234）。

### 6.5 分块读取（存在但不可达）

- 命令：`08` + startIndex(2B BE) + count(2B BE)，`CHUNK_SIZE = 30`（CM:347-359；VM:156）。
- 续读条件（VM:1251-1252）：`records.size >= CHUNK_SIZE && (expectedTotal == 0 || accumulated < expectedTotal)`，续读起点 `readChunkNextIndex`，直到不足 30 条为止。
- 但入口 `startChunkRead()`（VM:1236-1243）**在整仓无任何调用点**（grep 仅定义处命中），且两个读全部入口都显式把 `readChunkAddress = null`（VM:1222,1232），故 `onChunkReceived` 实际不会触发。复刻时保留代码形态即可，不要指望设备走这条路径。
- 同理 `readRecordsByTime()`（`0A` 帧，CM:362-371）在 VM 有包装（VM:1286-1296），但 UI 的"按时间读取"调用的是 `readAllRecordsForTime()` → `readAllRecordsStream()`（VM:1227-1234；`app/src/main/java/com/tag/config/RecordDialog.kt:186-189`），然后在本地按 `timestamp in start..end` 过滤（`app/src/main/java/com/tag/config/RecordDialog.kt:403-406`）。**即 `0x0A` 从不发送。**
- `cancelStream()`（`09`，CM:303-306）全仓无调用点。

### 6.6 记录里的"标记记录"（UI 层语义，非协议文档）

`app/src/main/java/com/tag/config/RecordDialog.kt:418-433` 用魔数把某些记录识别为分隔标记，**解析层不加区分，全部当普通记录**：

| 判定 | 条件 | 显示标签 | 显示颜色 |
| --- | --- | --- | --- |
| 段起始 | `temperature > 100f && humidity == 255` | `[起始]` / `[Start]` | primary |
| 间隔标记 | `humidity == 0xEE`（238） | `[间隔]` / `[Interval]` | tertiary |
| 段结束 | `temperature < -100f && humidity == 0` | `[结束]` / `[End]` | error |

- 温度阈值对应的原始值：`>100.00℃` 即 tempRaw > 10000（0x2710）；`<-100.00℃` 即 tempRaw（有符号）= 0x8000 类负值（-327.68℃）。
- 标记行使背景为 `tertiaryContainer.copy(alpha=0.4f)`；非标记行按 `i%2` 交替 `surface` / `surfaceVariant@0.3`（`app/src/main/java/com/tag/config/RecordDialog.kt:444-448`）。
- 行首若 `isSegmentStart` 且非首项，插入 24dp 空隙（`app/src/main/java/com/tag/config/RecordDialog.kt:437-439`）。
- 最多只渲染**最后 10 条**（`displayItems.takeLast(10)`，`app/src/main/java/com/tag/config/RecordDialog.kt:435`），标题固定带"（最近10条）/ records (last 10)"（`app/src/main/java/com/tag/config/RecordDialog.kt:409-411`）。
- 时间格式 `yyyy-MM-dd HH:mm:ss`，默认时区，`timestamp*1000`（`app/src/main/java/com/tag/config/RecordDialog.kt:440-442`）。
- 报警着色：非标记记录且温度低于 `alarmThresholdLow` 或高于 `alarmThresholdHigh`（字符串转 Float，可为空）→ error 色（`app/src/main/java/com/tag/config/RecordDialog.kt:453-461`）。

---

## 7. F · 超时 / 重试 / 节流常量全表

### 7.1 ConnectionManager

| 常量/字面量 | 值 | 含义 | 位置 |
| --- | --- | --- | --- |
| 连接超时（GATT 层） | **15000 ms** | `connect()` 后 15s 内未 `STATE_CONNECTED` → 回调 `onConnected(false)` 触发重试 | `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:129-137` |
| `BATCH_IDLE_TIMEOUT_MS` | **500 ms** | 记录批次间无数据 → 判定传输结束 | `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:68` |
| MTU 请求值 | **247** | `requestMtu(247)` → 载荷 244 字节 | `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:476` |
| MTU 前延迟 | **300 ms** | 服务发现完成后延迟再请求 MTU（鸿蒙兼容） | `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:474-478` |
| CCCD 写前延迟 | **300 ms** | `onMtuChanged` 后延迟写 FFC4、FFC8 的 CCCD（FFD2 的 CCCD 随后在 `onDescriptorWrite` 中写），鸿蒙兼容 | `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:522-555` |
| `RECORDING_STATUS_MARKER` | **0x01** | FFD3 字节值：1=正在记录，0=停止 | `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:65` |
| 超时重试次数（本类） | 0 | CM 只上报失败，不自行重试 | `app/src/main/java/com/tag/config/ble/BluetoothLeConnectionManager.kt:417-437` |

### 7.2 ViewModel

| 常量/字面量 | 值 | 含义 | 位置 |
| --- | --- | --- | --- |
| `SCAN_PERIOD` | **300000 ms（5 分钟）** | 扫描自动停止 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:154,499` |
| `CHUNK_SIZE` | **30** | 分块读取每次请求记录数 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:156` |
| `MAX_CONNECTION_RETRIES` | **3** | 连接失败最大重试次数 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:394,651` |
| 单次连接尝试超时 | **30000 ms** | 超时则 `close()` 触发断开→重试（鸿蒙连接慢） | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:844-852` |
| 重试退避 | 第 2 次 **1000 ms**，其余 **2000 ms** | `val delay = if (nextAttempt == 2) 1000L else 2000L` | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:658-663` |
| autoConnect 交替 | 偶数次 `true`，奇数次 `false` | `attempt % 2 == 0`；第 1 次直连、第 2 次后台、第 3 次直连 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:619-620` |
| `FILTER_DEBOUNCE_MS` | **200 ms** | 设备列表刷新去抖（注释里写"最多每 500ms"是旧文案，常量是 200） | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:415-416,443` |
| 连接成功后延迟读取 | **300 ms** | 读固件/记录状态/记录间隔 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:632-636` |
| 密码验证无响应超时 | **3000 ms** | 3s 内仍无结果 → 错误文案 `设备无响应，请重试` / `No response, try again` | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:924-928` |
| 密码成功后进详情页 | **400 ms** | `navigateToDetail` 延迟 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:700` |
| 详情页补读固件+getInfo | **800 ms** | `readFirmwareVersion()` + `getInfo()` | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1110-1113` |
| 参数回读重试 | **1000 ms** | 首次发现无 FFC7/FFC8 时延迟再试一次 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1119-1123` |
| 参数加载兜底 | **10000 ms** | 10s 后强置 `detailParamsLoaded=true` | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1129-1133` |
| 参数队列启动延迟 | **500 ms** | `readAllDeviceParams` 后延迟发第一项 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1148-1152` |
| 参数逐项间隔 | **250 ms** | 每收到一个 FFC8 响应后延迟读下一项 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:803` |
| 写间隔→写功率间隔 | **300 ms** | `writeAllParams` 先 interval 再 txPower（参数弹窗"确认修改"） | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:972-973` |
| 参数写保护窗口 | **500 ms** | `paramWritePending` 加入后 500ms 移除并触发回读 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1028-1034,1045-1051,1062-1068` |
| 清空记录下发延迟 | **200 ms** | 密码通过后延迟发 `0x05`，避免在 GATT 回调线程直接写 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1326-1328` |
| 断开后重扫 | **400 ms** → stopScan/cancelDiscovery → **600 ms** → startScan | 避开蓝牙栈缓存 | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:881-889` |
| 分块读取起始 | `0` 索引 + 30 条 | `readRecordsChunk(0, 30)` | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1242` |
| RSSI 过滤默认 | `rssiFilter = 60` → 阈值 **-100 dBm**；`0` → **-40 dBm** | `threshold = -(filter + 40)` | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:71,438` |
| 记录间隔 coerce | **1 ~ 3600 秒** | `recordInterval` | `app/src/main/java/com/tag/config/ble/BluetoothLeViewModel.kt:1197-1199` |
| 记录间隔 UI 选项 | 3 / 10 / 30 / 60 / 300 / 600 秒 | 两行按钮 | `app/src/main/java/com/tag/config/RecordDialog.kt:90-126` |

### 7.3 扫描过滤默认值（UI state，复刻需同步）

`BleScannerUiState` 默认值（VM:69-139）：`isScanning=false`、`rssiFilter=60`、`filterText=""`、`majorFilter=""`、`minorFilter=""`、`currentIntervalCode=5`、`currentTxPower=4`、`currentPassword=""`、`detailMode="iBeacon"`、`detailParamsLoaded=false`、`recordInterval=3`、`deviceInterval=0`、`temperatureUnit=CELSIUS`、`alarmThresholdLow=""`、`alarmThresholdHigh=""`。

MAC 过滤规则：`filterText.trim().replace(":","").uppercase()`，与 `device.address.replace(":","")` 做 `contains` 匹配（`app/src/main/java/com/tag/config/BleScannerScreen.kt:144,152,164`）——即过滤时**忽略冒号**。

---

## 8. G · 设备/固件特殊行为与坑（逐条可验）

1. **小米/红米不调 `gatt.close()`**：`close()` 只 `disconnect()`，注释明确"gatt.close() 会损坏蓝牙控制器状态，导致设备不再广播"，让系统自行回收（CM:141-148；`CLAUDE.md:123`）。复刻时 `disconnect()` 后不得 `close()`。
2. **旧固件没有 F0CA**：`chUnlock == null` → `onUnlockResult(false, "未找到解锁特征")`，不崩溃（CM:192-199）。已知支持机型/固件：KTBB818-K + `KLB0111v3.01`（`CLAUDE.md:134`）。旧固件从 Unknown Service 里拿不到 F0CA 是常态。
3. **F0CA 的语义随固件不同**：文档 `蓝牙配置协议.md:16` 说 F0CA 写 `B1` = 进入升级模式；`CLAUDE.md:40` 说 F0CA：`A7`=解锁、`B1`=升级。本 App 只发 `A7`（CM:194），**没有任何升级流程、DFU 代码或 B1 字节**（全仓 grep `0xB1` 无命中）。复刻若需要"升级"按钮，属于新增功能而非复刻。
4. **状态字节 ≠ RSSI**：0xFF value[24] 是复合字节（bit7-2 电量 0.1V / bit1 运动 / bit0 按键），代码只取 bit1/bit0（VM:322-328）。按有符号 RSSI 解析会得到错误值（`CLAUDE.md:117,122`）。
5. **MAC 两种格式**：`detailDeviceMac` 来自广播 0x16 value[6..11]，格式 `AABBCCDDEEFF`（**无冒号**，VM:345-346,1096）；`connections` 的 key 是 Android 地址 `AA:BB:CC:DD:EE:FF`（**有冒号**）。禁止用 `detailDeviceMac` 查连接池，必须用 `dialogDeviceAddress`（`CLAUDE.md:135`）。设备列表左侧显示的是带冒号的 `device.address`（`app/src/main/java/com/tag/config/BleScannerScreen.kt:738`）。
6. **固件版本有两个来源，后到覆盖**：① DIS `0x2A26` 读特征（CM:241-245,490-494）；② `getInfo`(`0x01`) 的 FFD2 文本 payload（CM:299-302,657-668）。VM 在连接成功 +300ms 读一次 DIS（VM:632-636），进详情页 +800ms 再读 DIS 并同时 `getInfo()`（VM:1110-1113），两者都写入 `deviceFirmwares[address]` 且都更新 `detailFirmware`（VM:805-808）——**最后返回者胜出**，UI 不做版本比较。
7. **鸿蒙兼容延迟**：服务发现后 300ms 才 `requestMtu`，MTU 回调后 300ms 才写 CCCD；且 MTU 失败也继续（CM:474-478,517-555）。注释见 CM:474、CM:522。
8. **连接就绪靠 CCCD 写回调而非 `STATE_CONNECTED`**：`connectedNotified` 防重入；`onDescriptorWrite` 不校验是哪个特征的 CCCD，只按 `ffd2CccdWritten` 标志推进（CM:568-584）。若设备无 CCCD（`getDescriptor(CCCD)==null`），仍会回调成功（CM:549-554,577-582）。
9. **FFD2 的 `status != 0` 即失败**，失败文案 `命令 0x%02X 失败`，VM 再翻译成中文"设备没有数据"（针对 0x07/0x08 失败，VM:716-728）。
10. **FFC4 判成功只看 `'@'`**：`$@0CA` 成功、`$&0CA` 失败；`s.contains('@')`（CM:599）。因此任何含 `@` 的字符串都算成功，复刻时保持同一判据，不要改成"等于 `$@0`"。
11. **AD 0x16 的 d[5] 用 `toInt()` 保留符号**（VM:344），而 0xFF 状态字节用 `and 0xFF`（VM:325）。两处口径不同，复刻时注意：功率为负时（如 `0xF4` = -12）`toInt()` 得 -12，直接当 dBm 显示，`txPowerDbmToCode(-12)` = 5（VM:1445）。若错用无符号，-12 会变 244 → `txPowerDbmToCode(244)` 落到默认 2（0 dBm），详情页显示错误。
12. **`hasBP2001ServiceData` 的判定顺序**：先判 `value.size < 12` 再判 `type == 0x16`（VM:261-269），对非 0x16 结构也会做长度判断——逻辑结果正确但实现冗余；实际扫描热路径用的是 `scanRecordQuickCheck`（VM:200-239）。
13. **必须能收到 Scan Response**：识别只认 0x16（在 Scan Response 里），需关闭硬件去重 + 不加 `neverForLocation` 权限（VM:494-495；`CLAUDE.md:132`）。
14. **`getInfo` 不解析记录条数/首末时间**：`deviceRecordCount` 只由 `records.size` 赋值（VM:751,1269），`deviceFirstTime`/`deviceLastTime` 声明后**从未赋值**（VM:119-120）——FFD2 cmd=0x01 的 payload 只被当固件文本（CM:657-668）。
15. **开始记录用手机本地时间**：`ts = System.currentTimeMillis()/1000` 大端 4 字节（CM:287-289）。协议里没有独立的"校时"命令；设备时钟只在这一刻被设置。时区不做转换。
16. **清空记录需要密码**：`clearRecords()` 置 `pendingClearAfterPwd=true` 并弹密码框，密码成功后走 `executeClearRecords()` 才发 `0x05`（VM:1298-1329,684-703）。若之前已验证过（`authenticatedDevices`）仍会重新弹框——流程未复用已认证状态。
17. **参数弹窗与详情页的功率编码冲突**（§5.4）、**间隔显示文案差异**（`1000ms` vs `1 s`）都是既有行为，1:1 复刻需保留。
18. **FFC5/FFC6/FFA4/FFA5 未实现**：文档有、App 无（§2）。设备若依赖 FFC5 的"移动时广播间隔"或 FFC6 的"采样间隔"，本 App 无法配置。
19. **`BleDevice.equals/hashCode` 包含 `scanRecordBytes`**（VM:40-62）：每帧广播都产生新对象，列表项永远不相等 → 复刻时若在 Flutter 侧用 `==` 判重需注意（原 App 靠 `scannedDevices[address]` 覆盖实现去重）。
20. **停止扫描保留已连接设备**：重启扫描时只清掉未连接的 key（VM:481-483；`CLAUDE.md:129`）。

---

## 9. 文档 vs 代码 冲突清单（复刻裁决表）

| # | 冲突点 | 文档 | 代码 | 裁决 |
| --- | --- | --- | --- | --- |
| 1 | FFA7 功率编码范围 | `1~7` 对应 8 个 dBm 值（`蓝牙配置协议.md:38`） | `1..8` → +4/0/-4/-8/-12/-16/-20/-40（VM:1444-1447） | 用代码 |
| 2 | 0xFF 的 Major/Minor/状态偏移 | 绝对 25/27/29（`Beacon Protocol BP2001v1.01.md:20-22`） | value 相对 20-21/22-23/24（VM:319-325） | 用代码 |
| 3 | 状态字节 bit7-2 电量 | 协议定义 6 位电量（`Beacon Protocol BP2001v1.01.md:22`） | 完全不解析，电量取 0x16 mV（VM:339-341） | 用代码 |
| 4 | 广播协议版本号 | 文件名 v1.01，正文标题 v1.02（`Beacon Protocol BP2001v1.01.md:3`） | 注释统一写 BP2001v1.01（VM:291,1394） | 不影响字节 |
| 5 | F0CA 用途 | 升级触发 `B1`（`蓝牙配置协议.md:16`） | 解除报警 `A7`（CM:194） | 用代码 |
| 6 | 传感器特征 FFC5/FFC6 | 存在且定义完整（`蓝牙配置协议.md:21-22`） | 未绑定 | 用代码（记为未实现） |
| 7 | 密码命令长度 | "6 字节"（`蓝牙配置协议.md:19`，即 4 位密码） | 不校验长度，仅要求 ≥4 位（VM:907） | 长度隐式，按实际字节发 |
| 8 | 间隔显示 10 号 | 1000ms（`蓝牙配置协议.md:37`） | 详情页 `"1 s"`，扫描卡片 `"1000 ms"` | 分位置照抄 |

---

## 10. Dart/Flutter 复刻要点（字节级）

1. 所有多字节整数的端序**不统一**，必须逐字段照抄：命令里的 Major/Minor/时间戳/间隔/count/data_len = **大端**；记录体时间戳与温度 = **小端**；0x16 电池 = **大端**；0xFF Major/Minor = **大端**；Company ID / Service UUID 按字节序字面处理（`4C 00` / `4C 4B`）。
2. 有符号处理点：0x16 `d[5]` 保留符号（Kotlin `Byte.toInt()`）；0xFF 状态字节 `&0xFF`；FFC8 0x03/0x04 做 `>127 → -256`；记录温度按 `int16` 小端再 `/100`；FFA8 写入负值用补码（Dart 用 `v & 0xFF`）。
3. 一个"ACK 通道"映射：FFC0/FFA0 写 → 等 **FFC4** 文本 ACK（判 `@` + 后缀）；FFD0 写 → 等 **FFD2** 二进制 ACK（判 `raw[1]==0`）；FFC7 写 → 等 **FFC8**（`code=data[1]`）。三条通道相互独立，不要混用。
4. 记录读取结束不是由"最后一帧"标志位决定，而是 **500ms 空闲超时** + `dataLen==0` 重置计时器；并且要忽略流式首帧的空 ack。
5. 连接成功应以 `onDescriptorWrite`（`ffd2CccdWritten` 已置位）为准，而不是 `STATE_CONNECTED`；并保留 300ms/300ms 的鸿蒙兼容延迟与 `requestMtu(247)`。
6. 断开只 `disconnect()`，不 `close()`（小米/红米）。
7. 设备识别 = AD 0x16 value 前两字节 `4C 4B` 且 value 长度 ≥ 12；无 Scan Response 即不显示设备。
8. 记录标记记录（起始/间隔/结束）是 UI 层用温度/湿度魔数推断的，解析层不得过滤。
