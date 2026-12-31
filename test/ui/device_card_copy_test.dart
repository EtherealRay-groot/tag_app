// 锁定「原始数据」复制按钮的行为：
// 复制内容是去掉尾部 0x00 填充后的紧凑 HEX（无空格），与界面展示的字节一致。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';
import 'package:tag_app/state/app_state.dart';
import 'package:tag_app/ui/widgets/device_card.dart';

/// 真机 K120901 的广播（与 nRF Connect 抓包一致，58 字节）。
List<int> realAd() => [
      0x02, 0x01, 0x06,
      0x1A, 0xFF, 0x4C, 0x00, 0x02, 0x15,
      0xFD, 0xA5, 0x06, 0x93, 0xA4, 0xE2, 0x4F, 0xB1,
      0xAF, 0xCF, 0xC6, 0xEB, 0x07, 0x64, 0x78, 0x25,
      0x26, 0x12, 0x09, 0x01, 0xC5,
      0x12, 0x16, 0x4C, 0x4B, 0x0A, 0xDA, 0x0A, 0x00,
      0xF0, 0x20, 0x26, 0x12, 0x09, 0x01, 0x28, 0x00, 0x00, 0x00, 0x00,
      0x08, 0x09, 0x4B, 0x31, 0x32, 0x30, 0x39, 0x30, 0x31,
    ];

DeviceState buildDevice({List<int>? ad}) {
  final bytes = ad ?? realAd();
  final structures = parseAdStructures(bytes);
  return DeviceState(
    id: 'f0:20:26:12:09:01',
    name: 'K120901',
    rssi: -18,
    scanIntervalMs: 1000,
    timestamp: 1700000000000,
    rawAd: Uint8List.fromList(bytes),
    adStructures: structures,
    sensorData: parseSensorData(structures),
  );
}

Future<void> pumpCard(
  WidgetTester tester,
  DeviceState device, {
  bool identityTrusted = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DeviceCard(
              device: device,
              expanded: true,
              onTap: () {},
              onConnect: () {},
              onShowMoveInfo: () {},
              identityTrusted: identityTrusted,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// 拦截 Clipboard.setData，拿到真正写入的内容。
List<String> mockClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(() {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  return copied;
}

void main() {
  testWidgets('原始数据标题行有复制按钮', (tester) async {
    await pumpCard(tester, buildDevice());
    expect(find.byIcon(Icons.copy), findsOneWidget);
  });

  testWidgets('点复制写入紧凑 HEX（无空格、真机字节完全一致）', (tester) async {
    final copied = mockClipboard(tester);
    await pumpCard(tester, buildDevice());

    await tester.tap(find.byIcon(Icons.copy));
    await tester.pump();

    expect(copied, hasLength(1));
    const expected =
        '0201061AFF4C000215FDA50693A4E24FB1AFCFC6EB0764782526120901C5'
        '12164C4B0ADA0A00F020261209012800000000'
        '08094B313230393031';
    expect(copied.single, expected);
    expect(copied.single.contains(' '), isFalse, reason: '不能带空格');
    expect(copied.single.length, 58 * 2, reason: '58 字节 -> 116 个字符');
  });

  testWidgets('复制会去掉尾部 0x00 填充', (tester) async {
    final copied = mockClipboard(tester);
    final padded = [...realAd(), 0x00, 0x00, 0x00];
    await pumpCard(tester, buildDevice(ad: padded));

    await tester.tap(find.byIcon(Icons.copy));
    await tester.pump();

    expect(copied, hasLength(1));
    expect(copied.single.length, 58 * 2, reason: '尾部填充不应被复制');
    expect(copied.single.endsWith('00'), isFalse);
  });

  testWidgets('复制后给出「已复制」反馈', (tester) async {
    mockClipboard(tester);
    await pumpCard(tester, buildDevice());

    await tester.tap(find.byIcon(Icons.copy));
    await tester.pump(); // 让 SnackBar 进入
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('已复制'), findsOneWidget);
  });

  testWidgets('HEX 全为大写', (tester) async {
    final copied = mockClipboard(tester);
    await pumpCard(tester, buildDevice());

    await tester.tap(find.byIcon(Icons.copy));
    await tester.pump();

    expect(copied.single, equals(copied.single.toUpperCase()));
  });
}
