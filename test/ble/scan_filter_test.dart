import 'package:tag_app/ble/universal_ble_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS 扫描带 4B4C 系统级服务过滤，降低通道拥塞', () {
    final filter = UniversalBleTransport.scanFilterFor(true);
    expect(filter, isNotNull);
    expect(filter!.withServices, ['4B4C']);
  });

  test('非 iOS 平台保持无过滤（Android 系统 filter 会丢扫描响应设备）', () {
    expect(UniversalBleTransport.scanFilterFor(false), isNull);
  });
}
