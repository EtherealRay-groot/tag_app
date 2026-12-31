import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    this.identityTrusted = true,
  });

  final DeviceState device;
  final bool expanded;
  final VoidCallback onTap;
  final VoidCallback onConnect;
  final VoidCallback onShowMoveInfo;

  /// 广播里的 Major/Minor 是否可信。
  ///
  /// iOS 在 GATT 精确绑定前是 CLBeacon 猜测补全的（可能串号），
  /// 此时列表显示 '--' 而不是猜的值；Android 广播即真值，恒为 true。
  final bool identityTrusted;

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
                    // 展开的设备会被钉在列表里（移出范围也不消失），
                    // 此时 RSSI/电量都是最后一包的陈旧值，必须明确告诉用户。
                    if (expanded && device.isStale())
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          S('已失联', 'Out of range'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _detachedColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        // 显示广播里解析出的 MAC（显示层统一大写）；iOS 的 deviceId
                        // 是 CBPeripheral UUID，只有广播 0x16 里才有真实 MAC。
                        // 拿不到时才退回平台 id。连接仍用原始 device.id。
                        // 用 Expanded + 省略号：iOS 退回 UUID 时有 36 个字符，
                        // 会在窄屏上顶爆这一行。
                        device.displayAddress.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    if (device.scanIntervalMs > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          'Δ${device.scanIntervalMs}ms',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
                if (sensor != null) ...[
                  const SizedBox(height: 6),
                  _uuidRow(context, sensor, identityTrusted),
                  _pairRow(
                    context,
                    'Major: ',
                    identityTrusted ? '${sensor.major}' : '--',
                    'Minor: ',
                    identityTrusted ? '${sensor.minor}' : '--',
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

  Widget _uuidRow(BuildContext context, SensorData sensor, bool identityTrusted) {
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
            identityTrusted ? sensor.uuidHex : '--',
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
          // 标题行：左侧「原始数据」，右侧复制按钮（复制要贴到 nRF Connect /
          // 聊天工具里对比，直接给无空格大写 HEX）。
          Row(
            children: [
              Expanded(child: _dividerText(context, S('原始数据', 'Raw Data'))),
              IconButton(
                key: const ValueKey('copyRawData'),
                tooltip: S('复制原始数据', 'Copy raw data'),
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                // 内边距压紧，避免按钮把标题行撑得比原来高
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.copy),
                color: scheme.primary,
                onPressed: () => _copyRawData(context),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _hexDump(device.rawAd),
            style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
          if (structures.isNotEmpty) ...[
            const SizedBox(height: 8),
            _dividerText(context, 'AD Structures'),
            // Len/Type 用「实测文本宽度」定宽，Value 占剩余并换行。
            // 不用 Expanded 比例：比例换算到绝对宽度会随屏宽变化，
            // 320dp 小屏上 Len 会窄到放不下 "0x12"，
            // 于是 Len 与 Type 挤成 "0x120x16"（本次修复的 bug）。
            Builder(
              builder: (context) {
                final style = _monoStyle(context);
                final lenW = _measureTextWidth(context, style, '0x1A');
                final typeW = _measureTextWidth(context, style, '0xFF');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Divider(height: 1, thickness: 1, color: scheme.outline),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: lenW, child: _thCell(context, 'Len')),
                        SizedBox(width: typeW, child: _thCell(context, 'Type')),
                        Expanded(child: _thCell(context, 'Value')),
                      ],
                    ),
                    Divider(height: 1, thickness: 1, color: scheme.outline),
                    for (var i = 0; i < structures.length; i++) ...[
                      if (i > 0)
                        Divider(
                            height: 0.5,
                            thickness: 0.5,
                            color: scheme.outlineVariant),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: lenW,
                              child: Text(
                                _hex2(structures[i].value.length + 1),
                                style: style,
                                softWrap: false,
                              ),
                            ),
                            SizedBox(
                              width: typeW,
                              child: Text(
                                _hex2(structures[i].type),
                                style: style,
                                softWrap: false,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                _hexBytes(structures[i].value),
                                style: style,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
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

  /// 用真实字体量出文本宽度，并留一点余量给不同字体/字号。
  ///
  /// 等宽体在 Web/桌面与移动端的字宽不一致，写死像素值容易在小屏上溢出，
  /// 因此按实际排版结果定列宽。
  double _measureTextWidth(
      BuildContext context, TextStyle? style, String sample) {
    final painter = TextPainter(
      text: TextSpan(text: sample, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = painter.maxIntrinsicWidth;
    painter.dispose();
    // 12dp 余量：容纳字距差异与用户放大字号的情况
    return w.ceilToDouble() + 12;
  }

  String _hexBytes(List<int> bytes) =>
      bytes.map((b) => (b & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0')).join(' ');

  /// 无空格的大写 HEX，供复制。
  ///
  /// 与 [_hexDump] 共用同一份「去尾部 0x00 填充」规则，保证复制出去的内容
  /// 和界面上显示的是同一串字节，只是没有分隔符。
  String _compactHex(List<int> bytes) {
    var end = bytes.length;
    while (end > 0 && (bytes[end - 1] & 0xFF) == 0) {
      end--;
    }
    return bytes
        .sublist(0, end)
        .map((b) => (b & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0'))
        .join();
  }

  /// 复制原始广播字节，并用 SnackBar 反馈。
  Future<void> _copyRawData(BuildContext context) async {
    final text = _compactHex(device.rawAd);
    // 提前取 messenger：await 之后 context 可能已失效。
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (text.isEmpty) {
      messenger?.showSnackBar(
        SnackBar(content: Text(S('没有可复制的数据', 'No data to copy'))),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    messenger?.showSnackBar(
      SnackBar(
        content: Text(S('已复制原始数据', 'Raw data copied')),
        duration: const Duration(seconds: 2),
      ),
    );
  }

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
