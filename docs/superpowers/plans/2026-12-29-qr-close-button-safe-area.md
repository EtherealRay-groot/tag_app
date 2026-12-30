# 二维码扫描关闭按钮安全区布局 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将二维码扫描页关闭按钮移到顶部安全区下方，避免被状态栏/挖孔区域遮挡。

**Architecture:** 保持 `QrScannerScreen` 的现有扫描、相机和按钮行为不变，只在关闭按钮的 `Positioned` 内容外包裹 `SafeArea(bottom: false, right: false)`。新增 widget 回归测试通过带 48dp 顶部 padding 的 `MediaQuery` 验证关闭图标不会进入状态栏区域。

**Tech Stack:** Flutter、Dart、flutter_test、Riverpod、mobile_scanner。

## Global Constraints

- 只调整二维码扫描页关闭按钮的位置。
- 关闭按钮外观、尺寸、点击行为保持不变。
- 扫描框、提示文字和闪光灯按钮位置不改变。
- 顶部安全区存在时，关闭图标顶部必须不小于安全区高度；无安全区时保留原有 16dp 边距。

---

### Task 1: 添加关闭按钮安全区回归测试

**Files:**
- Create: `test/ui/qr_close_button_test.dart`
- Reference: `lib/ui/qr_scanner_screen.dart`

**Interfaces:**
- Consumes: `QrScannerScreen`、`bleTransportProvider`、`FakeBleTransport`。
- Produces: 可复现顶部状态栏遮挡问题的 widget 测试。

- [ ] **Step 1: Write the failing test**

创建测试，使用 `ProviderContainer` 覆盖 `bleTransportProvider`，在 `MediaQueryData(size: Size(400, 800), padding: EdgeInsets.only(top: 48))` 中挂载 `QrScannerScreen`，然后断言关闭图标顶部不小于 48dp：

```dart
testWidgets('关闭按钮位于状态栏下方', (tester) async {
  final transport = FakeBleTransport();
  final container = ProviderContainer(
    overrides: [bleTransportProvider.overrideWithValue(transport)],
  );
  addTearDown(container.dispose);
  addTearDown(transport.dispose);

  const statusBar = 48.0;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 800),
            padding: EdgeInsets.only(top: statusBar),
          ),
          child: const QrScannerScreen(),
        ),
      ),
    ),
  );
  await tester.pump();

  final rect = tester.getRect(find.byIcon(Icons.close));
  expect(rect.top, greaterThanOrEqualTo(statusBar));
});
```

- [ ] **Step 2: Run test to verify it fails**

Run from `D:\Flutter\tag_app`:

```powershell
$env:FLUTTER_SUPPRESS_ANALYTICS='true'; $env:PUB_CACHE='D:\Flutter\cache'; & 'D:\Flutter\flutter\bin\flutter.bat' test test/ui/qr_close_button_test.dart
```

Expected: FAIL because the current fixed `top: 16` places the 44dp close button at top 16, which is above the simulated 48dp status bar.

- [ ] **Step 3: Commit the test-only red state**

```powershell
git add test/ui/qr_close_button_test.dart
git commit -m "test: 覆盖二维码关闭按钮状态栏布局"
```

### Task 2: 用 SafeArea 修复关闭按钮布局

**Files:**
- Modify: `lib/ui/qr_scanner_screen.dart:150-160`
- Test: `test/ui/qr_close_button_test.dart`

**Interfaces:**
- Consumes: Task 1 的失败回归测试。
- Produces: 顶部安全区下方的关闭按钮；点击仍调用 `appControllerProvider.notifier.closeQrScanner()`。

- [ ] **Step 1: Write minimal implementation**

将关闭按钮从当前结构：

```dart
Positioned(
  top: 16,
  left: 16,
  child: _circleButton(...),
)
```

改为：

```dart
Positioned(
  top: 16,
  left: 16,
  child: SafeArea(
    bottom: false,
    right: false,
    child: _circleButton(...),
  ),
)
```

保留 `_circleButton` 的 `size: 44`、颜色、图标和关闭回调不变。

- [ ] **Step 2: Run the focused test to verify it passes**

```powershell
$env:FLUTTER_SUPPRESS_ANALYTICS='true'; $env:PUB_CACHE='D:\Flutter\cache'; & 'D:\Flutter\flutter\bin\flutter.bat' test test/ui/qr_close_button_test.dart
```

Expected: PASS。

- [ ] **Step 3: Commit the implementation**

```powershell
git add lib/ui/qr_scanner_screen.dart test/ui/qr_close_button_test.dart
git commit -m "fix: 调整二维码关闭按钮避开状态栏"
```

### Task 3: 全量验证

**Files:**
- Verify: `lib/ui/qr_scanner_screen.dart`
- Verify: `test/ui/qr_close_button_test.dart`

**Interfaces:**
- Consumes: Task 2 的布局修复。
- Produces: 全量测试与静态分析通过的提交。

- [ ] **Step 1: Run analyzer**

```powershell
$env:FLUTTER_SUPPRESS_ANALYTICS='true'; $env:PUB_CACHE='D:\Flutter\cache'; & 'D:\Flutter\flutter\bin\flutter.bat' analyze lib test
```

Expected: `No issues found!`。

- [ ] **Step 2: Run all tests**

```powershell
$env:FLUTTER_SUPPRESS_ANALYTICS='true'; $env:PUB_CACHE='D:\Flutter\cache'; & 'D:\Flutter\flutter\bin\flutter.bat' test
```

Expected: all tests pass, including `qr_close_button_test.dart`。

- [ ] **Step 3: Review final diff and status**

```powershell
git diff HEAD~2..HEAD -- lib/ui/qr_scanner_screen.dart test/ui/qr_close_button_test.dart
git status --short
```

Expected: only the intended SafeArea wrapper and regression test are present; no temporary files remain.

- [ ] **Step 4: Commit any required formatting-only adjustment**

If `dart format` reports a needed formatting change, run:

```powershell
& 'D:\Flutter\flutter\bin\dart.bat' format lib/ui/qr_scanner_screen.dart test/ui/qr_close_button_test.dart
git add lib/ui/qr_scanner_screen.dart test/ui/qr_close_button_test.dart
git commit -m "style: 格式化二维码扫描布局代码"
```

Otherwise, do not create an extra commit.

## Self-Review

- Spec coverage: SafeArea wrapper, unchanged button behavior/appearance, 48dp regression test, analyzer and full test verification are covered by Tasks 1–3.
- Placeholder scan: no TBD/TODO or unspecified implementation steps remain.
- Type consistency: the test uses existing `QrScannerScreen`, `bleTransportProvider`, and `FakeBleTransport`; production callback remains unchanged.
- Scope: one UI layout bug and one regression test; no unrelated refactoring.
