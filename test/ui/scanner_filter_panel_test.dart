import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';
import 'package:tag_app/state/app_state.dart';
import 'package:tag_app/ui/scanner_screen.dart';
import 'package:tag_app/ui/widgets/filter_panel.dart';

import '../ble/fake_ble_transport.dart';

/// 锁定「扫描时筛选面板消失」这个 bug 的修复：
/// 面板必须始终在页面上，扫描中的转圈只能占列表区域。
void main() {
  Future<(ProviderContainer, FakeBleTransport)> pumpScanner(
      WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    final transport = FakeBleTransport();
    final container = ProviderContainer(
      overrides: [bleTransportProvider.overrideWithValue(transport)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ScannerScreen()),
      ),
    );
    await tester.pump();
    return (container, transport);
  }

  testWidgets('一进页面筛选面板就是展开的', (tester) async {
    await pumpScanner(tester);

    expect(find.byType(FilterPanel), findsOneWidget);
    expect(find.text('筛选 MAC 地址'), findsOneWidget);
    expect(find.text('筛选 Major'), findsOneWidget);
    expect(find.text('筛选 Minor'), findsOneWidget);
  });

  testWidgets('扫描中且还没有设备时，筛选面板仍然可见（不能被转圈页顶掉）',
      (tester) async {
    final (container, _) = await pumpScanner(tester);
    final controller = container.read(appControllerProvider.notifier);

    await controller.startScan();
    await tester.pump();

    // 前提：确实在扫描，且一台设备都没扫到。
    final AppState state = container.read(appControllerProvider);
    expect(state.isScanning, isTrue);
    expect(state.devices, isEmpty);

    // 转圈只在列表区域。
    expect(find.text('Scanning for BLE devices...'), findsOneWidget);

    // 筛选面板必须还在，且仍是展开状态。
    expect(find.byType(FilterPanel), findsOneWidget);
    expect(find.text('筛选'), findsOneWidget);
    expect(find.text('筛选 MAC 地址'), findsOneWidget);
    expect(find.text('筛选 Major'), findsOneWidget);
    expect(find.text('筛选 Minor'), findsOneWidget);

    await tester.runAsync(() => controller.stopScan());
  });

  testWidgets('扫描过程中扫到设备后，面板仍然在（列表换成设备卡）', (tester) async {
    final (container, transport) = await pumpScanner(tester);
    final controller = container.read(appControllerProvider.notifier);

    await controller.startScan();
    await tester.pump();
    expect(find.text('Scanning for BLE devices...'), findsOneWidget);

    await tester.runAsync(() async {
      transport.emitScan();
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump(const Duration(milliseconds: 400));

    expect(container.read(appControllerProvider).devices, isNotEmpty);
    expect(find.text('Scanning for BLE devices...'), findsNothing);
    expect(find.byType(FilterPanel), findsOneWidget);
    expect(find.text('筛选 MAC 地址'), findsOneWidget);

    await tester.runAsync(() => controller.stopScan());
  });

  testWidgets('手动收起面板后仍可再次展开（toggle 没被扫描逻辑锁死）', (tester) async {
    await pumpScanner(tester);

    expect(find.text('筛选 MAC 地址'), findsOneWidget);
    await tester.tap(find.text('筛选'));
    await tester.pump();
    expect(find.text('筛选 MAC 地址'), findsNothing);
    expect(find.byType(FilterPanel), findsOneWidget);

    await tester.tap(find.text('筛选'));
    await tester.pump();
    expect(find.text('筛选 MAC 地址'), findsOneWidget);
  });
}
