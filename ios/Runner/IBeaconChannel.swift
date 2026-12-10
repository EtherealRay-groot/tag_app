import CoreLocation
import Flutter
import UIKit

/// iOS 专用：用 CoreLocation 读取 iBeacon 的 UUID / Major / Minor。
///
/// 背景：BP2001 的 iBeacon 段用的是 Apple 的 Company ID `0x004C`，
/// **CoreBluetooth 会剥离以 Apple ID 开头的厂商数据**，所以
/// `CBAdvertisementDataManufacturerDataKey` 里拿不到这段，
/// iOS 上的列表页因此显示不出 UUID / Major / Minor。
///
/// CoreLocation 则可以直接给出解析好的 `CLBeacon`：
/// 在 `didRangeBeacons` 回调里读 `uuid` / `major` / `minor` 即可。
///
/// 通道协议（Dart -> native）：
///   start(uuid: String, uuid2?: String)  开始监听/测距
///   stop()                               停止
///   getLatest()                          取最近一次结果（可轮询补漏）
/// native -> Dart 回调 `onBeacon`：
///   { uuid: String(32 hex), major: int, minor: int, rssi: int }
final class IBeaconChannel: NSObject, CLLocationManagerDelegate {
  private var channel: FlutterMethodChannel?
  private var manager: CLLocationManager?

  /// 已监听的 region（按 UUID 建，系统限制单个 App 最多监控 20 个）。
  private var regions: [CLBeaconRegion] = []

  /// 最近一次 CLBeacon 结果，供 Dart 侧在扫描回调里补齐。
  private var latest: [String: [String: Any]] = [:]

  func register(with messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: "tag_app/ibeacon", binaryMessenger: messenger)
    channel = ch
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "start":
        let args = call.arguments as? [String: Any]
        let uuid = args?["uuid"] as? String
        let uuid2 = args?["uuid2"] as? String
        self.start(primary: uuid, secondary: uuid2)
        result(nil)
      case "stop":
        self.stop()
        result(nil)
      case "getLatest":
        result(Array(self.latest.values))
      case "invalidate":
        self.invalidate()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func start(primary: String?, secondary: String?) {
    // 定位权限：iBeacon 监控必须先拿到 whenInUse
    let mgr = manager ?? CLLocationManager()
    mgr.delegate = self
    manager = mgr
    if mgr.authorizationStatus == .notDetermined {
      mgr.requestWhenInUseAuthorization()
    }

    var wanted: [String] = []
    if let p = primary, !p.isEmpty { wanted.append(p) }
    if let s = secondary, !s.isEmpty { wanted.append(s) }

    // 已存在就不重复建（start 可能被调用多次）
    for uuidStr in wanted {
      guard let uuid = UUID(uuidString: normalizeUuid(uuidStr)) else { continue }
      // iOS 13+ 用 uuid: 初始化；proximityUUID 已废弃（部署目标 15.0）。
      if regions.contains(where: { $0.uuid == uuid }) { continue }
      let region = CLBeaconRegion(
        uuid: uuid,
        identifier: "tagconfig-\(uuidStr.prefix(8))"
      )
      region.notifyOnEntry = true
      region.notifyOnExit = false
      regions.append(region)
      mgr.startMonitoring(for: region)
      mgr.startRangingBeacons(in: region)
    }
  }

  private func stop() {
    guard let mgr = manager else { return }
    for region in regions {
      mgr.stopRangingBeacons(in: region)
      mgr.stopMonitoring(for: region)
    }
    regions.removeAll()
    latest.removeAll()
  }

  private func invalidate() {
    stop()
    manager?.delegate = nil
    manager = nil
  }

  /// 32 位 hex / 带连字符 → 标准 UUID 字符串。
  private func normalizeUuid(_ raw: String) -> String {
    let hex = raw.replacingOccurrences(of: "-", with: "").uppercased()
    guard hex.count == 32 else { return raw }
    let i = hex.index(hex.startIndex, offsetBy: 8)
    let j = hex.index(hex.startIndex, offsetBy: 12)
    let k = hex.index(hex.startIndex, offsetBy: 16)
    let l = hex.index(hex.startIndex, offsetBy: 20)
    return "\(hex[..<i])-\(hex[i..<j])-\(hex[j..<k])-\(hex[k..<l])-\(hex[l...])"
  }

  // MARK: - CLLocationManagerDelegate

  func locationManager(_ manager: CLLocationManager,
                       didRangeBeacons beacons: [CLBeacon],
                       in region: CLBeaconRegion) {
    for b in beacons {
      // iOS 13+ 用 b.uuid；major/minor 是 NSNumber，取 intValue。
      let uuid = b.uuid.uuidString.replacingOccurrences(of: "-", with: "").uppercased()
      let key = "\(uuid)|\(b.major.intValue)|\(b.minor.intValue)"
      latest[key] = [
        "uuid": uuid,
        "major": b.major.intValue,
        "minor": b.minor.intValue,
        "rssi": b.rssi,
      ]
    }
    // 一次性把当前所有结果推给 Dart（Dart 侧自己做去重）
    if !latest.isEmpty {
      channel?.invokeMethod("onBeacon", arguments: Array(latest.values))
    }
  }

  func locationManager(_ manager: CLLocationManager,
                       didDetermineState state: CLRegionState,
                       for region: CLRegion) {
    // 进入区域时补一次测距，提高首包命中率
    if state == .inside, let beaconRegion = region as? CLBeaconRegion {
      manager.startRangingBeacons(in: beaconRegion)
    }
  }

  func locationManager(_ manager: CLLocationManager,
                       didChangeAuthorization status: CLAuthorizationStatus) {
    if status == .authorizedWhenInUse || status == .authorizedAlways {
      for region in regions {
        manager.startRangingBeacons(in: region)
      }
    }
  }
}
