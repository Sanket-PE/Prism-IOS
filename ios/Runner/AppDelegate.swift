import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var deepLinkChannel: FlutterMethodChannel?
  private var initialLink: String?
  private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
  private var backgroundTaskTimer: Timer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let url = launchOptions?[.url] as? URL {
      initialLink = url.absoluteString
    }

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.prismmusic/deep_link",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        if call.method == "getInitialLink" {
          result(self?.initialLink)
          self?.initialLink = nil
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
      deepLinkChannel = channel

      FlutterMethodChannel(
        name: "com.prismmusic/background_time",
        binaryMessenger: controller.binaryMessenger
      ).setMethodCallHandler { [weak self] call, result in
        if call.method == "request" {
          self?.requestBackgroundTime()
          result(nil)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Holds off suspension between songs. Released after 25 seconds, before
  /// iOS's own limit of about 30, or earlier if iOS asks for it back.
  private func requestBackgroundTime() {
    let previousTask = backgroundTask
    backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Next song") { [weak self] in
      self?.endBackgroundTime()
    }
    if previousTask != .invalid {
      UIApplication.shared.endBackgroundTask(previousTask)
    }
    backgroundTaskTimer?.invalidate()
    backgroundTaskTimer = Timer.scheduledTimer(withTimeInterval: 25, repeats: false) { [weak self] _ in
      self?.endBackgroundTime()
    }
  }

  private func endBackgroundTime() {
    backgroundTaskTimer?.invalidate()
    backgroundTaskTimer = nil
    guard backgroundTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(backgroundTask)
    backgroundTask = .invalid
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    let urlString = url.absoluteString
    if let channel = deepLinkChannel {
      channel.invokeMethod("onDeepLink", arguments: urlString)
    } else {
      initialLink = urlString
    }
    return true
  }
}
