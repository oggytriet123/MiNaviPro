import Foundation

@MainActor
final class WatchStreamClient: ObservableObject {
    @Published var isConnected: Bool = false
    @Published var lastError: String?

    private var webSocketTask: URLSessionWebSocketTask?
    private let session = URLSession(configuration: .default)
    private let encoder = JSONEncoder()

    func connect(urlString: String) {
        disconnect()
        let cleaned = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let url = URL(string: cleaned) else {
            lastError = "Invalid Bridge WebSocket URL"
            return
        }

        lastError = nil
        let task = session.webSocketTask(with: url)
        webSocketTask = task
        task.resume()
        isConnected = true
        listen(task: task)
    }

    func disconnect() {
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        isConnected = false
    }

    func send(payload: WatchNavPayload) {
        guard let task = webSocketTask, isConnected else { return }
        do {
            let data = try encoder.encode(payload)
            guard let jsonString = String(data: data, encoding: .utf8) else { return }
            task.send(.string(jsonString)) { [weak self] error in
                if let error {
                    Task { @MainActor in
                        self?.isConnected = false
                        self?.lastError = error.localizedDescription
                    }
                }
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func sendEndSession() {
        let endPayload = WatchNavPayload(
            type: "nav_end",
            timestamp: Int64(Date().timeIntervalSince1970 * 1000),
            connected: false,
            state: "idle",
            icon: "arrive",
            arrow: "",
            actionText: "",
            streetName: "",
            nextTurnDistanceMeters: 0,
            remainingDistanceMeters: 0,
            etaSeconds: 0,
            etaClockText: "",
            currentTimeText: "",
            speedKmh: 0,
            speedLimitKmh: 50,
            showSpeedAndLimit: true,
            showCameraAlerts: true,
            cameraDistanceMeters: nil,
            latitude: 0,
            longitude: 0,
            headingDeg: 0,
            alertLevel: 0,
            nextStepArrow: nil,
            nextStepAction: nil,
            miniMapPoints: [],
            nextTurnPoint: nil
        )
        send(payload: endPayload)
        disconnect()
    }

    private func listen(task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.webSocketTask === task else { return }
                switch result {
                case .success:
                    self.isConnected = true
                    self.listen(task: task)
                case .failure(let error):
                    self.isConnected = false
                    self.lastError = error.localizedDescription
                }
            }
        }
    }
}
