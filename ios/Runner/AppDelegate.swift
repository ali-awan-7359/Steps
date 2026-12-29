import CoreMotion
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let steps = StepBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    steps.register(with: engineBridge.applicationRegistrar.messenger())
  }
}

/// Reads steps from Core Motion, which counts all the time and keeps seven days
/// of history, so nothing has to run in the background.
final class StepBridge: NSObject, FlutterStreamHandler {
  private static let hour: TimeInterval = 3600
  private static let history: TimeInterval = 7 * 24 * hour
  /// Core Motion reports no active time; assume an ordinary walking cadence.
  private static let activeMsPerStep = 60_000.0 / 110

  private let pedometer = CMPedometer()

  func register(with messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "steps/sensor", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in self.handle(call, result) }
    FlutterEventChannel(name: "steps/live", binaryMessenger: messenger)
      .setStreamHandler(self)
  }

  private var authorized: Bool { CMPedometer.authorizationStatus() == .authorized }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "available": result(CMPedometer.isStepCountingAvailable())
    case "hasPermission": result(authorized)
    case "requestPermission":
      // The first query is what makes iOS show its permission prompt.
      let now = Date()
      pedometer.queryPedometerData(from: now.addingTimeInterval(-60), to: now) { _, _ in
        DispatchQueue.main.async { result(self.authorized) }
      }
    case "start": result(nil)
    case "hourly":
      let ms = ((call.arguments as? [String: Any])?["from"] as? NSNumber)?.doubleValue ?? 0
      hourly(from: Date(timeIntervalSince1970: ms / 1000), result)
    case "openSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func hourly(from: Date, _ result: @escaping FlutterResult) {
    let now = Date()
    let first = max(from, now.addingTimeInterval(-Self.history))
    guard var start = Calendar.current.dateInterval(of: .hour, for: first)?.start else {
      return result([])
    }
    var rows: [[Int]] = []
    let group = DispatchGroup()
    while start < now {
      let from = start
      let to = min(now, from.addingTimeInterval(Self.hour))
      group.enter()
      pedometer.queryPedometerData(from: from, to: to) { data, _ in
        DispatchQueue.main.async {
          if let steps = data?.numberOfSteps.intValue, steps > 0 {
            let active = min(Double(steps) * Self.activeMsPerStep, to.timeIntervalSince(from) * 1000)
            rows.append([Int(from.timeIntervalSince1970 * 1000), steps, Int(active)])
          }
          group.leave()
        }
      }
      start = from.addingTimeInterval(Self.hour)
    }
    group.notify(queue: .main) { result(rows) }
  }

  func onListen(withArguments _: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    pedometer.startUpdates(from: Date()) { _, _ in
      DispatchQueue.main.async { events(nil) }
    }
    return nil
  }

  func onCancel(withArguments _: Any?) -> FlutterError? {
    pedometer.stopUpdates()
    return nil
  }
}
