import 'package:flutter/material.dart';

import '../../core/protocol/labels.dart';
import '../../core/protocol/sensor_data.dart';
import '../../l10n/s.dart';
import '../../state/app_state.dart';

/// 设备卡：头部两行 + 5 行遥测 + 操作行，展开后追加原始广播字节与 AD 结构表。
///
/// 颜色、文案、行顺序都按原版 1:1 复刻（含「已连接」和「展开」同色这个特征）。
class DeviceCard extends StatelessWidget {
  const DeviceCard({
    super.key,
    required this.device,
    required this.expanded,
    required this.onTap,
    required this.onConnect,
    required this.onShowMoveInfo,
  });

  final DeviceState device;
  final bool expanded;
  final VoidCallback onTap;
  final VoidCallback onConnect;
  final VoidCallback onShowMoveInfo;

  static const Color _highlight = Color(0xFF81D4FA);
  static const Color _movingColor = Color(0xFFE65100);
  static const Color _stillColor = Color(0xFF757575);
  static const Color _detachedColor = Color(0xFFD32F2F);
  static const Color _attachedColor = Color(0xFF757575);
  static const Color _infoColor = Color(0xFF9E9E9E);

  bool get _isConnected => device.conn == ConnStatus.connected;
  bool get _isConnecting => device.conn == ConnStatus.connecting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sensor = device.sensorData;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        // 原版是扁平卡片：默认底色与页面背景一致，不加阴影；
        // 只有「已连接 / 展开」时用浅蓝高亮。
        elevation: 0,
        color: (_isConnected || expanded) ? _highlight : scheme.surface,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        device.name.isEmpty ? 'Unknown Device' : device.name,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${device.rssi} dBm',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      // 显示广播里解析出的 MAC（显示层统一大写）；iOS 的 deviceId
                      // 是 CBPeripheral UUID，只有广播 0x16 里才有真实 MAC。
                      // 拿不到时才退回平台 id。连接仍用原始 device.id。
                      device.displayAddress.toUpperCase(),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (device.scanIntervalMs > 0)
                      Text(
                        'Δ${device.scanIntervalMs}ms',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
                if (sensor != null) ...[
                  const SizedBox(height: 6),
                  _uuidRow(context, sensor),
                  _pairRow(
                    context,
                    'Major: ',
                    '${sensor.major}',
                    'Minor: ',
                    '${sensor.minor}',
                  ),
                  _pairRow(
                    context,
                    'Tx Pwr: ',
                    '${sensor.txPowerLevel} dBm',
                    'Interval: ',
                    intervalCodeToDisplay(sensor.intervalCode),
                  ),
                  _labelValue(
                    context,
                    'Battery: ',
                    '${sensor.batteryVolts.toStringAsFixed(3)}V',
                  ),
                  _moveRow(context, sensor),
                ],
                Padding(
                  padding: EdgeInsets.only(top: 6, bottom: expanded ? 0 : 4),
                  // 原版「连接」按钮靠左，不是右对齐。
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      if (_isConnecting)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (!_isConnected)
                        FilledButton(
                          onPressed: onConnect,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            textStyle: theme.textTheme.labelSmall,
                          ),
                          child: Text(S('连接', 'Connect')),
                        ),
                    ],
                  ),
                ),
                if (expanded) _rawDataSection(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ 遥测行

  Widget _uuidRow(BuildContext context, SensorData sensor) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          'UUID: ',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        Expanded(
          child: Text(
            sensor.uuidHex,
            // 不设 maxLines：32 位 HEX 是一个不可断词，宽度不够时整段换到下一行，
            // 与原版一致（原版截图里 "UUID:" 与值分处两行）。
            style: _valueStyle(context),
          ),
        ),
      ],
    );
  }

  Widget _pairRow(BuildContext context, String label1, String value1,
      String label2, String value2) {
    return Row(
      children: [
        Expanded(child: _labelValue(context, label1, value1)),
        Expanded(child: _labelValue(context, label2, value2)),
      ],
    );
  }

  Widget _labelValue(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _valueStyle(context),
          ),
        ),
      ],
    );
  }

  TextStyle? _valueStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 11,
            fontFamily: 'monospace',
          );

  Widget _moveRow(BuildContext context, SensorData sensor) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Row(
      children: [
        Text('Move: ', style: labelStyle),
        Text(
          sensor.isMoving ? S('运动中', 'Moving') : S('静止', 'Still'),
          style: theme.textTheme.bodySmall
              ?.copyWith(color: sensor.isMoving ? _movingColor : _stillColor),
        ),
        const SizedBox(width: 2),
        InkWell(
          onTap: onShowMoveInfo,
          child: const Padding(
            padding: EdgeInsets.all(2),
            child: Icon(Icons.info, size: 14, color: _infoColor),
          ),
        ),
        const SizedBox(width: 12),
        Text('Btn: ', style: labelStyle),
        Text(
          sensor.isButtonPressed ? S('已拆卸', 'Detached') : S('未拆卸', 'Attached'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: sensor.isButtonPressed ? _detachedColor : _attachedColor,
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- 原始数据

  Widget _rawDataSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final structures = device.adStructures;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _dividerText(context, S('原始数据', 'Raw Data')),
          const SizedBox(height: 4),
          Text(
            _hexDump(device.rawAd),
            style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
          if (structures.isNotEmpty) ...[
            const SizedBox(height: 8),
            _dividerText(context, 'AD Structures'),
            Divider(height: 1, thickness: 1, color: scheme.outline),
            Row(
              children: [
                Expanded(flex: 12, child: _thCell(context, 'Len')),
                Expanded(flex: 25, child: _thCell(context, 'Type')),
                Expanded(flex: 63, child: _thCell(context, 'Value')),
              ],
            ),
            Divider(height: 1, thickness: 1, color: scheme.outline),
            for (var i = 0; i < structures.length; i++) ...[
              if (i > 0)
                Divider(
                    height: 0.5, thickness: 0.5, color: scheme.outlineVariant),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 12,
                      child: Text(_hex2(structures[i].value.length + 1),
                          style: _monoStyle(context)),
                    ),
                    Expanded(
                      flex: 25,
                      child: Text(_hex2(structures[i].type),
                          style: _monoStyle(context)),
                    ),
                    Expanded(
                      flex: 63,
                      child: Text(_hexBytes(structures[i].value),
                          style: _monoStyle(context)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _dividerText(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        text,
        style: theme.textTheme.labelMedium
            ?.copyWith(color: theme.colorScheme.primary),
      ),
    );
  }

  Widget _thCell(BuildContext context, String text) => Text(
        text,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(fontFamily: 'monospace'),
      );

  TextStyle? _monoStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .bodySmall
      ?.copyWith(fontFamily: 'monospace');

  String _hex2(int v) => '0x${v.toRadixString(16).toUpperCase().padLeft(2, '0')}';

  String _hexBytes(List<int> bytes) =>
      bytes.map((b) => (b & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0')).join(' ');

  /// 去掉尾部 0x00 填充后按空格分隔输出。
  String _hexDump(List<int> bytes) {
    var end = bytes.length;
    while (end > 0 && (bytes[end - 1] & 0xFF) == 0) {
      end--;
    }
    if (end == 0) return S('(无数据)', '(No data)');
    return _hexBytes(bytes.sublist(0, end));
  }
}
