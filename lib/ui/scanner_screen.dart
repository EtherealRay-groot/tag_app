import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/s.dart';
import '../ble/ibeacon_channel.dart';
import '../state/app_controller.dart';
import '../state/app_state.dart';
import 'dialogs/move_info_dialog.dart';
import 'widgets/device_card.dart';
import 'widgets/filter_panel.dart';
import 'widgets/status_card.dart';

/// 扫描页：顶栏 + 三种状态卡 + 筛选面板 + 设备列表。
class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key});

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  /// 筛选面板是否展开。
  ///
  /// 默认**展开**：一进页面 / 一点扫描就能看到四个筛选条件。
  /// 早期版本默认收起，又在开始扫描时自动收起一次，结果扫描过程中
  /// 面板整个不可见（复现的 bug）。
  bool _showFilter = true;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    // 扫码回填后把面板展开，确保用户看得到被填进去的 MAC 与筛选结果。
    ref.listen(appControllerProvider.select((s) => s.filterText), (prev, next) {
      if (next.isNotEmpty && next != prev && !_showFilter && mounted) {
        setState(() => _showFilter = true);
      }
    });

    final visible = _visibleDevices(state);
    final connected =
        visible.where((d) => d.conn == ConnStatus.connected).toList();
    final others =
        visible.where((d) => d.conn != ConnStatus.connected).toList();

    // 扫描中且一台都没扫到（或都被筛掉）时，只在**列表区域**显示转圈。
    // 以前这里替换的是整个 body，筛选面板会一起被顶掉。
    final scanningEmpty = state.isScanning && visible.isEmpty;

    return Scaffold(
      appBar: AppBar(
        // Compose 的 M3 TopAppBar 是 64dp，Flutter AppBar 默认 56dp。
        toolbarHeight: 64,
        title: Text(
          'Tag_Config_v1.0',
          maxLines: 1,
          softWrap: false,
          // 必须显式给色：Material 会把 textTheme 各层级染成 onSurface，
          // 只靠 AppBarTheme.foregroundColor 会被这个非空颜色覆盖掉。
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 19,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
        ),
        actions: [
          IconButton(
            tooltip: S('扫描二维码', 'Scan QR'),
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () {
              controller.openQrScanner();
            },
          ),
          if (state.isScanning)
            IconButton(
              tooltip: 'Stop Scan',
              icon: const Icon(Icons.stop),
              onPressed: controller.stopScan,
            )
          else
            IconButton(
              tooltip: 'Start Scan',
              icon: const Icon(Icons.refresh),
              onPressed: () {
                if (state.permissionGranted) {
                  controller.startScan();
                } else {
                  controller.requestPermissions();
                }
              },
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!state.bleSupported)
              const StatusCard(
                icon: Icons.bluetooth_disabled,
                title: 'BLE Not Supported',
                message: 'This device does not support Bluetooth Low Energy.',
              )
            else if (!state.bluetoothEnabled)
              StatusCard(
                icon: Icons.bluetooth_disabled,
                title: 'Bluetooth Disabled',
                message: 'Please enable Bluetooth to scan for devices.',
                actionLabel: 'Enable',
                onAction: controller.enableBluetooth,
              )
            else if (!state.permissionGranted)
              StatusCard(
                icon: Icons.bluetooth,
                title: 'Permission Required',
                message: 'Please grant Bluetooth permissions to scan for devices.',
                actionLabel: 'Enable',
                onAction: controller.requestPermissions,
              )
            else ...[
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    state.errorMessage!,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.error),
                  ),
                ),
              const SizedBox(height: 4),
              FilterPanel(
                expanded: _showFilter,
                deviceCount: visible.length,
                onToggle: () => setState(() => _showFilter = !_showFilter),
                // iOS 在 GATT 精确绑定前广播里的 Major/Minor 不可信。
                enableIdentityFilter: !IBeaconChannel.isSupported,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: controller.refreshScannedDevices,
                  child: scanningEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(height: 180, child: _scanningIndicator(context)),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        // 扫描最多每 200ms 刷新一次；用 builder 只构建可见卡片，
                        // 避免设备多时每个刷新周期都重建整个列表的 DeviceCard。
                        itemCount: (connected.length + others.length) * 2,
                        itemBuilder: (context, index) {
                          final isDivider = index.isOdd;
                          final position = index ~/ 2;
                          final isConnected = position < connected.length;
                          final device = isConnected
                              ? connected[position]
                              : others[position - connected.length];
                          if (isDivider) {
                            return Divider(
                              height: 0.5,
                              thickness: 0.5,
                              color: scheme.outlineVariant,
                            );
                          }
                          return DeviceCard(
                            key: ValueKey(
                              '${isConnected ? 'conn' : 'scan'}_${device.id}',
                            ),
                            device: device,
                            expanded: state.expandedDeviceId == device.id,
                            onTap: () => controller.toggleExpanded(device.id),
                            onConnect: () => controller.connect(device.id),
                            onShowMoveInfo: () => _showMoveInfo(context),
                            identityTrusted:
                                !IBeaconChannel.isSupported ||
                                device.exactBeaconBound,
                          );
                        },
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _scanningIndicator(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Scanning for BLE devices...',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  Future<void> _showMoveInfo(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const MoveInfoDialog(),
    );
  }

  /// 与原版一致的列表过滤：MAC（忽略冒号、大小写）+ Major + Minor。
  ///
  /// MAC 一定要匹配**广播里解析出的 MAC**而不是 [DeviceState.id]：
  /// iOS 的 id 是 CBPeripheral UUID，拿它做包含匹配永远匹配不上，
  /// 手输 / 扫码得到的 MAC 会一台设备都筛不出来。
  ///
  /// RSSI 不在这里过滤——它已经在 ViewModel 侧决定设备是否进入列表。
  List<DeviceState> _visibleDevices(AppState state) {
    final filter = state.filterText.trim().replaceAll(':', '').toUpperCase();
    final major = int.tryParse(state.majorFilter);
    final minor = int.tryParse(state.minorFilter);

    final result = <DeviceState>[];
    for (final id in state.order) {
      final device = state.devices[id];
      if (device == null) continue;
      if (filter.isNotEmpty) {
        final address = device.displayAddress.replaceAll(':', '').toUpperCase();
        if (!address.contains(filter)) continue;
      }
      // iOS 广播里的 Major/Minor 是 CLBeacon 猜测补全的，不能拿来筛选。
      if (major != null &&
          !IBeaconChannel.isSupported &&
          device.sensorData?.major != major) {
        continue;
      }
      if (minor != null &&
          !IBeaconChannel.isSupported &&
          device.sensorData?.minor != minor) {
        continue;
      }
      result.add(device);
    }
    return result;
  }
}
