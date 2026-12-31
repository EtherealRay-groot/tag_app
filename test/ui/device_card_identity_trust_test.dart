// iOS 扫描列表的 UUID/Major/Minor 在「精确绑定前」不可信：
// 卡片必须显示 '--'，只有 GATT 读回（精确绑定）后才显示真实值。
import 'package:flutter_test/flutter_test.dart';

import 'device_card_copy_test.dart';

void main() {
  testWidgets('identityTrusted=false：UUID/Major/Minor 显示 --，不显示猜的值',
      (tester) async {
    await pumpCard(tester, buildDevice(), identityTrusted: false);

    expect(find.text('FDA50693A4E24FB1AFCFC6EB07647825'), findsNothing,
        reason: 'CLBeacon 猜的 UUID 不能上屏');
    expect(find.text('9746'), findsNothing, reason: '广播里猜的 Major 不能上屏');
    expect(find.text('2305'), findsNothing, reason: '广播里猜的 Minor 不能上屏');
    expect(find.text('--'), findsNWidgets(3));
  });

  testWidgets('identityTrusted=true：正常显示广播值（Android 行为不变）',
      (tester) async {
    await pumpCard(tester, buildDevice());

    expect(find.text('FDA50693A4E24FB1AFCFC6EB07647825'), findsOneWidget);
    expect(find.text('9746'), findsOneWidget);
    expect(find.text('2305'), findsOneWidget);
  });
}
