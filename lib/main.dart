import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'l10n/s.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  updateLocale(PlatformDispatcher.instance.locale);

  // 原版 enableEdgeToEdge()：内容延伸到状态栏/导航栏下方。
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations(const []);

  runApp(const ProviderScope(child: TagConfigApp()));
}
