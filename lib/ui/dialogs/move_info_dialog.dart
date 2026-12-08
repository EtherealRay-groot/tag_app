import 'package:flutter/material.dart';

import '../../l10n/s.dart';

/// 「运动状态」说明弹窗（Move 行旁的 ℹ️ 图标触发）。
class MoveInfoDialog extends StatelessWidget {
  const MoveInfoDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(S('运动状态', 'Move Status')),
      content: Text(S(
        '如果资产标签不带加速度传感器，则运动状态默认为"静止"，此值没有任何实际意义。',
        'If the asset tag does not have an accelerometer, the Move status '
            'defaults to "Stationary" and this value has no practical meaning.',
      )),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(S('知道了', 'Got it')),
        ),
      ],
    );
  }
}
