# 二维码扫描关闭按钮安全区布局设计

## 背景

二维码扫描页的关闭按钮当前使用固定 `top: 16`。在状态栏较高、带挖孔或刘海的 Android 设备上，按钮可能进入系统状态栏区域，导致视觉位置过高并影响点击。

参考实现 `D:\Flutter\KL_connect\lib\ui\qr_scanner_screen.dart` 已将关闭按钮放入 `SafeArea`，使按钮自动避开顶部系统 inset。

## 目标与范围

- 仅调整二维码扫描页左上角关闭按钮的位置。
- 关闭按钮的外观、尺寸、点击行为保持不变。
- 扫描框、顶部提示、底部提示和闪光灯按钮不改变位置。
- 在存在顶部安全区时，按钮整体位于安全区下方；无安全区时保持原有 16dp 边距。

## 实现方案

在现有 `Positioned(top: 16, left: 16)` 内包裹 `SafeArea(bottom: false, right: false)`，沿用 KL_connect 的布局方式。这样保留固定的水平边距和 16dp 的安全区外间距，同时由 Flutter 根据 `MediaQuery.padding.top` 自动下移按钮。

## 测试与验收

- 新增 widget 回归测试，构造顶部 padding 为 48dp 的 `MediaQuery`，断言关闭图标的顶部坐标 `>= 48dp`。
- 运行该测试及全量 Flutter 测试。
- 运行 `flutter analyze lib test`，无 analyzer issue。

