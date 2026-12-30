import 'package:tag_app/ble/universal_ble_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS 扫描带 4B4C 系统级服务过滤，降低通道拥塞', () {
    final filter = UniversalBleTransport.scanFilterFor(true);
    expect(filter, isNotNull);
    // 插件 iOS 端只接受 128 位 UUID 字符串，16 位短形式会被
    // invalidServiceUuid 拒掉；必须用 SIG 基准 UUID 展开。
    expect(filter!.withServices, ['00004B4C-0000-1000-8000-00805F9B34FB']);
  });

  test('非 iOS 平台保持无过滤（Android 系统 filter 会丢扫描响应设备）', () {
    expect(UniversalBleTransport.scanFilterFor(false), isNull);
  });
}
