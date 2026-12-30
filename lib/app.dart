import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/s.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';
import 'ui/detail_screen.dart';
import 'ui/dialogs/password_dialog.dart';
import 'ui/qr_scanner_screen.dart';
import 'ui/scanner_screen.dart';

/// 应用根。
///
/// 主题跟随系统深浅色；Android 12+ 用系统动态取色（对齐原版 `dynamicColor = true`）。
class TagConfigApp extends ConsumerStatefulWidget {
  const TagConfigApp({super.key});

  @override
  ConsumerState<TagConfigApp> createState() => _TagConfigAppState();
}

class _TagConfigAppState extends ConsumerState<TagConfigApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    final locale = (locales != null && locales.isNotEmpty)
        ? locales.first
        : WidgetsBinding.instance.platformDispatcher.locale;
    updateLocale(locale);
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // iOS 退后台后 CoreBluetooth 停止投递，回前台时底层扫描可能已停而
    // isScanning 仍为 true，列表从此收不到包——回前台即重启底层扫描。
    if (state == AppLifecycleState.resumed) {
      ref.read(appControllerProvider.notifier).resumeScan();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return MaterialApp(
          title: 'Tag Config v1.0',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(dark: false, dynamicScheme: lightDynamic),
          darkTheme: buildAppTheme(dark: true, dynamicScheme: darkDynamic),
          themeMode: ThemeMode.system,
          home: const RootScreen(),
        );
      },
    );
  }
}

/// 页面切换：只有「扫描页」与「详情页」两态，零动画（对齐原版 if/else 重组）。
///
/// 二维码扫描与密码框以同层叠加的方式渲染，避免依赖二级路由。
class RootScreen extends ConsumerWidget {
  const RootScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);

    final page = state.showDetailPage ? const DetailScreen() : const ScannerScreen();

    return PopScope(
      // 密码框打开时拦截系统返回，等价于 AlertDialog 的 dismissOnBackPress。
      canPop: !state.showPasswordDialog && !state.showQrScanner,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (state.showPasswordDialog) {
          ref.read(appControllerProvider.notifier).dismissPasswordDialog();
        } else if (state.showQrScanner) {
          ref.read(appControllerProvider.notifier).closeQrScanner();
        }
      },
      child: Stack(
        children: [
          page,
          if (state.showQrScanner) const QrScannerScreen(),
          if (state.showPasswordDialog) const PasswordDialog(),
        ],
      ),
    );
  }
}
