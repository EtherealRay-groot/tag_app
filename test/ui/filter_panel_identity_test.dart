// iOS 在 GATT 读回前没有可信的 Major/Minor：筛选面板的
// Major/Minor 输入框必须禁用，MAC 输入框不受影响。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';
import 'package:tag_app/ui/widgets/filter_panel.dart';

import '../ble/fake_ble_transport.dart';

void main() {
  testWidgets('enableIdentityFilter=false：Major/Minor 输入框禁用，MAC 可用',
      (tester) async {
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
            body: FilterPanel(
              expanded: true,
              onToggle: () {},
              deviceCount: 0,
              enableIdentityFilter: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    TextField fieldOf(String hint) => tester.widget<TextField>(
          find
              .ancestor(
                of: find.text(hint),
                matching: find.byType(TextField),
              )
              .first,
        );
    expect(fieldOf('筛选 Major').enabled, isFalse);
    expect(fieldOf('筛选 Minor').enabled, isFalse);
    expect(fieldOf('筛选 MAC 地址').enabled, isTrue);
  });
}
