import 'package:flutter/material.dart';

class OptionItem {
  const OptionItem(this.value, this.label);

  final int value;
  final String label;
}

/// 详情页的滚轮选择器。
///
/// 规格照抄原版 `ScrollingOptionSelector`：固定 220dp 高、约 36dp 行高、
/// 选中项 primaryContainer 底色 + 加粗 + 右侧 `✓`、无渐变遮罩、滚动吸附到整行。
class OptionSelector extends StatefulWidget {
  const OptionSelector({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
  });

  final List<OptionItem> options;
  final int selectedValue;
  final void Function(int value) onSelected;

  @override
  State<OptionSelector> createState() => _OptionSelectorState();
}

class _OptionSelectorState extends State<OptionSelector> {
  static const double _itemExtent = 36;

  late final ScrollController _controller;
  bool _snapping = false;

  @override
  void initState() {
    super.initState();
    final index =
        widget.options.indexWhere((o) => o.value == widget.selectedValue);
    // 原版把已选项滚到列表顶部，而不是居中。
    _controller = ScrollController(
      initialScrollOffset: (index < 0 ? 0 : index) * _itemExtent,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 8, bottom: 4),
      child: Card(
        margin: EdgeInsets.zero,
        child: SizedBox(
          height: 220,
          child: NotificationListener<ScrollEndNotification>(
            onNotification: (_) {
              _snapToRow();
              return false;
            },
            child: ListView.builder(
              controller: _controller,
              itemExtent: _itemExtent,
              itemCount: widget.options.length,
              itemBuilder: (context, index) {
                final option = widget.options[index];
                final selected = option.value == widget.selectedValue;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: InkWell(
                    onTap: () => widget.onSelected(option.value),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      decoration: BoxDecoration(
                        color: selected
                            ? scheme.primaryContainer
                            : scheme.surfaceContainerHighest
                                .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              option.label,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight:
                                    selected ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                          if (selected)
                            Text(
                              '✓',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: scheme.primary),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// 滚动停止后吸附到最近的整行。
  void _snapToRow() {
    if (_snapping || !_controller.hasClients) return;
    final offset = _controller.offset;
    final target = (offset / _itemExtent).round() * _itemExtent;
    if ((target - offset).abs() < 0.5) return;
    _snapping = true;
    _controller
        .animateTo(
          target.clamp(0.0, _controller.position.maxScrollExtent),
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        )
        .whenComplete(() => _snapping = false);
  }
}
