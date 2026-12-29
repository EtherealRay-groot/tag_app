import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/protocol/ble_ids.dart';
import '../core/protocol/labels.dart';
import '../l10n/s.dart';
import '../state/app_controller.dart';
import 'dialogs/field_edit_dialog.dart';
import 'widgets/detail_row.dart';
import 'widgets/option_selector.dart';

/// 设备详情页：参数行 + 三个滚轮 + 解除报警 + 返回。
class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key});

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  bool _txExpanded = false;
  bool _intervalExpanded = false;
  bool _measureExpanded = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final device = state.activeDevice;

    if (device == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final detail = device.detail;
    final result = state.editResult;

    return PopScope(
      // 偏差 D1：系统返回键等价于页面上的「返回」（断开连接并回列表）。
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.navigateBack();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          leading: IconButton(
            tooltip: S('返回', 'Back'),
            icon: const Icon(Icons.arrow_back, size: 20),
            onPressed: controller.navigateBack,
          ),
          title: Text(
            S('设备详情', 'Device Detail'),
            maxLines: 1,
            style: theme.textTheme.titleSmall
                ?.copyWith(color: scheme.onPrimary),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (result != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    result,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color:
                          result.contains('❌') ? scheme.error : scheme.primary,
                    ),
                  ),
                ),
              if (!device.paramsLoaded) ...[
                LinearProgressIndicator(
                  minHeight: 3,
                  color: scheme.primary,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
                const SizedBox(height: 4),
              ],
              DetailRow(
                label: '设备名称',
                value: detail.name,
                onEdit: () => _editName(controller, detail.name),
              ),
              DetailRow(label: 'MAC 地址', value: detail.mac),
              DetailRow(
                label: 'UUID Value',
                value: detail.uuid,
                onEdit: () => _editUuid(controller, detail.uuid),
              ),
              DetailRow(
                label: 'Major Value',
                value: '${detail.major}',
                onEdit: () => _editMajor(controller, detail.major),
              ),
              DetailRow(
                label: 'Minor Value',
                value: '${detail.minor}',
                onEdit: () => _editMinor(controller, detail.minor),
              ),
              DetailRow(
                label: 'Transmitting Power',
                value:
                    txPowerLabels[detail.txPowerCode] ?? '${detail.txPowerCode} dBm',
                onEdit: () => setState(() => _txExpanded = !_txExpanded),
              ),
              if (_txExpanded)
                OptionSelector(
                  options: txPowerLabels.entries
                      .map((e) => OptionItem(e.key, e.value))
                      .toList(),
                  selectedValue: detail.txPowerCode,
                  onSelected: (code) {
                    setState(() => _txExpanded = false);
                    controller.writeTxPower(code);
                  },
                ),
              DetailRow(
                label: 'Broadcast Interval',
                value: intervalCodeToDisplay(detail.intervalCode),
                onEdit: () =>
                    setState(() => _intervalExpanded = !_intervalExpanded),
              ),
              if (_intervalExpanded)
                OptionSelector(
                  options: intervalOptionLabels.entries
                      .map((e) => OptionItem(e.key, e.value))
                      .toList(),
                  selectedValue: detail.intervalCode,
                  onSelected: (code) {
                    setState(() => _intervalExpanded = false);
                    controller.writeInterval(code);
                  },
                ),
              DetailRow(
                label: 'Measure Power',
                value: '${detail.measurePower} dBm',
                onEdit: () =>
                    setState(() => _measureExpanded = !_measureExpanded),
              ),
              if (_measureExpanded)
                OptionSelector(
                  options: measurePowerOptions
                      .map((v) => OptionItem(v, '$v dBm'))
                      .toList(),
                  selectedValue: detail.measurePower,
                  onSelected: (dbm) {
                    setState(() => _measureExpanded = false);
                    controller.writeMeasurePower(dbm);
                  },
                ),
              if (detail.supportsAccelThreshold)
                DetailRow(
                  label: 'Sensor Sensitivity',
                  value: detail.accelThreshold?.toString() ?? '--',
                  onEdit: () => _editAccelThreshold(
                    controller,
                    detail.accelThreshold,
                  ),
                ),
              DetailRow(
                label: 'Password',
                value: detail.password.isEmpty ? '********' : detail.password,
                onEdit: () => _editPassword(controller),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: controller.unlockAlarm,
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  textStyle: theme.textTheme.labelSmall,
                ),
                child: Text(S('解除报警', 'Clear Alarm')),
              ),
              const SizedBox(height: 4),
              FilledButton(
                onPressed: controller.navigateBack,
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  textStyle: theme.textTheme.labelSmall,
                ),
                child: Text(S('返回', 'Back')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 编辑弹窗

  Future<void> _editName(AppController controller, String current) {
    return showDialog<void>(
      context: context,
      builder: (_) => FieldEditDialog(
        title: '设备名称',
        label: S('设备名称（最长10字符）', 'Device Name (max 10 chars)'),
        initialValue: current,
        inputFormatters: [LengthLimitingTextInputFormatter(10)],
        onConfirm: controller.writeName,
      ),
    );
  }

  Future<void> _editUuid(AppController controller, String current) {
    return showDialog<void>(
      context: context,
      builder: (_) => FieldEditDialog(
        title: 'UUID Value',
        label: S('UUID（16字节HEX）', 'UUID (16 bytes HEX)'),
        initialValue: current,
        monospace: true,
        onConfirm: controller.writeUuid,
      ),
    );
  }

  Future<void> _editMajor(AppController controller, int current) {
    return showDialog<void>(
      context: context,
      builder: (_) => FieldEditDialog(
        title: 'Major Value',
        label: 'Major (0~65535)',
        initialValue: '$current',
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        validator: (value) {
          final parsed = int.tryParse(value);
          if (parsed == null || parsed < 0 || parsed > 65535) {
            return S('Major 必须为 0~65535', 'Major must be 0~65535');
          }
          return null;
        },
        onConfirm: (value) => controller.writeMajor(int.parse(value)),
      ),
    );
  }

  Future<void> _editMinor(AppController controller, int current) {
    return showDialog<void>(
      context: context,
      builder: (_) => FieldEditDialog(
        title: 'Minor Value',
        label: 'Minor (0~65535)',
        initialValue: '$current',
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        validator: (value) {
          final parsed = int.tryParse(value);
          if (parsed == null || parsed < 0 || parsed > 65535) {
            return S('Minor 必须为 0~65535', 'Minor must be 0~65535');
          }
          return null;
        },
        onConfirm: (value) => controller.writeMinor(int.parse(value)),
      ),
    );
  }

  Future<void> _editPassword(AppController controller) {
    return showDialog<void>(
      context: context,
      builder: (_) => FieldEditDialog(
        title: 'Password',
        label: S('新密码（至少4位）', 'New Password (min 4 chars)'),
        initialValue: '',
        obscure: true,
        keyboardType: TextInputType.number,
        onConfirm: controller.changePassword,
      ),
    );
  }

  Future<void> _editAccelThreshold(AppController controller, int? current) {
    return showDialog<void>(
      context: context,
      builder: (_) => FieldEditDialog(
        title: 'Sensor Sensitivity',
        label: S('灵敏度阈值（1~255）', 'Sensitivity threshold (1~255)'),
        initialValue: '${current ?? accelThresholdDefault}',
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        validator: (value) {
          final parsed = int.tryParse(value);
          if (parsed == null ||
              parsed < accelThresholdMin ||
              parsed > accelThresholdMax) {
            return S('灵敏度阈值必须为 1~255', 'Sensitivity must be 1~255');
          }
          return null;
        },
        onConfirm: (value) => controller.writeAccelThreshold(int.parse(value)),
      ),
    );
  }
}
