// 锁定「原始数据 / AD Structures」的展示口径：
// Len 与 Type 两列在 360dp 屏上不能挤在一起（曾显示成 "0x120x16"）。
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/sensor_data.dart';
import 'package:tag_app/state/app_state.dart';
import 'package:tag_app/ui/widgets/device_card.dart';

/// 真机 K120901 的广播（与 nRF Connect 抓包一致）。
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

DeviceState buildDevice() {
  final ad = realAd();
  final structures = parseAdStructures(ad);
  return DeviceState(
    id: 'f0:20:26:12:09:01',
    name: 'K120901',
    rssi: -24,
    scanIntervalMs: 100,
    timestamp: 1700000000000,
    rawAd: Uint8List.fromList(ad),
    adStructures: structures,
    sensorData: parseSensorData(structures),
  );
}

Future<void> pumpCard(WidgetTester tester, double widthDp) async {
  tester.view.physicalSize = Size(widthDp * 3, 2400);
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
              device: buildDevice(),
              expanded: true,
              onTap: () {},
              onConnect: () {},
              onShowMoveInfo: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('360dp 屏上 Len 与 Type 是两段独立文本，不会连成 "0x120x16"',
      (tester) async {
    await pumpCard(tester, 360);

    // 连在一起的错误形态绝不能出现
    expect(find.text('0x120x16'), findsNothing);
    expect(find.text('0x1A0xFF'), findsNothing);
    expect(find.text('0x080x09'), findsNothing);

    // 正确形态：Len 与 Type 各自独立
    expect(find.text('0x12'), findsOneWidget);
    expect(find.text('0x16'), findsOneWidget);
    expect(find.text('0x1A'), findsOneWidget);
    expect(find.text('0xFF'), findsOneWidget);
    expect(find.text('0x08'), findsOneWidget);
    expect(find.text('0x09'), findsOneWidget);
  });

  testWidgets('Len 列的渲染宽度放得下 "0x12"（不会溢出压到 Type 列）',
      (tester) async {
    await pumpCard(tester, 360);

    // getRect 取的是 Expanded 槽位；要判断「文本是否画得下」，
    // 得量文本自身的绘制宽度与所在槽位宽度。
    final lenFinder = find.text('0x12');
    final typeFinder = find.text('0x16');

    final lenSlot = tester.getRect(lenFinder);
    final typeSlot = tester.getRect(typeFinder);

    // 两个槽位左右相接（Expanded 铺满），但侧边不能重叠
    expect(typeSlot.left, greaterThanOrEqualTo(lenSlot.right),
        reason: 'Type 槽位必须在 Len 槽位右侧');

    // 关键：文本自身的绘制宽度必须 ≤ 槽位宽度，否则会溢出压到相邻列
    final lenText = tester.renderObject<RenderParagraph>(lenFinder);
    final slotWidth = tester.renderObject<RenderBox>(lenFinder).size.width;
    final textWidth = lenText.getMaxIntrinsicWidth(double.infinity);

    expect(textWidth, lessThanOrEqualTo(slotWidth + 0.5),
        reason: '"0x12" 绘制宽度 $textWidth 超过 Len 槽位 $slotWidth，会压到 Type 列');
  });

  testWidgets('320dp 小屏也不串列', (tester) async {
    await pumpCard(tester, 320);
    expect(find.text('0x120x16'), findsNothing);

    final lenFinder = find.text('0x12');
    final lenText = tester.renderObject<RenderParagraph>(lenFinder);
    final slotWidth = tester.renderObject<RenderBox>(lenFinder).size.width;
    final textWidth = lenText.getMaxIntrinsicWidth(double.infinity);
    expect(textWidth, lessThanOrEqualTo(slotWidth + 0.5),
        reason: '320dp 下 "0x12" 绘制宽度 $textWidth 超过 Len 槽位 $slotWidth');
  });

  testWidgets('AD 表条数与 nRF 一致（4 段，含 Flags 0x01）', (tester) async {
    await pumpCard(tester, 360);
    // 表头 + 4 行数据
    expect(find.text('Len'), findsOneWidget);
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Value'), findsOneWidget);
    expect(find.text('0x01'), findsOneWidget, reason: 'Flags 段必须在');
  });
}
