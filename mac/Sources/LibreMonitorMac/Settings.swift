import Foundation
import CoreGraphics
import LibreMonitorKit

// Port of windows/src/LibreMonitor.App/WidgetSettings.cs. Nothing here is sensitive, and no glucose data is stored:
// only preferences (the alert limits, and the insulin reminder: its times and when a dose was last
// marked as administered, which is the only thing recorded about it).

enum ThemeChoice: String, Codable, CaseIterable {
    case system
    case light
    case dark
    /// The dark look with no card: only the value and graph show over the desktop.
    case transparent
    /// Matches the system's own desktop widgets: a near-black card with a thin light outline and rounder corners.
    case widget

    /// Corner radius of the card (and of the alert border drawn around it).
    var cornerRadius: CGFloat { self == .widget ? 22 : 16 }
}

struct WidgetSettings: Codable, Equatable {
    var unit: GlucoseUnit = .mgPerDl
    var hours: Int = 6
    var theme: ThemeChoice = .system
    var showStatusIcon = true
    var showGraph = true
    var alwaysOnTop = true
    var alerts = AlertSettings()
    var insulin = InsulinSettings()
    /// The "sensor is about to end" alert: on or off, how many days before the end to start, and how often to repeat.
    var sensorAlert = SensorAlertSettings()
    /// All alerts are paused until the user turns them back on (the same as a snooze with no end). Kept across
    /// restarts, so the widget stays quiet until it is switched back on; the menu says so while it is on.
    var alertsPaused = false
    /// How many days the user's sensor lasts (a choice from `SensorSchedule.durationChoices`), used to estimate when it ends.
    var sensorDurationDays = SensorSchedule.defaultDurationDays

    init() {}

    // Written out so that settings saved by an older version, which lack newer keys, still load instead of being reset.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unit = try c.decodeIfPresent(GlucoseUnit.self, forKey: .unit) ?? unit
        hours = try c.decodeIfPresent(Int.self, forKey: .hours) ?? hours
        // Lenient: a theme this version does not know (saved by a newer one) falls back to the default instead of
        // failing the whole decode, which would reset every preference.
        theme = (try? c.decodeIfPresent(ThemeChoice.self, forKey: .theme)) ?? theme
        showStatusIcon = try c.decodeIfPresent(Bool.self, forKey: .showStatusIcon) ?? showStatusIcon
        showGraph = try c.decodeIfPresent(Bool.self, forKey: .showGraph) ?? showGraph
        alwaysOnTop = try c.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? alwaysOnTop
        alerts = try c.decodeIfPresent(AlertSettings.self, forKey: .alerts) ?? alerts
        insulin = try c.decodeIfPresent(InsulinSettings.self, forKey: .insulin) ?? insulin
        sensorDurationDays = try c.decodeIfPresent(Int.self, forKey: .sensorDurationDays) ?? sensorDurationDays
        sensorAlert = try c.decodeIfPresent(SensorAlertSettings.self, forKey: .sensorAlert) ?? sensorAlert
        alertsPaused = try c.decodeIfPresent(Bool.self, forKey: .alertsPaused) ?? alertsPaused
    }
}

enum SettingsStore {
    private static let key = "settings.v1"

    static func load() -> WidgetSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(WidgetSettings.self, from: data)
        else { return WidgetSettings() }
        return settings
    }

    static func save(_ settings: WidgetSettings) {
        // Preferences are a convenience; failing to save them must never disturb the monitor.
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
