// 展开设备被钉在列表里之后，需要能判断它是否已经失联（不再广播）。
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/state/app_state.dart';

DeviceState deviceAt(int timestampMs) => DeviceState(
      id: 'F0:20:26:12:09:01',
      name: 'K120901',
      rssi: -38,
      scanIntervalMs: 1000,
      timestamp: timestampMs,
      rawAd: Uint8List.fromList([0x02, 0x01, 0x06]),
      adStructures: const [],
    );

void main() {
  test('刚收到广播：未失联', () {
    final d = deviceAt(1000);
    expect(d.isStale(nowMs: 1000), isFalse);
    expect(d.isStale(nowMs: 2000), isFalse);
  });

  test('默认 10 分钟内不算失联，超过才算', () {
    final d = deviceAt(1000);
    const minute = 60 * 1000;
    // 实测设备广播间隔可达 1000ms，界面还按 250ms 节流，小阈值会误报。
    expect(d.isStale(nowMs: 1000 + 3 * 1000), isFalse, reason: '3s 不能误报');
    expect(d.isStale(nowMs: 1000 + 9 * minute), isFalse, reason: '9 分钟内仍算在线');
    expect(d.isStale(nowMs: 1000 + 11 * minute), isTrue, reason: '超过 10 分钟判失联');
  });

  test('阈值可调', () {
    // 用非 0 时间戳：timestamp == 0 表示「从未收到广播」，会被判为未失联。
    final d = deviceAt(1000);
    expect(d.isStale(nowMs: 1000 + 30000, lostAfterMs: 60000), isFalse);
    expect(d.isStale(nowMs: 1000 + 30000, lostAfterMs: 10000), isTrue);
  });

  test('没有时间戳的设备不误判', () {
    final d = deviceAt(0);
    expect(d.isStale(nowMs: 999999), isFalse);
  });
}
