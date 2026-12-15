import AVFoundation
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let permissionsChannelName = "com.cadence_ai/permissions"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: permissionsChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handlePermissionCall(call: call, result: result)
    }
  }

  private func handlePermissionCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    let permission = args?["permission"] as? String

    switch call.method {
    case "checkStatus":
      guard let permission else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing permission key", details: nil))
        return
      }
      checkPermissionStatus(permission: permission, result: result)

    case "requestPermission":
      guard let permission else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing permission key", details: nil))
        return
      }
      requestPermission(permission: permission, result: result)

    case "openAppSettings":
      openAppSettings(result: result)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func checkPermissionStatus(permission: String, result: @escaping FlutterResult) {
    switch permission {
    case "notifications":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let status: String
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
          status = "granted"
        case .denied:
          status = "permanentlyDenied"
        case .notDetermined:
          status = "notDetermined"
        @unknown default:
          status = "unavailable"
        }
        DispatchQueue.main.async {
          result(status)
        }
      }

    case "microphone":
      let status: String
      switch AVAudioSession.sharedInstance().recordPermission {
      case .granted:
        status = "granted"
      case .denied:
        status = "permanentlyDenied"
      case .undetermined:
        status = "notDetermined"
      @unknown default:
        status = "unavailable"
      }
      result(status)

    case "storage":
      // On iOS, Cadence AI stores offline downloads inside the app-private container
      // and does not request unnecessary media library permissions.
      result("notRequired")

    default:
      result("unavailable")
    }
  }

  private func requestPermission(permission: String, result: @escaping FlutterResult) {
    switch permission {
    case "notifications":
      UNUserNotificationCenter.current().requestAuthorization(
        options: [.alert, .badge, .sound]
      ) { granted, _ in
        DispatchQueue.main.async {
          result(granted ? "granted" : "permanentlyDenied")
        }
      }

    case "microphone":
      AVAudioSession.sharedInstance().requestRecordPermission { granted in
        DispatchQueue.main.async {
          result(granted ? "granted" : "permanentlyDenied")
        }
      }

    case "storage":
      result("notRequired")

    default:
      result("unavailable")
    }
  }

  private func openAppSettings(result: @escaping FlutterResult) {
    guard let settingsUrl = URL(string: UIApplication.openSettingsURLString),
      UIApplication.shared.canOpenURL(settingsUrl)
    else {
      result(false)
      return
    }
    DispatchQueue.main.async {
      UIApplication.shared.open(settingsUrl, options: [:]) { success in
        result(success)
      }
    }
  }
}
