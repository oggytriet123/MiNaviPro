import Foundation
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Keys.language) }
    }
    @Published var stadiaApiKey: String {
        didSet { UserDefaults.standard.set(stadiaApiKey, forKey: Keys.stadiaApiKey) }
    }
    @Published var avoidHighwaysForMotorbike: Bool {
        didSet { UserDefaults.standard.set(avoidHighwaysForMotorbike, forKey: Keys.avoidHighways) }
    }
    @Published var notifyThresholdFar: Int {
        didSet { UserDefaults.standard.set(notifyThresholdFar, forKey: Keys.thresholdFar) }
    }
    @Published var notifyThresholdMid: Int {
        didSet { UserDefaults.standard.set(notifyThresholdMid, forKey: Keys.thresholdMid) }
    }
    @Published var notifyThresholdNear: Int {
        didSet { UserDefaults.standard.set(notifyThresholdNear, forKey: Keys.thresholdNear) }
    }
    @Published var notifyAfterTurn: Bool {
        didSet { UserDefaults.standard.set(notifyAfterTurn, forKey: Keys.notifyAfterTurn) }
    }
    @Published var requireConfirmedBandConnection: Bool {
        didSet { UserDefaults.standard.set(requireConfirmedBandConnection, forKey: Keys.requireBand) }
    }
    @Published var watchBridgeURL: String {
        didSet { UserDefaults.standard.set(watchBridgeURL, forKey: Keys.bridgeURL) }
    }
    @Published var preferDarkDuringNavigation: Bool {
        didSet { UserDefaults.standard.set(preferDarkDuringNavigation, forKey: Keys.preferDarkNav) }
    }
    @Published var keepScreenAwake: Bool {
        didSet { UserDefaults.standard.set(keepScreenAwake, forKey: Keys.keepAwake) }
    }
    @Published var showSpeedAndLimit: Bool {
        didSet { UserDefaults.standard.set(showSpeedAndLimit, forKey: Keys.showSpeedAndLimit) }
    }
    @Published var showCameraAlerts: Bool {
        didSet { UserDefaults.standard.set(showCameraAlerts, forKey: Keys.showCameraAlerts) }
    }
    @Published var gpsSpeedOffsetKmh: Int {
        didSet { UserDefaults.standard.set(gpsSpeedOffsetKmh, forKey: Keys.gpsSpeedOffset) }
    }
    @Published var defaultSpeedLimitKmh: Int {
        didSet { UserDefaults.standard.set(defaultSpeedLimitKmh, forKey: Keys.defaultSpeedLimit) }
    }

    var sortedThresholds: [Int] {
        Array(Set([notifyThresholdFar, notifyThresholdMid, notifyThresholdNear].filter { $0 > 0 }))
            .sorted(by: >)
    }

    private enum Keys {
        static let language = "minavi.language"
        static let stadiaApiKey = "minavi.stadiaApiKey"
        static let avoidHighways = "minavi.avoidHighways"
        static let thresholdFar = "minavi.thresholdFar"
        static let thresholdMid = "minavi.thresholdMid"
        static let thresholdNear = "minavi.thresholdNear"
        static let notifyAfterTurn = "minavi.notifyAfterTurn"
        static let requireBand = "minavi.requireBand"
        static let bridgeURL = "minavi.bridgeURL"
        static let preferDarkNav = "minavi.preferDarkNav"
        static let keepAwake = "minavi.keepAwake"
        static let showSpeedAndLimit = "minavi.showSpeedAndLimit"
        static let showCameraAlerts = "minavi.showCameraAlerts"
        static let gpsSpeedOffset = "minavi.gpsSpeedOffset"
        static let defaultSpeedLimit = "minavi.defaultSpeedLimit"
    }

    init() {
        let defaults = UserDefaults.standard
        let savedLang = defaults.string(forKey: Keys.language) ?? AppLanguage.vietnamese.rawValue
        self.language = AppLanguage(rawValue: savedLang) ?? .vietnamese
        self.stadiaApiKey = defaults.string(forKey: Keys.stadiaApiKey) ?? ""
        self.avoidHighwaysForMotorbike = defaults.object(forKey: Keys.avoidHighways) as? Bool ?? true
        self.notifyThresholdFar = defaults.object(forKey: Keys.thresholdFar) as? Int ?? 300
        self.notifyThresholdMid = defaults.object(forKey: Keys.thresholdMid) as? Int ?? 100
        self.notifyThresholdNear = defaults.object(forKey: Keys.thresholdNear) as? Int ?? 25
        self.notifyAfterTurn = defaults.object(forKey: Keys.notifyAfterTurn) as? Bool ?? true
        self.requireConfirmedBandConnection = defaults.object(forKey: Keys.requireBand) as? Bool ?? true
        self.watchBridgeURL = defaults.string(forKey: Keys.bridgeURL) ?? "ws://192.168.1.10:8765"
        self.preferDarkDuringNavigation = defaults.object(forKey: Keys.preferDarkNav) as? Bool ?? true
        self.keepScreenAwake = defaults.object(forKey: Keys.keepAwake) as? Bool ?? true
        self.showSpeedAndLimit = defaults.object(forKey: Keys.showSpeedAndLimit) as? Bool ?? true
        self.showCameraAlerts = defaults.object(forKey: Keys.showCameraAlerts) as? Bool ?? true
        self.gpsSpeedOffsetKmh = defaults.object(forKey: Keys.gpsSpeedOffset) as? Int ?? 0
        self.defaultSpeedLimitKmh = defaults.object(forKey: Keys.defaultSpeedLimit) as? Int ?? 50
    }

    func calibratedSpeed(rawGpsKmh: Int) -> Int {
        guard rawGpsKmh > 0 else { return 0 }
        return max(0, rawGpsKmh + gpsSpeedOffsetKmh)
    }
}
