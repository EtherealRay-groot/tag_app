import 'dart:ui' show Locale;

/// 中英双语取值，等价原工程的 `AppStrings.str(zh, en)`。
///
/// 判定规则照抄原版：系统语言是 `zh`（含 `zh-CN`/`zh-TW`/`zh-HK`）用中文，
/// 其余语言一律英文。
bool _isChinese = true;

bool get isChineseLocale => _isChinese;

/// 在 App 启动与系统语言变化时调用。
void updateLocale(Locale locale) {
  _isChinese = locale.languageCode == 'zh';
}

/// 取当前语言的文案。
String S(String zh, String en) => _isChinese ? zh : en;
