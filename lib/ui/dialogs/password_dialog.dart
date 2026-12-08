import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/s.dart';
import '../../state/app_controller.dart';

/// 密码验证弹窗。
///
/// 与其它弹窗一样以叠加层渲染（原版是 M3 AlertDialog 独立窗口）：
/// 遮罩点击 = 取消，取消未认证设备会直接断开连接。
class PasswordDialog extends ConsumerStatefulWidget {
  const PasswordDialog({super.key});

  @override
  ConsumerState<PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends ConsumerState<PasswordDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final error = state.passwordError;

    return Stack(
      children: [
        ModalBarrier(
          dismissible: true,
          color: Colors.black54,
          onDismiss: () =>
              ref.read(appControllerProvider.notifier).dismissPasswordDialog(),
        ),
        Center(
          child: AlertDialog(
            title: Text(S('密码验证', 'Password Verification')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (error != null) ...[
                  Text(
                    error,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.error),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: _controller,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: S('请输入密码', 'Enter password'),
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _verify(),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => ref
                    .read(appControllerProvider.notifier)
                    .dismissPasswordDialog(),
                child: Text(S('取消', 'Cancel')),
              ),
              FilledButton(
                onPressed: _verify,
                child: Text(S('验证', 'Verify')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _verify() {
    ref.read(appControllerProvider.notifier).verifyPassword(_controller.text);
  }
}
