// Android 扫描必须显式要求低延迟，且不能加会丢 Scan Response 的硬件过滤；
// 扫描开关直接走底层通道，不再排 universal_ble 的 Dart 命令队列。
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/ble/ble_transport.dart';
import 'package:tag_app/ble/universal_ble_transport.dart';
import 'package:universal_ble/universal_ble.dart' as ub;
// ignore: implementation_imports
import 'package:universal_ble/src/universal_ble.g.dart' as g;

class _RecordingScanChannel extends g.UniversalBlePlatformChannel {
  g.UniversalScanFilter? lastFilter;
  g.UniversalScanConfig? lastConfig;
  int startCalls = 0;
  int stopCalls = 0;
  Object? startError;

  @override
  Future<void> startScan(
    g.UniversalScanFilter? filter,
    g.UniversalScanConfig? config,
  ) async {
    startCalls++;
    final error = startError;
    if (error != null) throw error;
    lastFilter = filter;
    lastConfig = config;
  }

  @override
  Future<void> stopScan() async {
    stopCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Android 扫描请求 LOW_LATENCY，不带 filter，仍逐包回调', () async {
    final channel = _RecordingScanChannel();
    final transport = UniversalBleTransport(
      scanChannel: channel,
      debugScanPermissionsGranted: true,
    );

    await transport.startScan();

    final config = channel.lastConfig;
    expect(config?.android?.scanMode, ub.AndroidScanMode.lowLatency);
    expect(config?.android?.legacy, isNull);
    expect(config?.android?.callbackType, isNull);
    expect(config?.android?.reportDelayMillis, isNull);
    expect(channel.lastFilter, isNull);
    expect(config?.skipDuplicates, isFalse);

    await transport.stopScan();
    expect(channel.stopCalls, 1);
  });

  test('未授予扫描权限时不向原生发起扫描', () async {
    final channel = _RecordingScanChannel();
    final transport = UniversalBleTransport(scanChannel: channel);

    await expectLater(
      transport.startScan(),
      throwsA(isA<BluetoothPermissionDeniedException>()),
    );
    expect(channel.startCalls, 0);
  });

  test('原生报蓝牙未开启时映射为 BluetoothDisabledException', () async {
    final channel = _RecordingScanChannel();
    final transport = UniversalBleTransport(
      scanChannel: channel,
      debugScanPermissionsGranted: true,
    );
    channel.startError = PlatformException(
      code: '${ub.UniversalBleErrorCode.bluetoothNotEnabled.index}',
      message: 'Bluetooth is not enabled.',
    );

    await expectLater(
      transport.startScan(),
      throwsA(isA<BluetoothDisabledException>()),
    );
  });
}
