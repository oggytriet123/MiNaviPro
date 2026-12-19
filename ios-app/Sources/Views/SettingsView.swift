import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        NavigationStack {
            Form {
                // Speed & Watch Display (G-Navigation style)
                Section(L10n.text("Tốc độ & Cảnh báo", "Speed & Alerts", lang: settings.language)) {
                    NavigationLink {
                        SpeedSettingsView()
                    } label: {
                        HStack {
                            Image(systemName: "speedometer")
                                .foregroundStyle(.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.text("Tốc độ, Biển giới hạn & Camera", "Speed, Limit Sign & Camera", lang: settings.language))
                                    .font(.subheadline.weight(.semibold))
                                let sign = settings.gpsSpeedOffsetKmh >= 0 ? "+" : ""
                                Text(L10n.text(
                                    "Giới hạn \(settings.defaultSpeedLimitKmh) km/h • Hiệu chỉnh \(sign)\(settings.gpsSpeedOffsetKmh) km/h",
                                    "Limit \(settings.defaultSpeedLimitKmh) km/h • Offset \(sign)\(settings.gpsSpeedOffsetKmh) km/h",
                                    lang: settings.language
                                ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                // Language
                Section(L10n.text("Ngôn ngữ & Giao diện", "Language & Appearance", lang: settings.language)) {
                    Picker(L10n.text("Ngôn ngữ", "Language", lang: settings.language), selection: $settings.language) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }

                    Toggle(
                        L10n.text("Ưu tiên nền tối (Dark Mode) khi dẫn đường", "Prefer Dark Mode during navigation", lang: settings.language),
                        isOn: $settings.preferDarkDuringNavigation
                    )

                    Toggle(
                        L10n.text("Giữ sáng màn hình khi đang dẫn đường", "Keep screen awake while navigating", lang: settings.language),
                        isOn: $settings.keepScreenAwake
                    )
                }

                // Routing
                Section {
                    Toggle(
                        L10n.text("Xe máy tránh đường cao tốc (Valhalla)", "Motorbike avoids highways (Valhalla)", lang: settings.language),
                        isOn: $settings.avoidHighwaysForMotorbike
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.text("Stadia Maps API Key (Tùy chọn)", "Stadia Maps API Key (Optional)", lang: settings.language))
                            .font(.subheadline)
                        TextField(
                            L10n.text("Để trống để dùng server Valhalla miễn phí", "Leave empty to use public Valhalla server", lang: settings.language),
                            text: $settings.stadiaApiKey
                        )
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote.monospaced())
                    }
                } header: {
                    Text(L10n.text("Tìm đường (Valhalla + Apple Fallback)", "Routing (Valhalla + Apple Fallback)", lang: settings.language))
                }

                // Alert Thresholds for Mi Band 9 Pro
                Section {
                    Stepper(
                        L10n.text("Mốc chuẩn bị: \(settings.notifyThresholdFar) m", "Far alert: \(settings.notifyThresholdFar) m", lang: settings.language),
                        value: $settings.notifyThresholdFar,
                        in: 150...800,
                        step: 50
                    )

                    Stepper(
                        L10n.text("Mốc sắp rẽ: \(settings.notifyThresholdMid) m", "Mid alert: \(settings.notifyThresholdMid) m", lang: settings.language),
                        value: $settings.notifyThresholdMid,
                        in: 50...250,
                        step: 25
                    )

                    Stepper(
                        L10n.text("Mốc rẽ ngay: \(settings.notifyThresholdNear) m", "Near alert: \(settings.notifyThresholdNear) m", lang: settings.language),
                        value: $settings.notifyThresholdNear,
                        in: 15...60,
                        step: 5
                    )

                    Toggle(
                        L10n.text("Báo hướng tiếp theo ngay sau khi qua ngã rẽ", "Notify next turn right after intersection", lang: settings.language),
                        isOn: $settings.notifyAfterTurn
                    )

                    Toggle(
                        L10n.text("Chỉ gửi khi đã xác nhận kết nối Mi Band", "Require confirmed Mi Band connection", lang: settings.language),
                        isOn: $settings.requireConfirmedBandConnection
                    )
                } header: {
                    Text(L10n.text("Mốc rung & Thông báo Mi Band 9 Pro", "Mi Band 9 Pro Alert Thresholds", lang: settings.language))
                }

                // Bridge URL
                Section(L10n.text("Watch Bridge (Mini-Map Vela 336×480)", "Watch Bridge (Vela 336×480 Mini-Map)", lang: settings.language)) {
                    TextField("ws://192.168.1.10:8765", text: $settings.watchBridgeURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote.monospaced())
                }
            }
            .navigationTitle(L10n.settingsTitle(settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.text("Xong", "Done", lang: settings.language)) {
                        dismiss()
                    }
                }
            }
        }
    }
}
