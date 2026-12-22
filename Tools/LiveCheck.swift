// Run explicitly only. This test changes the active system keyboard briefly.
import AppKit

final class VolatilePreferences: UserDefaults {
    private var values = [String: Any]()
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
}

@main
@MainActor
struct LiveCheck {
    static func main() async throws {
        _ = NSApplication.shared
        let system = SystemKeyboard()
        let list = system.reload()
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--switch" {
            let destination = CommandLine.arguments[2]
            guard system.select(destination) else { exit(2) }
            print("External selector sees \(system.currentID() ?? "unknown")")
            return
        }
        guard CommandLine.arguments.last == "--test-restore",
              let original = list.first(where: { $0.id == system.currentID() }),
              let other = list.first(where: { $0.id != original.id }) else {
            print("Read only:", list.map(\.name), "current:", system.currentID() ?? "unknown")
            return
        }
        let lock = InputLock(keyboard: system, defaults: VolatilePreferences())
        lock.start()
        lock.choose(original)
        var changed = false
        var recovered = false
        let start = ProcessInfo.processInfo.systemUptime
        lock.stateChanged = {
            let elapsed = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            print("+\(elapsed)ms", lock.current ?? "unknown", lock.state)
            if lock.current == other.id { changed = true }
            if changed && lock.state == .locked { recovered = true }
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = ["--switch", other.id]
        try process.run()
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(25))
            if recovered && !process.isRunning { break }
        }
        try await Task.sleep(for: .milliseconds(300))
        lock.stateChanged = nil
        lock.setEnabled(false)
        let passed = recovered && system.currentID() == original.id
        if system.currentID() != original.id {
            print("Fallback: restoring original")
            _ = system.select(original.id)
            try await Task.sleep(for: .milliseconds(300))
        }
        print("Original:", original.name, "Final:", system.currentID() ?? "unknown", "automatic:", passed)
        if !passed || system.currentID() != original.id { exit(1) }
    }
}
