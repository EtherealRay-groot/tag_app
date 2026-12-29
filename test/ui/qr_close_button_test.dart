import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';
import 'package:tag_app/ui/qr_scanner_screen.dart';

import '../ble/fake_ble_transport.dart';

void main() {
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
}
