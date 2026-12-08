import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/s.dart';

/// 详情页的字段编辑弹窗。
///
/// 名称 / UUID / Major / Minor / 密码共用这一个实现；校验规则由调用方传入，
/// 非法时保持在弹窗内并显示红字（与原版一致）。
class FieldEditDialog extends StatefulWidget {
  const FieldEditDialog({
    super.key,
    required this.title,
    required this.label,
    required this.initialValue,
    required this.onConfirm,
    this.obscure = false,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.monospace = false,
  });

  /// 标题：详情页的行名（中英混排，不本地化）。
  final String title;

  final String label;
  final String initialValue;
  final void Function(String value) onConfirm;
  final bool obscure;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String value)? validator;
  final bool monospace;

  @override
  State<FieldEditDialog> createState() => _FieldEditDialogState();
}

class _FieldEditDialogState extends State<FieldEditDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;

    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: widget.obscure,
            keyboardType: widget.keyboardType,
            inputFormatters: widget.inputFormatters,
            style: widget.monospace
                ? Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontFamily: 'monospace')
                : null,
            decoration: InputDecoration(
              labelText: widget.label,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _error!,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: errorColor),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(S('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(S('确认', 'Confirm')),
        ),
      ],
    );
  }

  void _submit() {
    final value = _controller.text;
    final error = widget.validator?.call(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    widget.onConfirm(value);
    Navigator.of(context).pop();
  }
}
