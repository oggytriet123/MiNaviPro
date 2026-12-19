import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case vietnamese = "vi"
    case english = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vietnamese: return "Tiếng Việt"
        case .english: return "English"
        }
    }

    var valhallaLanguageCode: String {
        switch self {
        case .vietnamese: return "vi-VN"
        case .english: return "en-US"
        }
    }
}

enum L10n {
    static func text(_ vi: String, _ en: String, lang: AppLanguage) -> String {
        lang == .vietnamese ? vi : en
    }

    // Common & Navigation
    static func searchPlaceholder(_ lang: AppLanguage) -> String {
        text("Tìm địa điểm hoặc chạm giữ bản đồ...", "Search destination or long-press map...", lang: lang)
    }

    static func startNavigation(_ lang: AppLanguage) -> String {
        text("Bắt đầu dẫn đường", "Start Navigation", lang: lang)
    }

    static func startSimulation(_ lang: AppLanguage) -> String {
        text("Chạy thử GPS (Test)", "Simulate GPS (Test)", lang: lang)
    }

    static func stopNavigation(_ lang: AppLanguage) -> String {
        text("Kết thúc", "Stop", lang: lang)
    }

    static func resendToBand(_ lang: AppLanguage) -> String {
        text("Gửi lại Band", "Resend Band", lang: lang)
    }

    static func calculatingRoute(_ lang: AppLanguage) -> String {
        text("Đang tính lộ trình...", "Calculating route...", lang: lang)
    }

    static func rerouting(_ lang: AppLanguage) -> String {
        text("Đang tính lại lộ trình...", "Rerouting...", lang: lang)
    }

    static func arrivedTitle(_ lang: AppLanguage) -> String {
        text("🏁 Đã đến nơi", "🏁 Arrived", lang: lang)
    }

    static func arrivedSubtitle(_ lang: AppLanguage) -> String {
        text("Bạn đã đến điểm đích", "You have reached your destination", lang: lang)
    }

    static func pinnedLocation(_ lang: AppLanguage) -> String {
        text("Điểm đã ghim trên bản đồ", "Pinned Location", lang: lang)
    }

    static func bandConnected(_ lang: AppLanguage) -> String {
        text("Mi Band 9 Pro: Sẵn sàng", "Mi Band 9 Pro: Ready", lang: lang)
    }

    static func bandNotReady(_ lang: AppLanguage) -> String {
        text("Chưa kết nối Mi Band", "Mi Band Not Connected", lang: lang)
    }

    static func connectWatchTitle(_ lang: AppLanguage) -> String {
        text("Kết nối Mi Band 9 Pro", "Connect Mi Band 9 Pro", lang: lang)
    }

    static func settingsTitle(_ lang: AppLanguage) -> String {
        text("Cài đặt", "Settings", lang: lang)
    }

    static func distanceFormat(_ meters: Double) -> String {
        if meters < 1000 {
            let rounded = max(5, Int((meters / 5.0).rounded() * 5))
            return "\(rounded)m"
        } else {
            return String(format: "%.1fkm", meters / 1000.0)
        }
    }

    static func shortDuration(_ seconds: Double, lang: AppLanguage) -> String {
        let totalMinutes = max(1, Int((seconds / 60.0).rounded()))
        if totalMinutes < 60 {
            return lang == .vietnamese ? "\(totalMinutes)p" : "\(totalMinutes)m"
        }
        let h = totalMinutes / 60
        let m = totalMinutes % 60
        if lang == .vietnamese {
            return m == 0 ? "\(h)g" : "\(h)g\(m)p"
        } else {
            return m == 0 ? "\(h)h" : "\(h)h\(m)m"
        }
    }
}
