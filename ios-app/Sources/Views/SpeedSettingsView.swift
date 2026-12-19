import SwiftUI

struct SpeedSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Live Mi Band horizontal map preview card (matches G-Navigation style)
                watchPreviewBezel
                    .padding(.top, 8)

                // Toggles Card
                VStack(spacing: 0) {
                    Toggle(
                        L10n.text("Tốc độ và biển giới hạn", "Speed & speed limit sign", lang: settings.language),
                        isOn: $settings.showSpeedAndLimit
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)

                    Divider().padding(.leading, 16)

                    Toggle(
                        L10n.text("Camera", "Speed cameras", lang: settings.language),
                        isOn: $settings.showCameraAlerts
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)

                    Divider().padding(.leading, 16)

                    HStack {
                        Text(L10n.text("Giới hạn tốc độ mặc định", "Default speed limit", lang: settings.language))
                        Spacer()
                        Picker("", selection: $settings.defaultSpeedLimitKmh) {
                            ForEach([40, 50, 60, 70, 80], id: \.self) { limit in
                                Text("\(limit) km/h").tag(limit)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                // GPS Speed Calibration Card (- | + stepper)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.text("Hiệu chỉnh tốc độ GPS", "GPS Speed Calibration", lang: settings.language))
                                .font(.headline)

                            let sampleRaw = 50
                            let sampleShown = max(0, sampleRaw + settings.gpsSpeedOffsetKmh)
                            let sign = settings.gpsSpeedOffsetKmh >= 0 ? "+" : ""
                            Text(L10n.text(
                                "\(sign)\(settings.gpsSpeedOffsetKmh) km/h · GPS \(sampleRaw) km/h → đồng hồ hiện \(sampleShown) km/h",
                                "\(sign)\(settings.gpsSpeedOffsetKmh) km/h · GPS \(sampleRaw) km/h → watch shows \(sampleShown) km/h",
                                lang: settings.language
                            ))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()

                        HStack(spacing: 0) {
                            Button {
                                if settings.gpsSpeedOffsetKmh > -15 {
                                    settings.gpsSpeedOffsetKmh -= 1
                                }
                            } label: {
                                Image(systemName: "minus")
                                    .font(.headline)
                                    .frame(width: 44, height: 38)
                            }

                            Divider().frame(height: 22)

                            Button {
                                if settings.gpsSpeedOffsetKmh < 20 {
                                    settings.gpsSpeedOffsetKmh += 1
                                }
                            } label: {
                                Image(systemName: "plus")
                                    .font(.headline)
                                    .frame(width: 44, height: 38)
                            }
                        }
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Text(L10n.text(
                        "So tốc độ trên đồng hồ với đồng hồ xe khi chạy đều. Đồng hồ hiện cao hơn (ví dụ 52 khi xe chỉ 50): bấm − cho đến khi khớp. Đồng hồ hiện thấp hơn xe: bấm +. Cảnh báo quá tốc độ dùng tốc độ đã hiệu chỉnh.",
                        "Compare watch speed with your vehicle speedometer at steady speed. If watch reads higher, tap − until matched; if lower, tap +. Overspeed alerts use the calibrated speed.",
                        lang: settings.language
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(L10n.text("Tốc độ", "Speed", lang: settings.language))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Live Mi Band Horizontal Watch Preview

    private var watchPreviewBezel: some View {
        let demoRawSpeed = 34
        let shownSpeed = settings.calibratedSpeed(rawGpsKmh: demoRawSpeed)
        let isOverspeed = shownSpeed > settings.defaultSpeedLimitKmh

        return HStack(spacing: 0) {
            // Left strap stub
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [.black.opacity(0.85), .gray.opacity(0.45)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 24, height: 84)

            // Metallic watch bezel
            ZStack {
                Capsule()
                    .fill(LinearGradient(colors: [Color(white: 0.25), Color(white: 0.1)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 296, height: 142)
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 5)

                // Inner map screen
                ZStack {
                    // Simulated daylight street map canvas
                    Canvas { ctx, size in
                        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.94, green: 0.95, blue: 0.96)))

                        // City blocks
                        let blocks: [CGRect] = [
                            CGRect(x: 10, y: 12, width: 62, height: 42),
                            CGRect(x: 84, y: 12, width: 52, height: 42),
                            CGRect(x: 148, y: 38, width: 46, height: 34),
                            CGRect(x: 204, y: 38, width: 58, height: 44),
                            CGRect(x: 148, y: 84, width: 46, height: 38),
                            CGRect(x: 204, y: 92, width: 58, height: 32)
                        ]
                        for b in blocks {
                            ctx.fill(Path(roundedRect: b, cornerRadius: 4), with: .color(Color(red: 0.88, green: 0.89, blue: 0.91)))
                        }

                        // Secondary streets
                        var roadGrid = Path()
                        roadGrid.move(to: CGPoint(x: 0, y: 66))
                        roadGrid.addLine(to: CGPoint(x: size.width, y: 66))
                        roadGrid.move(to: CGPoint(x: 138, y: 0))
                        roadGrid.addLine(to: CGPoint(x: 138, y: size.height))
                        roadGrid.move(to: CGPoint(x: 200, y: 0))
                        roadGrid.addLine(to: CGPoint(x: 200, y: size.height))
                        ctx.stroke(roadGrid, with: .color(.white), lineWidth: 5)

                        // Blue route line (going up then turning left)
                        var route = Path()
                        route.move(to: CGPoint(x: 184, y: size.height))
                        route.addLine(to: CGPoint(x: 184, y: 24))
                        route.addLine(to: CGPoint(x: 105, y: 24))
                        ctx.stroke(route, with: .color(Color(red: 0.08, green: 0.42, blue: 0.88)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                    }

                    // Left dark translucent turn-by-turn overlay (exact G-Navi style)
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 3) {
                            Image(systemName: "arrow.turn.up.left")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .center)

                            Text("120 m")
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.31))
                                .frame(maxWidth: .infinity, alignment: .center)

                            Text("Lê Thánh Tôn")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .center)

                            Text("2.4 km · \(L10n.text("Đến", "ETA", lang: settings.language)) 14:45")
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(width: 118, height: 128)
                        .background(Color.black.opacity(0.62))

                        // Right live map area overlays
                        ZStack {
                            // Top clock pill
                            VStack {
                                Text("14:38")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.black.opacity(0.68), in: Capsule())
                                Spacer()
                            }
                            .padding(.top, 7)

                            // Camera alert badge
                            if settings.showCameraAlerts {
                                VStack(spacing: 2) {
                                    Circle()
                                        .fill(Color.orange)
                                        .frame(width: 22, height: 22)
                                        .overlay(
                                            Image(systemName: "camera.fill")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.white)
                                        )
                                        .overlay(Circle().stroke(.white, lineWidth: 1.5))

                                    Text("350 m")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Color.black.opacity(0.75), in: Capsule())
                                }
                                .offset(x: -44, y: -16)
                            }

                            // Vehicle blue arrow dot
                            Circle()
                                .fill(.white)
                                .frame(width: 24, height: 24)
                                .shadow(radius: 2)
                                .overlay(
                                    Image(systemName: "location.north.fill")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(.blue)
                                )
                                .offset(x: 4, y: 20)

                            // Right side: Speed limit + Speed circle
                            if settings.showSpeedAndLimit {
                                VStack(spacing: 6) {
                                    Circle()
                                        .fill(.white)
                                        .frame(width: 34, height: 34)
                                        .overlay(Circle().stroke(Color.red, lineWidth: 3.5))
                                        .overlay(
                                            Text("\(settings.defaultSpeedLimitKmh)")
                                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                                .foregroundStyle(.black)
                                        )

                                    Circle()
                                        .fill(isOverspeed ? Color.red : Color(red: 0.12, green: 0.45, blue: 0.92))
                                        .frame(width: 36, height: 36)
                                        .overlay(Circle().stroke(.white, lineWidth: 1.5))
                                        .overlay(
                                            VStack(spacing: -2) {
                                                Text("\(shownSpeed)")
                                                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                                                Text("km/h")
                                                    .font(.system(size: 6.5, weight: .bold))
                                            }
                                            .foregroundStyle(.white)
                                        )
                                }
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.trailing, 18)
                            }
                        }
                        .frame(width: 164, height: 128)
                    }
                }
                .frame(width: 282, height: 128)
                .clipShape(Capsule())
            }

            // Right strap stub
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [.gray.opacity(0.45), .black.opacity(0.85)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 24, height: 84)
        }
    }
}
