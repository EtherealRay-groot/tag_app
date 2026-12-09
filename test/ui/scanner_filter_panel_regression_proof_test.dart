import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';
import 'package:tag_app/ui/widgets/filter_panel.dart';
import 'package:tag_app/ui/widgets/status_card.dart';

import '../ble/fake_ble_transport.dart';

/// 反向验证：用「扫描中替换整个 body」的老写法，证明
/// scanner_filter_panel_test 里的断言确实能抓到这个 bug（会失败）。
/// 这里只复刻老代码的分支结构，不 import 被修的页面。
void main() {
  testWidgets('老写法（替换整个 body）下筛选面板确实会消失', (tester) async {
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
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final state = ref.watch(appControllerProvider);
                // 老代码：扫描中且没有设备 → return 转圈，整个 body 被替换，
                // FilterPanel 根本不会被 build。
                if (state.isScanning && state.devices.isEmpty) {
                  return const Center(child: Text('Scanning for BLE devices...'));
                }
                return const Column(children: [
                  FilterPanel(expanded: true, onToggle: _noop, deviceCount: 0),
                ]);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // 未扫描时面板在。
    expect(find.byType(FilterPanel), findsOneWidget);

    await container.read(appControllerProvider.notifier).startScan();
    await tester.pump();

    // 老写法下这里就会找不到面板——正是被修复的 bug。
    expect(find.byType(FilterPanel), findsNothing);
    expect(find.byType(StatusCard), findsNothing);

    await tester.runAsync(
        () => container.read(appControllerProvider.notifier).stopScan());
  });
}

void _noop() {}
