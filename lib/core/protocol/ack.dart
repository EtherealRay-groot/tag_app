/// FFC4 通知（ASCII 文本）的分类。
///
/// 设备回执形如 `24 40 30 43 33 0D 0A`，即 `$@0C3\r\n`：
/// 含 `@` 为成功、含 `&` 为失败；尾缀标识是哪条命令的应答。
library;

enum AckKind {
  /// 密码验证 / 修改密码（尾缀 C3），由调用方按 pendingChangePwd 分流。
  password,

  /// 解除报警（尾缀 CA）。
  unlock,

  /// 加速度传感器灵敏度阈值写入（尾缀 C7，新功能）。
  accelThreshold,

  /// 参数类写入（尾缀 C1/C2/A1/A2/A3/A6/A7/A8）。
  param,

  /// 不认识的应答，调用方应忽略。
  unknown,
}

class Ack {
  final AckKind kind;
  final bool ok;

  /// 已 trim 的原始文本。
  final String text;

  /// 失败时的文案，成功为 null。
  final String? error;

  const Ack({
    required this.kind,
    required this.ok,
    required this.text,
    this.error,
  });

  @override
  String toString() => 'Ack($kind, ok=$ok, text=$text)';
}

/// 参数类应答的尾缀集合：C1、C2、A1、A2、A3、A6、A7、A8。
///
/// 原实现是正则 `.*(C[12]|A[1-3678])$`；这里等价展开，避免正则开销。
final RegExp _paramSuffix = RegExp(r'(C[12]|A[1-3678])$');

/// 解析一条 FFC4 文本应答。
Ack parseFfc4Ack(String raw) {
  final text = raw.trim();
  // 判成功只看有没有 '@'，与原实现一致（$@0CA 成功、$&0CA 失败）。
  final ok = text.contains('@');
  final error = ok ? null : '设备拒绝: $text';

  if (text.endsWith('C3')) {
    return Ack(kind: AckKind.password, ok: ok, text: text, error: error);
  }
  if (text.endsWith('CA')) {
    return Ack(kind: AckKind.unlock, ok: ok, text: text, error: error);
  }
  // C7 不在原版参数正则里：灵敏度阈值写的是 FFA9，固件单独回 C7。
  if (text.endsWith('C7')) {
    return Ack(kind: AckKind.accelThreshold, ok: ok, text: text, error: error);
  }
  if (_paramSuffix.hasMatch(text)) {
    return Ack(kind: AckKind.param, ok: ok, text: text, error: error);
  }
  return Ack(kind: AckKind.unknown, ok: ok, text: text, error: error);
}
