import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// iOS 专用：CoreBluetooth 会剥离以 0x004C(Apple) 开头的厂商数据，
  /// iBeacon 的 UUID/Major/Minor 必须由 CoreLocation 提供。
  private let iBeaconChannel = IBeaconChannel()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IBeaconChannel")
    if let messenger = registrar?.messenger() {
      iBeaconChannel.register(with: messenger)
    }
  }
}
