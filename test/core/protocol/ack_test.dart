import 'package:flutter_test/flutter_test.dart';
import 'package:tag_app/core/protocol/ack.dart';

void main() {
  group('parseFfc4Ack', () {
    test(r'$@0C3 是密码成功', () {
      final a = parseFfc4Ack(r'$@0C3');
      expect(a.kind, AckKind.password);
      expect(a.ok, isTrue);
      expect(a.error, isNull);
    });

    test(r'$&0C3 是密码失败，带设备原文', () {
      final a = parseFfc4Ack(r'$&0C3');
      expect(a.kind, AckKind.password);
      expect(a.ok, isFalse);
      expect(a.error, contains('设备拒绝'));
    });

    test(r'$@0CA 是解锁成功', () {
      final a = parseFfc4Ack(r'$@0CA');
      expect(a.kind, AckKind.unlock);
      expect(a.ok, isTrue);
    });

    test(r'$&0CA 是解锁失败', () {
      final a = parseFfc4Ack(r'$&0CA');
      expect(a.kind, AckKind.unlock);
      expect(a.ok, isFalse);
    });

    test(r'$@0C7 是灵敏度阈值写入成功', () {
      final a = parseFfc4Ack(r'$@0C7');
      expect(a.kind, AckKind.accelThreshold);
      expect(a.ok, isTrue);
      expect(a.error, isNull);
    });

    test(r'$&0C7 / $#0C7 是灵敏度阈值写入失败', () {
      final rejected = parseFfc4Ack(r'$&0C7');
      expect(rejected.kind, AckKind.accelThreshold);
      expect(rejected.ok, isFalse);
      expect(rejected.error, contains('设备拒绝'));

      final unauthorized = parseFfc4Ack(r'$#0C7');
      expect(unauthorized.kind, AckKind.accelThreshold);
      expect(unauthorized.ok, isFalse);
      expect(unauthorized.text, contains('#'));
    });

    test('参数应答覆盖 C1/C2/A1/A2/A3/A6/A7/A8', () {
      for (final s in [
        r'$@0C1',
        r'$@0C2',
        r'$@0A1',
        r'$@0A2',
        r'$@0A3',
        r'$@0A6',
        r'$@0A7',
        r'$@0A8',
      ]) {
        expect(parseFfc4Ack(s).kind, AckKind.param, reason: s);
      }
    });

    test('不认识的尾缀 → unknown，且不影响判定其它分支', () {
      expect(parseFfc4Ack(r'$@0Z9').kind, AckKind.unknown);
      expect(parseFfc4Ack('').kind, AckKind.unknown);
    });

    test('带 \\r\\n 的原始报文被 trim', () {
      final a = parseFfc4Ack('\$@0C3\r\n');
      expect(a.text, r'$@0C3');
      expect(a.kind, AckKind.password);
    });
  });
}
