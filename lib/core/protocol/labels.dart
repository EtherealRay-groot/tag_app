/// 参数取值与展示文案的映射表。
///
/// 注意：同一个「广播间隔」在本 App 里有两套标签，原版就不一致——
/// 详情页字段值用 [intervalCodeToDisplay]（`1000 ms`），
/// 滚轮选项用 [intervalOptionLabels]（`1 s`）。两者都要照抄，不要统一。
library;

/// 详情页字段值与设备卡用的间隔文案。
///
/// 1~10 → `100 ms`…`1000 ms`；11~16 → `1.5 s`/`2 s`/`2.5 s`/`3 s`/`5 s`/`10 s`；
/// 越界值按 `code*100 ms` 线性换算。
String intervalCodeToDisplay(int code) {
  if (code >= 1 && code <= 10) return '${code * 100} ms';
  switch (code) {
    case 11:
      return '1.5 s';
    case 12:
      return '2 s';
    case 13:
      return '2.5 s';
    case 14:
      return '3 s';
    case 15:
      return '5 s';
    case 16:
      return '10 s';
  }
  final ms = code * 100;
  if (ms < 1000) return '$ms ms';
  if (ms % 1000 == 0) return '${ms ~/ 1000} s';
  final tenths = (ms % 1000) ~/ 100;
  return '${ms ~/ 1000}.$tenths s';
}

/// 间隔毫秒数：`code * 100`。
int intervalCodeToMs(int code) => code * 100;

/// 详情页滚轮用的 16 项间隔标签（数字与单位之间有空格）。
const Map<int, String> intervalOptionLabels = {
  1: '100 ms',
  2: '200 ms',
  3: '300 ms',
  4: '400 ms',
  5: '500 ms',
  6: '600 ms',
  7: '700 ms',
  8: '800 ms',
  9: '900 ms',
  10: '1 s',
  11: '1.5 s',
  12: '2 s',
  13: '2.5 s',
  14: '3 s',
  15: '5 s',
  16: '10 s',
};

/// 详情页滚轮用的 8 项发射功率标签（协议编码 1~8）。
const Map<int, String> txPowerLabels = {
  1: '4 dBm',
  2: '0 dBm',
  3: '-4 dBm',
  4: '-8 dBm',
  5: '-12 dBm',
  6: '-16 dBm',
  7: '-20 dBm',
  8: '-40 dBm',
};

/// dBm → 协议编码；未知值一律回落到 2（0 dBm）。
int txPowerDbmToCode(int dbm) {
  switch (dbm) {
    case 4:
      return 1;
    case 0:
      return 2;
    case -4:
      return 3;
    case -8:
      return 4;
    case -12:
      return 5;
    case -16:
      return 6;
    case -20:
      return 7;
    case -40:
      return 8;
    default:
      return 2;
  }
}

/// 参考功率选项：-100 ~ -30 dBm，共 71 项。
final List<int> measurePowerOptions =
    List<int>.generate(71, (i) => -100 + i);
