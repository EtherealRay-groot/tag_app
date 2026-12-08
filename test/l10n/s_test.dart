import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/l10n/s.dart';

void main() {
  test('系统语言为 zh 时用中文，其余用英文', () {
    updateLocale(const Locale('zh', 'CN'));
    expect(S('设备详情', 'Device Detail'), '设备详情');

    updateLocale(const Locale('en', 'US'));
    expect(S('设备详情', 'Device Detail'), 'Device Detail');

    updateLocale(const Locale('ja'));
    expect(S('设备详情', 'Device Detail'), 'Device Detail');

    // 复原，避免影响其它用例。
    updateLocale(const Locale('zh'));
  });
}
