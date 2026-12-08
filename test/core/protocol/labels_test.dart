import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/labels.dart';

void main() {
  group('intervalCodeToDisplay（字段值文案）', () {
    test('1~10 用 ms', () {
      expect(intervalCodeToDisplay(1), '100 ms');
      expect(intervalCodeToDisplay(5), '500 ms');
      expect(intervalCodeToDisplay(10), '1000 ms');
    });

    test('11~16 用 s', () {
      expect(intervalCodeToDisplay(11), '1.5 s');
      expect(intervalCodeToDisplay(12), '2 s');
      expect(intervalCodeToDisplay(13), '2.5 s');
      expect(intervalCodeToDisplay(14), '3 s');
      expect(intervalCodeToDisplay(15), '5 s');
      expect(intervalCodeToDisplay(16), '10 s');
    });

    test('越界值走线性换算', () {
      expect(intervalCodeToDisplay(0), '0 ms');
      expect(intervalCodeToDisplay(20), '2 s');
      expect(intervalCodeToDisplay(25), '2.5 s');
    });

    test('intervalCodeToMs', () {
      expect(intervalCodeToMs(8), 800);
    });
  });

  test('滚轮选项里 10 号是 "1 s"，与字段值文案故意不同', () {
    expect(intervalOptionLabels[10], '1 s');
    expect(intervalCodeToDisplay(10), '1000 ms');
  });

  test('发射功率编码表', () {
    expect(txPowerLabels[1], '4 dBm');
    expect(txPowerLabels[2], '0 dBm');
    expect(txPowerLabels[8], '-40 dBm');
  });

  test('txPowerDbmToCode 双向一致', () {
    expect(txPowerDbmToCode(4), 1);
    expect(txPowerDbmToCode(0), 2);
    expect(txPowerDbmToCode(-12), 5);
    expect(txPowerDbmToCode(-40), 8);
    expect(txPowerDbmToCode(123), 2); // 未知值回落 0 dBm
  });

  test('参考功率选项 -100..-30 共 71 项', () {
    expect(measurePowerOptions.length, 71);
    expect(measurePowerOptions.first, -100);
    expect(measurePowerOptions.last, -30);
  });
}
