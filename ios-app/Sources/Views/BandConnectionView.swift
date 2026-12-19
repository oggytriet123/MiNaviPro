import SwiftUI
import CoreBluetooth

struct BandConnectionView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var bandSync: BandSyncManager
    @EnvironmentObject private var watchStream: WatchStreamClient

    var body: some View {
        NavigationStack {
            List {
                // Step 1: Bluetooth Check
                Section {
                    HStack {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .foregroundStyle(bandSync.bluetoothState == .poweredOn ? .blue : .orange)
                        VStack(alignment: .leading) {
                            Text(L10n.text("Trạng thái Bluetooth", "Bluetooth Status", lang: settings.language))
                                .font(.subheadline.weight(.semibold))
                            Text(bluetoothStatusText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            if bandSync.isScanning {
                                bandSync.stopScanningForBand()
                            } else {
                                bandSync.startScanningForBand()
                            }
                        } label: {
                            if bandSync.isScanning {
                                ProgressView()
                            } else {
                                Text(L10n.text("Quét", "Scan", lang: settings.language))
                                    .font(.caption.weight(.bold))
                            }
                        }
                        .buttonStyle(.bordered)
                    }

                    if bandSync.detectedBands.isEmpty {
                        Text(L10n.text(
                            "Nếu Mi Band 9 Pro đang ghép đôi sẵn qua Mi Fitness, đồng hồ có thể ẩn quảng bá BLE — bạn chỉ cần thực hiện Bước 2 và Bước 3 để xác nhận.",
                            "If Mi Band 9 Pro is already paired in Mi Fitness, it may hide BLE advertising — proceed to Step 2 & Step 3 to verify.",
                            lang: settings.language
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    } else {
                        ForEach(bandSync.detectedBands) { device in
                            HStack {
                                Image(systemName: "applewatch")
                                    .foregroundStyle(.green)
                                VStack(alignment: .leading) {
                                    Text(device.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text(device.isConnectedToSystem
                                         ? L10n.text("Đã kết nối với iPhone", "Connected to iPhone", lang: settings.language)
                                         : "RSSI: \(device.rssi) dBm")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                } header: {
                    Text(L10n.text("Bước 1 • Kiểm tra Bluetooth Mi Band 9 Pro", "Step 1 • Mi Band 9 Pro Bluetooth", lang: settings.language))
                }

                // Step 2: Notification / Mi Fitness ANCS
                Section {
                    HStack {
                        Image(systemName: bandSync.notificationAuthorized ? "bell.badge.fill" : "bell.slash.fill")
                            .foregroundStyle(bandSync.notificationAuthorized ? .green : .red)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.text("Quyền thông báo iOS (ANCS)", "iOS Notification Permission (ANCS)", lang: settings.language))
                                .font(.subheadline.weight(.semibold))
                            Text(bandSync.notificationAuthorized
                                 ? L10n.text("Đã cấp quyền", "Authorized", lang: settings.language)
                                 : L10n.text("Chưa cấp quyền — Bắt buộc để đẩy lên Mi Band", "Not authorized — Required for Mi Band", lang: settings.language))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !bandSync.notificationAuthorized {
                            Button(L10n.text("Cấp quyền", "Allow", lang: settings.language)) {
                                bandSync.requestNotificationPermission()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }

                    Text(L10n.text(
                        "Mở app Mi Fitness → Thiết bị → Thông báo ứng dụng → Bật thông báo cho \"MiNavi Pro\" (hoặc mục Khác).",
                        "Open Mi Fitness → Device → App Notifications → Enable notifications for \"MiNavi Pro\" (or Other).",
                        lang: settings.language
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } header: {
                    Text(L10n.text("Bước 2 • Bật chuyển tiếp trong Mi Fitness", "Step 2 • Enable Forwarding in Mi Fitness", lang: settings.language))
                }

                // Step 3: Send Test Signal & Confirm
                Section {
                    Button {
                        bandSync.sendTestSignal(lang: settings.language)
                    } label: {
                        Label(
                            L10n.text("Gửi tín hiệu Test sang Mi Band 9 Pro", "Send Test Alert to Mi Band 9 Pro", lang: settings.language),
                            systemImage: "paperplane.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .disabled(!bandSync.notificationAuthorized)

                    if !bandSync.lastPushedTitle.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.text("Lệnh gần nhất vừa gửi:", "Last sent alert:", lang: settings.language))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(bandSync.lastPushedTitle)
                                .font(.subheadline.weight(.bold))
                            Text(bandSync.lastPushedBody)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }

                    Toggle(isOn: $bandSync.isBandConfirmed) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.text("Xác nhận Mi Band 9 Pro đã nhận tín hiệu", "Confirm Mi Band 9 Pro Received Alert", lang: settings.language))
                                .font(.subheadline.weight(.semibold))
                            Text(L10n.text(
                                "Bật sau khi thấy đồng hồ rung và hiện mũi tên thử nghiệm.",
                                "Turn on after your band vibrates and shows the test turn.",
                                lang: settings.language
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(L10n.text("Bước 3 • Kiểm tra & Xác nhận kết nối", "Step 3 • Test & Confirm Connection", lang: settings.language))
                }

                // Optional: Vela Mini-Map Bridge (LAN WebSocket)
                Section {
                    HStack {
                        Circle()
                            .fill(watchStream.isConnected ? Color.green : Color.gray)
                            .frame(width: 10, height: 10)
                        Text(watchStream.isConnected
                             ? L10n.text("Đã nối Watch Bridge (Mini-Map 336×480)", "Watch Bridge Connected (336×480)", lang: settings.language)
                             : L10n.text("Chưa nối Watch Bridge", "Watch Bridge Disconnected", lang: settings.language))
                            .font(.subheadline)
                        Spacer()
                        Button(watchStream.isConnected
                               ? L10n.text("Ngắt", "Disconnect", lang: settings.language)
                               : L10n.text("Kết nối", "Connect", lang: settings.language)) {
                            if watchStream.isConnected {
                                watchStream.disconnect()
                            } else {
                                watchStream.connect(urlString: settings.watchBridgeURL)
                            }
                        }
                        .buttonStyle(.bordered)
                    }

                    TextField("ws://192.168.1.10:8765", text: $settings.watchBridgeURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote.monospaced())
                } header: {
                    Text(L10n.text("Tùy chọn • Luồng Mini-Map cho Vela (.rpk) / Bridge", "Optional • Vela (.rpk) Mini-Map Bridge", lang: settings.language))
                }
            }
            .navigationTitle(L10n.connectWatchTitle(settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.text("Xong", "Done", lang: settings.language)) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                bandSync.initializeBluetooth()
                bandSync.refreshNotificationStatus()
            }
        }
    }

    private var bluetoothStatusText: String {
        switch bandSync.bluetoothState {
        case .poweredOn: return L10n.text("Bluetooth đang bật", "Bluetooth Powered On", lang: settings.language)
        case .poweredOff: return L10n.text("Bluetooth đang tắt — Hãy bật trong Cài đặt iPhone", "Bluetooth Off — Enable in iOS Settings", lang: settings.language)
        case .unauthorized: return L10n.text("Chưa cấp quyền Bluetooth", "Bluetooth Unauthorized", lang: settings.language)
        default: return L10n.text("Đang kiểm tra...", "Checking...", lang: settings.language)
        }
    }
}
