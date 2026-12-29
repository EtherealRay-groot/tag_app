// 锁定详情页灵敏度行的可见性、默认值/回显、编辑弹窗校验与确认写入。
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_controller.dart';
import 'package:tag_app/state/app_state.dart';
import 'package:tag_app/ui/detail_screen.dart';
import 'package:tag_app/ui/widgets/detail_row.dart';

class _FakeAppController extends AppController {
  _FakeAppController(this._initial, this.written);

  final AppState _initial;
  final List<int> written;

  @override
  AppState build() => _initial;

  @override
  Future<void> writeAccelThreshold(int value) async {
    written.add(value);
    final id = state.activeDeviceId;
    final device = id == null ? null : state.devices[id];
    if (id == null || device == null) return;
    state = state.copyWith(
      devices: {
        ...state.devices,
        id: device.copyWith(
          detail: device.detail.copyWith(accelThreshold: value),
        ),
      },
      editResult: '✅ 传感器灵敏度已修改为 $value',
    );
  }
}

AppState _state({required bool supported, int? threshold}) {
  const id = 'f0:20:26:12:09:01';
  final device = DeviceState(
    id: id,
    name: 'K02109b',
    rssi: -50,
    scanIntervalMs: 100,
    timestamp: 1700000000000,
    rawAd: Uint8List(0),
    adStructures: const [],
    conn: ConnStatus.connected,
    authenticated: true,
    paramsLoaded: true,
    detail: DeviceDetail(
      mac: 'F0C89002109B',
      name: 'K02109b',
      uuid: 'FDA50693A4E24FB1AFCFC6EB07647825',
      major: 10816,
      minor: 1,
      txPowerCode: 1,
      intervalCode: 8,
      measurePower: 0,
      supportsAccelThreshold: supported,
      accelThreshold: threshold,
      password: '1234',
    ),
  );
  return AppState(
    devices: {id: device},
    order: const [id],
    activeDeviceId: id,
    showDetailPage: true,
  );
}

Future<List<int>> _pumpDetail(
  WidgetTester tester, {
  required bool supported,
  int? threshold,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  final written = <int>[];
  final controller = _FakeAppController(
    _state(supported: supported, threshold: threshold),
    written,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appControllerProvider.overrideWith(() => controller)],
      child: const MaterialApp(home: DetailScreen()),
    ),
  );
  await tester.pump();
  return written;
}

Finder _rowEditIcon() {
  final row = find.ancestor(
    of: find.text('Sensor Sensitivity'),
    matching: find.byType(DetailRow),
  );
  return find.descendant(of: row, matching: find.byIcon(Icons.edit));
}

TextField _dialogField(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

void main() {
  testWidgets('带 FFA9 且已回读：显示数值，弹窗回显，确认后写入', (tester) async {
    final written = await _pumpDetail(tester, supported: true, threshold: 30);

    expect(find.text('Sensor Sensitivity'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);

    await tester.tap(_rowEditIcon());
    await tester.pumpAndSettle();
    expect(find.text('Sensor Sensitivity'), findsNWidgets(2)); // 行 + 弹窗标题
    expect(_dialogField(tester).controller!.text, '30');

    await tester.enterText(find.byType(TextField), '100');
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();

    expect(written, [100]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('30'), findsNothing);
  });

  testWidgets('未读到值：显示 --，弹窗默认 30；0/256 被拦截且不发写入', (tester) async {
    final written = await _pumpDetail(tester, supported: true, threshold: null);

    final row = find.ancestor(
      of: find.text('Sensor Sensitivity'),
      matching: find.byType(DetailRow),
    );
    expect(find.descendant(of: row, matching: find.text('--')), findsOneWidget);

    await tester.tap(_rowEditIcon());
    await tester.pumpAndSettle();
    expect(_dialogField(tester).controller!.text, '30');

    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.text('确认'));
    await tester.pump();
    expect(find.text('灵敏度阈值必须为 1~255'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(written, isEmpty);

    await tester.enterText(find.byType(TextField), '256');
    await tester.tap(find.text('确认'));
    await tester.pump();
    expect(find.text('灵敏度阈值必须为 1~255'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(written, isEmpty);

    // 改为合法值后弹窗关闭并写入；行值随之更新。
    await tester.enterText(find.byType(TextField), '1');
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(written, [1]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Sensor Sensitivity'),
          matching: find.byType(DetailRow),
        ),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('设备无 FFA9：不显示灵敏度行', (tester) async {
    await _pumpDetail(tester, supported: false, threshold: 30);

    expect(find.text('Sensor Sensitivity'), findsNothing);
    expect(find.byType(DetailRow), findsWidgets);
    // 其它行仍在
    expect(find.text('Measure Power'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });
}
