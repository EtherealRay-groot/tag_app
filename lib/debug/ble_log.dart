import 'dart:io';

import 'package:flutter/foundation.dart';

/// BLE 诊断日志：只在 debug 构建里输出，真机排查连接/订阅问题时
/// 用 `flutter run -d <id>` 就能在控制台看到。
const bool _enabled = true;

/// `flutter test` 会设置这个环境变量，单测里不需要刷 BLE 日志。
final bool _isTest = Platform.environment['FLUTTER_TEST'] == 'true';

void bleLog(String message) {
  if (kDebugMode && _enabled && !_isTest) {
    debugPrint('[BLE] $message');
  }
}
