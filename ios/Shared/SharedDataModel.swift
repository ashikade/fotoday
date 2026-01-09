import Foundation
import WidgetKit

struct SharedDataModel {
    static let appGroupIdentifier = "group.com.calendar.fotoday.widget"
    
    // MARK: - Calendar Data Methods
    static func getCalendarTheme() -> String {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return "Calendar" }
        return userDefaults.string(forKey: "flutter.calendar_theme")
            ?? userDefaults.string(forKey: "calendar_theme")
            ?? "Calendar"
    }
    
    static func saveCalendarTheme(_ theme: String) {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return }
        userDefaults.set(theme, forKey: "flutter.calendar_theme")
        userDefaults.set(theme, forKey: "calendar_theme")
        userDefaults.synchronize()
        WidgetCenter.shared.reloadAllTimelines()
    }
    
    static func saveCalendarData(_ data: [String: String]) {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return }
        
        if let encoded = try? JSONEncoder().encode(data) {
            userDefaults.set(encoded, forKey: "calendar_events")
            userDefaults.synchronize()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    
    static func getCalendarData() -> [String: String] {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return [:] }
        
        if let data = userDefaults.data(forKey: "calendar_events"),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            return decoded
        }
        
        if let dataString = userDefaults.string(forKey: "calendar_events"),
           let data = dataString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            return decoded
        }
        
        return [:]
    }
    
    // MARK: - Calendar Image Methods
    static func getCalendarImagePath() -> String? {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return nil }
        return userDefaults.string(forKey: "calendar_uploaded_image")
    }
    
    static func saveCalendarImagePath(_ imagePath: String) {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return }
        userDefaults.set(imagePath, forKey: "calendar_uploaded_image")
        userDefaults.synchronize()
        WidgetCenter.shared.reloadAllTimelines()
    }
    
    static func getCalendarImageRotation() -> Double {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return 0.0 }
        return userDefaults.double(forKey: "calendar_image_rotation")
    }
    
    static func getCalendarImageScale() -> Double {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return 1.0 }
        return userDefaults.double(forKey: "calendar_image_scale")
    }
    
    static func getCalendarImageOffset() -> (x: Double, y: Double) {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else { return (0.0, 0.0) }
        let x = userDefaults.double(forKey: "calendar_image_offset_x")
        let y = userDefaults.double(forKey: "calendar_image_offset_y")
        return (x, y)
    }
}


