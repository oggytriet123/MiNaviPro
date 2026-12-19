import Foundation
import CoreBluetooth
import UserNotifications
import UIKit

struct DetectedBandDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int
    let isConnectedToSystem: Bool
}

@MainActor
final class BandSyncManager: NSObject, ObservableObject {
    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var detectedBands: [DetectedBandDevice] = []
    @Published var notificationAuthorized: Bool = false
    @Published var isMiFitnessInstalled: Bool = false
    @Published var isBandConfirmed: Bool {
        didSet { UserDefaults.standard.set(isBandConfirmed, forKey: "minavi.bandConfirmed") }
    }
    @Published var lastPushedTitle: String = ""
    @Published var lastPushedBody: String = ""
    @Published var lastPushedDate: Date?

    private var centralManager: CBCentralManager?
    private var triggeredKeys: Set<String> = []
    private var lastNotificationSentAt: Date = .distantPast

    // Known Xiaomi / Mi Band standard & proprietary BLE service UUIDs
    private let knownBandServiceUUIDs: [CBUUID] = [
        CBUUID(string: "FEE0"),
        CBUUID(string: "FE95"),
        CBUUID(string: "180D"),
        CBUUID(string: "180F"),
        CBUUID(string: "180A")
    ]

    override init() {
        self.isBandConfirmed = UserDefaults.standard.bool(forKey: "minavi.bandConfirmed")
        super.init()
        UNUserNotificationCenter.current().delegate = self
        refreshNotificationStatus()
        refreshMiFitnessStatus()
    }

    func refreshMiFitnessStatus() {
        let schemes = ["miwear://", "xiaomiwear://", "mihealth://"]
        isMiFitnessInstalled = schemes.contains { scheme in
            guard let url = URL(string: scheme) else { return false }
            return UIApplication.shared.canOpenURL(url)
        }
    }

    func openMiFitness() {
        let schemes = ["miwear://", "xiaomiwear://", "mihealth://"]
        for scheme in schemes {
            if let url = URL(string: scheme), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
        }
        // Fallback to Mi Fitness on Apple App Store if not installed
        if let storeURL = URL(string: "https://apps.apple.com/app/id1380585690") {
            UIApplication.shared.open(storeURL)
        }
    }

    func openAppNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(url)
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    func initializeBluetooth() {
        // Guard against TCC crash if Info.plist is ever missing Bluetooth usage description
        guard Bundle.main.object(forInfoDictionaryKey: "NSBluetoothAlwaysUsageDescription") != nil else {
            bluetoothState = .unauthorized
            return
        }
        if centralManager == nil {
            centralManager = CBCentralManager(delegate: self, queue: nil)
        } else {
            refreshConnectedSystemBands()
        }
    }

