# MiNavi Pro — Ứng Dụng Dẫn Đường Cho Xiaomi Smart Band 9 Pro (iOS)

Ứng dụng định vị và dẫn đường Turn-by-Turn độ chính xác cao lấy cảm hứng từ **G Navigation**, thiết kế riêng cho **Xiaomi Smart Band 9 Pro (336 × 480 px)** kết hợp với **iPhone (iOS 17+, cài đặt bằng file `.ipa` qua Sideloadly)**.

---

## Cấu trúc dự án

| Thư mục | Mô tả |
|---|---|
| `ios-app/` | Ứng dụng iPhone Native (**Swift + SwiftUI, iOS 17+**): Apple MapKit 3D Dark Mode, tìm kiếm địa điểm + chạm giữ ghim điểm, định tuyến **Valhalla** (có chế độ **Xe máy tránh cao tốc**) + fallback Apple MapKit, **Map-Matching bám tim đường**, Auto-Reroute (>35m/3s), Test GPS, đồng bộ **Mi Band 9 Pro qua ANCS/Mi Fitness** (mốc `300m → 100m → 25m` + nút gửi lại 1 chạm) và truyền luồng Mini-Map WebSocket 1Hz. |
| `watch-vela-app/` | Ứng dụng đồng hồ **Xiaomi Vela Quick App (`.rpk`)** chuẩn **336 × 480 px** cho Mi Band 9 Pro: màn hình chờ kết nối từ điện thoại, chạm đổi nhanh giữa **[2 tầng Mũi tên + Mini-Map xoay hướng xe]** và **[Chữ cực to dưới nắng]**, rung cảnh báo `@system.vibrator`. |
| `watch-bridge/` | Server LAN Node.js (không cần cài thư viện ngoài) nhận luồng GPS + Mini-Map trực tiếp từ iPhone và hiển thị khung giả lập chuẩn **Mi Band 9 Pro 336×480** trên trình duyệt để kiểm thử / thuyết trình đồ án. |
| `.github/workflows/build-ipa.yml` | Tự động biên dịch mã nguồn Swift thành file **`MiNaviPro.ipa`** (unsigned) miễn phí trên GitHub Actions mà không cần máy Mac. |

---

## 1. Cách xuất file `.ipa` trên Windows và cài lên iPhone bằng Sideloadly

1. **Đưa thư mục dự án lên GitHub:**
   ```powershell
   git init
   git add .
   git commit -m "Initial MiNavi Pro"
   git branch -M main
   git remote add origin https://github.com/<tai-khoan-cua-ban>/<ten-repo>.git
   git push -u origin main
   ```
2. **Tải file `MiNaviPro.ipa`:**
   - Mở repo trên GitHub → tab **Actions** → chọn workflow **Build MiNavi Pro IPA (Sideloadly)** vừa chạy xong.
   - Kéo xuống mục **Artifacts** → tải file `MiNaviPro-iOS-IPA.zip` và giải nén lấy **`MiNaviPro.ipa`**.
3. **Cài lên iPhone bằng Sideloadly (Windows):**
   - Cắm iPhone vào máy tính Windows, mở **Sideloadly**.
   - Kéo thả **`MiNaviPro.ipa`** vào Sideloadly → nhập Apple ID miễn phí → bấm **Start**.
   - Trên iPhone: vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị** → nhấn **Tin cậy (Trust)** Apple ID của bạn.

---

## 2. Cách thiết lập kết nối với Mi Band 9 Pro thật (qua Mi Fitness)

1. Đảm bảo **Mi Band 9 Pro** đang kết nối bình thường với iPhone qua ứng dụng **Mi Fitness**.
2. Trong **Mi Fitness**: vào **Thiết bị → Thông báo và cuộc gọi → Thông báo ứng dụng** → bật **Thông báo ứng dụng** và bật mục **Khác (Other)** *(trên iOS, Mi Fitness không liệt kê tên app cài ngoài riêng lẻ mà chuyển tiếp qua mục Khác)*.
3. Trên **iPhone**:
   - Vào **Cài đặt → Bluetooth** → bấm biểu tượng **(i)** cạnh **Xiaomi Smart Band 9 Pro** → bật **Chia sẻ thông báo hệ thống (Share System Notifications)**.
   - Vào **Cài đặt → Thông báo → MiNavi Pro** → đặt **Hiển thị bản xem trước (Show Previews)** thành **Luôn luôn** hoặc **Khi được mở khóa**.
4. Mở **MiNavi Pro** trên iPhone → chạm vào thẻ trạng thái **Mi Band** ở phía trên (có sẵn nút **Mở Mi Fitness** và **Cài đặt TB** ngay trong app):
   - **Bước 1:** Kiểm tra Bluetooth đang bật.
   - **Bước 2:** Bấm **Mở Mi Fitness** để kiểm tra bật mục **Khác** và cấp quyền Thông báo iOS (ANCS).
   - **Bước 3:** Nhấn **"Gửi tín hiệu Test sang Mi Band 9 Pro"** → thấy đồng hồ rung & hiện `↱ 100m • Rẽ phải` → bật **"Xác nhận Mi Band 9 Pro đã nhận tín hiệu"**.
5. Chọn điểm đến (gõ ô tìm kiếm hoặc **chạm giữ trực tiếp lên bản đồ**), chọn chế độ **Xe máy**, nhấn **Bắt đầu dẫn đường** (hoặc **Test GPS** để chạy thử ngay tại nhà).

> **Mẹo dùng Valhalla ổn định hơn:** Mặc định app dùng server Valhalla cộng đồng miễn phí. Nếu cần độ ổn định cao hơn khi đi xa, bạn có thể đăng ký **Stadia Maps API Key** miễn phí rồi dán trực tiếp vào mục **Cài đặt** trong app iPhone (không cần build lại `.ipa`).

---

## 3. Cách chạy Watch Bridge & Xem trực tiếp Mini-Map 336×480 từ iPhone

1. Trên máy tính Windows (cùng Wi-Fi với iPhone), chạy lệnh:
   ```powershell
   node watch-bridge/server.js
   ```
2. Terminal sẽ hiển thị:
   - Địa chỉ xem màn hình Mi Band 9 Pro trên trình duyệt: `http://localhost:8765`
   - Địa chỉ nhập vào iPhone: `ws://<IP-PC-cua-ban>:8765`
3. Mở **MiNavi Pro** trên iPhone → vào **Kết nối Mi Band 9 Pro** → nhập địa chỉ `ws://<IP-PC>:8765` → nhấn **Kết nối**.
4. Khi bắt đầu dẫn đường (hoặc bấm **Test GPS** trên iPhone), màn hình Mi Band 9 Pro 336×480 sẽ tự động chuyển từ trạng thái chờ sang hiển thị **Mũi tên + Mini-Map xoay theo hướng xe**. Chạm vào màn hình đồng hồ để chuyển sang chế độ **Chữ cực to dưới nắng**.

---

## 4. Build gói `.rpk` cho Xiaomi Vela (AIoT-IDE)

- Mở thư mục `watch-vela-app/` bằng **Xiaomi AIoT-IDE** (Vela Quick App).
- Chọn thiết bị mục tiêu là màn hình chữ nhật **336 × 480** (Xiaomi Smart Band 9 Pro) để chạy thử trên Vela Emulator hoặc đóng gói file `.rpk`.
