import AppKit
import Foundation

private struct ClaudeSession: Codable {
    let pid: Int32
    let sessionId: String
    let cwd: String
    let updatedAt: Int
    let status: String
    let name: String?
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var fsEventStream: FSEventStreamRef?
    private let sessionsDir = (("~/.claude/sessions") as NSString).expandingTildeInPath
    private var audioAlertEnabled = true
    private var lastAlertedKeys: Set<String> = []
    private var lastKnownStatuses: [String: String] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        refresh()
        startWatching()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopWatching()
    }

    private func readSessions() -> [ClaudeSession] {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: sessionsDir) else { return [] }
        return files
            .filter { $0.hasSuffix(".json") }
            .compactMap { file -> ClaudeSession? in
                let path = (sessionsDir as NSString).appendingPathComponent(file)
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                      let session = try? JSONDecoder().decode(ClaudeSession.self, from: data),
                      kill(session.pid, 0) == 0
                else { return nil }
                return session
            }
    }

    private func statusIcon(_ status: String) -> String {
        switch status {
        case "waiting": return "🟡"
        case "busy":    return "🔵"
        default:        return "⚪️"
        }
    }

    private func buildTitle(_ sessions: [ClaudeSession]) -> String {
        sessions.isEmpty ? "⚪️" : sessions.map { statusIcon($0.status) }.joined(separator: " ")
    }

    private func refresh() {
        let sessions = readSessions()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.updateMenu(sessions)
            self.maybePlaySound(sessions)
        }
    }

    private func updateMenu(_ sessions: [ClaudeSession]) {
        statusItem.button?.attributedTitle = NSAttributedString(
            string: buildTitle(sessions),
            attributes: [.font: NSFont.systemFont(ofSize: 10)]
        )

        let menu = NSMenu()

        if sessions.isEmpty {
            menu.addItem(NSMenuItem(title: "No active Claude sessions", action: nil, keyEquivalent: ""))
        } else {
            for session in sessions {
                let label = session.name ?? URL(fileURLWithPath: session.cwd).lastPathComponent
                let item = NSMenuItem(
                    title: "\(statusIcon(session.status)) \(label)",
                    action: #selector(openSession(_:)),
                    keyEquivalent: ""
                )
                item.representedObject = session.cwd
                item.target = self
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        let audioItem = NSMenuItem(
            title: "\(audioAlertEnabled ? "✓ " : "")Audio alert",
            action: #selector(toggleAudio),
            keyEquivalent: ""
        )
        audioItem.target = self
        menu.addItem(audioItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    @objc private func openSession(_ sender: NSMenuItem) {
        guard let cwd = sender.representedObject as? String else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: cwd))
    }

    @objc private func toggleAudio() {
        audioAlertEnabled.toggle()
        updateMenu(readSessions())
    }

    private func maybePlaySound(_ sessions: [ClaudeSession]) {
        guard audioAlertEnabled else { return }
        var shouldPlay = false

        let waiting = sessions.filter { $0.status == "waiting" }
        let waitingKeys = Set(waiting.map { "\($0.sessionId):\($0.updatedAt)" })
        if !waitingKeys.isSubset(of: lastAlertedKeys) {
            shouldPlay = true
            lastAlertedKeys = waitingKeys
        }

        for session in sessions {
            let prev = lastKnownStatuses[session.sessionId]
            let isReady = session.status != "waiting" && session.status != "busy"
            let wasActive = prev == "waiting" || prev == "busy"
            if isReady && wasActive {
                shouldPlay = true
            }
        }

        lastKnownStatuses = Dictionary(uniqueKeysWithValues: sessions.map { ($0.sessionId, $0.status) })

        if shouldPlay { NSSound(named: "Glass")?.play() }
    }

    private func startWatching() {
        try? FileManager.default.createDirectory(atPath: sessionsDir, withIntermediateDirectories: true)

        var ctx = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )

        let cb: FSEventStreamCallback = { _, info, _, _, _, _ in
            Unmanaged<AppDelegate>.fromOpaque(info!).takeUnretainedValue().refresh()
        }

        fsEventStream = FSEventStreamCreate(
            nil, cb, &ctx,
            [sessionsDir] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.1,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        )

        if let stream = fsEventStream {
            FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
            FSEventStreamStart(stream)
        }
    }

    private func stopWatching() {
        guard let stream = fsEventStream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        fsEventStream = nil
    }
}