    func refreshNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            Task { @MainActor in
                self?.notificationAuthorized = authorized
            }
        }
    }

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            Task { @MainActor in
                self?.notificationAuthorized = granted
            }
        }
    }

    func startScanningForBand() {
        initializeBluetooth()
        guard let cm = centralManager, cm.state == .poweredOn else { return }

        detectedBands.removeAll()
        refreshConnectedSystemBands()

        isScanning = true
        cm.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])

        // Stop scanning after 8 seconds to save battery
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) { [weak self] in
            Task { @MainActor in
                self?.stopScanningForBand()
            }
        }
    }

    func stopScanningForBand() {
        centralManager?.stopScan()
        isScanning = false
    }

    func refreshConnectedSystemBands() {
        guard let cm = centralManager, cm.state == .poweredOn else { return }
        let peripherals = cm.retrieveConnectedPeripherals(withServices: knownBandServiceUUIDs)
        for p in peripherals {
            let name = p.name ?? ""
            if isLikelyXiaomiBand(name) {
                upsertDetectedDevice(id: p.identifier, name: name, rssi: 0, connectedToSystem: true)
            }
        }
    }

    func confirmBandConnection(_ confirmed: Bool) {
        isBandConfirmed = confirmed
    }

    func sendTestSignal(lang: AppLanguage) {
        let title = lang == .vietnamese ? "↱ 100m • Rẽ phải" : "↱ 100m • Turn right"
        let body = lang == .vietnamese
            ? "Nguyễn Huệ | 2.1km • 6p (Test Mi Band 9 Pro)"
            : "Nguyen Hue | 2.1km • 6m (Mi Band 9 Pro Test)"
        deliverLocalNotification(title: title, body: body, identifier: "minavi.test.\(Int(Date().timeIntervalSince1970))")
    }

    func resetTracking() {
        triggeredKeys.removeAll()
        lastNotificationSentAt = .distantPast
    }

    var isReadyToSync: Bool {
        notificationAuthorized && isBandConfirmed
    }

    /// Evaluates distance thresholds (default 300m -> 100m -> 25m + post-turn) and sends ANCS notification.
    /// Returns alert level (0 = none, 1 = far, 2 = mid, 3 = near) for Watch Mini-Map haptic parity.
    @discardableResult
    func evaluateAndSyncTurn(
        step: RouteStep?,
        distanceMeters: Double,
        remainingMeters: Double,
        etaSeconds: Double,
        didAdvanceStep: Bool,
        settings: AppSettings
    ) -> Int {
        guard let step else { return 0 }
        guard canPushToBand(settings: settings) else { return 0 }

        let thresholds = settings.sortedThresholds // e.g. [300, 100, 25]

        // 1. Check post-turn announcement immediately after advancing to a new step
        if didAdvanceStep && settings.notifyAfterTurn {
            let key = "step-\(step.id)-enter"
            if !triggeredKeys.contains(key) {
                triggeredKeys.insert(key)
                pushFormattedStep(
                    step: step,
                    distanceMeters: distanceMeters,
                    remainingMeters: remainingMeters,
                    etaSeconds: etaSeconds,
                    lang: settings.language
                )
                return 1
            }
        }

        // 2. Check distance thresholds from closest (most urgent) to farthest
        for (idxFromFar, threshold) in thresholds.enumerated().reversed() {
            let triggerWindow = Double(threshold) + (threshold <= 35 ? 10.0 : 20.0)
            if distanceMeters <= triggerWindow {
                let key = "step-\(step.id)-t\(threshold)"
                if !triggeredKeys.contains(key) {
                    // Mark this and any farther thresholds for this step as triggered so we don't fire backwards
                    for t in thresholds where t >= threshold {
                        triggeredKeys.insert("step-\(step.id)-t\(t)")
                    }
                    pushFormattedStep(
                        step: step,
                        distanceMeters: max(Double(threshold), distanceMeters),
                        remainingMeters: remainingMeters,
                        etaSeconds: etaSeconds,
                        lang: settings.language
                    )
                    // Map threshold index to alert level (1=far, 2=mid, 3=near)
                    return min(3, idxFromFar + 1)
                }
                break
            }
        }
        return 0
    }

    func pushImmediateTurnAlert(
        step: RouteStep?,
        distanceMeters: Double,
        remainingMeters: Double,
        etaSeconds: Double,
        settings: AppSettings,
        force: Bool = false
    ) {
        guard let step else { return }
        if !force && !canPushToBand(settings: settings) { return }
        guard notificationAuthorized else { return }

        pushFormattedStep(
            step: step,
            distanceMeters: distanceMeters,
            remainingMeters: remainingMeters,
            etaSeconds: etaSeconds,
            lang: settings.language,
            bypassCooldown: force
        )
    }

    func pushArrivalNotification(destinationName: String, settings: AppSettings) {
        guard canPushToBand(settings: settings) else { return }
        let title = L10n.arrivedTitle(settings.language)
        let body = destinationName
        deliverLocalNotification(title: title, body: body, identifier: "minavi.nav.turn")
    }

    private func canPushToBand(settings: AppSettings) -> Bool {
        guard notificationAuthorized else { return false }
        if settings.requireConfirmedBandConnection && !isBandConfirmed {
            return false
        }
        return true
    }

    private func pushFormattedStep(
        step: RouteStep,
        distanceMeters: Double,
        remainingMeters: Double,
        etaSeconds: Double,
        lang: AppLanguage,
        bypassCooldown: Bool = false
    ) {
        let now = Date()
        if !bypassCooldown && now.timeIntervalSince(lastNotificationSentAt) < 2.2 {
            return
        }
        lastNotificationSentAt = now

        // Compact Mi Band 9 Pro format:
        // Title: "↱ 100m • Rẽ phải"
        // Body:  "Nguyễn Huệ | 2.1km • 6p"
        let distText = L10n.distanceFormat(distanceMeters)
        let actionText = step.icon.shortAction(lang: lang)
        let title = "\(step.icon.arrowSymbol) \(distText) • \(actionText)"

        let cleanStreet = sanitizeStreetName(step.streetName, fallback: actionText)
        let remDist = L10n.distanceFormat(remainingMeters)
        let remTime = L10n.shortDuration(etaSeconds, lang: lang)
        let body = "\(cleanStreet) | \(remDist) • \(remTime)"

        deliverLocalNotification(title: title, body: body, identifier: "minavi.nav.turn")
    }

    private func deliverLocalNotification(title: String, body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive

        // Replace previous turn banner cleanly so Notification Center & Mi Band stay uncluttered
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)

        lastPushedTitle = title
        lastPushedBody = body
        lastPushedDate = Date()
    }

    private func sanitizeStreetName(_ raw: String, fallback: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        if trimmed.count > 28 {
            return String(trimmed.prefix(27)) + "…"
        }
        return trimmed
    }

    private func isLikelyXiaomiBand(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.contains("band") || lower.contains("xiaomi") || lower.contains("mi smart") || lower.contains("redmi")
    }

    private func upsertDetectedDevice(id: UUID, name: String, rssi: Int, connectedToSystem: Bool) {
        let item = DetectedBandDevice(id: id, name: name, rssi: rssi, isConnectedToSystem: connectedToSystem)
        if let idx = detectedBands.firstIndex(where: { $0.id == id }) {
            detectedBands[idx] = item
        } else {
            detectedBands.append(item)
        }
    }
}

extension BandSyncManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor in
            self.bluetoothState = state
            if state == .poweredOn {
                self.refreshConnectedSystemBands()
            } else {
                self.isScanning = false
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard !name.isEmpty else { return }
        let id = peripheral.identifier
        let rssiValue = RSSI.intValue

        Task { @MainActor in
            if self.isLikelyXiaomiBand(name) {
                self.upsertDetectedDevice(id: id, name: name, rssi: rssiValue, connectedToSystem: false)
            }
        }
    }
}

extension BandSyncManager: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // Keep banner + list + sound enabled even in foreground so ANCS mirrors reliably to Mi Band 9 Pro
        return [.banner, .list, .sound]
    }
}
