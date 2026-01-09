import Flutter
import UIKit
import WidgetKit
import FirebaseCore

@main
@objc class AppDelegate: FlutterAppDelegate {

  private let appGroupIdentifier = "group.com.calendar.fotoday.widget"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    // Initialize Firebase
    FirebaseApp.configure()

    let controller = window?.rootViewController as! FlutterViewController
    let channel = FlutterMethodChannel(
      name: "ios_widget_service",
      binaryMessenger: controller.binaryMessenger
    )

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }

      let userDefaults = UserDefaults(suiteName: self.appGroupIdentifier)

      switch call.method {

      // --------------------------------------------------
      // Update calendar data
      // --------------------------------------------------
      case "updateCalendarWidget":
        if let args = call.arguments as? [String: Any],
           let calendarData = args["calendarData"] as? [String: String],
           let userDefaults = userDefaults,
           let encoded = try? JSONEncoder().encode(calendarData) {

          userDefaults.set(encoded, forKey: "calendar_events")
          userDefaults.synchronize()
          WidgetCenter.shared.reloadAllTimelines()
          result(true)

        } else {
          result(FlutterError(
            code: "INVALID_ARGS",
            message: "Invalid arguments",
            details: nil
          ))
        }

      // --------------------------------------------------
      // Save calendar image + transformations
      // --------------------------------------------------
      case "saveCalendarImage":
        if let args = call.arguments as? [String: Any],
           let imagePath = args["imagePath"] as? String,
           let rotation = args["rotation"] as? Double,
           let scale = args["scale"] as? Double,
           let offsetX = args["offsetX"] as? Double,
           let offsetY = args["offsetY"] as? Double,
           let userDefaults = userDefaults {

          userDefaults.set(imagePath, forKey: "calendar_uploaded_image")
          userDefaults.set(rotation, forKey: "calendar_image_rotation")
          userDefaults.set(scale, forKey: "calendar_image_scale")
          userDefaults.set(offsetX, forKey: "calendar_image_offset_x")
          userDefaults.set(offsetY, forKey: "calendar_image_offset_y")
          userDefaults.synchronize()

          WidgetCenter.shared.reloadAllTimelines()
          result(true)

        } else {
          result(FlutterError(
            code: "INVALID_ARGS",
            message: "Invalid arguments",
            details: nil
          ))
        }

      // --------------------------------------------------
      // Force refresh widgets
      // --------------------------------------------------
      case "refreshAllWidgets":
        WidgetCenter.shared.reloadAllTimelines()
        result(true)

      default:
        result(FlutterMethodNotImplemented)
      }
    }

    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
