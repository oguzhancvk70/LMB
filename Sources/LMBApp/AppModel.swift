import AppKit
import Foundation
import LMBCore
import Observation

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    var status: DaemonStatus?
    var connectionError: String?
    var history: [HistoryPoint] = []
    var logs: [String] = []
    var windowOpen = false
    var settingsOpen = false
    var busy = false
    var lastError: String?
    var probeRunning = false

    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var lastEventID: Int {
        get { UserDefaults.standard.integer(forKey: "lastEventID") }
        set { UserDefaults.standard.set(newValue, forKey: "lastEventID") }
    }

    var showPercent: Bool {
        get { access(keyPath: \.showPercent); return UserDefaults.standard.object(forKey: "showPercent") as? Bool ?? true }
        set { withMutation(keyPath: \.showPercent) { UserDefaults.standard.set(newValue, forKey: "showPercent") } }
    }
    var notificationsOn: Bool {
        get { access(keyPath: \.notificationsOn); return UserDefaults.standard.object(forKey: "notificationsOn") as? Bool ?? true }
        set { withMutation(keyPath: \.notificationsOn) { UserDefaults.standard.set(newValue, forKey: "notificationsOn") } }
    }
    var onboardingDone: Bool {
        get { access(keyPath: \.onboardingDone); return UserDefaults.standard.bool(forKey: "onboardingDone") }
        set { withMutation(keyPath: \.onboardingDone) { UserDefaults.standard.set(newValue, forKey: "onboardingDone") } }
    }

    var connected: Bool { status != nil && connectionError == nil }
    var versionMismatch: Bool { status.map { $0.version != LMB.version } ?? false }
    var settings: Settings { status?.settings ?? Settings() }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                let fast = (self?.windowOpen ?? false) || (self?.settingsOpen ?? false)
                try? await Task.sleep(for: .seconds(fast ? 2 : 30))
            }
        }
    }

    func refresh() async {
        let r = await Task.detached { () -> Result<DaemonStatus, Error> in
            Result { try SocketClient(timeout: 5).status() }
        }.value
        switch r {
        case .success(let s):
            status = s
            connectionError = nil
            handleEvents(s.events)
        case .failure(let e):
            connectionError = "\(e)"
        }
    }

    private func handleEvents(_ events: [DaemonEvent]) {
        let last = lastEventID
        if last == 0 || (events.last.map { $0.id < last } ?? false) {
            lastEventID = events.last?.id ?? 0
            return
        }
        for e in events where e.id > last {
            if notificationsOn { Notifier.post(e) }
        }
        if let m = events.last?.id { lastEventID = m }
    }

    @discardableResult
    func send(_ cmd: Command, _ args: JSONValue? = nil, timeout: Int = 30) async -> JSONValue? {
        busy = true
        defer { busy = false }
        let r = await Task.detached { () -> Result<JSONValue?, Error> in
            Result { try SocketClient(timeout: timeout).send(cmd, args) }
        }.value
        switch r {
        case .success(let v):
            lastError = nil
            if let v, let s = try? v.to(DaemonStatus.self) { status = s }
            return v
        case .failure(let e):
            lastError = "\(e)"
            return nil
        }
    }

    func update(_ mutate: (inout Settings) -> Void) {
        var s = settings
        mutate(&s)
        if var st = status { st.settings = s; status = st }
        Task {
            if let v = await send(.setSettings, try? JSONValue.from(s)), let ns = try? v.to(Settings.self) {
                status?.settings = ns
            }
            await refresh()
        }
    }

    func loadHistory(_ range: HistoryRange) async {
        if let v = await send(.history, .object(["range": .string(range.rawValue)])),
           let h = try? v.to([HistoryPoint].self) { history = h }
    }

    func loadLogs() async {
        if let v = await send(.logs, .object(["lines": .number(200)])), let l = try? v.to([String].self) { logs = l }
    }

    func probe() async {
        probeRunning = true
        await send(.probe, timeout: 60)
        probeRunning = false
        await refresh()
    }

    func diagnosticsReport() -> String {
        var out = "LMB Tanılama Raporu · \(Date().formatted())\n"
        out += "Uygulama \(LMB.version)\n"
        if let s = status {
            let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601
            out += String(decoding: (try? e.encode(s)) ?? Data(), as: UTF8.self)
        } else {
            out += "Daemon bağlantısı yok: \(connectionError ?? "-")\n"
        }
        out += "\n\n--- Log (son 200) ---\n" + logs.joined(separator: "\n")
        return out
    }
}
